-- SPDX-License-Identifier: GPL-3.0-or-later

local tree = require("./tree.luau")
local house = require("./house.luau")
local ship = require("./ship.luau")

local SIDE = noctalia.getConfig("side") == "right" and "right" or "left"
local WIDTH = (noctalia.getConfig("width") or 300) // 2 * 2
local FONT = noctalia.getConfig("font_family") or "monospace"
local MUTED = "on_surface_variant"
local NAME = 92
local GRAPH = 158
-- Noctalia centres a widget on its place, so a widget that grows moves up by half of that. This room
-- holds the calm tree plus a few lines of news, and the top stays where it is.
local ROOM = 620
local COLORS = { good = "on_surface", attention = "tertiary", trouble = "error" }
local SHIPS = { good = "primary", attention = "tertiary", trouble = "error", away = MUTED }
local ICONS = { attention = "bell-ringing", trouble = "alert-triangle" }

local status
local lastKey

local function outward(...)
  local items = { ... }
  if SIDE == "right" then
    for i = 1, #items // 2 do items[i], items[#items + 1 - i] = items[#items + 1 - i], items[i] end
  end
  return items
end

local function label(text, color, width, size, weight)
  return ui.label({
    text = tostring(text), fontFamily = FONT, fontSize = size or 12, color = color or MUTED,
    maxWidth = width, fontWeight = weight or "medium", maxLines = 1, baseline = "textFixedHeight", shadow = true,
  })
end

local function glyph(name, color, size)
  return ui.glyph({ name = name, color = color or "primary", size = size or 15 })
end

local function section(title, icon, rows)
  return tree.branch(ui.row({ gap = 6, align = "center" }, outward(
    glyph(icon), label(title, "primary", WIDTH - 40, 12, "bold")
  )), rows)
end

-- On the left "Uptime:  3d 04h 02m", as in Conky Forecast; on the right "[3d 04h 02m] Uptime ──", as in
-- Conky System.
local function row(name, value, color)
  if SIDE == "left" then
    return ui.row({ width = WIDTH, height = 20, gap = 7, align = "center" }, {
      ui.row({ width = NAME }, { label(name .. ":", "secondary", NAME) }),
      label(value, color or "on_surface", WIDTH - NAME - 7),
    })
  end
  local field = 98
  return ui.row({ width = WIDTH, height = 20, gap = 7, align = "center", justify = "end" }, {
    label("[" .. value .. "]", color or "on_surface", WIDTH - field - 7),
    tree.field(label(name, MUTED, field - 4), field),
  })
end

local function withBelow(reading, drawing, height)
  return tree.leaf(ui.column({ width = WIDTH, gap = 3, align = SIDE == "right" and "end" or "start" }, {
    reading, drawing,
  }), 23 + height, 10)
end

local function meter(part, color)
  return ui.progress({
    width = GRAPH, height = 5, radius = 0, track = "outline_variant",
    fill = color, progress = math.clamp(part, 0, 1),
  })
end

-- Breaks at spaces, so that the tree knows how tall a line of news is.
local function wrap(text, width)
  local most = math.max(12, math.floor(width / 7.4))
  local lines = { "" }
  for word in text:gmatch("%S+") do
    local last = lines[#lines]
    if last == "" then lines[#lines] = word
    elseif utf8.len(last .. " " .. word) <= most then lines[#lines] = last .. " " .. word
    else table.insert(lines, word) end
  end
  return lines
end

local function news(text, level, icon)
  local color = COLORS[level] or MUTED
  local labels = {}
  for _, line in ipairs(wrap(text, WIDTH - 21)) do
    table.insert(labels, ui.row({ height = 16, align = "center" }, { label(line, color, WIDTH - 21) }))
  end
  return tree.leaf(ui.row({ width = WIDTH, gap = 6, align = "start", justify = SIDE == "right" and "end" or "start" }, outward(
    ui.row({ height = 16, align = "center" }, { glyph(icon or ICONS[level] or "info-circle", color) }),
    ui.column({ align = SIDE == "right" and "end" or "start" }, labels)
  )), 16 * #labels + 4, 10)
end

local function houseSection(view)
  local rows = {}
  local answer = view.answer
  if view.live then
    local down = answer.running < answer.wanted
    table.insert(rows, row("Services", `{answer.running}/{answer.wanted} running`, down and COLORS[view.mood] or nil))
    table.insert(rows, row("Uptime", house.uptime(view.uptime)))
    table.insert(rows, row("NixOS", tostring(answer.nixos or "—"):match("^%d+%.%d+") or answer.nixos or "—"))
  end
  if view.note then
    table.insert(rows, news(view.note, view.mood, ({ away = "plug-connected-x", restarting = "refresh" })[view.state]))
  end
  if answer and not view.live then
    table.insert(rows, row("Last seen", view.seen, MUTED))
  end
  for _, line in ipairs(view.lines) do table.insert(rows, news(line.text, line.level)) end
  if view.live and #view.lines == 0 and not view.note and not view.change and view.mood == "good" then
    table.insert(rows, news("All is well", "calm", "check"))
  end
  return section(view.name or "normandy", "server-2", rows)
end

local function changeSection(change)
  local rows = { label(change.title, "on_surface", WIDTH) }
  if change.stage == "trial" then
    local big = change.left and house.countdown(change.left) or "starting"
    table.insert(rows, tree.leaf(ui.row({ width = WIDTH, height = 32, gap = 8, align = "center", justify = SIDE == "right" and "end" or "start" }, {
      label(big, "tertiary", 130, 23),
      label(change.left == 0 and "going back" or "to keep it", MUTED, WIDTH - 138),
    }), 32))
  else
    local color = change.stage == "failed" and "error" or change.stage == "ready" and "tertiary" or MUTED
    table.insert(rows, label(change.words, color, WIDTH))
  end
  return section("CHANGE", "refresh", rows)
end

-- The last two minutes of one or two of the history's fields, as parts of `most`.
local function graph(history, most, color, field, color2, field2)
  local function values(key)
    local out = {}
    for _, sample in ipairs(history) do table.insert(out, math.clamp((sample[key] or 0) / most, 0, 1)) end
    return out
  end
  return ui.graph({
    width = GRAPH, height = 17, lineWidth = 1.5, fillOpacity = 0.14, color = color, values = values(field),
    color2 = color2, values2 = field2 and values(field2) or nil,
  })
end

local function share(amount)
  if type(amount) ~= "table" or type(amount.used) ~= "number" or (amount.total or 0) <= 0 then return 0, "—" end
  return amount.used / amount.total, `{house.bytes(amount.used)} / {house.bytes(amount.total)}`
end

local function machineSections(answer)
  local cpu, history = answer.cpu or {}, answer.history or {}
  local heat = cpu.temperature and string.format(" · %.0f°C", cpu.temperature) or ""
  local memory, memoryText = share(answer.memory)
  local disk, diskText = share(answer.disk)
  local network, busiest = answer.network or {}, 256 * 1024 -- below this the line stays low, and quiet looks quiet
  for _, sample in ipairs(history) do busiest = math.max(busiest, sample.received or 0, sample.sent or 0) end
  return section("MACHINE", "cpu", {
    withBelow(row("CPU", house.percent(cpu.percent) .. heat), graph(history, 100, "primary", "cpu"), 17),
    withBelow(row("RAM", memoryText), meter(memory, "tertiary"), 5),
    withBelow(row("Storage", diskText), meter(disk, "secondary"), 5),
  }), section("NETWORK", "network", {
    row("↓ Down", house.rate(network.received)),
    withBelow(row("↑ Up", house.rate(network.sent)),
      graph(history, busiest, "tertiary", "received", "secondary", "sent"), 17),
  })
end

local function backupSection(view)
  local rows = {}
  if view.backup then
    table.insert(rows, row("Last backup", view.backup.text, view.live and COLORS[view.backup.level] or MUTED))
    if view.backup.away and view.live then table.insert(rows, row("Backup disk", "not plugged in", MUTED)) end
  end
  for _, disk in ipairs(view.disks) do
    if not (view.backup and view.backup.away and disk.name == "Backup disk") then
      table.insert(rows, row(disk.name, disk.text, COLORS[disk.level]))
    end
  end
  return #rows > 0 and section("BACKUP · DISKS", "device-floppy", rows) or nil
end

local function paint()
  local now = noctalia.nowMs()
  local view = house.view(status, now)
  -- What moves by itself between two answers: the countdown, and the minutes.
  local moving = view.change and view.change.left or now // 60000
  local key = `{view.state}|{view.mood}|{moving}|{view.note}|{noctalia.getColor("primary")}`
  if key == lastKey then return end
  lastKey = key

  local branches = { houseSection(view) }
  if view.change then table.insert(branches, changeSection(view.change)) end
  if view.live then
    for _, branch in ipairs({ machineSections(view.answer) }) do table.insert(branches, branch) end
  end
  local backup = backupSection(view)
  if backup then table.insert(branches, backup) end

  local cap = ship(SHIPS[view.mood], 32, view.mood == "away" and 0.5 or 1)
  desktopWidget.render(ui.column({ minHeight = ROOM, align = "start", justify = "start", onClick = "open" }, {
    tree.root(SIDE, WIDTH, branches, cap, { indent = 22, sectionGap = 20 }),
  }))
end

function open() house.open() end

function update() paint() end

noctalia.state.watch("status", function(new)
  status, lastKey = new, nil
  paint()
end)
status = noctalia.state.get("status")
noctalia.setUpdateInterval(1000)
paint()
