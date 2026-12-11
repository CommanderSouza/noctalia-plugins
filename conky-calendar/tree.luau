-- Generated from conky-desk/tree.luau; run tools/sync-conky-shared.py.
-- SPDX-License-Identifier: GPL-3.0-or-later

local tree = {}
local STEM = "primary/0.55"
local STEP = 14
local ROW_HEIGHT = 20
local BRANCH_GAP = 7
local BAR_LINK = math.clamp(noctalia.getConfig("bar_link") or 0, 0, 80)

local function outward(side, content, connector)
  if side == "right" then return { content, connector } end
  return { connector, content }
end

local function stroke(width, height, visible)
  return ui.box({ width = width, height = height, fill = visible and STEM or nil })
end

local function horizontal(width, height, anchor)
  return ui.column({ width = width, height = height, align = "stretch" }, {
    ui.box({ height = anchor }),
    stroke(width, 1, true),
  })
end

function tree.field(content, width)
  -- Reserve a fixed label column, then draw across its unused space to the tree.
  -- Start the odd-height band at y=1 so its line lands on the rail's integer y=10 joint.
  return ui.column({ width = width, height = ROW_HEIGHT }, {
    ui.box({ height = 1 }),
    ui.row({ width = width, height = ROW_HEIGHT - 1, gap = 3, align = "center" }, {
      content, ui.box({ width = 1, height = 1, flexGrow = 1, fill = STEM }),
    }),
  })
end

function tree.branch(title, rows)
  return { heading = title, children = rows }
end

function tree.leaf(content, height, anchor)
  return { content = content, leafHeight = height, anchor = anchor }
end

local function gapBefore(node, index, sectionGap)
  return index > 1 and node.heading and sectionGap or 0
end

local function heightOf(node)
  if not node.heading then return node.leafHeight or ROW_HEIGHT end
  local height = ROW_HEIGHT
  for index, child in ipairs(node.children) do height += heightOf(child) + gapBefore(child, index, BRANCH_GAP) end
  return height
end

local function rail(side, indent, height, anchor, connectsAbove, hasNext)
  local edge = side == "right" and "end" or "start"
  return ui.column({ width = indent, height = height, align = edge }, {
    stroke(1, anchor, connectsAbove),
    stroke(indent, 1, true),
    -- No tail below the last sibling's joint, even when its content is another subtree.
    stroke(1, height - anchor - 1, hasNext),
  })
end

local function caption(side, width, content, height, anchor, hasChildren, capIndent)
  local edge = side == "right" and "end" or "start"
  local starter = ui.column({ width = 1, height = height }, {
    stroke(1, anchor, false), stroke(1, height - anchor, hasChildren),
  })
  if capIndent then
    content = ui.row({ height = height, gap = 6, align = "center" },
      outward(side, content, horizontal(capIndent, height, anchor)))
  end
  return ui.row({ width = width, height = height, gap = capIndent and 0 or 5, align = "center", justify = edge },
    outward(side, content, starter))
end

local function renderList(side, width, nodes, attached, indent, sectionGap)
  local items = {}
  local edge = side == "right" and "end" or "start"
  for index, node in ipairs(nodes) do
    local available = width - indent
    local height = heightOf(node)
    local anchor = node.anchor or math.floor((node.heading and ROW_HEIGHT or height) / 2)
    local gap = gapBefore(node, index, sectionGap)
    local content
    if node.heading then
      local hasChildren = #node.children > 0
      local rows = { caption(side, available, node.heading, ROW_HEIGHT, anchor, hasChildren) }
      if hasChildren then table.insert(rows, renderList(side, available, node.children, true, indent, BRANCH_GAP)) end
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
      outward(side, content, rail(side, indent, height, anchor, attached or index > 1, index < #nodes))))
  end
  return ui.column({ width = width, align = edge }, items)
end

function tree.width(contentWidth, indent)
  return contentWidth + (indent or STEP) * 3 + BAR_LINK
end

function tree.root(side, width, branches, cap, spacing)
  local indent = spacing and spacing.indent or STEP
  local sectionGap = spacing and spacing.sectionGap or BRANCH_GAP
  local available = tree.width(width, indent) - BAR_LINK
  local body = renderList(side, available, branches, cap ~= nil, indent, sectionGap)
  if cap then
    body = ui.column({ width = available }, {
      caption(side, available, cap, 40, 20, true, indent),
      body,
    })
  end
  if BAR_LINK == 0 then return body end
  local leader = cap and horizontal(BAR_LINK, 40, 20) or horizontal(BAR_LINK, ROW_HEIGHT, ROW_HEIGHT / 2)
  return ui.row({ width = available + BAR_LINK, align = "start" }, outward(side, body, leader))
end

return tree
