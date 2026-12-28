--!nonstrict
-- The state in words: the bar's tooltip and the desktop widget's caption.
local Desk = require("./desk.luau")

local M = {}

local ACTS = {
  none = true, idle = true, asleep = true, thinking = true, command = true, edit = true, read = true, web = true,
  reply = true, tool = true, team = true, plane = true, letter = true, compact = true, waiting = true,
  offline = true, error = true, limit = true, done = true,
  music = true, notice = true, charge = true, low = true, hot = true, download = true, back = true,
}

-- `act` is what is on stage, which may be the desktop's.
function M.act(act, pet, desk)
  act = ACTS[act] and act or "tool"
  if act == "idle" and pet.act == "none" then act = "none" end -- awake for the desktop, not for Claude
  if act == "limit" and (pet.resets or "") ~= "" then
    return noctalia.tr("act.limit_until", { time = pet.resets })
  end
  if act == "low" and desk and (desk.percent or 0) > 0 then
    return noctalia.tr("act.low_percent", { percent = tostring(desk.percent) })
  end
  return noctalia.tr("act." .. act)
end

local function count(list, state)
  local n = 0
  for _, item in ipairs(list or {}) do
    if (type(item) == "table" and item.state or item) == state then n += 1 end
  end
  return n
end

-- Rows for barWidget.setTooltip.
function M.rows(act, pet, desk)
  local rows = { { pet.project ~= "" and pet.project or "Claude Code", M.act(pet.act, pet) } }
  if Desk.SCENES[act] then
    rows[2] = { noctalia.tr("tooltip.desktop"), M.act(act, pet, desk) }
  elseif desk and desk.level == "critical" then
    rows[2] = { noctalia.tr("tooltip.desktop"), M.act("low", pet, desk) }
  end
  local function add(key, n)
    if n > 0 then rows[#rows + 1] = { noctalia.tr(key), tostring(n) } end
  end
  add("tooltip.helpers", count(pet.agents, "running"))
  add("tooltip.background", count(pet.commands, "running"))
  local c = pet.counts or {}
  if (c.busy or 0) + (c.waiting or 0) + (c.idle or 0) > 1 then
    add("tooltip.busy", c.busy or 0)
    add("tooltip.waiting", c.waiting or 0)
    add("tooltip.idle", c.idle or 0)
  end
  return rows
end

return M
