-- SPDX-License-Identifier: GPL-3.0-or-later

local system = require("./system.luau")
local tree = require("./tree.luau")

local WIDTH = noctalia.getConfig("width") or 352
local FONT = noctalia.getConfig("font_family") or "monospace"
local SHOW_GPU = noctalia.getConfig("show_gpu") ~= false
local MUTED = "on_surface_variant"
local INNER = WIDTH - 26
local gpuRequested = false
local nextSample = 0
local cpuHistory, gpuHistory = {}, {}
local liveStats, liveCores, details = {}, {}, nil
local lastRead, lastWrite

local function textLabel(text, width, color, size)
  return ui.label({
    text = tostring(text), fontFamily = FONT, fontSize = size or 12,
    maxWidth = width, color = color or MUTED,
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

local function section(title, icon, rows, width)
  local heading = ui.row({ padding = { right = 6 }, gap = 6, align = "center" }, {
    label(title, nil, "primary", nil, 12), glyph(icon),
  })
  return tree.branch("right", width or WIDTH, heading, rows)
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
  return ui.row({ width = width, height = 17, gap = 7, align = "center", justify = "end" }, children)
end

local function metric(name, value, color)
  return packed(INNER, {
    meter(value, 102, color), label("[" .. percent(value) .. "]", nil, "on_surface"), label(name),
  })
end

local function dataRow(name, value, width, color)
  -- Keep the whole pair against its connector; do not stretch the label into a separate column.
  local captionWidth = math.min((utf8.len(name) or #name) * 8, math.floor(width * 0.48))
  return packed(width, {
    textLabel("[" .. value .. "]", width - captionWidth - 7, color or "on_surface"),
    textLabel(name, captionWidth),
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
  return packed(118, {
    meter(value, 34, "secondary"), label(percent(value), 32, "on_surface", "right", 11),
    label(string.format("CPU%02d", index - 1), nil, MUTED, nil, 11),
  })
end

local function history(parent, value)
  if value == nil then return end
  if #parent == 48 then table.remove(parent, 1) end
  table.insert(parent, math.clamp(value / 100, 0, 1))
end

local function usageGraph(name, stats, values, color)
  return ui.row({ width = INNER, height = 26, gap = 8, align = "center", justify = "end" }, {
    ui.graph({ width = 123, height = 23, values = values, color = color, lineWidth = 1.5, fillOpacity = 0.14 }),
    label("[" .. percent(stats.usagePercent) .. " · " .. temp(stats.tempC) .. "]", nil, color),
    label(name),
  })
end

local function appendProcesses(rows, processes, field)
  for _, process in ipairs(processes) do
    table.insert(rows, dataRow(process.name, string.format("%.1f%%", process[field]), INNER))
  end
end

local function systemSection(stats, cores, details)
  local cpu, gpu = stats.cpu or {}, stats.gpu or {}
  local compute = { label(details.cpuName or "", INNER, MUTED, "right", 11) }
  table.insert(compute, usageGraph("CPU", cpu, cpuHistory, "primary"))
  if SHOW_GPU then table.insert(compute, usageGraph("GPU", gpu, gpuHistory, "secondary")) end
  if cpu.freqMhz then
    table.insert(compute, dataRow("Clock", string.format("%.2f GHz", cpu.freqMhz / 1000), INNER))
  end
  for i = 1, math.min(16, #cores), 2 do
    table.insert(compute, packed(INNER, {
      cores[i + 1] and core(i + 1, cores[i + 1]) or ui.box({ width = 1 }), core(i, cores[i]),
    }))
  end
  local load = stats.loadAvg
  if load and #load >= 3 then
    local suffix = #cores > 16 and string.format("  +%d threads", #cores - 16) or ""
    table.insert(compute, dataRow("Load", string.format("%.2f / %.2f / %.2f", load[1], load[2], load[3]) .. suffix, INNER))
  end
  local processes = {
    dataRow("Tasks", details.processes and string.format("%d total · %d running", details.processes, details.running) or "Sampling", INNER),
  }
  appendProcesses(processes, details.cpuTop, "cpu")
  local sensors = {}
  for i = 1, math.min(2, #details.temperatures) do
    local sensor = details.temperatures[i]
    table.insert(sensors, dataRow(sensor.label, temp(sensor.value), INNER))
  end
  for i = 1, math.min(2, #details.fans) do
    local fan = details.fans[i]
    table.insert(sensors, dataRow(fan.label, string.format("%.0f RPM", fan.value), INNER))
  end
  local rows = {
    section("COMPUTE", "cpu", compute, INNER),
    section("PROCESSES · CPU", "activity", processes, INNER),
  }
  if #sensors > 0 then table.insert(rows, section("THERMALS", "temperature", sensors, INNER)) end
  return section("SYSTEM", "device-desktop", rows)
end

local function diskLight(caption, value, lit, color)
  return packed(INNER, {
    label("[" .. rate(value) .. "]", nil, "on_surface"),
    ui.box({ width = 6, height = 6, radius = 3, fill = lit and color or "outline_variant" }),
    label(caption, nil, lit and color or MUTED),
  })
end

local function resourceSection(stats, details, readLit, writeLit)
  local ram, swap = stats.ram or {}, stats.swap or {}
  local used = ram.usedMb and bytes(ram.usedMb * 1024 ^ 2) or "—"
  local total = ram.totalMb and bytes(ram.totalMb * 1024 ^ 2) or "—"
  local memory = {
    metric("RAM", ram.usagePercent, "tertiary"),
    dataRow("Used", used .. " / " .. total, INNER),
  }
  if swap.totalMb and swap.totalMb > 0 and swap.usedMb then
    table.insert(memory, dataRow("Swap", bytes(swap.usedMb * 1024 ^ 2) .. " / " .. bytes(swap.totalMb * 1024 ^ 2), INNER))
  end
  appendProcesses(memory, details.ramTop, "ram")

  local disks = {
    diskLight("Read", details.diskRead, readLit, "tertiary"),
    diskLight("Write", details.diskWrite, writeLit, "primary"),
  }
  local mounts = noctalia.diskMounts()
  local paths = { "/" }
  for _, mount in ipairs(mounts) do
    if mount.path ~= "/" and #paths < 3 then table.insert(paths, mount.path) end
  end
  for _, path in ipairs(paths) do
    local disk = noctalia.diskStats(path)
    if disk and disk.totalBytes and disk.freeBytes then
      table.insert(disks, packed(INNER, {
        meter(disk.usagePercent, 72, "secondary"),
        label("[" .. bytes(disk.totalBytes - disk.freeBytes) .. " / " .. bytes(disk.totalBytes) .. "]"),
        label(path, nil, "on_surface"),
      }))
    end
  end
  return section("RESOURCES", "server-2", {
    section("MEMORY · TOP RAM", "device-desktop", memory, INNER),
    section("FILESYSTEMS", "device-floppy", disks, INNER),
  })
end

local function networkSection(stats, details)
  local net = stats.net or {}
  local traffic = details.interface and net.interfaces and net.interfaces[details.interface] or net
  return section("NETWORK", "network", {
    dataRow(details.interface or "Interface", details.address or "—", WIDTH),
    dataRow("↑ Up", rate(traffic.txBytesPerSec), WIDTH),
    dataRow("↓ Down", rate(traffic.rxBytesPerSec), WIDTH),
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
  local readLit = now < (details.readUntil or 0)
  local writeLit = now < (details.writeUntil or 0)
  if not sampled and readLit == lastRead and writeLit == lastWrite then return end
  lastRead, lastWrite = readLit, writeLit

  local distro = details.arch and label("", nil, "primary", nil, 35)
    or label(details.os or "Linux", nil, "primary", nil, 21)
  local battery = details.battery
  local batteryText = battery and string.format("%d%% · %s", battery.capacity, battery.status) or "Not available"
  desktopWidget.render(tree.root("right", WIDTH, {
    ui.row({ width = WIDTH + 26, height = 43, gap = 7, align = "center", justify = "end" }, {
      distro, ui.box({ width = 23, height = 1, fill = "primary/0.45" }),
    }),
    section(details.hostname or "HOST", "terminal-2", {
      dataRow("Kernel", details.kernel or "—", WIDTH),
      dataRow("Arch", details.machine or "—", WIDTH),
      dataRow("Uptime", uptime(details.uptime), WIDTH),
      dataRow("Battery", batteryText, WIDTH, battery and battery.capacity < 20 and "error" or nil),
    }),
    systemSection(liveStats, liveCores, details),
    resourceSection(liveStats, details, readLit, writeLit),
    networkSection(liveStats, details),
  }))
end

noctalia.setUpdateInterval(200)
