-- SPDX-License-Identifier: GPL-3.0-or-later

local house = require("./house.luau")
local ship = require("./ship.luau")

local SHOW_TEXT = noctalia.getConfig("show_text") ~= false
-- Read once at load: inside state.watch callbacks barWidget.isVertical() is always false.
local VERTICAL = barWidget.isVertical()
local MARKS = {
  attention = { "bell-ringing", "tertiary" },
  trouble = { "alert-triangle", "error" },
  away = { "plug-connected-x", "on_surface_variant" },
}

local status
local lastKey

-- Only what can't wait for the tooltip, and nothing while all is well.
local function short(view)
  if view.change and view.change.left then return house.countdown(view.change.left) end
  if view.live and view.answer.running < view.answer.wanted then return `{view.answer.running}/{view.answer.wanted}` end
  return ""
end

local function tooltip(view)
  local rows = {}
  local function add(name, value) table.insert(rows, { key = name, value = tostring(value) }) end
  local answer = view.answer
  if view.note then add(view.name or "normandy", view.note) end
  if view.live then
    add(view.note and "Services" or view.name or "normandy", `{answer.running}/{answer.wanted} running`)
    for _, line in ipairs(view.lines) do add(line.level == "trouble" and "Trouble" or "For you", line.text) end
    if view.change then
      add(view.change.title, view.change.words .. (view.change.left and `, {house.countdown(view.change.left)} left` or ""))
    end
    local cpu, memory, disk, network = answer.cpu or {}, answer.memory or {}, answer.disk or {}, answer.network or {}
    add("CPU", house.percent(cpu.percent) .. (cpu.temperature and string.format(" · %.0f°C", cpu.temperature) or ""))
    add("RAM", `{house.bytes(memory.used)} / {house.bytes(memory.total)}`)
    add("Storage", `{house.bytes(disk.used)} / {house.bytes(disk.total)}`)
    add("Network", `↓ {house.rate(network.received)} · ↑ {house.rate(network.sent)}`)
    add("Uptime", house.uptime(view.uptime))
  elseif answer then
    add("Last seen", view.seen)
  end
  if view.backup then add("Last backup", view.backup.text) end
  for _, item in ipairs(view.disks) do add(item.name, item.text) end
  return rows
end

local function paint()
  local now = noctalia.nowMs()
  local view = house.view(status, now)
  local moving = view.change and view.change.left or now // 60000
  local key = `{view.state}|{view.mood}|{moving}|{view.note}|{noctalia.getColor("on_surface")}`
  if key == lastKey then return end
  lastKey = key

  local children = { ship("on_surface", 16, view.mood == "away" and 0.45 or 1) }
  local mark = MARKS[view.mood]
  if mark then table.insert(children, ui.glyph({ name = mark[1], size = 11, color = mark[2] })) end
  local text = SHOW_TEXT and short(view) or ""
  if text ~= "" then
    table.insert(children, ui.label({ text = text, fontWeight = "bold", fontSize = VERTICAL and 10 or nil, color = mark and mark[2] or nil }))
  end
  barWidget.render((VERTICAL and ui.column or ui.row)({ gap = VERTICAL and 2 or 5, align = "center" }, children))
  barWidget.setTooltip(tooltip(view))
end

function update() paint() end
function onClick() house.open() end
function onRightClick() noctalia.state.set("refresh", noctalia.nowMs()) end

noctalia.state.watch("status", function(new)
  status, lastKey = new, nil
  paint()
end)
status = noctalia.state.get("status")
noctalia.setUpdateInterval(1000)
paint()
