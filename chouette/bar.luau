--!nonstrict
local Stage = require("./lib/stage.luau")
local Words = require("./lib/words.luau")
local options = require("./lib/options.luau").options()

-- Read once at load: inside state.watch callbacks barWidget.isVertical() is always false.
options.vertical = barWidget.isVertical()
options.owlOnly = noctalia.getConfig("scene") == "owl"
local CELL = math.clamp(tonumber(noctalia.getConfig("pixel_size")) or 2, 1, 4)
-- Noctalia's box shader dims the edges of boxes that start on an odd pixel both ways. Across the
-- default 34 px bar, and a 40 px vertical one, she would; one more pixel of room avoids it.
local ROOM = options.vertical and { minWidth = 14 * CELL } or { minHeight = 13 * CELL }
local HIDE = noctalia.getConfig("hide_without_session") == true

local stage = Stage.new(options)
local pet, desk = Stage.NOBODY, nil
local shownKey, shownWords, interval, visible

local function paint()
  local canvas, wait = stage:frame(noctalia.nowMs())
  local key = canvas:key()
  if key ~= shownKey then -- most looks change nothing, and then nothing is sent to the shell
    shownKey = key
    barWidget.render(canvas:tree(CELL, ROOM))
  end
  local rows = Words.rows(stage.acting, pet, desk)
  local words = noctalia.json.encode(rows)
  if words ~= shownWords then
    shownWords = words
    barWidget.setTooltip(rows)
  end
  if wait ~= interval then
    interval = wait
    noctalia.setUpdateInterval(wait)
  end
end

local function take(newPet, newDesk)
  pet, desk = newPet or Stage.NOBODY, options.desktop and newDesk or nil
  stage:set(pet, desk)
  local show = not (HIDE and pet.act == "none")
  if show ~= visible then
    visible = show
    barWidget.setVisible(show)
  end
  paint()
end

function update() paint() end

function onClick()
  stage:wave(noctalia.nowMs())
  paint()
end

function onRightClick()
  local panel = noctalia.getConfig("right_click_panel") or ""
  if panel ~= "" then noctalia.togglePanel(panel) end
end

-- For a keybind, and to look at a scene without waiting for Claude:
--   noctalia msg plugin ricardo/chouette:bar all wave
--   noctalia msg plugin ricardo/chouette:bar all show edit
--   noctalia msg plugin ricardo/chouette:bar all show        (back to what Claude does)
local showing = false
function onIpc(event, payload)
  if event == "wave" then
    onClick()
  elseif event == "show" then
    showing = (payload or "") ~= ""
    if showing then
      take(Stage.sample(payload, noctalia.nowMs()))
    else
      take(noctalia.state.get("pet"), noctalia.state.get("desk"))
    end
  end
end

noctalia.state.watch("pet", function(new) if not showing then take(new, desk) end end)
noctalia.state.watch("desk", function(new) if not showing then take(pet, new) end end)
take(noctalia.state.get("pet"), noctalia.state.get("desk"))
