-- SPDX-License-Identifier: GPL-3.0-or-later

local system = require("./system.luau")
local tree = require("./tree.luau")

local WIDTH = noctalia.getConfig("width") or 352
local FONT = noctalia.getConfig("font_family") or "monospace"
local SHOW_GPU = noctalia.getConfig("show_gpu") ~= false
local MUTED = "on_surface_variant"
local INNER = WIDTH - 26
local CORES_PER_ROW = math.min(4, math.floor((INNER + 7) / 80))
local COMPUTE_FIELD = 42
local THERMAL_FIELD = 84
local NETWORK_FIELD = 104
local gpuRequested = false
local nextSample = 0
local cpuHistory, gpuHistory = {}, {}
local liveStats, liveCores, details = {}, {}, nil
local lastLights = ""

local function textLabel(text, width, color, size, weight)
  return ui.label({
    text = tostring(text), fontFamily = FONT, fontSize = size or 12,
    maxWidth = width, color = color or MUTED, fontWeight = weight or "medium",
    maxLines = 1, baseline = "textFixedHeight", shadow = true,
  })
end

local function label(text, width, color, align, size)
  local content = textLabel(text, width, color, size)
  if width == nil then return content end
  return ui.row({ width = width, align = "center", justify = align == "right" and "end" or align or "start" }, { content })
end

local function glyph(name, color, size)
  return ui.glyph({ name = name, color = color or "primary", size = size or 15 })
end

local function section(title, icon, rows)
  local heading = ui.row({ gap = 6, align = "center" }, {
    textLabel(title, nil, "primary", 12, "bold"), glyph(icon),
  })
  return tree.branch(heading, rows)
end

local function percent(value)
  return value == nil and "—" or string.format("%.0f%%", value)
end

local function temp(value)
  return value == nil and "—" or string.format("%.0f°C", value)
end

local function meter(value, width, color)
  return ui.progress({
    width = width, height = 5, radius = 0, track = "outline_variant",
    fill = color, progress = math.clamp((value or 0) / 100, 0, 1),
  })
end

local function packed(width, children)
  return ui.row({ width = width, height = 20, gap = 7, align = "center", justify = "end" }, children)
end

local function withGraph(reading, graph, graphHeight)
  return tree.leaf(ui.column({ width = INNER, gap = 3, align = "end" }, { reading, graph }),
    23 + graphHeight, 10)
end

local function dataRow(name, value, width, fieldWidth, color)
  fieldWidth = fieldWidth or 59
  return packed(width, {
    label("[" .. value .. "]", width - fieldWidth - 7, color or "on_surface", "right"),
    tree.field(textLabel(name, fieldWidth - 4), fieldWidth),
  })
end

local function bytes(value)
  if value == nil then return "—" end
  if value >= 1024 ^ 4 then return string.format("%.1f TiB", value / 1024 ^ 4) end
  if value >= 1024 ^ 3 then return string.format("%.1f GiB", value / 1024 ^ 3) end
  if value >= 1024 ^ 2 then return string.format("%.1f MiB", value / 1024 ^ 2) end
  return string.format("%.0f KiB", value / 1024)
end

local function rate(value)
  return value == nil and "—" or (bytes(value) .. "/s")
end

local function uptime(value)
  if not value then return "—" end
  local mins = math.floor(value / 60)
  return string.format("%dd %02dh %02dm", math.floor(mins / 1440), math.floor(mins / 60) % 24, mins % 60)
end

local function core(index, value)
  return packed(73, {
    label("[" .. percent(value) .. "]", 39, "secondary", "right", 11),
    label(string.format("C%02d", index - 1), nil, MUTED, nil, 11),
  })
end

local function history(parent, value)
  if value == nil then return end
  if #parent == 48 then table.remove(parent, 1) end
  table.insert(parent, math.clamp(value / 100, 0, 1))
end

local function usageGraph(name, stats, values, color)
  return withGraph(
    dataRow(name, percent(stats.usagePercent) .. " · " .. temp(stats.tempC), INNER, COMPUTE_FIELD, color),
    ui.graph({ width = 158, height = 17, values = values, color = color, lineWidth = 1.5, fillOpacity = 0.14 }),
    17)
end

local function appendProcesses(rows, processes, field)
  for _, process in ipairs(processes) do
    table.insert(rows, packed(INNER, {
      label(process.name, 142, MUTED, "start"),
      label(string.format("[%.1f%%]", process[field]), 57, "on_surface", "right"),
    }))
  end
end

local function systemSection(stats, cores, details)
  local cpu, gpu = stats.cpu or {}, stats.gpu or {}
  local compute = { label(details.cpuName or "", INNER, MUTED, "right", 11) }
  table.insert(compute, usageGraph("CPU", cpu, cpuHistory, "primary"))
  if SHOW_GPU then table.insert(compute, usageGraph("GPU", gpu, gpuHistory, "secondary")) end
  if cpu.freqMhz then
    table.insert(compute, dataRow("Clock", string.format("%.2f GHz", cpu.freqMhz / 1000), INNER, COMPUTE_FIELD))
  end
  for i = 1, math.min(16, #cores), CORES_PER_ROW do
    local cells = {}
    for index = i, math.min(i + CORES_PER_ROW - 1, #cores, 16) do
      table.insert(cells, core(index, cores[index]))
    end
    table.insert(compute, packed(INNER, cells))
  end
  local load = stats.loadAvg
  if load and #load >= 3 then
    local suffix = #cores > 16 and string.format("  +%d threads", #cores - 16) or ""
    table.insert(compute, dataRow("Load", string.format("%.2f / %.2f / %.2f", load[1], load[2], load[3]) .. suffix, INNER, COMPUTE_FIELD))
  end
  local processes = {
    dataRow("Tasks", details.processes and string.format("%d total · %d running", details.processes, details.running) or "Sampling", INNER),
  }
  appendProcesses(processes, details.cpuTop, "cpu")
  local sensors = {}
  for i = 1, math.min(2, #details.temperatures) do
    local sensor = details.temperatures[i]
    table.insert(sensors, dataRow(sensor.label, temp(sensor.value), INNER, THERMAL_FIELD))
  end
  for i = 1, math.min(2, #details.fans) do
    local fan = details.fans[i]
    table.insert(sensors, dataRow(fan.label, string.format("%.0f RPM", fan.value), INNER, THERMAL_FIELD))
  end
  local rows = {
    section("COMPUTE", "cpu", compute),
    section("PROCESSES · CPU", "activity", processes),
  }
  if #sensors > 0 then table.insert(rows, section("THERMALS", "temperature", sensors)) end
  return section("SYSTEM", "device-desktop", rows)
end

-- A row with an activity light; without a color the light is an empty spacer.
local function lightRow(caption, value, lit, color, width, fieldWidth)
  local markerColor = color and (lit and color or "outline_variant")
  return packed(width, {
    label("[" .. value .. "]", width - fieldWidth - 19, "on_surface", "right"),
    ui.box({ width = 5, height = 5, radius = 0, fill = markerColor }),
    tree.field(textLabel(caption, fieldWidth - 4, lit and color or MUTED), fieldWidth),
  })
end

local function diskRow(caption, value, lit, color)
  return lightRow(caption, value, lit, color, INNER, 44)
end

local function resourceSection(stats, details, readLit, writeLit)
  local ram, swap = stats.ram or {}, stats.swap or {}
  local used = ram.usedMb and bytes(ram.usedMb * 1024 ^ 2) or "—"
  local total = ram.totalMb and bytes(ram.totalMb * 1024 ^ 2) or "—"
  local memory = {
    withGraph(dataRow("RAM", percent(ram.usagePercent) .. " · " .. used .. " / " .. total, INNER),
      meter(ram.usagePercent, 158, "tertiary"), 5),
  }
  if swap.totalMb and swap.totalMb > 0 and swap.usedMb then
    table.insert(memory, dataRow("Swap", bytes(swap.usedMb * 1024 ^ 2) .. " / " .. bytes(swap.totalMb * 1024 ^ 2), INNER))
  end
  appendProcesses(memory, details.ramTop, "ram")

  local disks = {
    diskRow("Read", rate(details.diskRead), readLit, "tertiary"),
    diskRow("Write", rate(details.diskWrite), writeLit, "secondary"),
  }
  local mounts = noctalia.diskMounts()
  local paths = { "/" }
  for _, mount in ipairs(mounts) do
    if mount.path ~= "/" and #paths < 3 then table.insert(paths, mount.path) end
  end
  for _, path in ipairs(paths) do
    local disk = noctalia.diskStats(path)
    if disk and disk.totalBytes and disk.freeBytes then
      table.insert(disks, withGraph(
        diskRow(path, bytes(disk.totalBytes - disk.freeBytes) .. " / " .. bytes(disk.totalBytes)),
        meter(disk.usagePercent, 158, "secondary"), 5))
    end
  end
  return section("RESOURCES", "server-2", {
    section("MEMORY · TOP RAM", "device-desktop", memory),
    section("FILESYSTEMS", "device-floppy", disks),
  })
end

local function networkSection(stats, details, upLit, downLit)
  local net = stats.net or {}
  local traffic = details.interface and net.interfaces and net.interfaces[details.interface] or net
  return section("NETWORK", "network", {
    lightRow(details.interface or "Interface", details.address or "—", false, nil, WIDTH, NETWORK_FIELD),
    lightRow("↑ Up", rate(traffic.txBytesPerSec), upLit, "secondary", WIDTH, NETWORK_FIELD),
    lightRow("↓ Down", rate(traffic.rxBytesPerSec), downLit, "tertiary", WIDTH, NETWORK_FIELD),
  })
end

function update()
  if SHOW_GPU and not gpuRequested then gpuRequested = noctalia.setGpuMonitoring(true) end
  local now = noctalia.nowMs()
  local sampled = now >= nextSample
  if sampled then
    nextSample = now + 1000
    details = system.sample(now)
    liveStats = noctalia.systemStats() or {}
    liveCores = noctalia.cpuCores() or {}
    history(cpuHistory, liveStats.cpu and liveStats.cpu.usagePercent)
    history(gpuHistory, SHOW_GPU and liveStats.gpu and liveStats.gpu.usagePercent or nil)
  end
  system.sampleDisk(now)
  if not details then return end
  system.sampleTraffic(now, details.interface)
  local readLit = now < (details.readUntil or 0)
  local writeLit = now < (details.writeUntil or 0)
  local upLit = now < (details.txUntil or 0)
  local downLit = now < (details.rxUntil or 0)
  local lights = tostring(readLit) .. tostring(writeLit) .. tostring(upLit) .. tostring(downLit)
  if not sampled and lights == lastLights then return end
  lastLights = lights

  local distro = details.arch and label("", nil, "primary", nil, 35)
    or label(details.os or "Linux", nil, "primary", nil, 21)
  local battery = details.battery
  local batteryText = battery and string.format("%d%% · %s", battery.capacity, battery.status) or "Not available"
  desktopWidget.render(tree.root("right", WIDTH, {
    section(details.hostname or "HOST", "terminal-2", {
      dataRow("Kernel", details.kernel or "—", WIDTH),
      dataRow("Arch", details.machine or "—", WIDTH),
      dataRow("Uptime", uptime(details.uptime), WIDTH),
      dataRow("Battery", batteryText, WIDTH, nil, battery and battery.capacity < 20 and "error" or nil),
    }),
    systemSection(liveStats, liveCores, details),
    resourceSection(liveStats, details, readLit, writeLit),
    networkSection(liveStats, details, upLit, downLit),
  }, distro, { indent = 22, sectionGap = 20 }))
end

noctalia.setUpdateInterval(system.UPDATE_MS)
