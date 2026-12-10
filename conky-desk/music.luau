-- SPDX-License-Identifier: GPL-3.0-or-later

local online = require("./online.luau")
local tree = require("./tree.luau")

local WIDTH = noctalia.getConfig("width") or 320
local FONT = noctalia.getConfig("font_family") or "monospace"
local ONLINE_LYRICS = noctalia.getConfig("online_lyrics") ~= false
local COVER_SIZE = 72
local MUTED = "on_surface_variant"

local artSource, artPath, cachedPath
local artworkGeneration = 0
local artworkInstance = string.format("%.0f-%06d", noctalia.nowMs(), math.random(0, 999999))

local function coverPath(url)
  if artSource == url then return artPath end
  artSource = url
  artPath = nil
  artworkGeneration += 1
  if cachedPath then
    noctalia.removeFile(cachedPath)
    cachedPath = nil
  end

  local file = url:match("^file://(/.+)$")
  if file then
    artPath = file:gsub("%%(%x%x)", function(byte) return string.char(tonumber(byte, 16)) end)
  elseif url:match("^https://") then
    local home = noctalia.getenv("XDG_CACHE_HOME") or noctalia.expandPath("~/.cache")
    local dir = home .. "/noctalia/conky-desk"
    if not noctalia.mkdirAll(dir) then return nil end
    local generation = artworkGeneration
    local destination = dir .. "/cover-" .. artworkInstance .. "-" .. generation .. ".img"
    noctalia.download(url, destination, function(ok)
      if ok and artworkGeneration == generation then
        cachedPath, artPath = destination, destination
      else
        noctalia.removeFile(destination)
      end
    end)
  end
  return artPath
end

local function label(text, width, color, size, right)
  return ui.row({ width = width, justify = right and "end" or "start" }, {
    ui.label({
      text = text, maxWidth = width, fontSize = size or 12, fontFamily = FONT,
      color = color or MUTED, baseline = "textFixedHeight", maxLines = 1, shadow = true,
    }),
  })
end

local function duration(ms)
  local seconds = math.max(0, math.floor(ms / 1000))
  return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function glyph(name, color, size)
  return ui.glyph({ name = name, color = color, size = size or 15 })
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

function update()
  local player = noctalia.mediaPlayer()
  local active = player and player.title ~= "" and player.status ~= "Stopped"
  local heading = ui.row({ gap = 6, align = "center" }, {
    ui.box({ width = 6 }), glyph("music", "primary"),
    ui.label({ text = "NOW PLAYING", fontFamily = FONT, fontSize = 12, color = "primary", shadow = true }),
  })
  local rows = {}
  if not active then
    coverPath("")
    online.lyrics(nil, "", ONLINE_LYRICS, noctalia.nowMs())
    table.insert(rows, label("Nothing playing", WIDTH))
    desktopWidget.render(tree.root("left", WIDTH, { tree.branch("left", WIDTH, heading, rows) }))
    return
  end

  local art = coverPath(player.artUrl or "")
  local cover = art and ui.image({ path = art, width = COVER_SIZE, height = COVER_SIZE, radius = 8, fit = "cover" })
    or ui.column({ width = COVER_SIZE, height = COVER_SIZE, align = "center", justify = "center" },
      { glyph("disc", "secondary", 34) })
  local artist = table.concat(player.artists or {}, ", ")
  local textWidth = WIDTH - COVER_SIZE - 12
  table.insert(rows, ui.row({ width = WIDTH, gap = 12, align = "center" }, {
    cover,
    ui.column({ width = textWidth, gap = 2 }, {
      label(player.title, textWidth, "on_surface", 15),
      label(artist ~= "" and artist or player.identity, textWidth),
      ui.row({ gap = 4, align = "center" }, {
        control("player-skip-back", "previousTrack", MUTED),
        control(player.status == "Playing" and "player-pause" or "player-play", "togglePlayback", "primary"),
        control("player-skip-forward", "nextTrack", MUTED),
      }),
    }),
  }))
  table.insert(rows, ui.row({ width = WIDTH, height = 17, gap = 8, align = "center" }, {
    label(duration(player.positionMs), 44),
    ui.progress({
      width = WIDTH - 104, height = 5, radius = 0, track = "outline_variant", fill = "primary",
      progress = player.lengthMs > 0 and math.clamp(player.positionMs / player.lengthMs, 0, 1) or 0,
    }),
    label(duration(player.lengthMs), 44, MUTED, nil, true),
  }))
  local current, nextLine = online.lyrics(player, artist, ONLINE_LYRICS, noctalia.nowMs())
  local branches = { tree.branch("left", WIDTH, heading, rows) }
  if current or nextLine then
    local lyricRows = {}
    if current then table.insert(lyricRows, label(current, WIDTH, "primary")) end
    if nextLine then table.insert(lyricRows, label(nextLine, WIDTH)) end
    table.insert(branches, tree.branch("left", WIDTH, ui.row({ gap = 6, align = "center" }, {
      ui.box({ width = 6 }), glyph("microphone-2", "secondary"),
      ui.label({ text = "LYRICS", fontFamily = FONT, fontSize = 11, color = "secondary", shadow = true }),
    }), lyricRows))
  end
  desktopWidget.render(tree.root("left", WIDTH, branches))
end

noctalia.setUpdateInterval(500)
