--!nonstrict
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Just enough of Noctalia to load the scripts outside of it: the ui.* constructors, a clock we turn by
-- hand, settings, state, a file that holds the token and an answer to every request.
local M = {}

local function ctor(kind)
  return function(props, children)
    for _, child in ipairs(children or {}) do assert(type(child) == "table" and child.type, `a {kind} holds something that is no node`) end
    return { type = kind, props = props or {}, children = children or {} }
  end
end
M.ui = {}
for _, kind in ipairs({ "box", "row", "column", "label", "glyph", "image", "progress", "graph" }) do M.ui[kind] = ctor(kind) end

local state, watchers

function M.reset()
  state, watchers = {}, {}
  M.now, M.config, M.files, M.requests, M.logs, M.terminal = 1798851459000, {}, {}, {}, {}, {}
  M.tree, M.tooltip, M.renders, M.vertical, M.hold, M.answer = nil, nil, 0, false, false, { ok = false, status = 0, body = "" }
  M.waiting, M.colors = {}, nil
end

-- The answers Noctalia would hand over later, when M.hold is set.
function M.release()
  local calls = M.waiting
  M.waiting = {}
  for _, call in ipairs(calls) do call() end
end

M.noctalia = {
  nowMs = function() return M.now end,
  getConfig = function(key)
    assert(M.declared[key], "undeclared setting " .. key)
    return M.config[key]
  end,
  getColor = function(role) return M.colors and M.colors[role] or "#7aa2f7" end,
  setUpdateInterval = function(ms) M.interval = ms end,
  pluginDataDir = function() return "/data" end,
  readFile = function(path) return M.files[path] end,
  writeFile = function(path, text) M.files[path] = text return true end,
  fileExists = function(path) return M.files[path] ~= nil end,
  readFileAsync = function(path, done)
    done(M.files[path], M.files[path] == nil and "no such file" or nil)
    return true
  end,
  http = function(request, done)
    table.insert(M.requests, request)
    local answer = M.answer
    if M.hold then table.insert(M.waiting, function() done(answer) end) else done(answer) end
    return true
  end,
  log = function(text) table.insert(M.logs, text) end,
  runInTerminal = function(command) table.insert(M.terminal, command) return true end,
  string = { trim = function(text) return string.match(text, "^%s*(.-)%s*$") end },
  json = { decode = function(body) return type(body) == "table" and body or nil end },
  idle = { watch = function(seconds, f) M.idleAfter, M.onIdle = seconds, f end },
  state = {
    get = function(key) return state[key] end,
    set = function(key, value)
      state[key] = value
      for _, f in ipairs(watchers[key] or {}) do f(value) end
    end,
    watch = function(key, f)
      watchers[key] = watchers[key] or {}
      table.insert(watchers[key], f)
    end,
  },
}

local function render(tree) M.tree, M.renders = tree, M.renders + 1 end
M.barWidget = {
  isVertical = function() return M.vertical end,
  render = render,
  setTooltip = function(rows) M.tooltip = rows end,
}
M.desktopWidget = { render = render }

-- Everything a tree says, in order, and the first node that says `text`.
function M.texts(node, found)
  found = found or {}
  if node.type == "label" then table.insert(found, node.props.text) end
  if node.type == "glyph" then table.insert(found, "<" .. node.props.name .. ">") end
  for _, child in ipairs(node.children) do M.texts(child, found) end
  return found
end

function M.find(node, text)
  if node.props.text == text then return node end
  for _, child in ipairs(node.children) do
    local found = M.find(child, text)
    if found then return found end
  end
  return nil
end

M.reset()
return M
