--!nonstrict
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Run by run.py. Loads the entry scripts themselves against host.luau.
local host = require("./host.luau")
local given = require("./given.luau")
local loadService = require("../service.luau")
local loadDesktop = require("../desktop.luau")
local loadBar = require("../bar.luau")
host.declared = given.declared

local ADDRESS = "https://panel.normandy.internal/api/widget"
local TOKEN = "nw_secret"
local passed = 0

local function check(name, f)
  host.reset()
  host.config = { address = ADDRESS, token_file = "/token", command = "ssh -t house normandy" }
  host.files["/token"] = TOKEN .. "\n"
  host.files["ship.svg"] = '<svg><path fill="#f0f0f0" d=""/></svg>'
  local ok, err = pcall(f)
  if not ok then error(name .. ": " .. tostring(err), 0) end
  passed += 1
end
local function same(got, want, what) assert(got == want, `{what or "got"}: {tostring(got)}, want {tostring(want)}`) end
local function status() return host.noctalia.state.get("status") end
local function says(text, node)
  assert(host.find(node or host.tree, text), `"{text}" is missing from: {table.concat(host.texts(host.tree), " | ")}`)
end
local function silent(text) assert(not host.find(host.tree, text), `"{text}" should not be there`) end
local function ok(house) return { ok = true, status = 200, body = house } end

-- The demo's house with its troubles taken away.
local function calm()
  local house = given.sample()
  house.level, house.lines, house.running, house.proposals = "good", {}, 14, 0
  house.change = { title = "Update the system", stage = "kept", started = house.now - 9000, packages = 4 }
  house.disks[1].state = "good"
  return house
end
local function tell(house, state)
  host.noctalia.state.set("status", { state = state or "here", house = house, at = host.now })
end
local function row(name, value)
  for _, item in ipairs(host.tooltip) do
    if item.key == name then return same(item.value, value, name) end
  end
  error(`no "{name}" in the tooltip`)
end

-- service

check("service: asks with the token and shares the answer", function()
  host.answer = ok(calm())
  loadService()
  same(#host.requests, 1)
  same(host.requests[1].url, ADDRESS)
  same(host.requests[1].headers[2], "Authorization: Bearer " .. TOKEN)
  same(host.requests[1].allow_insecure_tls, nil, "certificates are always checked")
  same(host.requests[1].follow_redirects, nil, "the token follows no redirect")
  same(status().state, "here")
  same(status().house.running, 14)
  same(host.interval, 10000)
end)

check("service: the token is in no log and not in what it shares", function()
  local function holds(value)
    if type(value) ~= "table" then return tostring(value):find(TOKEN, 1, true) ~= nil end
    for k, v in pairs(value) do if holds(k) or holds(v) then return true end end
    return false
  end
  for _, answer in ipairs({ ok(calm()), { ok = true, status = 401, body = "" }, { ok = false, status = 0 }, { ok = true, status = 500 } }) do
    host.answer = answer
    loadService().update()
    assert(not holds(status()) and not holds(host.logs))
  end
end)

check("service: no token is sent without https", function()
  for _, address in ipairs({ "http://panel.normandy.internal/api/widget", "http://127.0.0.1.evil.example/", "https://me@evil.example/x", "ftp://x/", "" }) do
    host.config.address = address
    loadService()
    same(status().state, "setup", address)
    same(status().problem, "address")
  end
  same(#host.requests, 0)
  host.config.address = "http://127.0.0.1:8100/api/widget"
  loadService()
  same(#host.requests, 1, "but this computer itself is fine")
end)

check("service: waits for a token, and takes a new one", function()
  host.files["/token"] = nil
  local service = loadService()
  same(status().state, "setup")
  host.files["/token"] = "two words"
  service.update()
  same(#host.requests, 0, "that is no token")
  host.files["/token"] = "nw_old"
  host.answer = { ok = true, status = 401, body = "" }
  service.update()
  same(status().state, "denied")
  host.files["/token"] = "nw_new"
  host.answer = ok(calm())
  service.update()
  same(host.requests[2].headers[2], "Authorization: Bearer nw_new")
  same(status().state, "here")
end)

check("service: one lost answer is no news, two are, and the last answer stays", function()
  host.answer = ok(calm())
  local service = loadService()
  host.answer = { ok = false, status = 0, body = "" }
  service.update()
  same(status().state, "here")
  service.update()
  same(status().state, "away")
  same(status().house.running, 14)
  host.answer = { ok = true, status = 502, body = "" }
  service.update()
  same(status().state, "restarting")
  host.answer = ok("<html>")
  service.update()
  same(status().state, "strange")
  host.answer = ok(calm())
  service.update()
  same(status().state, "here")
end)

check("service: one request at a time, and a late answer is dropped", function()
  host.hold = true
  host.answer = ok(calm())
  local service = loadService()
  service.update()
  same(#host.requests, 1)
  host.now += 46000
  host.answer = { ok = true, status = 503, body = "" }
  service.update()
  same(#host.requests, 2, "the first counts as lost")
  host.release()
  same(status().state, "restarting", "only the second counts")
end)

check("service: slower while nobody is there, at once on coming back or on a click", function()
  host.answer = ok(calm())
  local service = loadService()
  same(host.idleAfter, 300)
  host.onIdle(true)
  same(host.interval, 60000)
  same(#host.requests, 1)
  host.onIdle(false)
  same(host.interval, 10000)
  same(#host.requests, 2)
  host.noctalia.state.set("refresh", 1)
  service.onResume()
  service.onIpc("refresh")
  same(#host.requests, 5)
  host.config.interval = 30
  service.onConfigChanged()
  same(host.interval, 30000)
  same(#host.requests, 6)
end)

-- desktop

for _, side in ipairs({ "left", "right" }) do
  local function value(text) return side == "right" and `[{text}]` or text end

  check(side .. ": all is well", function()
    host.config.side = side
    loadDesktop()
    says("Looking for normandy")
    tell(calm())
    for _, text in ipairs({ "normandy", "All is well", "MACHINE", "NETWORK", "BACKUP · DISKS" }) do says(text) end
    for _, text in ipairs({ "14/14 running", "3d 04h 02m", "26.11", "12% · 44°C", "3.4 GiB / 15.0 GiB", "93 KiB/s", "2 h ago", "healthy" }) do says(value(text)) end
    silent("CHANGE")
    same(host.tree.props.minHeight % 2, 0)
  end)

  check(side .. ": a service down, a change on trial and a patch", function()
    host.config.side = side
    local desktop = loadDesktop()
    tell(given.sample())
    says(value("13/14 running"))
    same(host.find(host.tree, value("13/14 running")).props.color, "error")
    says("1 patch waits for you")
    says("CHANGE")
    says("Update the system")
    says("4:31")
    silent("All is well")
    for _, text in ipairs(host.texts(host.tree)) do assert(not text:find("on trial, ", 1, true), "the trial is told once") end
    host.now += 2000
    desktop.update()
    says("4:29")
    local before = host.renders
    host.now += 200
    desktop.update()
    same(host.renders, before, "nothing moved")
  end)

  check(side .. ": away", function()
    host.config.side = side
    local desktop = loadDesktop()
    tell(given.sample())
    host.now += 12 * 60000
    desktop.update()
    for _, text in ipairs({ "No answer", value("12 min ago"), "<plug-connected-x>" }) do
      assert(table.find(host.texts(host.tree), text), text)
    end
    for _, text in ipairs({ "MACHINE", "NETWORK", "CHANGE", "4:31", "1 patch waits for you" }) do silent(text) end
    says(value("2 h ago"))
  end)
end

check("desktop: what it says when it can't know", function()
  loadDesktop()
  local function told(state, words, problem)
    host.noctalia.state.set("status", { state = state, problem = problem })
    assert(table.concat(host.texts(host.tree), " "):find(words, 1, true), table.concat(host.texts(host.tree), " "))
  end
  told("setup", "No token yet", "token")
  told("setup", "has to be https", "address")
  told("denied", "Make a new token")
  told("away", "certificate isn't trusted")
  told("strange", "(HTTP 500)", "HTTP 500")
  tell(calm(), "restarting")
  says("Starting again")
  says("14/14 running")
end)

check("desktop: an answer with holes in it", function()
  loadDesktop()
  tell({ now = 1798851459, uptime = 60, running = 0, wanted = 0, level = "good" })
  says("0/0 running")
  says("—")
  local house = calm()
  house.cpu.temperature, house.backup.last_good, house.disks, house.history = nil, nil, {}, {}
  house.backup.state = "never"
  tell(house)
  says("12%")
  says("none yet")
  house.backup = { state = "good", last_good = house.now - 3 * 86400, away = true }
  house.change = { title = "Update", stage = "trial", started = house.now }
  tell(house)
  says("3 days ago")
  says("not plugged in")
  says("starting")
end)

check("desktop: the change's other stages", function()
  loadDesktop()
  local house = calm()
  local function stage(name, started)
    house.change = { title = "Update", stage = name, started = started }
    tell(house)
  end
  stage("building", house.now)
  says("being built")
  stage("ready", house.now)
  says("built, waits for your go")
  stage("failed", house.now - 60)
  says("failed")
  stage("failed", house.now - 2 * 86400)
  silent("CHANGE")
end)

check("desktop: a click opens the manager, and its words stay when that fails", function()
  local desktop = loadDesktop()
  same(host.tree.props.onClick, "open")
  desktop.open()
  same(host.terminal[1], "ssh -t house normandy || { printf '\\nEnter closes this. '; read -r _; }")
  host.config.command = ""
  desktop.open()
  same(#host.terminal, 1)
end)

-- bar

check("bar: only the ship while all is well", function()
  host.colors = { on_surface = "#C0CAF5" }
  loadBar()
  tell(calm())
  same(#host.tree.children, 1)
  same(host.tree.children[1].props.path, "/data/ship-c0caf5.svg")
  same(host.files["/data/ship-c0caf5.svg"], '<svg><path fill="#c0caf5" d=""/></svg>')
  row("normandy", "14/14 running")
  row("CPU", "12% · 44°C")
  row("Last backup", "2 h ago")
end)

check("bar: a mark and a word when something is up", function()
  local bar = loadBar()
  tell(given.sample())
  says("4:31")
  row("Trouble", "not running as it should: Retro games")
  row("For you", "1 patch waits for you")
  row("Update the system", "on trial, 4:31 left")
  local house = given.sample()
  house.change = nil
  tell(house)
  says("13/14")
  same(host.tree.children[2].props.name, "alert-triangle")
  host.now += 200000
  bar.update()
  same(#host.tree.children, 2)
  same(host.tree.children[2].props.name, "plug-connected-x")
  row("normandy", "No answer")
  row("Last seen", "3 min ago")
end)

check("bar: vertical, without text, and its clicks", function()
  host.vertical, host.config.show_text = true, false
  local bar = loadBar()
  host.vertical = false -- as inside a watch callback
  tell(given.sample())
  same(host.tree.type, "column")
  same(#host.tree.children, 2)
  bar.onClick()
  same(#host.terminal, 1)
  bar.onRightClick()
  same(host.noctalia.state.get("refresh"), host.now)
end)

print(`conky-normandy: {passed} passed`)
