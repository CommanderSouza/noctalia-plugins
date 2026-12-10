-- SPDX-License-Identifier: GPL-3.0-or-later

local tree = {}
local STEM = "primary/0.55"
local STEP = 14
local ROW_HEIGHT = 20
local BRANCH_GAP = 7

local function outward(side, content, connector)
  if side == "right" then return { content, connector } end
  return { connector, content }
end

local function stroke(width, height, visible)
  return ui.box({ width = width, height = height, fill = visible and STEM or nil })
end

function tree.branch(title, rows)
  return { heading = title, children = rows }
end

function tree.leaf(content, height, anchor)
  return { content = content, leafHeight = height, anchor = anchor }
end

local function gapBefore(node, index)
  return index > 1 and node.heading and BRANCH_GAP or 0
end

local function heightOf(node)
  if not node.heading then return node.leafHeight or ROW_HEIGHT end
  local height = ROW_HEIGHT
  for index, child in ipairs(node.children) do height += heightOf(child) + gapBefore(child, index) end
  return height
end

local function rail(side, height, anchor, connectsAbove, hasNext)
  local edge = side == "right" and "end" or "start"
  return ui.column({ width = STEP, height = height, align = edge }, {
    stroke(1, anchor, connectsAbove),
    stroke(STEP, 1, true),
    -- No tail below the last sibling's joint, even when its content is another subtree.
    stroke(1, height - anchor - 1, hasNext),
  })
end

local function caption(side, width, content, height, anchor, hasChildren, cap)
  local edge = side == "right" and "end" or "start"
  local starter = ui.column({ width = 1, height = height }, {
    stroke(1, anchor, false), stroke(1, height - anchor, hasChildren),
  })
  if cap then
    content = ui.row({ gap = 6, align = "center" }, outward(side, content, stroke(14, 1, true)))
  end
  return ui.row({ width = width, height = height, gap = cap and 0 or 5, align = "center", justify = edge },
    outward(side, content, starter))
end

local function renderList(side, width, nodes, attached)
  local items = {}
  local edge = side == "right" and "end" or "start"
  for index, node in ipairs(nodes) do
    local available = width - STEP
    local height = heightOf(node)
    local anchor = node.anchor or math.floor((node.heading and ROW_HEIGHT or height) / 2)
    local gap = gapBefore(node, index)
    local content
    if node.heading then
      local hasChildren = #node.children > 0
      local rows = { caption(side, available, node.heading, ROW_HEIGHT, anchor, hasChildren, false) }
      if hasChildren then table.insert(rows, renderList(side, available, node.children, true)) end
      content = ui.column({ width = available, height = height, align = edge }, rows)
    else
      content = ui.row({ width = available, height = height, align = "center", justify = edge }, { node.content or node })
    end
    if gap > 0 then
      content = ui.column({ width = available, height = height + gap }, {
        ui.box({ height = gap }), content,
      })
      height += gap
      anchor += gap
    end
    table.insert(items, ui.row({ width = width, height = height },
      outward(side, content, rail(side, height, anchor, attached or index > 1, index < #nodes))))
  end
  return ui.column({ width = width, align = edge }, items)
end

function tree.width(contentWidth)
  return contentWidth + STEP * 3
end

function tree.root(side, width, branches, cap)
  local available = tree.width(width)
  local list = renderList(side, available, branches, cap ~= nil)
  if not cap then return list end
  return ui.column({ width = available }, {
    caption(side, available, cap, 40, 20, true, true),
    list,
  })
end

return tree
