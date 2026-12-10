-- SPDX-License-Identifier: GPL-3.0-or-later

local system = require("./system.luau")
local online = require("./online.luau")
local tree = require("./tree.luau")

local WIDTH = noctalia.getConfig("width") or 352
local FONT = noctalia.getConfig("font_family") or "monospace"
local CITY = (noctalia.getConfig("weather_city") or ""):match("^%s*(.-)%s*$")
local SHOW_GPU = noctalia.getConfig("show_gpu") ~= false
local MUTED = "on_surface_variant"
local HALF = (WIDTH - 12) / 2
local gpuRequested = false
local nextSample = 0
local cpuHistory, gpuHistory = {}, {}
local liveStats, liveCores, details = {}, {}, nil
local lastRead, lastWrite

local function label(text, width, color, align, size)
  local content = ui.label({
    text = tostring(text), fontFamily = FONT, fontSize = size or 12,
    maxWidth = width, color = color or MUTED,
    maxLines = 1, baseline = "textFixedHeight", shadow = true,
  })
  if width == nil then return content end
  return ui.row({ width = width, align = "center", justify = align == "right" and "end" or align or "start" }, { content })
end

local function glyph(name, color, size)
  return ui.glyph({ name = name, color = color or "primary", size = size or 15 })
end

local function section(title, icon, rows)
  local heading = ui.row({ padding = { right = 6 }, gap = 6, align = "center" }, {
    label(title, nil, "primary", nil, 12), glyph(icon),
  })
  return tree.branch("right", WIDTH, heading, rows)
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

local function metric(name, value, detail, color)
  return ui.row({ width = WIDTH, height = 17, gap = 8, align = "center" }, {
    label(detail, 80, MUTED, "right"), label(percent(value), 38, "on_surface", "right"),
    meter(value, WIDTH - 202, color), label(name, 60, MUTED, "right"),
  })
end

local function pair(left, right)
  return ui.row({ width = WIDTH, gap = 12, align = "start" }, { left, right })
end

local function dataRow(name, value, width, valueWidth)
  return ui.row({ width = width, height = 17, gap = 6, align = "center" }, {
    label(value, valueWidth, "on_surface", "right"), label(name, width - valueWidth - 6, MUTED, "right"),
  })
end

local function sensorRows(title, readings, format)
  local rows = { label(title, HALF, "secondary", "right", 11) }
  for i = 1, math.min(3, #readings) do
    local item = readings[i]
    table.insert(rows, dataRow(item.label, format(item.value), HALF, 70))
  end
  if #readings == 0 then table.insert(rows, label("No readings", HALF, MUTED, "right")) end
  return ui.column({ width = HALF, gap = 3 }, rows)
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
  return ui.row({ width = HALF, height = 16, gap = 6, align = "center" }, {
    label(percent(value), 38, "on_surface", "right", 11), meter(value, HALF - 74, "secondary"),
    label(string.format("%02d", index - 1), 24, MUTED, "right", 11),
  })
end

local function history(parent, value)
  if value == nil then return end
  if #parent == 48 then table.remove(parent, 1) end
  table.insert(parent, math.clamp(value / 100, 0, 1))
end

local function usageGraph(name, stats, values, color)
  return ui.column({ width = HALF, gap = 3, align = "end" }, {
    dataRow(name, percent(stats.usagePercent) .. " · " .. temp(stats.tempC), HALF, HALF - 40),
    ui.graph({ width = HALF, height = 24, values = values, color = color, lineWidth = 1.5, fillOpacity = 0.14 }),
  })
end

local function systemSection(stats, cores, details)
  local cpu, gpu = stats.cpu or {}, stats.gpu or {}
  local rows = { label(details.cpuName or "", WIDTH, MUTED, "right", 11) }
  table.insert(rows, pair(
    SHOW_GPU and usageGraph("GPU", gpu, gpuHistory, "secondary") or ui.box({ width = HALF }),
    usageGraph("CPU", cpu, cpuHistory, "primary")
  ))
  for i = 1, math.min(16, #cores), 2 do
    table.insert(rows, pair(core(i, cores[i]), cores[i + 1] and core(i + 1, cores[i + 1]) or ui.box({ width = HALF })))
  end
  local load = stats.loadAvg
  if load and #load >= 3 then
    local suffix = #cores > 16 and string.format("  +%d threads", #cores - 16) or ""
    table.insert(rows, dataRow("Load", string.format("%.2f / %.2f / %.2f", load[1], load[2], load[3]) .. suffix, WIDTH, WIDTH - 64))
  end
  return section("SYSTEM", "cpu", rows)
end

local function memorySection(stats)
  local ram, swap = stats.ram or {}, stats.swap or {}
  local used = ram.usedMb and bytes(ram.usedMb * 1024 ^ 2) or "—"
  local total = ram.totalMb and bytes(ram.totalMb * 1024 ^ 2) or "—"
  local rows = {
    metric("RAM", ram.usagePercent, "", "tertiary"),
    dataRow("Memory used", used .. " / " .. total, WIDTH, WIDTH - 106),
  }
  if swap.totalMb and swap.totalMb > 0 and swap.usedMb then
    table.insert(rows, dataRow("Swap", bytes(swap.usedMb * 1024 ^ 2) .. " / " .. bytes(swap.totalMb * 1024 ^ 2), WIDTH, WIDTH - 106))
  end
  return section("MEMORY", "device-desktop", rows)
end

local function processColumn(title, processes, field)
  local rows = { label(title, HALF, "secondary", "right", 11) }
  for _, process in ipairs(processes) do
    table.insert(rows, dataRow(process.name, string.format("%.1f%%", process[field]), HALF, 54))
  end
  return ui.column({ width = HALF, gap = 3 }, rows)
end

local function processesSection(details)
  local total = details.processes and string.format("%d total  /  %d running", details.processes, details.running) or "Sampling"
  return section("PROCESSES", "activity", {
    dataRow("Tasks", total, WIDTH, WIDTH - 68),
    pair(processColumn("TOP CPU", details.cpuTop, "cpu"), processColumn("TOP RAM", details.ramTop, "ram")),
  })
end

local function diskLight(caption, lit, color)
  return ui.row({ width = 67, gap = 5, align = "center", justify = "end" }, {
    label(caption, nil, lit and color or MUTED, nil, 10),
    ui.box({ width = 6, height = 6, radius = 3, fill = lit and color or "outline_variant" }),
  })
end

local function diskSection(details, readLit, writeLit)
  local rows = {}
  local mounts = noctalia.diskMounts()
  local paths = { "/" }
  for _, mount in ipairs(mounts) do
    if mount.path ~= "/" and #paths < 3 then table.insert(paths, mount.path) end
  end
  for _, path in ipairs(paths) do
    local disk = noctalia.diskStats(path)
    if disk and disk.totalBytes and disk.freeBytes then
      table.insert(rows, metric(path, disk.usagePercent, bytes(disk.totalBytes - disk.freeBytes), "secondary"))
    end
  end
  if #rows == 0 then table.insert(rows, label("Waiting for disk readings", WIDTH, MUTED, "right")) end
  table.insert(rows, pair(
    dataRow("↓ Read", rate(details.diskRead), HALF, 92),
    dataRow("↑ Write", rate(details.diskWrite), HALF, 92)
  ))
  table.insert(rows, ui.row({ width = WIDTH, gap = 3, justify = "end", align = "center" }, {
    diskLight("READ", readLit, "tertiary"), diskLight("WRITE", writeLit, "primary"),
  }))
  return section("FILESYSTEMS", "device-floppy", rows)
end

local function networkSection(stats, details)
  local net = stats.net or {}
  local traffic = details.interface and net.interfaces and net.interfaces[details.interface] or net
  return section("NETWORK", "network", {
    dataRow(details.interface or "Interface", details.address or "—", WIDTH, WIDTH - 110),
    pair(
      dataRow("↓ Down", rate(traffic.rxBytesPerSec), HALF, 92),
      dataRow("↑ Up", rate(traffic.txBytesPerSec), HALF, 92)
    ),
  })
end

local function condition(code)
  if code == 0 then return "Clear", "sun" end
  if code == 1 or code == 2 then return "Partly cloudy", "cloud" end
  if code == 3 then return "Overcast", "cloud" end
  if code == 45 or code == 48 then return "Fog", "cloud-fog" end
  if code and (code >= 95) then return "Thunderstorms", "cloud-storm" end
  if code and ((code >= 71 and code <= 77) or code == 85 or code == 86) then return "Snow", "cloud-snow" end
  if code and code >= 51 then return "Rain", "cloud-rain" end
  return "Conditions unavailable", "cloud"
end

local function weatherSection(now)
  local data, status, place = online.weather(CITY, now)
  if not data then return section("WEATHER", "cloud", { label(status, WIDTH, MUTED, "right") }) end
  local text, icon = condition(data.current.weather_code)
  local rows = {
    dataRow((place or CITY) .. " · " .. text, temp(data.current.temperature_2m), WIDTH, 66),
  }
  local current = data.current
  if current.apparent_temperature or current.relative_humidity_2m then
    table.insert(rows, pair(
      dataRow("Humidity", percent(current.relative_humidity_2m), HALF, 68),
      dataRow("Feels like", temp(current.apparent_temperature), HALF, 68)
    ))
  end
  if current.wind_speed_10m then
    table.insert(rows, dataRow("Wind", string.format("%.0f km/h", current.wind_speed_10m), WIDTH, WIDTH - 82))
  end
  local forecast = data.daily
  if forecast and forecast.temperature_2m_min and forecast.temperature_2m_max then
    local sunrise = forecast.sunrise and forecast.sunrise[1] and forecast.sunrise[1]:match("T(%d%d:%d%d)")
    local sunset = forecast.sunset and forecast.sunset[1] and forecast.sunset[1]:match("T(%d%d:%d%d)")
    if sunrise and sunset then
      table.insert(rows, pair(dataRow("Sunset", sunset, HALF, 68), dataRow("Sunrise", sunrise, HALF, 68)))
    end
    local days = {}
    local cardWidth = (WIDTH - 12) / 3
    for i, day in ipairs({ "Today", "Tomorrow", "+2 days" }) do
      local _, dayIcon = condition(forecast.weather_code and forecast.weather_code[i])
      table.insert(days, ui.column({ width = cardWidth, gap = 2, align = "center" }, {
        label(day, cardWidth, "secondary", "center", 11),
        glyph(dayIcon, i == 2 and "primary" or MUTED, 18),
        label(temp(forecast.temperature_2m_min[i]) .. " / " .. temp(forecast.temperature_2m_max[i]),
          cardWidth, "on_surface", "center", 11),
      }))
    end
    table.insert(rows, ui.row({ width = WIDTH, gap = 6 }, days))
  end
  return section("WEATHER", icon, rows)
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

  local osName = details.arch and "Arch Linux" or (details.os or "Linux")
  local osHeading = ui.row({ padding = { right = 6 }, gap = 8, align = "center" }, {
    label(osName, nil, "on_surface", nil, 16),
    details.arch and label("", 20, "primary", "center", 17) or glyph("terminal-2"),
  })
  desktopWidget.render(tree.root("right", WIDTH, {
    tree.branch("right", WIDTH, osHeading, {
      dataRow("Kernel", details.kernel or "—", WIDTH, WIDTH - 68),
      dataRow("Uptime", uptime(details.uptime), WIDTH, WIDTH - 68),
    }),
    weatherSection(now),
    systemSection(liveStats, liveCores, details),
    memorySection(liveStats),
    processesSection(details),
    section("SENSORS", "temperature", {
      pair(sensorRows("TEMPERATURE", details.temperatures, temp),
        sensorRows("FAN SPEED", details.fans, function(value) return string.format("%d RPM", math.floor(value)) end)),
    }),
    diskSection(details, readLit, writeLit),
    networkSection(liveStats, details),
  }))
end

noctalia.setUpdateInterval(200)
