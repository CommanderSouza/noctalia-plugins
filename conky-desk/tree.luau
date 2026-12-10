-- SPDX-License-Identifier: GPL-3.0-or-later

local tree = {}
local STEM = "primary/0.45"
local INDENT = 26
local TWIG = 8

local function outward(side, content, connector)
  if side == "right" then return { content, connector } end
  return { connector, content }
end

local function stroke(width, height)
  return ui.box({ width = width, height = height, fill = STEM })
end

function tree.branch(side, width, title, rows)
  local alignment = side == "right" and "end" or "start"
  local leaves = {}
  for _, row in ipairs(rows) do
    table.insert(leaves, ui.row({ width = width + TWIG, align = "center", justify = alignment },
      outward(side, row, stroke(TWIG, 1))))
  end

  local heading = ui.row({ width = width + INDENT, height = 20, align = "center", justify = alignment },
    outward(side, title, stroke(INDENT - 3, 1)))
  if #leaves == 0 then return heading end

  local body = ui.row({ align = "stretch" }, outward(side,
    ui.column({ width = width + TWIG, gap = 2, align = alignment }, leaves), stroke(1, nil)))
  return ui.column({ width = width + INDENT }, {
    heading,
    ui.row({ width = width + INDENT, justify = side == "right" and "start" or "end" }, { body }),
  })
end

function tree.root(side, width, branches)
  return ui.row({ align = "stretch" }, outward(side,
    ui.column({ width = width + INDENT, gap = 7 }, branches), stroke(1, nil)))
end

return tree
