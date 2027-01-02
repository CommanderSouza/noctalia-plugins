-- SPDX-License-Identifier: GPL-3.0-or-later

-- What the service's status means, in words and numbers the two widgets show.
local house = {}

-- An answer older than this is no longer how the house is, as after this computer slept.
local OLD_MS = 90000
local DAY = 86400

function house.bytes(value)
  if type(value) ~= "number" then return "—" end
  for index, unit in ipairs({ "TiB", "GiB", "MiB" }) do
    local size = 1024 ^ (5 - index)
    if value >= size then return string.format("%.1f %s", value / size, unit) end
  end
  return string.format("%.0f KiB", value / 1024)
end

function house.rate(value)
  return type(value) == "number" and house.bytes(value) .. "/s" or "—"
end

function house.percent(value)
  return type(value) == "number" and string.format("%.0f%%", value) or "—"
end

-- "3d 04h 02m", as Conky System writes it.
function house.uptime(seconds)
  if type(seconds) ~= "number" then return "—" end
  local minutes = math.floor(seconds / 60)
  return string.format("%dd %02dh %02dm", minutes // 1440, minutes // 60 % 24, minutes % 60)
end

function house.ago(seconds)
  if type(seconds) ~= "number" then return "never" end
  if seconds < 60 then return "just now" end
  if seconds < 3600 then return string.format("%d min ago", seconds // 60) end
  if seconds < 2 * DAY then return string.format("%d h ago", seconds // 3600) end
  return string.format("%d days ago", seconds // DAY)
end

function house.countdown(seconds)
  return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local STAGES = {
  building = "being built",
  ready = "built, waits for your go",
  trial = "on trial",
  failed = "failed",
  undone = "undone",
}

-- The change, while there is something to tell about it: `left` counts down between two answers.
local function changeOf(answer, age)
  local change = answer.change
  if type(change) ~= "table" or not STAGES[change.stage] then return nil end
  local ended = change.stage == "failed" or change.stage == "undone"
  if ended and answer.now - (change.started or 0) > DAY then return nil end
  local left = change.stage == "trial" and change.seconds_left or nil
  return {
    title = change.title or "Change", stage = change.stage, words = STAGES[change.stage], packages = change.packages,
    left = left and math.max(0, math.ceil(left - age)) or nil,
  }
end

-- normandy's own lines, without the one about a change that has its own branch.
local function linesOf(answer, change)
  local lines = {}
  for _, line in ipairs(answer.lines or {}) do
    local own = change and line.text:sub(1, #change.title + 1) == change.title .. ":"
    if not own then table.insert(lines, line) end
  end
  return lines
end

local function backupOf(answer, age)
  local backup = answer.backup
  if type(backup) ~= "table" then return nil end
  local last = backup.last_good and house.ago(answer.now + age - backup.last_good)
  local text, level = last or "never", "good"
  if backup.state == "off" then text = "not set up"
  elseif backup.state == "running" then text = "running"
  elseif backup.state == "never" then text, level = "none yet", "attention"
  elseif backup.state == "old" then level = "attention"
  elseif backup.state == "failed" then text, level = last and "failed, " .. last or "failed", "trouble" end
  return { text = text, level = level, away = backup.away == true }
end

local DISKS = {
  good = { "healthy", "good" }, worn = { "worn", "attention" },
  failing = { "failing", "trouble" }, unknown = { "can't tell", "good" },
}

local function disksOf(answer)
  local disks = {}
  for _, disk in ipairs(answer.disks or {}) do
    local words = DISKS[disk.state] or DISKS.unknown
    table.insert(disks, { name = disk.backup and "Backup disk" or "Disk", text = words[1], level = words[2] })
  end
  return disks
end

local NOTES = {
  waiting = "Looking for normandy",
  denied = "normandy doesn't let this computer in. Make a new token",
  away = "No answer",
  strange = "An answer I can't read",
}
local PROBLEMS = {
  token = "No token yet. See the README",
  address = "The status address has to be https",
}

-- mood: "good", "attention" or "trouble" as normandy sees it, or "away" when nobody knows.
-- live: whether the numbers are from now.
function house.view(status, now)
  status = status or { state = "waiting" }
  local answer = status.house
  local age = answer and math.max(0, (now - status.at) / 1000) or 0
  local state = status.state
  if state == "here" and age * 1000 > OLD_MS then state = "away" end
  local live = answer ~= nil and (state == "here" or state == "restarting")
  local view = { state = state, live = live, answer = answer, lines = {}, disks = {} }
  if answer then
    view.name = answer.hostname
    view.seen = house.ago(age)
    view.backup = backupOf(answer, age)
  end
  if live then
    view.mood = (answer.level == "trouble" or answer.level == "attention") and answer.level or "good"
    view.change = changeOf(answer, age)
    view.lines = linesOf(answer, view.change)
    view.disks = disksOf(answer)
    view.uptime = answer.uptime + age
    if state == "restarting" then view.note = "Starting again" end
  else
    view.mood = (state == "denied" or state == "setup" or state == "strange") and "attention" or "away"
    view.note = state == "setup" and PROBLEMS[status.problem] or NOTES[state] or NOTES.waiting
    if state == "away" and not answer then view.note = "No answer yet: off, away from home, or its certificate isn't trusted here" end
    if state == "strange" and status.problem then view.note ..= ` ({status.problem})` end
  end
  return view
end

-- Opens the manager in a terminal. Should SSH fail, its words stay on the screen until Enter.
function house.open()
  local command = noctalia.string.trim(noctalia.getConfig("command") or "")
  if command == "" then return end
  noctalia.runInTerminal(command .. " || { printf '\\nEnter closes this. '; read -r _; }")
end

return house
