-- SPDX-License-Identifier: GPL-3.0-or-later

local http = require("./http.luau")
local source = {}
local weather = { nextAt = 0 }

local function forecast(latitude, longitude, now)
  local url = string.format("https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f", latitude, longitude)
    .. "&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code"
    .. "&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset&timezone=auto&forecast_days=3"
  http.get(url, function(data)
    if data and data.current and type(data.current.temperature_2m) == "number" then
      weather.data = data
      weather.status = nil
    else
      weather.nextAt = now + 120000
      weather.status = "Weather unavailable"
    end
  end)
end

function source.current(city, now)
  if city == "" then return nil, "Set a weather city in widget settings" end
  if now >= weather.nextAt then
    weather.nextAt = now + 900000
    weather.status = "Loading forecast"
    if weather.location then
      forecast(weather.location.latitude, weather.location.longitude, now)
    else
      local name, country = city:match("^(.-),%s*(%a%a)$")
      local url = "https://geocoding-api.open-meteo.com/v1/search?count=1&name=" .. http.encode(name or city)
      if country then url ..= "&countryCode=" .. country:upper() end
      http.get(url, function(data)
        local place = data and data.results and data.results[1]
        if place and type(place.latitude) == "number" and type(place.longitude) == "number" then
          weather.location = place
          forecast(place.latitude, place.longitude, now)
        else
          weather.status = data and "City not found" or "Weather unavailable"
          weather.nextAt = now + 120000
        end
      end)
    end
  end
  return weather.data, weather.status, weather.location and weather.location.name
end

return source
