--!nonstrict
-- What stands beside the owl: one drawing per act, each a function of `k`, the ticks since it began.
-- Every prop is as large as the owl.
local M = { WIDTH = 13, HEIGHT = 12 }

local SCREEN = {
  ".OOOOOOOOOOO.",
  "OFFFFFFFFFFFO",
  "OFFFFFFFFFFFO",
  "OFFFFFFFFFFFO",
  "OFFFFFFFFFFFO",
  "OFFFFFFFFFFFO",
  "OFFFFFFFFFFFO",
  "OFFFFFFFFFFFO",
  "OFFFFFFFFFFFO",
  ".OOOOOOOOOOO.",
  ".....OOO.....",
  "...OOOOOOO...",
}
-- Inside the screen: 9 x 8 pixels with a margin, from (2, 1).
local LEFT, TOP, WIDE = 2, 1, 9

local function screen(c) c:sprite(SCREEN, 0, 0) end
local function line(c, row, from, length, ink)
  if length > 0 then c:rect(LEFT + from, TOP + 1 + row * 2, math.min(length, WIDE - from), 1, ink) end
end

-- A terminal: a prompt, a command being typed, and the lines above it moving up.
function M.command(c, k)
  screen(c)
  local typed = { 6, 4, 7, 5, 3 }
  local current, left = 0, k % 1000
  while left > typed[current % #typed + 1] + 3 do
    left -= typed[current % #typed + 1] + 4
    current += 1
  end
  for back = 0, math.min(2, current) do
    local n = typed[(current - back) % #typed + 1]
    local row = math.min(current, 2) - back
    line(c, row, 0, 1, "T")
    line(c, row, 2, back == 0 and math.min(left, n) or n, back == 0 and "W" or "O")
    if back == 0 and k % 4 < 2 then line(c, row, 2 + math.min(left, n), 1, "B") end
  end
end

-- Code: a line goes out from its end, and another comes in where it was.
function M.edit(c, k)
  screen(c)
  local code = { { 0, 6 }, { 1, 7 }, { 1, 5 } }
  local round, phase = k // 26, k % 26
  local busy = round % #code + 1
  for i, l in ipairs(code) do
    if i ~= busy then line(c, i - 1, l[1], l[2], "O") end
  end
  local from, length = code[busy][1], code[busy][2]
  if phase < 5 then
    line(c, busy - 1, from, length, "R")
  elseif phase < 12 then
    line(c, busy - 1, from, length - (phase - 4), "R")
  else
    line(c, busy - 1, from, math.min(length + 1, phase - 11), "T")
  end
end

-- A page with a marker going down it.
function M.read(c, k)
  screen(c)
  local lengths = { 9, 7, 9, 5 }
  local at = k // 5 % 5
  for i = 0, 2 do
    local n = lengths[(i + at // 3) % #lengths + 1]
    if i == at % 3 then c:dot(LEFT - 1, TOP + 1 + i * 2, "T") end
    line(c, i, 0, n, i == at % 3 and "W" or "O")
  end
end

-- A globe turning.
function M.web(c, k)
  local round = { 5, 7, 9, 9, 9, 9, 9, 7, 5 }
  local land = {
    "................",
    "..BBB.....BB....",
    ".BBBBB...BBBBB..",
    "..BBB...BBBBBB..",
    "...B.....BBBB...",
    "...BB.....BB....",
    "..BBB......B..B.",
    "...B............",
    "................",
  }
  for j, wide in ipairs(round) do
    local x = (M.WIDTH - wide) // 2
    for i = 0, wide - 1 do
      local at = (x + i + k // 2) % 16 + 1
      c:dot(x + i, j, string.sub(land[j], at, at) == "B" and "B" or "T")
    end
  end
end

-- A page filling with lines.
function M.reply(c, k)
  screen(c)
  local lengths = { 9, 8, 6 }
  local left = k % 34
  for i, n in ipairs(lengths) do
    line(c, i - 1, 0, math.min(n, left), "W")
    left = math.max(0, left - n)
  end
end

local BUBBLE = {
  "...OOOOOOO...",
  "..OFFFFFFFO..",
  ".OFFFFFFFFFO.",
  ".OFFFFFFFFFO.",
  ".OFFFFFFFFFO.",
  "..OFFFFFFFO..",
  "...OOOOOOO...",
}
function M.thinking(c, k)
  c:sprite(BUBBLE, 0, 0)
  for i = 0, 2 do c:dot(4 + i * 2, 3 - (k // 3 % 4 == i and 1 or 0), k // 3 % 4 >= i and "W" or "O") end
  if k % 8 < 6 then c:rect(1, 8, 2, 2, "O") end
  if k % 8 < 4 then c:dot(0, 11, "O") end
end

-- Any other tool: a cog.
local COG = {
  {
    "...SSS...",
    ".S.SSS.S.",
    "..SSSSS..",
    "SSSFFFSSS",
    "SSSFFFSSS",
    "SSSFFFSSS",
    "..SSSSS..",
    ".S.SSS.S.",
    "...SSS...",
  },
  {
    ".SS...SS.",
    "SSSSSSSSS",
    "SSSSSSSSS",
    ".SSFFFSS.",
    ".SSFFFSS.",
    ".SSFFFSS.",
    "SSSSSSSSS",
    "SSSSSSSSS",
    ".SS...SS.",
  },
}
function M.tool(c, k) c:sprite(COG[k // 3 % 2 + 1], 2, 2) end

-- Lines of text under a press.
function M.compact(c, k)
  local phase = k % 20
  local down = phase < 6 and 0 or phase < 12 and phase - 5 or phase < 16 and 6 or 20 - phase
  c:rect(5, 0, 3, down + 1, "O")
  c:rect(1, down + 1, 11, 2, "O")
  c:rect(0, 11, 13, 1, "O")
  local room = 11 - (down + 3)
  for i = 0, 3 do
    local y = 10 - math.floor(i * room / 4)
    if y > down + 2 then c:rect(2, y, ({ 9, 7, 8, 6 })[i + 1], 1, i % 2 == 0 and "W" or "S") end
  end
end

-- To a helper: a paper plane. To another session: a letter.
function M.plane(c, k)
  local x = k % 26 - 7
  local y = 5 - math.floor(math.sin(math.clamp(x / 13, 0, 1) * math.pi) * 4 + 0.5)
  c:sprite({ "WW.....", ".WWWW..", "..OWWWW", ".OOO...", "OO....." }, x, y)
  for i = 1, 3 do c:dot(x - i * 2, y + 3, "O") end
end
function M.letter(c, k)
  local up = math.max(0, k % 24 - 10)
  c:sprite({
    "WWWWWWWWWWW",
    "WOWWWWWWWOW",
    "WWOWWWWWOWW",
    "WWWOWTWOWWW",
    "WWWWOTOWWWW",
    "WWWWWWWWWWW",
    "WWWWWWWWWWW",
  }, 1, 4 - up)
end

-- Claude needs an answer.
function M.waiting(c, k)
  local on = k % 8 < 5
  c:sprite({
    "..RRRRRRRRR..",
    ".RRRRRRRRRRR.",
    ".RRRRRRRRRRR.",
    ".RRRRRRRRRRR.",
    ".RRRRRRRRRRR.",
    ".RRRRRRRRRRR.",
    ".RRRRRRRRRRR.",
    ".RRRRRRRRRRR.",
    "..RRRRRRRRR..",
    "..RR.........",
    ".R...........",
  }, 0, 0)
  c:rect(6, 1, 2, 4, on and "X" or "R")
  c:rect(6, 6, 2, 2, on and "X" or "R")
end

-- A signal that never gets through.
function M.offline(c, k)
  local lit = k // 3 % 5
  local function ink(i) return lit >= i and "W" or "L" end
  c:rect(5, 9, 3, 2, ink(0))
  c:sprite({ "..###..", ".#...#." }, 3, 6, ink(1))
  c:sprite({ "...###...", ".##...##.", "#.......#" }, 2, 3, ink(2))
  c:sprite({ "...#######...", ".##.......##.", "#...........#" }, 0, 0, ink(3))
  if lit == 4 then c:sprite({ "R...R", ".R.R.", "..R..", ".R.R.", "R...R" }, 8, 7) end
end

function M.error(c, k)
  screen(c)
  if k % 10 < 8 then c:sprite({ "R...R", ".R.R.", "..R..", ".R.R.", "R...R" }, 4, 2) end
end

-- Out of usage: a clock.
local HANDS = { { 0, -1 }, { 1, -1 }, { 1, 0 }, { 1, 1 }, { 0, 1 }, { -1, 1 }, { -1, 0 }, { -1, -1 } }
function M.limit(c, k)
  c:sprite({
    "...OOOOO...",
    ".OOFFFFFOO.",
    ".OFFFFFFFO.",
    "OFFFFFFFFFO",
    "OFFFFFFFFFO",
    "OFFFFFFFFFO",
    "OFFFFFFFFFO",
    "OFFFFFFFFFO",
    ".OFFFFFFFO.",
    ".OOFFFFFOO.",
    "...OOOOO...",
  }, 1, 1)
  local long, short = HANDS[k // 4 % 8 + 1], HANDS[k // 32 % 8 + 1]
  for i = 1, 3 do c:dot(6 + long[1] * i, 6 + long[2] * i, "W") end
  for i = 1, 2 do c:dot(6 + short[1] * i, 6 + short[2] * i, "T") end
  c:dot(6, 6, "W")
end

-- Finished: sparks, each a dot that opens into a star and goes out.
local SPARKS = { { 3, 4 }, { 9, 2 }, { 6, 8 }, { 11, 7 }, { 1, 9 }, { 6, 1 }, { 10, 10 }, { 2, 1 } }
function M.done(c, k)
  for i, at in ipairs(SPARKS) do
    local age = (k + i * 5) % 14
    local ink = ({ "T", "S", "B" })[i % 3 + 1]
    if age < 6 then c:dot(at[1], at[2], ink) end
    if age >= 2 and age < 5 then
      for _, d in ipairs({ { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }) do c:dot(at[1] + d[1], at[2] + d[2], ink) end
      if age == 4 then c:dot(at[1], at[2], ".") end
    end
  end
end

-- Zs, one after another.
function M.asleep(c, k)
  local at = k // 4 % 8
  if at >= 1 and at < 6 then c:sprite({ "OOOO", "..O.", ".O..", "OOOO" }, 1, 8 - at // 2) end
  if at >= 3 then c:sprite({ "WWWWW", "...W.", "..W..", ".W...", "WWWWW" }, 7, 3 - at // 3) end
end

-- For the idles in stage.luau.
function M.tea(c, k)
  c:sprite({ "SSSSSSS..", "SSSSSSSSS", "SSSSSSS.S", "SSSSSSSSS", ".SSSSS..." }, 2, 7)
  for i = 0, 1 do
    local y = 5 - (k // 3 + i * 3) % 6
    c:dot(4 + i * 2 + y % 2, y, "O")
  end
end
function M.book(c, k)
  c:sprite({ ".WWWW.WWWW.", "WWWWWWWWWWW", "WOOOWWWOOOW", "WWWWWWWWWWW", "WOOOWWWOOOW", "WWWWWWWWWWW", "SSSSSSSSSSS" }, 1, 5)
  local page = k % 16
  if page < 4 then c:rect(6 + (page < 2 and 2 or -2), 3, 1, 4, "W") end
end

-- ── The desktop's ──────────────────────────────────────────────────────────

function M.music(c, k)
  for i = 0, 2 do
    local age = (k + i * 8) % 24
    local x = ({ 0, 7, 3 })[i + 1] + (age // 3 % 2)
    local y = 9 - age // 2
    local ink = ({ "T", "S", "B" })[i + 1]
    if i == 1 then
      c:sprite({ ".####", ".#..#", "##.##" }, x, y, ink)
    else
      c:sprite({ ".##", ".#.", ".#.", "##." }, x, y, ink)
    end
  end
end

-- A bell, swinging until the event is nearly over.
function M.notice(c, k)
  local swing = k < 30 and ({ -1, 0, 1, 0 })[k // 2 % 4 + 1] or 0
  c:sprite({ "...T...", "..TTT..", ".TTTTT.", ".TTTTT.", ".TTTTT.", "TTTTTTT" }, 3 + swing, 2)
  c:rect(6 - swing, 9, 1, 1, "T")
  if k < 30 and k % 4 < 2 then
    c:sprite({ "#", ".", "#" }, 0, 3, "O")
    c:sprite({ "#", ".", "#" }, 12, 3, "O")
  end
end

local BATTERY = {
  "OOOOOOOOOOO..",
  "O.........O..",
  "O.........OO.",
  "O.........OO.",
  "O.........OO.",
  "O.........O..",
  "OOOOOOOOOOO..",
}
function M.low(c, k)
  c:sprite(BATTERY, 0, 3)
  if k % 8 < 5 then c:rect(2, 5, 1, 3, "R") end
end
function M.charge(c, k)
  c:sprite(BATTERY, 0, 3)
  c:rect(2, 5, math.min(7, 1 + k // 3 % 9), 3, "B")
  c:sprite({ "...##", "..##.", ".####", "..##.", ".##..", ".#..." }, 3, 3, "T")
end

-- A processor, and the heat coming off it.
function M.hot(c, k)
  c:sprite({
    "..O.O.O..",
    ".OOOOOOO.",
    "OOFFFFFOO",
    ".OFRRRFO.",
    "OOFRRRFOO",
    ".OFFFFFO.",
    ".OOOOOOO.",
    "..O.O.O..",
  }, 2, 4)
  for i = 0, 2 do
    local x = 3 + i * 3
    for y = 0, 2 do c:dot(x + (y + k // 2 + i) % 2, y, "R") end
  end
end

-- Boxes coming down into a tray.
function M.download(c, k)
  local y = k % 12
  if y < 8 then c:sprite({ "SSSSS", "SSTSS", "SSSSS" }, 4, y - 2) end
  c:sprite({ "OO.........OO", "OO.........OO", "OOOOOOOOOOOOO" }, 0, 9)
  local stored = k // 12 % 4
  if stored > 0 then c:rect(2, 10 - (stored > 2 and 1 or 0), math.min(9, stored * 4), stored > 2 and 2 or 1, "S") end
end

-- Beside Claude's work: the battery, nearly empty.
function M.smallBattery(c, x, y, k)
  c:sprite({ "OOOOOO.", "O....O.", "O....OO", "O....O.", "OOOOOO." }, x, y + 1)
  if k % 8 < 5 then c:rect(x + 1, y + 2, 1, 3, "R") end
end

-- A command that still runs in the background: its own little terminal, 7 x 6.
M.SMALL_WIDTH, M.SMALL_HEIGHT = 7, 6
function M.background(c, x, y, state, k)
  c:sprite({ "OOOOOOO", "OFFFFFO", "OFFFFFO", "OFFFFFO", "OOOOOOO", ".OOOOO." }, x, y)
  if state == "running" then
    c:dot(x + 1, y + 2, "T")
    if k % 8 < 4 then c:dot(x + 3, y + 2, "W") end
  elseif state == "completed" then
    c:sprite({ "....T", "T..T.", ".TT.." }, x + 1, y + 1)
  else
    c:sprite({ "R.R", ".R.", "R.R" }, x + 2, y + 1)
  end
end

return M
