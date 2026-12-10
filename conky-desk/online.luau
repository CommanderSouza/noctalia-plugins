-- SPDX-License-Identifier: GPL-3.0-or-later

local online = {}
local weather = { nextAt = 0 }
local lyrics = { key = "", nextAt = 0 }

local function encode(value)
  return (value:gsub("[^%w._~-]", function(byte) return string.format("%%%02X", string.byte(byte)) end))
end

local function get(url, done)
  if not noctalia.http({ url = url, headers = { "Accept: application/json", "User-Agent: ConkyDesk/0.1" } }, function(response)
    local payload = response.ok and noctalia.json.decode(response.body) or nil
    done(type(payload) == "table" and payload or nil, response.status)
  end) then
    done(nil, 0)
  end
end

local function forecast(latitude, longitude, now)
  local url = string.format("https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f", latitude, longitude)
    .. "&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code"
    .. "&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset&timezone=auto&forecast_days=3"
  get(url, function(data)
    if data and data.current and type(data.current.temperature_2m) == "number" then
      weather.data = data
      weather.status = nil
    else
      weather.nextAt = now + 120000
      weather.status = "Weather unavailable"
    end
  end)
end

function online.weather(city, now)
  if city == "" then return nil, "Set a weather city in widget settings" end
  if now >= weather.nextAt then
    weather.nextAt = now + 900000
    weather.status = "Loading forecast"
    if weather.location then
      forecast(weather.location.latitude, weather.location.longitude, now)
    else
      local name, country = city:match("^(.-),%s*(%a%a)$")
      local url = "https://geocoding-api.open-meteo.com/v1/search?count=1&name=" .. encode(name or city)
      if country then url ..= "&countryCode=" .. country:upper() end
      get(url, function(data)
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

local function parseLrc(text)
  local lines = {}
  for line in text:gmatch("[^\r\n]+") do
    local words = line:gsub("^%s+", ""):gsub("^%b[]", "")
    while words:match("^%[%d+:%d+") do words = words:gsub("^%b[]", "") end
    if words:match("%S") then
      for minutes, seconds in line:gmatch("%[(%d+):(%d+%.?%d*)%]") do
        table.insert(lines, { ms = (tonumber(minutes) * 60 + tonumber(seconds)) * 1000, text = words })
      end
    end
  end
  table.sort(lines, function(a, b) return a.ms < b.ms end)
  local offset = tonumber(text:match("%[offset:([%+%-]?%d+)%]")) or 0
  for _, line in ipairs(lines) do line.ms -= offset end
  return lines
end

local function startLyrics(player, artist, key, allowOnline, now)
  lyrics.nextAt = math.huge
  lyrics.status = "Looking for lyrics"
  local function finish(text, plain, status, retry)
    if lyrics.key ~= key then return end
    lyrics.lines = type(text) == "string" and parseLrc(text) or {}
    lyrics.plain = type(plain) == "string" and plain:match("[^\r\n]+") or nil
    lyrics.status = status
    if retry then lyrics.nextAt = now + 60000 end
  end

  local function lookup()
    if lyrics.key ~= key then return end
    if not allowOnline or artist == "" then
      finish(nil, nil, "No local lyrics")
      return
    end
    local url = "https://lrclib.net/api/get?track_name=" .. encode(player.title) .. "&artist_name=" .. encode(artist)
    if player.lengthMs > 0 then url ..= "&duration=" .. math.floor(player.lengthMs / 1000 + 0.5) end
    get(url, function(data, status)
      if data and data.instrumental then
        finish(nil, nil, "Instrumental")
      elseif data then
        finish(data.syncedLyrics, data.plainLyrics, "No lyrics found")
      else
        finish(nil, nil, status == 404 and "No lyrics found" or "Lyrics unavailable", status ~= 404)
      end
    end)
  end

  local file = player.url:match("^file://(/.+)$")
  local sidecar = file and file:gsub("%%(%x%x)", function(byte) return string.char(tonumber(byte, 16)) end)
    :match("^(.*)%.[^/.]+$")
  if sidecar and noctalia.readFileAsync(sidecar .. ".lrc", function(text)
    if text and #parseLrc(text) > 0 then finish(text, nil, "No lyrics found") else lookup() end
  end) then return end
  lookup()
end

function online.lyrics(player, artist, allowOnline, now)
  if not player or player.title == "" or player.status == "Stopped" then
    lyrics = { key = "", nextAt = 0 }
    return nil
  end
  local key = table.concat({ player.busName, player.trackId, player.title, artist, player.url }, "\n")
  if lyrics.key ~= key then lyrics = { key = key, nextAt = 0 } end
  if now >= lyrics.nextAt then startLyrics(player, artist, key, allowOnline, now) end
  local last, nextLine
  for _, line in ipairs(lyrics.lines or {}) do
    if line.ms <= player.positionMs then last = line.text else nextLine = line.text; break end
  end
  return last or lyrics.plain or (not nextLine and lyrics.status or nil), nextLine
end

return online
