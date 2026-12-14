-- SPDX-License-Identifier: GPL-3.0-or-later

local http = require("./http.luau")
local source = {}
local lyrics = { key = "", nextAt = 0 }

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
  local function finish(text, plain, retry)
    if lyrics.key ~= key then return end
    lyrics.lines = type(text) == "string" and parseLrc(text) or {}
    lyrics.plain = type(plain) == "string" and plain:match("[^\r\n]*%S[^\r\n]*") or nil
    if retry then lyrics.nextAt = now + 60000 end
  end

  local function lookup()
    if lyrics.key ~= key then return end
    if not allowOnline or artist == "" then
      finish(nil, nil)
      return
    end
    local url = "https://lrclib.net/api/get?track_name=" .. http.encode(player.title) .. "&artist_name=" .. http.encode(artist)
    if player.lengthMs > 0 then url ..= "&duration=" .. math.floor(player.lengthMs / 1000 + 0.5) end
    http.get(url, function(data, status)
      if data and data.instrumental then
        finish(nil, nil)
      elseif data then
        finish(data.syncedLyrics, data.plainLyrics)
      else
        finish(nil, nil, status ~= 404)
      end
    end)
  end

  local file = (player.url or ""):match("^file://(/.+)$")
  local sidecar = file and file:gsub("%%(%x%x)", function(byte) return string.char(tonumber(byte, 16)) end)
    :match("^(.*)%.[^/.]+$")
  if sidecar and noctalia.readFileAsync(sidecar .. ".lrc", function(text)
    if text and #parseLrc(text) > 0 then finish(text, nil) else lookup() end
  end) then return end
  lookup()
end

function source.current(player, artist, allowOnline, now)
  if not player or player.title == "" or player.status == "Stopped" then
    lyrics = { key = "", nextAt = 0 }
    return nil
  end
  local key = table.concat({ player.busName or "", player.trackId or "", player.title or "", artist or "", player.url or "" }, "\n")
  if lyrics.key ~= key then lyrics = { key = key, nextAt = 0 } end
  if player.status ~= "Playing" then return nil end
  if now >= lyrics.nextAt then startLyrics(player, artist, key, allowOnline, now) end
  local last, nextLine
  for _, line in ipairs(lyrics.lines or {}) do
    if line.ms <= player.positionMs then last = line.text else nextLine = line.text; break end
  end
  return last or (not nextLine and lyrics.plain or nil), nextLine
end

return source
