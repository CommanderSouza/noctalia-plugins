--!nonstrict
-- What the desktop gives the owl to do while Claude Code is quiet. Fed by service.luau with plain
-- numbers and yes-or-no answers; it never sees a track title or a notification.
--
-- Two kinds of scene: an event plays once and is over (a notification, the charger), and a steady
-- one lasts as long as its cause (music). stage.luau decides whether Claude Code leaves room for it.
local M = {}
M.__index = M

-- How long an event plays, and which wins when two meet: the higher rank.
local EVENTS = {
  back = { ms = 3000, rank = 0 }, -- you came back to the computer
  notice = { ms = 6000, rank = 1 },
  charge = { ms = 8000, rank = 2 },
  low = { ms = 10000, rank = 3 },
}
-- Every scene there is: the events above and the steady ones.
M.SCENES = { music = true, notice = true, charge = true, low = true, hot = true, download = true, back = true }
M.LOW, M.CRITICAL = 20, 10 -- battery, in percent
local RECOVERED = 3 -- percent above LOW before the battery counts as low again

-- A load only counts once it lasted, and ends once it stayed down, so that a scene doesn't flicker.
local LOADS = {
  hot = { on = 85, off = 70, onMs = 15000, offMs = 6000 }, -- processor, in percent
  download = { on = 3e6, off = 1e6, onMs = 10000, offMs = 6000 }, -- bytes a second
}

function M.new()
  return setmetatable({ away = false, loads = {}, charge = nil, event = nil, playing = false }, M)
end

function M:happen(name, now)
  local e = self.event
  if e and now < e.ends and EVENTS[e.scene].rank > EVENTS[name].rank then return end
  self.event = { scene = name, since = now, ends = now + EVENTS[name].ms }
end

function M:setAway(away, now)
  if self.away and not away then self:happen("back", now) end
  self.away = away
end

-- battery: { percent, state } with state discharging | charging | plugged; nil without one.
function M:setBattery(battery, now)
  local before = self.charge
  self.charge = battery
  if not battery then self.level = nil return end
  local running = battery.state == "discharging"
  if before and before.state == "discharging" and not running then self:happen("charge", now) end
  local was = self.level
  if not running then
    self.level = nil
  elseif battery.percent <= M.CRITICAL then
    self.level = "critical"
  elseif battery.percent <= M.LOW or (was and battery.percent < M.LOW + RECOVERED) then
    self.level = "low"
  else
    self.level = nil
  end
  if self.level and not was then self:happen("low", now) end
end

function M:setLoad(name, value, now)
  local rule, load = LOADS[name], self.loads[name] or { on = false }
  self.loads[name] = load
  local turning = value ~= nil and (load.on and value < rule.off or not load.on and value >= rule.on) or value == nil and load.on
  if not turning then
    load.since = nil
    return
  end
  load.since = load.since or now
  if now - load.since >= (load.on and rule.offMs or rule.onMs) then load.on, load.since = not load.on, nil end
end

function M:setPlaying(playing) self.playing = playing end

-- Plain data for noctalia.state.
function M:state(now)
  local steady = self.level == "critical" and "low"
    or self.loads.hot and self.loads.hot.on and "hot"
    or self.loads.download and self.loads.download.on and "download"
    or self.playing and "music"
    or ""
  local e = self.event
  return {
    event = e and now < e.ends and e or nil,
    steady = steady,
    away = self.away,
    level = self.level or "",
    percent = self.level and self.charge.percent or 0,
  }
end

return M
