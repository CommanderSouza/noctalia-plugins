--!nonstrict
-- A small grid of pixels, and the ui.* tree that shows it. Noctalia has no canvas control, and an
-- image can't follow the theme, so each run of equal pixels becomes one ui.box filled with a theme role.
local M = {}
M.__index = M

-- One letter per colour in the sprites. "." and " " are see-through.
local INK = {
  B = "primary", -- the owl
  E = "on_primary", -- its eyes: always stands out against primary, in light and dark themes
  S = "secondary",
  T = "tertiary",
  R = "error",
  X = "on_error",
  W = "on_surface",
  O = "on_surface_variant",
  L = "outline_variant",
  F = "surface_container_highest", -- the inside of a screen
}
local CLEAR = "#00000000"

function M.new(width, height)
  local rows = {}
  for y = 1, height do rows[y] = table.create(width, ".") end
  return setmetatable({ width = width, height = height, rows = rows }, M)
end

-- Every position below counts from 0, and anything outside the canvas is cut off.
function M:dot(x, y, ink)
  local row = self.rows[y + 1]
  if row and x >= 0 and x < self.width then row[x + 1] = ink end
end

function M:rect(x, y, width, height, ink)
  for j = y, y + height - 1 do
    for i = x, x + width - 1 do self:dot(i, j, ink) end
  end
end

-- `ink`, when given, paints the whole sprite in one colour.
function M:sprite(lines, x, y, ink)
  for j, line in ipairs(lines) do
    for i = 1, #line do
      local c = string.sub(line, i, i)
      if c ~= "." and c ~= " " then self:dot(x + i - 1, y + j - 1, ink or c) end
    end
  end
end

function M:paste(other, x, y)
  for j, row in ipairs(other.rows) do
    for i, c in ipairs(row) do
      if c ~= "." then self:dot(x + i - 1, y + j - 1, c) end
    end
  end
end

-- The whole picture as text: equal keys look the same, so a repeat needs no render.
function M:key()
  local out = {}
  for y, row in ipairs(self.rows) do out[y] = table.concat(row) end
  return table.concat(out, "\n")
end

-- Column of rows of boxes, `cell` logical px per pixel. Equal rows below each other share one row
-- of taller boxes, which keeps the tree small.
function M:tree(cell, props)
  local lines = {}
  local y = 1
  while y <= self.height do
    local text = table.concat(self.rows[y])
    local tall = 1
    while y + tall <= self.height and table.concat(self.rows[y + tall]) == text do tall += 1 end
    local boxes = {}
    local x = 1
    while x <= self.width do
      local ink = string.sub(text, x, x)
      local wide = 1
      while string.sub(text, x + wide, x + wide) == ink do wide += 1 end
      if ink ~= "." or x + wide <= self.width or #boxes == 0 then -- nothing to draw after the last pixel
        boxes[#boxes + 1] = ui.box({ width = wide * cell, height = tall * cell, radius = 0, fill = INK[ink] or CLEAR })
      end
      x += wide
    end
    lines[#lines + 1] = ui.row({ gap = 0, align = "start" }, boxes)
    y += tall
  end
  local root = { gap = 0, align = "start", minWidth = self.width * cell, minHeight = self.height * cell }
  for k, v in pairs(props or {}) do root[k] = v end
  return ui.column(root, lines)
end

return M
