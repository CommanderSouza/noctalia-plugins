-- SPDX-License-Identifier: GPL-3.0-or-later

local weather = require("./weather.luau")
local tree = require("./tree.luau")

local WIDTH = 240
local FONT = noctalia.getConfig("font_family") or "monospace"
local CITY = (noctalia.getConfig("weather_city") or ""):match("^%s*(.-)%s*$")
local MUTED = "on_surface_variant"

local function glyph(name, color, size)
  return ui.glyph({ name = name, size = size, color = color })
end

local function label(text, color, size, width, weight)
  return ui.label({
    text = text, fontFamily = FONT, fontSize = size or 12, color = color or MUTED,
    maxWidth = width or WIDTH, fontWeight = weight or "medium", maxLines = 1, baseline = "textFixedHeight", shadow = true,
  })
end

local function condition(code)
  if code == 0 then return "Clear", "sun" end
  if code == 1 or code == 2 then return "Partly cloudy", "cloud" end
  if code == 3 then return "Overcast", "cloud" end
  if code == 45 or code == 48 then return "Fog", "cloud-fog" end
  if code and code >= 95 then return "Thunderstorms", "cloud-storm" end
  if code and ((code >= 71 and code <= 77) or code == 85 or code == 86) then return "Snow", "cloud-snow" end
  if code and code >= 51 then return "Rain", "cloud-rain" end
  return "Unavailable", "cloud"
end

local function temperature(value)
  return type(value) == "number" and string.format("%.0f°C", value) or "—"
end

local function row(name, value)
  return ui.row({ width = WIDTH, height = 17, gap = 7, align = "center" }, {
    ui.row({ width = 84 }, { label(name .. ":", "secondary", 12, 84) }),
    label(value, "on_surface", 12, WIDTH - 91),
  })
end

local function forecastDay(day, index, daily)
  local _, icon = condition(daily.weather_code and daily.weather_code[index])
  return ui.column({ width = 112, gap = 2, align = "start" }, {
    label(day, "secondary", 11),
    ui.row({ height = 28, gap = 7, align = "center" }, {
      glyph(icon, "primary", 24),
      label(temperature(daily.temperature_2m_max[index]), "on_surface", 14),
    }),
    label("Low " .. temperature(daily.temperature_2m_min[index]), MUTED, 11),
  })
end

function update()
  local data, status, city = weather.current(CITY, noctalia.nowMs())
  local title = ui.row({ gap = 6, align = "center" }, {
    glyph("cloud", "primary", 15), label("FORECAST", "primary", 12, nil, "bold"),
  })
  local branches = {}
  if not data then
    branches[1] = tree.branch(title, { label(status or "Waiting for weather") })
  else
    local rows = {}
    local current, daily = data.current, data.daily
    local description, icon = condition(current.weather_code)
    table.insert(rows, label(city or CITY, "secondary", 11))
    table.insert(rows, tree.leaf(ui.row({ width = WIDTH, height = 32, gap = 8, align = "center" }, {
      glyph(icon, "primary", 27), label(temperature(current.temperature_2m), "on_surface", 23),
      label(description, MUTED, 12, WIDTH - 90),
    }), 32))
    table.insert(rows, row("Feels like", temperature(current.apparent_temperature)))
    if current.wind_speed_10m then table.insert(rows, row("Wind", string.format("%.0f km/h", current.wind_speed_10m))) end
    if current.relative_humidity_2m then table.insert(rows, row("Humidity", string.format("%.0f%%", current.relative_humidity_2m))) end
    if daily then
      local sunrise = daily.sunrise and daily.sunrise[1] and daily.sunrise[1]:match("T(%d%d:%d%d)")
      local sunset = daily.sunset and daily.sunset[1] and daily.sunset[1]:match("T(%d%d:%d%d)")
      if sunrise then table.insert(rows, row("Sunrise", sunrise)) end
      if sunset then table.insert(rows, row("Sunset", sunset)) end
    end
    branches[1] = tree.branch(title, rows)
    if daily and daily.temperature_2m_min and daily.temperature_2m_max then
      table.insert(branches, tree.branch(label("NEXT DAYS", "primary", 11, nil, "bold"), {
        tree.leaf(ui.row({ width = WIDTH, gap = 12 }, {
          forecastDay("Tomorrow", 2, daily), forecastDay("+2 days", 3, daily),
        }), 68),
      }))
    end
  end
  desktopWidget.render(tree.root("left", WIDTH, branches))
end

noctalia.setUpdateInterval(2000)
