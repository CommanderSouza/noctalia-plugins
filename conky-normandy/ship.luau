-- SPDX-License-Identifier: GPL-3.0-or-later

-- The ship in a palette colour. Noctalia can't tint an image at this plugin API, so each colour gets
-- a copy of ship.svg in the plugin's data folder. One file per colour, since images are cached by path.
-- (From API 62, `colorize` on ui.image could take over.)
local FILL = 'fill="#f0f0f0"'
local template
local made = {} -- hex -> path, or false once writing it failed

local function tinted(role)
  local hex = noctalia.getColor(role)
  if not hex or not hex:match("^#%x%x%x%x%x%x$") then return nil end
  hex = hex:lower()
  if made[hex] == nil then
    made[hex] = false
    template = template or noctalia.readFile("ship.svg")
    local folder = noctalia.pluginDataDir()
    if template and folder then
      local path = `{folder}/ship-{hex:sub(2)}.svg`
      if noctalia.fileExists(path) or noctalia.writeFile(path, (template:gsub(FILL, `fill="{hex}"`, 1))) then
        made[hex] = path
      end
    end
  end
  return made[hex] or nil
end

return function(role, size, opacity)
  return ui.image({ path = tinted(role) or "ship.svg", width = size, height = size, fit = "contain", opacity = opacity or 1 })
end
