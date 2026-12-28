--!nonstrict
-- Run by tests/run.py. Loads the entry scripts themselves against host.luau.
local host = require("./host.luau")
local loadBar = require("../bar.luau")
local loadDesktop = require("../desktop.luau")
local loadService = require("../service.luau")
host.words = require("./words.luau")

local passed = 0
local function check(name, f)
  host.reset()
  local ok, err = pcall(f)
  if not ok then error(name .. ": " .. tostring(err), 0) end
  passed += 1
end
local function same(got, want, what) assert(got == want, `{what or "got"} {tostring(got)}, want {tostring(want)}`) end
local function pet(act, extra)
  local p = { act = act, since = host.now, project = "demo", agents = {}, commands = {}, resets = "", counts = { busy = 1, waiting = 0, idle = 0 } }
  for k, v in pairs(extra or {}) do p[k] = v end
  return p
end
local function tick(entry, ms)
  host.now += ms
  entry.update()
end

check("bar: follows the state, and only renders what changed", function()
  local bar = loadBar()
  same(host.tooltip[1][2], "No session")
  host.noctalia.state.set("pet", pet("edit"))
  same(host.tooltip[1][1], "demo")
  same(host.tooltip[1][2], "Editing a file")
  same(host.interval, 250)
  host.noctalia.state.set("pet", pet("waiting"))
  same(host.interval, 125, "for what wants to be noticed")
  host.noctalia.state.set("pet", pet("edit"))
  same(host.tree.props.minWidth, 27 * 2)
  same(host.tree.props.minHeight, 13 * 2)
  host.noctalia.state.set("pet", pet("idle"))
  local before = host.renders
  for _ = 1, 8 do tick(bar, 250) end
  same(host.renders, before, "renders while she only stands there")
  same(host.interval, 250)
end)

check("bar: tooltip counts helpers, commands and other sessions", function()
  loadBar()
  host.noctalia.state.set("pet", pet("limit", {
    resets = "3:45pm",
    agents = { { id = "a", state = "running" }, { id = "b", state = "failed" } },
    commands = { "running" },
    counts = { busy = 1, waiting = 2, idle = 0 },
  }))
  same(host.tooltip[1][2], "Out of usage until 3:45pm")
  local got = {}
  for i = 2, #host.tooltip do got[#got + 1] = table.concat(host.tooltip[i], "=") end
  same(table.concat(got, ","), "Subagents running=1,Background commands=1,Sessions working=1,Sessions waiting for you=2")
end)

check("bar: vertical, clicks, and hiding", function()
  host.vertical = true
  host.config = { hide_without_session = true, right_click_panel = "a/b:c", pixel_size = 1 }
  local bar = loadBar()
  host.vertical = false -- as inside a watch callback
  same(host.visible, false)
  host.noctalia.state.set("pet", pet("command"))
  same(host.visible, true)
  same(host.tree.props.minWidth, 14)
  local before = host.renders
  bar.onClick()
  assert(host.renders > before)
  bar.onRightClick()
  same(host.panel, "a/b:c")
end)

check("bar: a preview over IPC stays until it is taken back", function()
  local bar = loadBar()
  bar.onIpc("show", "web")
  same(host.tooltip[1][2], "Browsing the web")
  host.noctalia.state.set("pet", pet("edit"))
  same(host.tooltip[1][2], "Browsing the web")
  bar.onIpc("show")
  same(host.tooltip[1][2], "Editing a file")
  bar.onIpc("wave")
end)

check("holds still with Noctalia's animations off, unless told otherwise", function()
  host.animations = false
  host.config = { motion = "auto" }
  local bar = loadBar()
  host.noctalia.state.set("pet", pet("web"))
  local before = host.renders
  for _ = 1, 20 do tick(bar, 1000) end
  same(host.renders, before)
  host.config = { motion = "always" }
  bar = loadBar()
  before = host.renders
  for _ = 1, 20 do tick(bar, 125) end
  assert(host.renders > before)
end)

check("desktop: caption, project and a click on her", function()
  local desktop = loadDesktop()
  host.noctalia.state.set("desk", { steady = "", level = "", percent = 0, away = false })
  same(host.tree.children[2].props.text, "No session")
  host.noctalia.state.set("pet", pet("read"))
  same(host.tree.children[1].props.onClick, "wave")
  same(host.tree.children[2].props.text, "Reading or searching")
  same(host.tree.children[3].props.text, "demo")
  for size = 2, 7 do -- an odd size would put her between the screen's pixels
    host.config = { pixel_size = size }
    loadDesktop()
    same(host.tree.props.minWidth % 2, 0, "odd width")
    same(host.tree.props.height % 2, 0, "odd height")
  end
  desktop.wave()
  host.config = { caption = false }
  loadDesktop()
  same(#host.tree.children, 1)
end)

check("service: quotes paths, passes the state on, and starts again after silence", function()
  host.config = { desktop = false, config_dirs = { "~/.claude-work", "" } }
  local service = loadService()
  same(host.commands[1], [[exec python3 '/plugins/it'\''s here/watch.py' '/home/me/.claude-work']])
  host.json = { good = pet("web"), bad = 5 }
  host.onLine("bad")
  host.onLine("not json")
  same(host.noctalia.state.get("pet"), nil)
  host.onLine("good")
  same(host.noctalia.state.get("pet").act, "web")
  tick(service, 3600000) -- a suspend: watch.py slept too, and is still there
  for _ = 1, 5 do tick(service, 10000) end
  same(#host.commands, 1)
  tick(service, 10000)
  same(#host.commands, 2)
  same(host.noctalia.state.get("pet").act, "none")
end)

check("service: without python3 it says so once", function()
  host.python = false
  local service = loadService()
  for _ = 1, 31 do tick(service, 2000) end
  same(#host.commands, 0)
  same(#host.logs, 2) -- one notification, one line in the log
end)

check("service: asks for what is turned on, and passes on no more than that", function()
  host.config = { sleep_minutes = 3 }
  local service = loadService()
  assert(string.find(host.commands[1], "watch.py' --battery --notices", 1, true), host.commands[1])
  same(host.idleAfter, 180)
  host.player = { status = "Playing", title = "PRIVATE", artists = { "PRIVATE" } }
  tick(service, 2000)
  same(host.noctalia.state.get("desk").steady, "music")
  host.player.status = "Paused"
  tick(service, 2000)
  same(host.noctalia.state.get("desk").steady, "")
  host.onIdle(true)
  same(host.noctalia.state.get("desk").away, true)
  host.onIdle(false)
  same(host.noctalia.state.get("desk").event.scene, "back")
  host.json = { flat = pet("idle", { battery = { percent = 7, state = "discharging" }, notices = 0 }) }
  host.onLine("flat")
  same(host.noctalia.state.get("desk").level, "critical")
  same(host.noctalia.state.get("pet").battery, nil)
  assert(not string.find(host.noctalia.json.encode({ host.noctalia.state.get("desk"), host.noctalia.state.get("pet") }), "PRIVATE"))

  host.reset()
  host.config = { desktop_music = false, desktop_notices = false, desktop_battery = false, desktop_load = false }
  service = loadService()
  host.player = { status = "Playing" }
  tick(service, 2000)
  same(host.noctalia.state.get("desk").steady, "")
  assert(string.sub(host.commands[1], -10) == "/watch.py'", host.commands[1])
end)

check("service: a notification stirs her, but not in do not disturb", function()
  local service = loadService()
  host.json = { [0] = pet("idle", { notices = 0 }) }
  local function count(n)
    host.json.n = pet("idle", { notices = n })
    host.onLine("n")
    local d = host.noctalia.state.get("desk")
    return d.event and d.event.scene
  end
  same(count(0), nil)
  host.answer = "on\n"
  same(count(1), nil)
  host.answer = "off\n"
  same(count(2), "notice")
  same(#host.ran, 2)
  same(count(2), "notice")
  same(#host.ran, 2, "questions about do not disturb")
  tick(service, 6000)
  same(count(2), nil, "after six seconds")
end)

check("bar: the desktop shows in the tooltip, below Claude Code", function()
  loadBar()
  host.noctalia.state.set("pet", pet("idle"))
  host.noctalia.state.set("desk", { steady = "music", level = "", percent = 0, away = false })
  same(host.tooltip[1][2], "Waiting for you")
  same(host.tooltip[2][2], "Something is playing")
  host.noctalia.state.set("pet", pet("edit"))
  same(#host.tooltip, 1)
  host.noctalia.state.set("desk", { steady = "low", level = "critical", percent = 8, away = false })
  same(host.tooltip[1][2], "Editing a file")
  same(host.tooltip[2][2], "Battery low, 8%")
end)

check("desktop reactions off: the widgets pay no attention", function()
  host.config = { desktop = false }
  loadBar()
  host.noctalia.state.set("pet", pet("idle"))
  host.noctalia.state.set("desk", { steady = "music", level = "critical", percent = 5, away = false })
  same(#host.tooltip, 1)
  same(host.tree.props.minWidth, 26)
end)

print(`entries: {passed} passed`)
