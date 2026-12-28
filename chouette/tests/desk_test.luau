--!nonstrict
-- Run by tests/run.py. What counts as a scene of the desktop, and for how long.
local Desk = require("../lib/desk.luau")

local passed = 0
local function check(name, f)
  local ok, err = pcall(f)
  if not ok then error(name .. ": " .. tostring(err), 0) end
  passed += 1
end
local function same(got, want, what) assert(got == want, `{what or "got"} {tostring(got)}, want {tostring(want)}`) end
local function scene(d, now)
  local s = d:state(now)
  return s.event and s.event.scene or s.steady
end
local function battery(percent, state) return { percent = percent, state = state or "discharging" } end

check("battery: low once, critical for good, and quiet on the charger", function()
  local d = Desk.new()
  d:setBattery(battery(21), 0)
  same(scene(d, 0), "")
  d:setBattery(battery(20), 1000)
  same(scene(d, 1000), "low")
  same(scene(d, 11000), "", "after ten seconds")
  d:setBattery(battery(22), 12000) -- the reading wavers
  d:setBattery(battery(20), 13000)
  same(scene(d, 13000), "")
  d:setBattery(battery(10), 20000)
  same(d:state(20000).level, "critical")
  same(d:state(20000).percent, 10)
  same(scene(d, 1e9), "low")
  d:setBattery(battery(10, "charging"), 30000)
  same(scene(d, 30000), "charge")
  same(d:state(30000).level, "")
  same(scene(d, 38000), "")
  d:setBattery(battery(100, "plugged"), 40000)
  same(scene(d, 40000), "")
end)

check("battery: a computer that starts on the charger, or has none", function()
  local d = Desk.new()
  d:setBattery(nil, 0)
  same(scene(d, 0), "")
  d:setBattery(battery(50, "charging"), 0)
  same(scene(d, 0), "")
  d:setBattery(battery(5), 0)
  d:setBattery(nil, 0)
  same(d:state(1e6).level, "")
end)

check("load: only when it lasts, and until it is over", function()
  local d = Desk.new()
  for t = 0, 14000, 2000 do d:setLoad("hot", 99, t) end
  same(scene(d, 14000), "")
  d:setLoad("hot", 50, 15000)
  for t = 16000, 30000, 2000 do d:setLoad("hot", 99, t) end
  same(scene(d, 30000), "", "it starts over after a pause")
  d:setLoad("hot", 99, 31000)
  same(scene(d, 31000), "hot")
  d:setLoad("hot", 75, 60000)
  same(scene(d, 60000), "hot", "between the two limits")
  d:setLoad("hot", 5, 70000)
  same(scene(d, 70000), "hot")
  d:setLoad("hot", 5, 76000)
  same(scene(d, 76000), "")
  d:setLoad("download", nil, 0) -- the system monitor is off
  same(scene(d, 0), "")
end)

check("which comes first", function()
  local d = Desk.new()
  d:setPlaying(true)
  same(scene(d, 0), "music")
  d:happen("low", 0)
  d:happen("notice", 1000)
  same(scene(d, 1000), "low", "a notification doesn't push the battery off")
  d:happen("notice", 10000)
  same(scene(d, 10000), "notice")
  d:happen("back", 11000)
  same(scene(d, 11000), "notice")
  same(scene(d, 16000), "music")
end)

check("away and back", function()
  local d = Desk.new()
  d:setAway(false, 0)
  same(scene(d, 0), "")
  d:setAway(true, 0)
  same(d:state(0).away, true)
  d:setAway(false, 5000)
  same(scene(d, 5000), "back")
  same(scene(d, 8000), "")
end)

print(`desk: {passed} passed`)
