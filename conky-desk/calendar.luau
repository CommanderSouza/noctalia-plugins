-- SPDX-License-Identifier: GPL-3.0-or-later

local tree = require("./tree.luau")

local FONT = noctalia.getConfig("font_family") or "monospace"
local CELL = 30
local WIDTH = CELL * 7
local MONTH_OFFSETS = { 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 }
local MONTH_LENGTHS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
local lastDate

local function leadingDays(year, month)
  if month < 3 then year -= 1 end
  local sundayBased = (year + math.floor(year / 4) - math.floor(year / 100)
    + math.floor(year / 400) + MONTH_OFFSETS[month] + 1) % 7
  return (sundayBased + 6) % 7
end

local function monthDays(year, month)
  local leap = year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0)
  return MONTH_LENGTHS[month] + ((month == 2 and leap) and 1 or 0)
end

local function label(text, color, size, weight)
  return ui.label({
    text = text, fontFamily = FONT, fontSize = size, color = color, fontWeight = weight,
    baseline = "textFixedHeight", shadow = true,
  })
end

local function cell(text, color, weight)
  return ui.row({ width = CELL, height = 19, align = "center", justify = "center" },
    { label(text, color, 12, weight) })
end

function update()
  local date = noctalia.formatTime("{:%Y-%m-%d}")
  if date == lastDate then return end
  local year, month, today = date:match("^(%d+)%-(%d+)%-(%d+)$")
  year, month, today = tonumber(year), tonumber(month), tonumber(today)
  if not year or not month or not today then return end
  lastDate = date

  local header = ui.row({ gap = 6, align = "center" }, {
    ui.box({ width = 6 }),
    ui.glyph({ name = "calendar", size = 15, color = "primary" }),
    label("CALENDAR", "primary", 12),
  })
  local labels = {}
  for i, name in ipairs({ "Mo", "Tu", "We", "Th", "Fr", "Sa", "Su" }) do
    labels[i] = cell(name, i > 5 and "tertiary" or "secondary")
  end
  local rows = {
    ui.row({ width = WIDTH, height = 22, align = "center" }, {
      label(noctalia.formatTime("{:%B %Y}"), "on_surface", 14),
    }),
    ui.row({ width = WIDTH }, labels),
  }

  local leading = leadingDays(year, month)
  local count = monthDays(year, month)
  for week = 0, math.ceil((leading + count) / 7) - 1 do
    local days = {}
    for i = 1, 7 do
      local day = week * 7 + i - leading
      local text = day >= 1 and day <= count and tostring(day) or ""
      local isToday = day == today
      days[i] = cell(text, isToday and "primary" or (i > 5 and "on_surface_variant" or "on_surface"),
        isToday and "bold" or nil)
    end
    table.insert(rows, ui.row({ width = WIDTH }, days))
  end
  desktopWidget.render(tree.root("left", WIDTH, { tree.branch("left", WIDTH, header, rows) }))
end

noctalia.setUpdateInterval(15000)
