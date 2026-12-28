--!nonstrict
-- Settings every entry shares, read in one place.
local M = {}

-- "auto" holds still while Noctalia's own animations are off.
local function still()
  local motion = noctalia.getConfig("motion")
  if motion == "always" then return false end
  if motion == "still" then return true end
  return noctalia.getSetting("shell.animation.enabled") == false
end

function M.options()
  return {
    maxOwlets = math.clamp(tonumber(noctalia.getConfig("max_owlets")) or 5, 0, 5),
    sleepMs = math.max(0, tonumber(noctalia.getConfig("sleep_minutes")) or 5) * 60000,
    idles = noctalia.getConfig("idles") ~= false,
    still = still(),
    desktop = noctalia.getConfig("desktop") ~= false,
  }
end

return M
