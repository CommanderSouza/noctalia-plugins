--!nonstrict
-- Runs watch.py for as long as the plugin is on, and hands each line to the widgets as state "pet".
-- What the desktop is up to goes into state "desk", unless that is turned off.
-- There is no onConfigChanged() on purpose: Noctalia then restarts this service when a setting
-- changes, which ends the old watch.py and starts one with the new settings.
local Desk = require("./lib/desk.luau")

local DESKTOP = noctalia.getConfig("desktop") ~= false
local MUSIC = DESKTOP and noctalia.getConfig("desktop_music") ~= false
local NOTICES = DESKTOP and noctalia.getConfig("desktop_notices") ~= false
local BATTERY = DESKTOP and noctalia.getConfig("desktop_battery") ~= false
local LOAD = DESKTOP and noctalia.getConfig("desktop_load") ~= false
local SLEEP_MINUTES = tonumber(noctalia.getConfig("sleep_minutes")) or 5

local CHECK_MS = DESKTOP and 2000 or 10000
local SILENT_MS = 60000 -- watch.py says something every 20 s; after this long it is gone

-- Counted in our own looks and not by the clock: after a suspend the clock has jumped while
-- watch.py is still there, and a second one would then run beside it.
local silent = 0
local complained = false
local desk = Desk.new()
local shownDesk
local notices = 0

local function quote(s) return "'" .. string.gsub(s, "'", "'\\''") .. "'" end

local function publishDesk()
  if not DESKTOP then return end
  local state = desk:state(noctalia.nowMs())
  local text = noctalia.json.encode(state)
  if text == shownDesk then return end
  shownDesk = text
  noctalia.state.set("desk", state)
end

-- One more notification came. In do not disturb you don't see it, so the owl doesn't stir either.
local function onNotice()
  noctalia.runAsync({ "noctalia", "msg", "notification-dnd-status" }, function(result)
    if noctalia.string.trim(result.stdout or "") == "on" then return end
    desk:happen("notice", noctalia.nowMs())
    publishDesk()
  end)
end

local function onLine(line)
  local pet = noctalia.json.decode(line)
  if type(pet) ~= "table" or not pet.act then return end
  silent = 0
  if BATTERY then desk:setBattery(pet.battery, noctalia.nowMs()) end
  if NOTICES and pet.notices then
    if pet.notices > notices then onNotice() end
    notices = pet.notices
  end
  pet.battery, pet.notices = nil, nil
  publishDesk()
  noctalia.state.set("pet", pet)
end

local function start()
  silent, notices = 0, 0
  if not noctalia.commandExists("python3") then
    if not complained then noctalia.notifyError("Chouette", noctalia.tr("error.python")) end
    complained = true
    return
  end
  -- `exec`, so that ending the stream ends watch.py and not only the shell around it.
  local command = "exec python3 " .. quote(noctalia.pluginDir() .. "/watch.py")
  if BATTERY then command ..= " --battery" end
  if NOTICES then command ..= " --notices" end
  for _, dir in ipairs(noctalia.getConfig("config_dirs") or {}) do
    if dir ~= "" then command ..= " " .. quote(noctalia.expandPath(dir)) end
  end
  if not noctalia.runStream(command, onLine) then noctalia.log("chouette: could not start watch.py") end
end

function update()
  silent += CHECK_MS
  local now = noctalia.nowMs()
  if MUSIC then
    local player = noctalia.mediaPlayer() -- only whether it plays; the rest of the answer is dropped here
    desk:setPlaying(player ~= nil and player.status == "Playing")
  end
  if LOAD then
    local stats = noctalia.systemStats()
    desk:setLoad("hot", stats and stats.cpu and stats.cpu.usagePercent, now)
    desk:setLoad("download", stats and stats.net and stats.net.rxBytesPerSec, now)
  end
  publishDesk()
  if silent > SILENT_MS then
    noctalia.log("chouette: watch.py went silent, starting it again")
    noctalia.state.set("pet", { act = "none", since = 0, project = "", agents = {}, commands = {}, resets = "", counts = {} })
    start()
  end
end

if DESKTOP and SLEEP_MINUTES > 0 then
  -- A film or a call that keeps the screen on also keeps her up.
  noctalia.idle.watch(SLEEP_MINUTES * 60, function(away)
    desk:setAway(away, noctalia.nowMs())
    publishDesk()
  end)
end
noctalia.setUpdateInterval(CHECK_MS)
start()
update()
