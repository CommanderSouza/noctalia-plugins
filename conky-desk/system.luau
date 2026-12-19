-- SPDX-License-Identifier: GPL-3.0-or-later

local system = {}
-- How often desktop.luau runs update().
system.UPDATE_MS = 500
-- A read callback lands after the update that queued it, so a light first shows one
-- update later. Keep it on past that update, but not past the one after.
local LIGHT_MS = system.UPDATE_MS * 3 // 2
local details = { cpuTop = {}, ramTop = {}, temperatures = {}, fans = {} }
local nextDetails = 0
local nextSensors = 0
local detailsPending = false
local identityRequested = false
local previousDisk
local rateBase
local diskPending = false
local previousNet
local netPending = false

local function sampleProcesses()
  if detailsPending then return end
  detailsPending = noctalia.runAsync({ "env", "LC_ALL=C", "ps", "-eo", "stat=,pcpu=,pmem=,comm=", "--sort=-pcpu" }, function(result)
    detailsPending = false
    if result.exitCode ~= 0 then return end

    local processes, running = {}, 0
    for state, cpu, ram, name in result.stdout:gmatch("([^%s]+)%s+([%d.]+)%s+([%d.]+)%s+([^\r\n]+)") do
      if name ~= "ps" then
        if state:sub(1, 1) == "R" then running += 1 end
        table.insert(processes, { name = name, cpu = tonumber(cpu), ram = tonumber(ram) })
      end
    end

    details.processes = #processes
    details.running = running
    details.cpuTop = {}
    for i = 1, math.min(3, #processes) do details.cpuTop[i] = processes[i] end
    table.sort(processes, function(a, b)
      if a.ram ~= b.ram then return a.ram > b.ram end
      return a.name < b.name
    end)
    details.ramTop = {}
    for i = 1, math.min(3, #processes) do details.ramTop[i] = processes[i] end
  end)
end

local function sampleNetwork()
  if not noctalia.commandExists("ip") then return end
  -- This is a route lookup in the kernel, not a connection to the address.
  noctalia.runAsync({ "ip", "-j", "-4", "route", "get", "1.1.1.1" }, function(result)
    local routes = result.exitCode == 0 and noctalia.json.decode(result.stdout)
    local route = type(routes) == "table" and routes[1]
    details.interface = route and route.dev or nil
    details.address = route and route.prefsrc or nil
  end)
end

local function sampleSensors()
  noctalia.runAsync({ "sh", noctalia.pluginDir() .. "/sensors.sh" }, function(result)
    if result.exitCode ~= 0 then return end
    local temperatures, fans, battery = {}, {}, nil
    for kind, raw, label in result.stdout:gmatch("(%a+)\t([%-]?%d+)\t([^\r\n]+)") do
      local value = tonumber(raw)
      if kind == "temp" and value > -50000 and value < 150000 then
        table.insert(temperatures, { label = label, value = value / 1000 })
      elseif kind == "fan" and value >= 0 then
        table.insert(fans, { label = label, value = value })
      elseif kind == "battery" and not battery and value >= 0 and value <= 100 then
        battery = { capacity = value, status = label }
      end
    end
    details.temperatures = temperatures
    details.fans = fans
    details.battery = battery
  end)
end

function system.sampleDisk(now)
  if diskPending then return end
  diskPending = noctalia.readFileAsync("/proc/diskstats", function(text)
    diskPending = false
    if not text then return end
    local reads, writes = 0, 0
    for line in text:gmatch("[^\n]+") do
      local name, readSectors, writeSectors = line:match(
        "^%s*%d+%s+%d+%s+(%S+)%s+%d+%s+%d+%s+(%d+)%s+%d+%s+%d+%s+%d+%s+(%d+)"
      )
      -- Count entire devices, not their partitions or the device-mapper layer above them.
      if name and (name:match("^[svh]d%a+$") or name:match("^nvme%d+n%d+$") or name:match("^mmcblk%d+$")) then
        reads += tonumber(readSectors)
        writes += tonumber(writeSectors)
      end
    end
    local current = { reads = reads, writes = writes, time = now }
    if not previousDisk or reads < previousDisk.reads or writes < previousDisk.writes then
      rateBase = current
      details.diskRead, details.diskWrite = nil, nil
    else
      if reads > previousDisk.reads then details.readUntil = now + LIGHT_MS end
      if writes > previousDisk.writes then details.writeUntil = now + LIGHT_MS end
      if now - rateBase.time >= 1000 then
        local factor = 512000 / (now - rateBase.time)
        details.diskRead = (reads - rateBase.reads) * factor
        details.diskWrite = (writes - rateBase.writes) * factor
        rateBase = current
      end
    end
    previousDisk = current
  end)
end

function system.sampleTraffic(now, interface)
  if netPending or not interface then return end
  netPending = noctalia.readFileAsync("/proc/net/dev", function(text)
    netPending = false
    local rx, tx
    for line in (text or ""):gmatch("[^\n]+") do
      local name, counters = line:match("^%s*([^%s:]+):(.*)$")
      if name == interface then
        -- Received bytes are the first counter, transmitted bytes the ninth.
        local fields = {}
        for value in counters:gmatch("%d+") do table.insert(fields, tonumber(value)) end
        rx, tx = fields[1], fields[9]
        break
      end
    end
    if not rx or not tx then
      previousNet = nil
      return
    end
    if previousNet and previousNet.interface == interface then
      if rx > previousNet.rx then details.rxUntil = now + LIGHT_MS end
      if tx > previousNet.tx then details.txUntil = now + LIGHT_MS end
    end
    previousNet = { interface = interface, rx = rx, tx = tx }
  end)
end

function system.sample(now)
  if not identityRequested then
    identityRequested = true
    noctalia.runAsync({ "uname", "-n", "-r", "-m" }, function(result)
      if result.exitCode == 0 then
        details.hostname, details.kernel, details.machine = result.stdout:match("^(%S+)%s+(%S+)%s+(%S+)")
      end
    end)
    noctalia.readFileAsync("/proc/cpuinfo", function(text)
      details.cpuName = text and text:match("model name%s*:%s*([^\n]+)")
    end)
    noctalia.readFileAsync("/etc/os-release", function(text)
      if not text then return end
      local fields = {}
      for key, value in text:gmatch("([A-Z_]+)=([^\r\n]+)") do
        fields[key] = value:gsub('^"(.*)"$', "%1")
      end
      details.arch = fields.ID == "arch" or (fields.ID_LIKE or ""):find("%f[%a]arch%f[%A]") ~= nil
      details.os = fields.ID == "arch" and "Arch Linux" or fields.NAME
    end)
  end
  if now >= nextDetails then
    nextDetails = now + 8000
    noctalia.readFileAsync("/proc/uptime", function(text)
      details.uptime = text and tonumber(text:match("^[%d.]+"))
    end)
    sampleProcesses()
    sampleNetwork()
  end
  if now >= nextSensors then
    nextSensors = now + 15000
    sampleSensors()
  end

  return details
end

return system
