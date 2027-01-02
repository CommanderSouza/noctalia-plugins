-- SPDX-License-Identifier: GPL-3.0-or-later

-- Asks normandy how it is doing and shares the answer with the widgets as "status":
--   state  "waiting"       nothing asked yet
--          "setup"         no token, or an address the token must not be sent to (see `problem`)
--          "denied"        normandy doesn't know the token
--          "here"          it answered; `house` is the answer
--          "restarting"    its web service is starting again, as during a change
--          "away"          no answer: off, or this computer is away from home
--          "strange"       an answer that isn't how the house is
--   house  the last good answer, kept through every state after it
--   at     when that came, in this computer's milliseconds
-- Nothing is ever sent but the request itself, and the token goes nowhere else: not to the log,
-- not into the shared status.

local IDLE_AFTER = 300 -- seconds without input
local IDLE_MS = 60000
local STUCK_MS = 45000 -- Noctalia gives a request up after 30 seconds

local intervalMs, address, tokenFile
local token
local status = { state = "waiting" }
local misses = 0
local generation = 0
local pendingSince
local idle = false

local function readSettings()
  intervalMs = math.clamp(tonumber(noctalia.getConfig("interval")) or 10, 5, 300) * 1000
  address = noctalia.string.trim(noctalia.getConfig("address") or "")
  tokenFile = noctalia.string.trim(noctalia.getConfig("token_file") or "")
  token = nil
end

local function pace()
  noctalia.setUpdateInterval(idle and math.max(intervalMs, IDLE_MS) or intervalMs)
end

local function publish(state, problem)
  status = { state = state, problem = problem, house = status.house, at = status.at }
  noctalia.state.set("status", status)
end

-- https, where the certificate says who is asking for the token, or this very computer.
local function safe(url)
  return url:match("^https://[^/@]+/") ~= nil
    or url:match("^http://127%.0%.0%.1[:/]") ~= nil
    or url:match("^http://localhost[:/]") ~= nil
end

local function answered(response)
  local house = response.status == 200 and noctalia.json.decode(response.body) or nil
  if type(house) == "table" and type(house.running) == "number" and type(house.wanted) == "number" then
    misses = 0
    status = { house = house, at = noctalia.nowMs() }
    publish("here")
  elseif response.status == 401 or response.status == 403 then
    token = nil -- a new one may be in the file by the next look
    publish("denied")
  elseif response.status == 502 or response.status == 503 then
    publish("restarting")
  elseif response.ok and response.status ~= 0 then
    publish("strange", `HTTP {response.status}`)
  else
    misses += 1
    -- One lost answer says nothing yet, unless there never was one.
    if misses > 1 or not status.house then publish("away") end
  end
end

local function ask(mine)
  local started = noctalia.http({
    url = address,
    headers = { "Accept: application/json", "Authorization: Bearer " .. token },
  }, function(response)
    if mine ~= generation then return end
    pendingSince = nil
    answered(response)
  end)
  if not started then
    pendingSince = nil
    publish("away")
  end
end

local function look()
  local now = noctalia.nowMs()
  if pendingSince and now - pendingSince < STUCK_MS then return end
  generation += 1
  local mine = generation
  if not safe(address) then return publish("setup", "address") end
  if token then
    pendingSince = now
    return ask(mine)
  end
  if tokenFile == "" then return publish("setup", "token") end
  pendingSince = now
  local started = noctalia.readFileAsync(tokenFile, function(text)
    if mine ~= generation then return end
    pendingSince = nil
    token = text and text:match("^%s*([%w_%-%.]+)%s*$")
    if not token then return publish("setup", "token") end
    pendingSince = noctalia.nowMs()
    ask(mine)
  end)
  if not started then pendingSince = nil end
end

-- For a look right now, whatever is still on its way.
local function lookAgain()
  pendingSince = nil
  look()
end

function update() look() end

function onResume()
  misses = 0
  lookAgain()
end

function onConfigChanged()
  readSettings()
  pace()
  status = { state = "waiting" }
  misses = 0
  publish("waiting")
  lookAgain()
end

-- noctalia msg plugin ricardo/conky-normandy:poller all refresh
function onIpc(event)
  if event == "refresh" then lookAgain() end
end

noctalia.state.watch("refresh", lookAgain)
noctalia.idle.watch(IDLE_AFTER, function(now)
  idle = now
  pace()
  if not idle then lookAgain() end
end)

readSettings()
pace()
publish("waiting")
look()
