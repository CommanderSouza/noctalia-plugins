--!nonstrict
local Stage = require("./lib/stage.luau")
local Words = require("./lib/words.luau")
local options = require("./lib/options.luau").options()

local CELL = math.clamp(tonumber(noctalia.getConfig("pixel_size")) or 6, 2, 16)
local CAPTION = noctalia.getConfig("caption") ~= false
-- Room for the owl and one prop, so that the widget keeps its place while props come and go.
local WIDTH = 27 * CELL
-- Noctalia centres the widget on its place. An odd width or height would put every pixel between
-- two of the screen's, with a seam around each, so both are kept even, whatever the labels measure.
local function even(length) return math.ceil(length / 2) * 2 end

options.vertical, options.owlOnly = false, false
local stage = Stage.new(options)
local pet, desk, shownKey, interval = Stage.NOBODY, nil, nil, nil

local function paint()
  local canvas, wait = stage:frame(noctalia.nowMs())
  local caption = CAPTION and Words.act(stage.acting, pet, desk) or ""
  local project = CAPTION and pet.project or ""
  local key = `{canvas:key()}\n{caption}\n{project}`
  if key ~= shownKey then
    shownKey = key
    local children = { canvas:tree(CELL, { onClick = "wave" }) }
    if CAPTION then
      children[2] = ui.label({ text = caption, fontSize = 13, fontWeight = "bold", color = "on_surface" })
      if project ~= "" then children[3] = ui.label({ text = project, fontSize = 11, color = "on_surface_variant" }) end
    end
    local size = { gap = 4, align = "start", minWidth = even(math.max(WIDTH, canvas.width * CELL)) }
    size.height = even(canvas.height * CELL + 22 * (#children - 1))
    desktopWidget.render(ui.column(size, children))
  end
  if wait ~= interval then
    interval = wait
    noctalia.setUpdateInterval(wait)
  end
end

local function take(newPet, newDesk)
  pet, desk = newPet or Stage.NOBODY, options.desktop and newDesk or nil
  stage:set(pet, desk)
  paint()
end

function update() paint() end

function wave()
  stage:wave(noctalia.nowMs())
  paint()
end

noctalia.state.watch("pet", function(new) take(new, desk) end)
noctalia.state.watch("desk", function(new) take(pet, new) end)
take(noctalia.state.get("pet"), noctalia.state.get("desk"))
