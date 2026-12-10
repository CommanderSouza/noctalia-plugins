-- SPDX-License-Identifier: GPL-3.0-or-later

local system = require("./system.luau")
local online = require("./online.luau")

local WIDTH = noctalia.getConfig("width") or 352
local FONT = noctalia.getConfig("font_family") or "monospace"
local CITY = (noctalia.getConfig("weather_city") or ""):match("^%s*(.-)%s*$")
local ONLINE_LYRICS = noctalia.getConfig("online_lyrics") ~= false
local SHOW_GPU = noctalia.getConfig("show_gpu") ~= false
local MUTED = "on_surface_variant"
local HALF = (WIDTH - 12) / 2
local gpuRequested = false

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

local function line(width)
  return ui.box({ width = width, height = 1, fill = "outline_variant" })
end

local function section(title, icon, rows)
  local heading = ui.row({ gap = 8, align = "center" }, {
    glyph(icon), label(title, nil, "primary", nil, 12), ui.box({
      width = 1, flexGrow = 1, height = 1, fill = "outline_variant",
    }),
  })
  return ui.column({ width = WIDTH, gap = 4 }, { heading, ui.column({ gap = 2 }, rows) })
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
    label(name, 60), meter(value, WIDTH - 202, color),
    label(percent(value), 38, "on_surface", "right"), label(detail, 80, MUTED, "right"),
  })
end

local function pair(left, right)
  return ui.row({ width = WIDTH, gap = 12, align = "start" }, { left, right })
end

local function dataRow(name, value, width, valueWidth)
  return ui.row({ width = width, height = 17, gap = 6, align = "center" }, {
    label(name, width - valueWidth - 6), label(value, valueWidth, "on_surface", "right"),
  })
end

local function sensorRows(title, readings, format)
  local rows = { label(title, HALF, "secondary", nil, 11) }
  for i = 1, math.min(3, #readings) do
    local item = readings[i]
    table.insert(rows, dataRow(item.label, format(item.value), HALF, 70))
  end
  if #readings == 0 then table.insert(rows, label("No readings", HALF)) end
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
    label(string.format("%02d", index - 1), 24, MUTED, nil, 11),
    meter(value, HALF - 74, "secondary"), label(percent(value), 38, "on_surface", "right", 11),
  })
end

local function systemSection(stats, cores, details)
  local cpu, gpu = stats.cpu or {}, stats.gpu or {}
  local rows = { label(details.cpuName or "", WIDTH, MUTED, nil, 11) }
  table.insert(rows, metric("CPU", cpu.usagePercent, temp(cpu.tempC), "primary"))
  if SHOW_GPU then table.insert(rows, metric("GPU", gpu.usagePercent, temp(gpu.tempC), "secondary")) end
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
    dataRow("Memory used", used .. " / " .. total, WIDTH, 168),
  }
  if swap.totalMb and swap.totalMb > 0 and swap.usedMb then
    table.insert(rows, dataRow("Swap", bytes(swap.usedMb * 1024 ^ 2) .. " / " .. bytes(swap.totalMb * 1024 ^ 2), WIDTH, 168))
  end
  return section("MEMORY", "device-desktop", rows)
end

local function processColumn(title, processes, field)
  local rows = { label(title, HALF, "secondary", nil, 11) }
  for _, process in ipairs(processes) do
    table.insert(rows, dataRow(process.name, string.format("%.1f%%", process[field]), HALF, 54))
  end
  return ui.column({ width = HALF, gap = 3 }, rows)
end

local function processesSection(details)
  local total = details.processes and string.format("%d total  /  %d running", details.processes, details.running) or "Sampling"
  return section("PROCESSES", "activity", {
    dataRow("Tasks", total, WIDTH, 200),
    pair(processColumn("TOP CPU", details.cpuTop, "cpu"), processColumn("TOP RAM", details.ramTop, "ram")),
  })
end

local function diskSection(details)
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
  if #rows == 0 then table.insert(rows, label("Waiting for disk readings", WIDTH)) end
  table.insert(rows, pair(
    dataRow("↓ Read", rate(details.diskRead), HALF, 92),
    dataRow("↑ Write", rate(details.diskWrite), HALF, 92)
  ))
  return section("FILESYSTEMS", "device-floppy", rows)
end

local function networkSection(stats, details)
  local net = stats.net or {}
  local traffic = details.interface and net.interfaces and net.interfaces[details.interface] or net
  return section("NETWORK", "network", {
    dataRow(details.interface or "Interface", details.address or "—", WIDTH, 154),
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
  if not data then return section("WEATHER", "cloud", { label(status, WIDTH) }) end
  local text, icon = condition(data.current.weather_code)
  local rows = {
    dataRow((place or CITY) .. " · " .. text, temp(data.current.temperature_2m), WIDTH, 66),
  }
  local forecast = data.daily
  if forecast and forecast.temperature_2m_min and forecast.temperature_2m_max then
    local days = {}
    for i, day in ipairs({ "Today", "+1d", "+2d" }) do
      table.insert(days, label(day .. " " .. temp(forecast.temperature_2m_min[i]) .. "/" .. temp(forecast.temperature_2m_max[i]),
        (WIDTH - 12) / 3, MUTED, "center", 11))
    end
    table.insert(rows, ui.row({ width = WIDTH, gap = 6 }, days))
  end
  return section("WEATHER", icon, rows)
end

local function formatDuration(ms)
  local seconds = math.max(0, math.floor(ms / 1000))
  return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function control(icon, handler, color)
  return ui.row({ width = 28, height = 24, align = "center", justify = "center", onClick = handler },
    { glyph(icon, color) })
end

function previousTrack()
  noctalia.runAsync({ "noctalia", "msg", "media", "previous" })
end

function togglePlayback()
  noctalia.runAsync({ "noctalia", "msg", "media", "toggle" })
end

function nextTrack()
  noctalia.runAsync({ "noctalia", "msg", "media", "next" })
end

local function mediaSection(now)
  local player = noctalia.mediaPlayer()
  if not player or player.title == "" or player.status == "Stopped" then
    online.lyrics(nil, "", ONLINE_LYRICS, now)
    return section("NOW PLAYING", "music", { label("Nothing playing", WIDTH) })
  end
  local artist = table.concat(player.artists or {}, ", ")
  local current, nextLine = online.lyrics(player, artist, ONLINE_LYRICS, now)
  local rows = {
    label(player.title, WIDTH, "on_surface", nil, 15),
    ui.row({ width = WIDTH, gap = 4, align = "center" }, {
      label(artist ~= "" and artist or player.identity, WIDTH - 96),
      control("player-skip-back", "previousTrack", MUTED),
      control(player.status == "Playing" and "player-pause" or "player-play", "togglePlayback", "primary"),
      control("player-skip-forward", "nextTrack", MUTED),
    }),
    ui.row({ width = WIDTH, gap = 8, align = "center" }, {
      label(formatDuration(player.positionMs), 44),
      meter(player.lengthMs > 0 and 100 * player.positionMs / player.lengthMs or 0, WIDTH - 104, "primary"),
      label(formatDuration(player.lengthMs), 44, MUTED, "right"),
    }),
  }
  if current then table.insert(rows, label(current, WIDTH, "primary")) end
  if nextLine then table.insert(rows, label(nextLine, WIDTH)) end
  return section("NOW PLAYING", "music", rows)
end

function update()
  if SHOW_GPU and not gpuRequested then gpuRequested = noctalia.setGpuMonitoring(true) end
  local now = noctalia.nowMs()
  local details = system.sample(now)
  local stats = noctalia.systemStats() or {}
  desktopWidget.render(ui.column({ width = WIDTH, gap = 8 }, {
    ui.column({ width = WIDTH, gap = 3 }, {
      ui.row({ width = WIDTH, gap = 9, align = "center" }, {
        glyph("terminal-2", "primary", 17), label("CONKY DESK", WIDTH - 110, "on_surface", nil, 17),
        label(noctalia.formatTime("{:%H:%M}"), 78, "primary", "right", 16),
      }),
      line(WIDTH),
      dataRow(noctalia.formatTime("{:%a %d %b %Y}"), "↑ " .. uptime(details.uptime), WIDTH, 128),
      label(details.kernel and ("Linux " .. details.kernel) or "Linux", WIDTH, MUTED, nil, 11),
    }),
    weatherSection(now),
    systemSection(stats, noctalia.cpuCores() or {}, details),
    memorySection(stats),
    processesSection(details),
    section("SENSORS", "temperature", {
      pair(sensorRows("TEMPERATURE", details.temperatures, temp),
        sensorRows("FAN SPEED", details.fans, function(value) return string.format("%d RPM", math.floor(value)) end)),
    }),
    diskSection(details),
    networkSection(stats, details),
    mediaSection(now),
  }))
end

noctalia.setUpdateInterval(1000)
