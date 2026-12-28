--!nonstrict
-- Decides what is on stage at a moment: the owl's pose, the prop beside her, a background command
-- and the owlets. Draws no controls and reads no settings, so the bar, the desktop and the tests
-- all use it the same way. The state comes from watch.py by way of service.luau.
local Canvas = require("./canvas.luau")
local Desk = require("./desk.luau")
local Owl = require("./owl.luau")
local Props = require("./props.luau")

local M = {}
M.__index = M

M.TICK_MS = 125
local CALM_MS, SLEEP_MS = 250, 500 -- slower looks for what can go on for hours, and asleep
-- Only what is short, or wants to be noticed, moves at every tick: each new picture makes Noctalia
-- lay out and draw the bar again.
local QUICK = { waiting = true, done = true, notice = true, back = true }
local WAVE_MS = 2000
local IDLE_EVERY, IDLE_TICKS = 320, 36 -- a small idle every 40 s
local GAP = 1

M.NOBODY = { act = "none", since = 0, project = "", agents = {}, commands = {}, resets = "", counts = { busy = 0, waiting = 0, idle = 0 } }

-- ── Poses ───────────────────────────────────────────────────────────────────

-- `aside` turns her towards the prop: right on a horizontal bar, down on a vertical one.
local function working(aside, k)
  local tap = k // 2 % 2
  return { lookX = aside.x, lookY = aside.y, left = tap, right = 1 - tap }
end

local POSE = {
  command = working,
  edit = working,
  reply = working,
  tool = working,
  read = function(aside, k)
    local down = k // 5 % 3 - 1
    return { lookX = aside.x, lookY = down }
  end,
  web = function(aside, k) return { lookX = k // 6 % 3 - 1, lookY = aside.y } end,
  thinking = function(aside, k) return { lookX = aside.x, lookY = -1, right = k % 24 < 4 and 1 or 0 } end,
  compact = function(aside, k)
    local phase = k % 20
    return { lookX = aside.x, lookY = aside.y, hop = phase < 6, left = phase < 6 and 2 or 0, right = phase < 6 and 2 or 0 }
  end,
  plane = function(aside, k)
    return { lookX = aside.x, lookY = aside.y, right = k % 22 < 5 and 2 or 0 }
  end,
  letter = function(aside, k) return { lookX = aside.x, lookY = aside.y, right = k % 24 < 12 and 1 or 0 } end,
  team = function(aside, k) return { lookX = aside.x, lookY = k // 8 % 2 } end,
  waiting = function(aside, k)
    return { lookX = aside.x, lookY = aside.y, hop = k % 16 < 2 or (k % 16 >= 4 and k % 16 < 6), right = k % 16 < 8 and 2 or 0 }
  end,
  offline = function(aside, k) return { lookX = aside.x, lookY = -1, eyes = k % 15 == 14 and "blink" or "open" } end,
  error = function() return { eyes = "dizzy", left = 1, right = 1 } end,
  limit = function(_, k) return { eyes = "sleep", breathe = k // 8 % 2 == 1 } end,
  asleep = function(_, k) return { eyes = "sleep", breathe = k // 8 % 2 == 1 } end,
  done = function(_, k)
    local up = k < 16 and k % 8 < 4
    return { eyes = "happy", hop = up, left = up and 2 or 0, right = up and 2 or 0 }
  end,
  idle = function() return {} end,
  -- The desktop's
  music = function(_, k)
    local beat = k // 4 % 4
    return { phones = true, eyes = k % 64 < 40 and "happy" or "open", breathe = k // 2 % 2 == 1, left = beat == 0 and 1 or 0, right = beat == 2 and 1 or 0 }
  end,
  notice = function(aside, k) return { lookX = aside.x, lookY = aside.y, hop = k < 4 or k >= 8 and k < 10, right = k < 12 and 1 or 0 } end,
  charge = function(aside, k) return { eyes = k % 16 < 12 and "happy" or "open", right = k % 16 < 8 and 1 or 0 } end,
  low = function(aside, k) return { lookX = aside.x, lookY = aside.y, breathe = k // 6 % 2 == 1, eyes = k % 20 > 17 and "blink" or "open" } end,
  hot = function(_, k) return { eyes = "blink", left = k // 2 % 2, right = k // 2 % 2, yawn = true } end,
  download = function(aside, k) return { lookX = aside.x, lookY = k % 12 < 6 and -1 or 1 } end,
  back = function(_, k) return { eyes = "happy", right = k // 2 % 2 == 0 and 2 or 1, hop = k < 3 } end,
}

-- ── Idles: what she does while nothing happens. Each lasts IDLE_TICKS. ─────

M.IDLES = {
  { id = "look", pose = function(k) return { lookX = k < 14 and -1 or k < 28 and 1 or 0 } end },
  { id = "preen", pose = function(k) return { left = 2, lookX = -1, lookY = k // 3 % 2, eyes = k % 12 > 9 and "blink" or "open" } end },
  { id = "hop", pose = function(k) return { hop = k < 24 and k % 8 < 3, eyes = "happy" } end },
  -- Owls can.
  { id = "turn", pose = function(k) return { back = k >= 6 and k < 26, lookX = k < 6 and -1 or 1, breathe = k % 12 == 0 } end },
  { id = "yawn", pose = function(k) return { eyes = k > 6 and k < 26 and "sleep" or "blink", yawn = k > 8 and k < 24, left = k > 10 and k < 22 and 1 or 0, right = k > 10 and k < 22 and 1 or 0 } end },
  { id = "tea", prop = "tea", pose = function(k, aside) return { lookX = aside.x, lookY = aside.y, eyes = k % 16 > 11 and "happy" or "open", right = k % 16 > 9 and 1 or 0 } end },
  { id = "book", prop = "book", pose = function(k, aside) return { lookX = k // 4 % 2 * aside.x, lookY = 1 } end },
  {
    id = "firefly",
    fly = function(k) return math.floor(6 + 5 * math.sin(k / 5)), math.floor(5 + 3 * math.cos(k / 3.3)) end,
    pose = function(k, aside)
      local y = 5 + 3 * math.cos(k / 3.3)
      return { lookX = aside.x, lookY = y < 4 and -1 or y > 6 and 1 or 0 }
    end,
  },
}

-- ── The stage ───────────────────────────────────────────────────────────────

-- options: vertical, owlOnly, maxOwlets, sleepMs (0 = never), idles, still, desktop
function M.new(options)
  return setmetatable({
    o = options,
    pet = M.NOBODY,
    began = 0, -- when the act on stage began, on our clock
    acting = nil,
    waveUntil = 0,
    births = {}, -- owlet id -> when we first saw it, so each hops in her own time
    aside = options.vertical and { x = 0, y = 1 } or { x = 1, y = 0 },
    random = math.random,
  }, M)
end

-- pet: from watch.py. desk: from desk.luau, or nil while she leaves the desktop alone.
function M:set(pet, desk)
  self.pet = type(pet) == "table" and pet.act and pet or M.NOBODY
  self.desk = self.o.desktop and type(desk) == "table" and desk or nil
end

-- A made-up state for `act`, for the previews: "team", "failed" and "background" bring their cast.
-- For a scene of the desktop it also returns the desktop's state.
function M.sample(act, now)
  local pet = table.clone(M.NOBODY)
  pet.act, pet.since, pet.project = act, now, "preview"
  local function cast(...)
    pet.agents = {}
    for i, state in ipairs({ ... }) do pet.agents[i] = { id = "owlet" .. i, state = state, at = now } end
  end
  if act == "team" then
    cast("running", "running", "running", "running", "running")
  elseif act == "failed" then
    pet.act = "team"
    cast("running", "failed", "stopped", "completed")
  elseif act == "background" then
    pet.act, pet.commands = "idle", { "running" }
  elseif act == "asleep" then
    pet.act = "none"
  elseif act == "limit" then
    pet.resets = "3:45pm"
  elseif Desk.SCENES[act] then
    pet.act = "idle"
    return pet, { steady = act, level = "", percent = 0, away = false }
  elseif act == "lowbeside" then
    pet.act = "edit"
    return pet, { steady = "low", level = "critical", percent = 8, away = false }
  end
  return pet
end

function M:wave(now) self.waveUntil = now + WAVE_MS end

-- The act she plays. Claude Code comes first; the desktop only gets the stage while Claude Code
-- waits for a prompt, is out of usage, or isn't running. In order:
--   1. Claude Code at work, waiting for an answer, or just finished
--   2. a nearly empty battery (beside 1 it shows as a small one, see frame())
--   3. asleep, when you are away
--   4. an event, then a steady scene, of the desktop
--   5. out of usage, idle
function M:act(now)
  local act, desk = self.pet.act, self.desk
  if act ~= "none" and act ~= "idle" and act ~= "limit" then return act end
  local company = #(self.pet.agents or {}) > 0 or #(self.pet.commands or {}) > 0
  if desk then
    if desk.level == "critical" then return "low" end
    if desk.away and not company then return act == "limit" and "limit" or "asleep" end
    local e = desk.event
    if e and now < e.ends then return e.scene end
    if (desk.steady or "") ~= "" then return desk.steady end
    return act == "limit" and "limit" or "idle"
  end
  -- Without the desktop, a quiet Claude Code is all she can tell the time by.
  if act == "none" then return "asleep" end
  if act == "idle" and self.o.sleepMs > 0 and not company and now - (self.pet.since or 0) >= self.o.sleepMs then
    return "asleep"
  end
  return act
end

local function propCanvas(draw, k)
  local c = Canvas.new(Props.WIDTH, Props.HEIGHT)
  draw(c, k)
  return c
end

-- The picture at `now`: a canvas, and how long it can stand before the next look.
function M:frame(now)
  local o, act = self.o, self:act(now)
  if act ~= self.acting then self.acting, self.began = act, now end
  local look = QUICK[act] and M.TICK_MS or CALM_MS
  local wait, step = look, look // M.TICK_MS
  local function ticks(since) return math.max(0, (now - since) // look * step) end
  local k = o.still and 12 or ticks(self.began)
  local pose, prop

  if now < self.waveUntil then
    pose = { eyes = "happy", right = o.still and 2 or (now // 250 % 2 == 0 and 2 or 1) }
  else
    pose = (POSE[act] or POSE.tool)(self.aside, k)
  end
  prop = POSE[act] and Props[act] or not POSE[act] and Props.tool or nil

  if act == "idle" and now >= self.waveUntil then
    local round, at = k // IDLE_EVERY, k % IDLE_EVERY
    if o.idles and not o.still and round > 0 and at < IDLE_TICKS then
      if self.idleRound ~= round then
        self.idleRound, self.idle = round, M.IDLES[self.random(#M.IDLES)]
      end
      local idle = self.idle
      pose = idle.pose(at, self.aside)
      if idle.prop then prop = Props[idle.prop] end
      if idle.fly then
        prop = function(c)
          local x, y = idle.fly(at)
          c:rect(x, y, 2, 2, at % 6 < 4 and "T" or "L")
        end
      end
      k = at
    elseif not o.still and (k // 2) % 17 == 16 then
      pose = { eyes = "blink" }
    end
  elseif act == "asleep" or act == "limit" then
    wait = SLEEP_MS
  end

  -- Lay everything out in a line; on a vertical bar, below each other.
  local parts = { { Owl.WIDTH, Owl.HEIGHT, function(c, x, y) Owl.draw(c, x, y, pose) end } }
  if prop and not o.owlOnly then
    local drawn = propCanvas(prop, k)
    parts[#parts + 1] = { Props.WIDTH, Props.HEIGHT, function(c, x, y) c:paste(drawn, x, y) end }
  end
  local commands = self.pet.commands or {}
  if #commands > 0 and not o.owlOnly then
    -- One terminal stands for all of them; it shows an ending only when nothing else still runs.
    local state = commands[1]
    for _, s in ipairs(commands) do if s == "running" then state = s end end
    parts[#parts + 1] = { Props.SMALL_WIDTH, Props.SMALL_HEIGHT, function(c, x, y) Props.background(c, x, y, state, k) end }
    wait = math.min(wait, CALM_MS)
  end
  local desk = self.desk
  if desk and desk.level == "critical" and act ~= "low" and not o.owlOnly then
    parts[#parts + 1] = { Props.SMALL_WIDTH, Props.SMALL_HEIGHT, function(c, x, y) Props.smallBattery(c, x, y, k) end }
    wait = math.min(wait, CALM_MS)
  end
  local agents = self.pet.agents or {}
  local shown = math.min(#agents, o.maxOwlets)
  if shown > 0 then
    local lines = 2 -- two owlets to a column, or to a row when vertical
    local along = math.ceil(shown / lines)
    local w = o.vertical and (Owl.OWLET_WIDTH * 2 + GAP) or along * (Owl.OWLET_WIDTH + GAP) - GAP
    local h = o.vertical and along * (Owl.OWLET_HEIGHT + GAP) - GAP or Owl.OWLET_HEIGHT * 2
    local births = {}
    for i = 1, shown do births[agents[i].id] = self.births[agents[i].id] or now end
    self.births = births
    parts[#parts + 1] = {
      w, h,
      function(c, x, y)
        for i = 1, shown do
          local n = i - 1
          local ox = o.vertical and (n % 2) * (Owl.OWLET_WIDTH + GAP) or (n // 2) * (Owl.OWLET_WIDTH + GAP)
          -- On a horizontal bar a lone one of a column stands at the bottom.
          local oy = o.vertical and (n // 2) * (Owl.OWLET_HEIGHT + GAP) or (1 - n % 2) * Owl.OWLET_HEIGHT
          local age = o.still and 12 or ticks(births[agents[i].id]) + n * 2
          Owl.owlet(c, x + ox, y + oy, agents[i].state, age)
        end
      end,
    }
    wait = math.min(wait, CALM_MS)
  end

  local width, height = 0, 0
  for i, p in ipairs(parts) do
    if o.vertical then
      width, height = math.max(width, p[1]), height + p[2] + (i > 1 and GAP or 0)
    else
      width, height = width + p[1] + (i > 1 and GAP or 0), math.max(height, p[2])
    end
  end
  local canvas = Canvas.new(width, height)
  local at = 0
  for _, p in ipairs(parts) do
    if o.vertical then
      p[3](canvas, (width - p[1]) // 2, at)
      at += p[2] + GAP
    else
      p[3](canvas, at, height - p[2])
      at += p[1] + GAP
    end
  end
  if now < self.waveUntil then wait = math.min(wait, CALM_MS) end
  if o.still then wait = 1000 end
  return canvas, wait
end

return M
