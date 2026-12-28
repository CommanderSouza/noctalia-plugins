--!nonstrict
-- Just enough of Noctalia to load the entry scripts outside of it: the ui.* constructors, a clock
-- we turn by hand, settings, state and a stream that never runs anything.
local M = { now = 1000000, config = {}, animations = true, vertical = false, renders = 0, logs = {}, commands = {} }

local function ctor(kind)
  return function(props, children) return { type = kind, props = props or {}, children = children or {} } end
end
M.ui = { box = ctor("box"), row = ctor("row"), column = ctor("column"), label = ctor("label") }

local state, watchers = {}, {}
local function encode(v)
  if type(v) ~= "table" then return tostring(v) end
  local out = {}
  for k, x in pairs(v) do out[#out + 1] = tostring(k) .. "=" .. encode(x) end
  table.sort(out)
  return "{" .. table.concat(out, ",") .. "}"
end

M.noctalia = {
  nowMs = function() return M.now end,
  getConfig = function(key)
    assert(M.declared == nil or M.declared[key], "undeclared setting " .. key)
    return M.config[key]
  end,
  getSetting = function(path)
    assert(path == "shell.animation.enabled", path)
    return M.animations
  end,
  setUpdateInterval = function(ms) M.interval = ms end,
  tr = function(key, subst)
    assert(M.words[key], "no text for " .. key)
    return (string.gsub(M.words[key], "{(%w+)}", subst or {}))
  end,
  log = function(text) M.logs[#M.logs + 1] = text end,
  notifyError = function(_, text) M.logs[#M.logs + 1] = text end,
  commandExists = function() return M.python ~= false end,
  pluginDir = function() return "/plugins/it's here" end,
  expandPath = function(path) return (string.gsub(path, "^~", "/home/me")) end,
  togglePanel = function(id) M.panel = id end,
  runStream = function(command, onLine)
    M.commands[#M.commands + 1], M.onLine = command, onLine
    return true
  end,
  mediaPlayer = function() return M.player end,
  systemStats = function() return M.stats end,
  runAsync = function(argv, done)
    M.ran[#M.ran + 1] = table.concat(argv, " ")
    if done then done({ exitCode = 0, stdout = M.answer or "", stderr = "" }) end
    return true
  end,
  string = { trim = function(text) return string.match(text, "^%s*(.-)%s*$") end },
  idle = { watch = function(seconds, f) M.idleAfter, M.onIdle = seconds, f end },
  json = { encode = encode, decode = function(text) return M.json and M.json[text] end },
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
  setVisible = function(on) M.visible = on end,
  setTooltip = function(rows) M.tooltip = rows end,
}
M.desktopWidget = { render = render }

function M.reset()
  state, watchers = {}, {}
  M.renders, M.tree, M.tooltip, M.panel, M.visible = 0, nil, nil, nil, nil
  M.logs, M.commands, M.config, M.animations, M.python = {}, {}, {}, true, nil
  M.player, M.stats, M.answer, M.ran, M.idleAfter, M.onIdle = nil, nil, nil, {}, nil, nil
end

return M
