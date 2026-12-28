--!nonstrict
-- Run by tests/run.py. Plays every scene the way the bar and the desktop would.
local Stage = require("../lib/stage.luau")
local passed = 0
local function check(name, f)
  local ok, err = pcall(f)
  if not ok then error(name .. ": " .. tostring(err), 0) end
  passed += 1
end
local function same(got, want, what) assert(got == want, `{what or "got"} {got}, want {want}`) end

local ACTS = { "idle", "thinking", "command", "edit", "read", "web", "reply", "tool", "compact", "plane", "letter", "waiting", "offline",
  "error", "limit", "done", "asleep", "team", "failed", "background", "something new",
  "music", "notice", "charge", "low", "hot", "download", "back", "lowbeside" }
local function options(extra)
  local o = { vertical = false, owlOnly = false, maxOwlets = 5, sleepMs = 300000, idles = true, still = false, desktop = false }
  for k, v in pairs(extra or {}) do o[k] = v end
  return o
end
local function on(act, extra)
  local pet, desk = Stage.sample(act, 1000)
  local s = Stage.new(options(extra))
  s.o.desktop = s.o.desktop or desk ~= nil
  s:set(pet, desk)
  return s
end
local function nodes(tree)
  local n = 1
  for _, child in ipairs(tree.children) do n += nodes(child) end
  return n
end

check("every scene plays, fits the bar and stays small", function()
  local inks = "BESTRXWOLF.\n"
  for _, vertical in ipairs({ false, true }) do
    for _, act in ipairs(ACTS) do
      local s, most = on(act, { vertical = vertical }), 0
      for tick = 0, 700 do
        local c, wait = s:frame(1000 + tick * Stage.TICK_MS)
        same(vertical and c.width or c.height, vertical and 13 or 12, act .. " across the bar")
        assert(wait >= 125 and wait <= 1000)
        for ink in string.gmatch(c:key(), "[^" .. inks .. "]") do error(act .. " draws " .. ink) end
        most = math.max(most, nodes(c:tree(2)))
      end
      assert(most <= 330, `{act} needs {most} controls`)
    end
  end
end)

check("the tree shows exactly the pixels of the canvas", function()
  local c = on("team"):frame(3000)
  local tree, y = c:tree(2), 0
  same(tree.props.minWidth, c.width * 2)
  for _, row in ipairs(tree.children) do
    local x, tall = 0, row.children[1].props.height / 2
    for _, box in ipairs(row.children) do
      same(box.props.height / 2, tall, "row height")
      for i = 1, box.props.width / 2 do
        x += 1
        for j = 1, tall do
          same(c.rows[y + j][x] == ".", box.props.fill == "#00000000", `pixel {x},{y + j}`)
        end
      end
    end
    for i = x + 1, c.width do same(c.rows[y + 1][i], ".", "after the last box") end
    y += tall
  end
  same(y, c.height, "rows")
end)

check("she falls asleep, but not while something still runs", function()
  local s = on("idle")
  same(s:act(1000 + 299999), "idle")
  same(s:act(1000 + 300000), "asleep")
  same(on("idle", { sleepMs = 0 }):act(1e9), "idle")
  same(on("background"):act(1e9), "idle")
  same(on("waiting"):act(1e9), "waiting")
  same(Stage.new(options()):act(5), "asleep", "without a session")
end)

check("holding still means one picture, until the state changes", function()
  for _, act in ipairs(ACTS) do
    if act ~= "idle" and act ~= "background" then -- those two fall asleep, or blink their cursor
      local s = on(act, { still = true })
      local first = s:frame(2000):key()
      for tick = 1, 80 do same(s:frame(2000 + tick * 700):key(), first, act) end
    end
  end
end)

check("every idle has its turn, and none shows when they are off", function()
  for i, idle in ipairs(Stage.IDLES) do
    local s = on("idle", { sleepMs = 0 })
    s.random = function() return i end
    local rest, moved = s:frame(1000):key(), false
    for tick = 320, 355 do moved = moved or s:frame(1000 + tick * 125):key() ~= rest end
    assert(moved, idle.id)
  end
  local s = on("idle", { sleepMs = 0, idles = false })
  same(s:frame(1000 + 325 * 125).width, 13)
end)

check("a click makes her wave for two seconds, whatever she does", function()
  local s = on("limit")
  local before = s:frame(9000):key()
  s:wave(9000)
  assert(s:frame(9000):key() ~= before)
  local other = on("limit")
  other:frame(9000)
  same(s:frame(11000):key(), other:frame(11000):key())
end)

check("owlets: as many as run, no more than allowed", function()
  same(on("team"):frame(2000).width, 13 + 1 + 17)
  same(on("team", { maxOwlets = 2 }):frame(2000).width, 13 + 1 + 5)
  same(on("team", { maxOwlets = 0 }):frame(2000).width, 13)
  same(on("team", { vertical = true }):frame(2000).height, 12 + 1 + 20)
end)

check("the owl alone brings no prop", function() same(on("edit", { owlOnly = true }):frame(2000).width, 13) end)

local function desk(extra)
  local d = { steady = "", away = false, level = "", percent = 0 }
  for k, v in pairs(extra or {}) do d[k] = v end
  return d
end
local function acts(act, d, now)
  local s = Stage.new(options({ desktop = true }))
  s:set((Stage.sample(act, 1000)), d)
  return s:act(now or 2000)
end

check("Claude Code comes before the desktop", function()
  local event = { scene = "notice", since = 1000, ends = 7000 }
  for _, act in ipairs({ "thinking", "command", "waiting", "done", "offline", "error" }) do
    same(acts(act, desk({ steady = "music", event = event, level = "critical", away = true })), act)
  end
  for _, act in ipairs({ "idle", "asleep", "limit" }) do -- "asleep" is the sample without a session
    same(acts(act, desk({ steady = "music" })), "music")
    same(acts(act, desk({ steady = "music", event = event })), "notice")
    same(acts(act, desk({ steady = "music", event = event }), 7000), "music", "once the event is over")
    same(acts(act, desk({ steady = "music", event = event, level = "critical" })), "low")
  end
  same(acts("limit", desk()), "limit")
end)

check("with the desktop she sleeps when you are away, not when Claude is quiet", function()
  same(acts("idle", desk(), 1e9), "idle")
  same(acts("asleep", desk(), 1e9), "idle", "without a session")
  same(acts("idle", desk({ away = true, steady = "music" })), "asleep")
  same(acts("limit", desk({ away = true })), "limit")
  same(acts("background", desk({ away = true })), "idle", "with a command running")
end)

check("a nearly empty battery stands beside Claude's work", function()
  same(on("lowbeside"):frame(2000).width, 27 + 1 + 7)
  same(on("low"):frame(2000).width, 27)
end)

check("turned off, the desktop changes nothing", function()
  local s = Stage.new(options())
  s:set((Stage.sample("idle", 1000)), desk({ steady = "music", level = "critical" }))
  same(s:act(2000), "idle")
  same(s:frame(2000).width, 13)
end)

print(`stage: {passed} passed`)
