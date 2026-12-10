-- SPDX-License-Identifier: GPL-3.0-or-later

local tree = require("./tree.luau")

local FONT = noctalia.getConfig("font_family") or "monospace"
local SUNDAY_FIRST = noctalia.getConfig("sunday_first") ~= false
local CELL = 38
local WIDTH = CELL * 7
local MONTH_OFFSETS = { 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 }
local MONTH_LENGTHS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
local WEEKDAYS = SUNDAY_FIRST and { "Su", "Mo", "Tu", "We", "Th", "Fr", "Sa" }
  or { "Mo", "Tu", "We", "Th", "Fr", "Sa", "Su" }
local PAGE_SIZE = 4
local selected, selectedPage, lastSignature = nil, 1, nil
local eventMonth, eventDays, nextSync = nil, {}, 0
local viewedMonth, shownMonth

local function leadingDays(year, month)
  if month < 3 then year -= 1 end
  local sundayBased = (year + math.floor(year / 4) - math.floor(year / 100)
    + math.floor(year / 400) + MONTH_OFFSETS[month] + 1) % 7
  return SUNDAY_FIRST and sundayBased or (sundayBased + 6) % 7
end

local function monthDays(year, month)
  local leap = year % 4 == 0 and (year % 100 ~= 0 or year % 400 == 0)
  return MONTH_LENGTHS[month] + ((month == 2 and leap) and 1 or 0)
end

local function label(text, color, size, weight)
  return ui.label({
    text = text, fontFamily = FONT, fontSize = size, color = color, fontWeight = weight or "medium",
    baseline = "textFixedHeight", shadow = true,
  })
end

local function cell(text, color, weight, onClick, marked)
  local day = onClick and ui.button({
    text = text, variant = "ghost", fontSize = 11, width = CELL, height = 17, controlSize = "sm", onClick = onClick,
  }) or label(text, color, 12, weight)
  return ui.column({ width = CELL, height = 20, align = "center", justify = "center" }, {
    day,
    ui.box({ width = 3, height = 3, radius = 1.5, fill = marked and "tertiary" or nil }),
  })
end

local function dateKey(ms)
  return noctalia.formatTime("{:%Y-%m-%d}", math.floor(ms / 1000))
end

local function syncEvents(monthKey, year, month, count)
  local now = noctalia.nowMs()
  if eventMonth == monthKey and now < nextSync then return end
  if eventMonth ~= monthKey then
    selected, selectedPage, eventDays = nil, 1, {}
  end
  eventMonth, nextSync = monthKey, now + 15000
  local events = noctalia.calendarEvents()
  if not events then return end

  local days = {}
  local roughStart = os.time({ year = year, month = month, day = 1, hour = 0 }) * 1000 - 2 * 86400000
  local roughEnd = roughStart + (count + 4) * 86400000
  local dateKeys = {}
  for day = 1, count do dateKeys[day] = string.format("%s-%02d", monthKey, day) end
  for _, event in ipairs(events) do
    if event.startMs < roughEnd and event.endMs >= roughStart then
      local start = dateKey(event.startMs)
      local finish = math.max(event.startMs, event.endMs - (event.allDay and 86400000 or 1))
      local final = dateKey(finish)
      for day, key in ipairs(dateKeys) do
        if key >= start and key <= final then
          days[day] = days[day] or {}
          table.insert(days[day], event)
        end
      end
    end
  end
  for _, day in pairs(days) do
    table.sort(day, function(a, b)
      if a.allDay ~= b.allDay then return a.allDay end
      if a.startMs ~= b.startMs then return a.startMs < b.startMs end
      return a.title < b.title
    end)
  end
  eventDays = days
end

local function title(text, icon, color)
  return ui.row({ gap = 6, align = "center" }, {
    ui.glyph({ name = icon, size = 15, color = color }),
    label(text, color, 12, "bold"),
  })
end

local function monthButton(icon, description, onClick)
  return ui.button({
    glyph = icon, glyphSize = 14, width = 25, height = 24, controlSize = "sm", variant = "ghost",
    tooltip = description, onClick = onClick,
  })
end

local function navigate(delta)
  viewedMonth = delta and (shownMonth + delta) or nil
  update()
end

local function monthHeader(name)
  return ui.row({ width = WIDTH, height = 26, justify = "space_between", align = "center" }, {
    label(name, "on_surface", 14),
    ui.row({ gap = 2, align = "center" }, {
      monthButton("chevron-left", "Previous month", function() navigate(-1) end),
      monthButton("calendar-event", "Current month", function() navigate(nil) end),
      monthButton("chevron-right", "Next month", function() navigate(1) end),
    }),
  })
end

local function agenda(monthName, events)
  local rows = {}
  local from = (selectedPage - 1) * PAGE_SIZE + 1
  local through = math.min(from + PAGE_SIZE - 1, #events)
  for i = from, through do
    local event = events[i]
    local clock = event.allDay and "All day" or noctalia.formatTime("{:%H:%M}", math.floor(event.startMs / 1000))
    table.insert(rows, ui.row({ width = WIDTH, height = 19, gap = 6, align = "center" }, {
      label(clock, "tertiary", 11),
      ui.label({ text = event.title, maxWidth = WIDTH - 62, maxLines = 1,
        fontFamily = FONT, fontSize = 12, fontWeight = "medium", color = "on_surface", shadow = true }),
    }))
  end
  if #events > PAGE_SIZE then
    table.insert(rows, ui.button({
      width = WIDTH, height = 19, controlSize = "sm", variant = "ghost",
      text = string.format("%d–%d of %d  ›", from, through, #events), onClick = function()
        selectedPage = selectedPage % math.ceil(#events / PAGE_SIZE) + 1
        update()
      end,
    }))
  end
  return tree.branch(title(string.format("%d %s", selected, monthName), "list-details", "primary"), rows)
end

function update()
  local date = noctalia.formatTime("{:%Y-%m-%d}")
  local year, month, today = date:match("^(%d+)%-(%d+)%-(%d+)$")
  year, month, today = tonumber(year), tonumber(month), tonumber(today)
  if not year or not month or not today then return end

  local currentMonth = year * 12 + month - 1
  shownMonth = viewedMonth or currentMonth
  if shownMonth ~= currentMonth then
    year, month, today = math.floor(shownMonth / 12), shownMonth % 12 + 1, nil
  end
  local monthKey = string.format("%04d-%02d", year, month)
  local count = monthDays(year, month)
  syncEvents(monthKey, year, month, count)
  local selectedEvents = selected and eventDays[selected]
  if not selectedEvents then selected, selectedPage = nil, 1 end
  if selectedEvents then selectedPage = math.min(selectedPage, math.ceil(#selectedEvents / PAGE_SIZE)) end
  local signatureParts = { date, monthKey, tostring(selected), tostring(selectedPage) }
  for day = 1, count do
    signatureParts[#signatureParts + 1] = eventDays[day] and "+" or "."
  end
  for _, event in ipairs(selectedEvents or {}) do
    signatureParts[#signatureParts + 1] = table.concat({event.title, tostring(event.startMs), tostring(event.allDay)}, "\t")
  end
  local signature = table.concat(signatureParts, "\n")
  if signature == lastSignature then return end
  lastSignature = signature
  local monthTime = os.time({ year = year, month = month, day = 15, hour = 12 })

  local labels = {}
  for i, name in ipairs(WEEKDAYS) do
    labels[i] = cell(name, (name == "Sa" or name == "Su") and "tertiary" or "secondary")
  end
  local rows = {
    monthHeader(noctalia.formatTime("{:%B %Y}", monthTime)),
    ui.row({ width = WIDTH }, labels),
  }

  local leading = leadingDays(year, month)
  for week = 0, math.ceil((leading + count) / 7) - 1 do
    local days = {}
    for i = 1, 7 do
      local day = week * 7 + i - leading
      local text = day >= 1 and day <= count and tostring(day) or ""
      local isToday, isSelected = day == today, day == selected
      local marked = eventDays[day] ~= nil
      local weekday = WEEKDAYS[i]
      days[i] = cell(text,
        isSelected and "secondary" or (isToday and "primary" or ((weekday == "Sa" or weekday == "Su") and "on_surface_variant" or "on_surface")),
        (isToday or isSelected) and "bold" or nil,
        marked and function()
          if selected == day then selected = nil else selected = day end
          selectedPage = 1
          update()
        end or nil, marked)
    end
    table.insert(rows, ui.row({ width = WIDTH }, days))
  end
  local monthGrid = tree.leaf(ui.column({ width = WIDTH }, rows), 26 + (#rows - 1) * 20, 13)
  local branches = { tree.branch(title("CALENDAR", "calendar", "primary"), { monthGrid }) }
  if selectedEvents then table.insert(branches, agenda(noctalia.formatTime("{:%b}", monthTime), selectedEvents)) end
  desktopWidget.render(ui.column({ width = tree.width(WIDTH), height = 320, align = "start" }, {
    tree.root("left", WIDTH, branches),
  }))
end

noctalia.setUpdateInterval(3000)
