--!nonstrict
local sessions = noctalia.state.get("sessions") or {}
local accounts = noctalia.state.get("accounts") or {}
local elsewhere = noctalia.state.get("elsewhere") or {}
local style = noctalia.getConfig("bar_style") or "dots"
local limitsMode = noctalia.getConfig("bar_limits") or "5h" -- "5h" | "7d" | "5h_7d" | "all" | "none"
local gaugeStyle = noctalia.getConfig("bar_limits_style") or "bar" -- "bar" | "ring"
local SHOWN = { ["5h"] = { ["5h"] = true }, ["7d"] = { ["7d"] = true }, ["5h_7d"] = { ["5h"] = true, ["7d"] = true } }
local COLOR = { waiting = "error", busy = "primary", idle = "on_surface_variant/0.45" }
local MAX_DOTS = 8
-- Read once at load: inside state.watch callbacks barWidget.isVertical() is always false (empty host
-- snapshot), which turned the dots into a row on a vertical bar whenever the sessions changed.
local VERTICAL = barWidget.isVertical()

-- ── Animated icon (fork change, after lowcache/claude-companion's bar pulse) ─────────────────────
-- The icon follows the most urgent session and its colour breathes: a raised-cosine brightness glow
-- whose tempo grows with urgency, snapped to a bright flash on every state change. The bar ignores
-- 8-digit alpha, so the glow scales a 6-digit #RRGGBB accent toward black instead.
local VISUAL = {
  none    = { glyph = "brain",        color = "on_surface_variant" },
  idle    = { glyph = "robot",        color = "secondary", period = 8.0 },
  busy    = { glyph = "brain",        color = "primary",   period = 5.0 },
  tool    = { glyph = "tool",         color = "secondary", period = 5.0 },
  done    = { glyph = "bell",         color = "primary",   period = 5.5 },
  waiting = { glyph = "bell-ringing", color = "error",     period = 3.0 },
}
local TICK_MS, IDLE_TICK_MS = 60, 1000 -- ~16 fps while breathing; a slow tick otherwise
local BMIN, BMAX = 0.45, 1.0
local SPEED = 3.0 -- breath speed multiplier, the breath_speed Ricardo used in claude-companion
local DONE_MS = 60000 -- how long the "finished" bell stays after a turn ends
local accents = {}
local iconState, phase, ticks = "none", 0, 0
local lastStatus, doneAt = {}, 0
local rest, restVertical = {}, false

local function resolveAccents()
  for name in VISUAL do
    local role = VISUAL[name].color
    local c = noctalia.getColor(role)
    accents[role] = type(c) == "string" and c:match("^#(%x%x%x%x%x%x)") or accents[role]
  end
end

local function glowColor(v)
  local rgb = accents[v.color]
  if not v.period or not rgb then return v.color end
  local t = phase % v.period
  local b = BMIN + (BMAX - BMIN) * (0.5 - 0.5 * math.cos(t / v.period * 2 * math.pi))
  local function ch(i) return math.clamp(math.floor((tonumber(rgb:sub(i, i + 1), 16) or 0) * b + 0.5), 0, 255) end
  return string.format("#%02X%02X%02X", ch(1), ch(3), ch(5))
end

local function paint()
  local v = VISUAL[iconState]
  local children = { ui.glyph({ name = v.glyph, size = 15, color = glowColor(v) }) }
  for _, n in ipairs(rest) do children[#children + 1] = n end
  local props = { gap = 4, align = "center" }
  barWidget.render(restVertical and ui.column(props, children) or ui.row(props, children))
end

local function setIconState(state)
  if state ~= iconState then
    iconState = state
    phase = (VISUAL[state].period or 0) / 2 -- start at peak brightness: a flash on every change
    noctalia.setUpdateInterval(VISUAL[state].period and TICK_MS or IDLE_TICK_MS)
  end
end

local function resetsIn(ms)
  local left = ms and ms > noctalia.nowMs() and math.floor((ms - noctalia.nowMs()) / 60000) or nil
  if not left then return nil end
  return left >= 1440 and `{left // 1440}d {left % 1440 // 60}h` or `{left // 60}h {left % 60}m`
end

-- Noctalia has no circular progress control and images can't follow the theme palette, so the ring
-- is a 9x9 grid of tiny boxes: cells on the circle are filled clockwise from 12 o'clock up to `progress`.
local RING_N, RING_CELL = 9, 2
local function ring(progress, color)
  local c = (RING_N - 1) / 2
  local radius = c - 0.3
  local rows = {}
  for i = 0, RING_N - 1 do
    local cells = {}
    for j = 0, RING_N - 1 do
      local dx, dy = j - c, i - c
      local fill = "#00000000"
      if math.abs(math.sqrt(dx * dx + dy * dy) - radius) < 0.55 then
        local angle = (math.atan2(dx, -dy) / (2 * math.pi)) % 1
        fill = angle < progress and color or "on_surface/0.18"
      end
      cells[#cells + 1] = ui.box({ width = RING_CELL, height = RING_CELL, radius = RING_CELL / 2, fill = fill })
    end
    rows[#rows + 1] = ui.row({ gap = 0 }, cells)
  end
  return ui.column({ gap = 0 }, rows)
end

local function severity(p) return p >= 90 and "error" or p >= 70 and "secondary" or "primary" end

-- Compact limit readouts for one account: "5h ▬▬▭ 45%" per window picked by the bar_limits setting.
local function limitNodes(account, vertical)
  local nodes = {}
  if limitsMode == "none" or not account or not account.limits then return nodes end
  for _, w in ipairs(account.limits.windows or {}) do
    if limitsMode == "all" or (SHOWN[limitsMode] and SHOWN[limitsMode][w.label]) then
      local pct = math.floor(w.percent + 0.5)
      local color = severity(pct)
      local progress = math.max(0, math.min(100, pct)) / 100
      local gauge = gaugeStyle == "ring" and ring(progress, color)
        or ui.progress({ progress = progress, width = vertical and 16 or 28, height = 4, fill = color, track = "on_surface/0.18" })
      local kids = {
        ui.label({ text = w.label, fontSize = 9, color = "on_surface_variant" }),
        gauge,
        ui.label({ text = `{pct}%`, fontSize = 10, fontWeight = "bold", color = color }),
      }
      nodes[#nodes + 1] = vertical and ui.column({ gap = 2, align = "center" }, kids) or ui.row({ gap = 3, align = "center" }, kids)
    end
  end
  return nodes
end

local function render()
  local multi = #accounts > 1
  local labels = {}
  for _, a in ipairs(accounts) do labels[a.dir] = a.label end

  local busy, waiting, rows = 0, 0, {}
  local tool, seen = false, {}
  for _, s in ipairs(sessions) do
    if s.status == "busy" then busy += 1 elseif s.status == "waiting" then waiting += 1 end
    local d = s.d or {}
    if s.status == "busy" and d.tool and d.tool ~= "" then tool = true end
    local key = s.pid or s.name
    if key then
      if lastStatus[key] == "busy" and s.status == "idle" then doneAt = noctalia.nowMs() end
      seen[key] = s.status
    end
    local what = s.status == "waiting" and (s.waitingFor ~= "" and s.waitingFor or "needs input")
      or s.status == "busy" and (d.tool or "working") or "idle"
    local title = d.title or s.name
    rows[#rows + 1] = { multi and `[{labels[s.account] or "?"}] {title}` or title, what }
  end
  -- Remote Control sessions on other machines get no dots, only the bell and a tooltip row.
  for _, r in ipairs(elsewhere) do
    if r.category == "need_input" then waiting += 1 end
    local what = r.category == "need_input" and (r.needs ~= "" and r.needs or "needs input") or "remote"
    rows[#rows + 1] = { (multi and `[{labels[r.account] or "?"}] ` or "") .. r.title .. " (elsewhere)", what }
  end

  lastStatus = seen

  local vertical = VERTICAL
  -- children[1] stands in for the animated icon, which paint() adds; it keeps the
  -- "#children > 1" divider checks below working unchanged.
  local children = { false }
  local function divider()
    children[#children + 1] = ui.box({ width = vertical and 10 or 1, height = vertical and 1 or 10, fill = "outline_variant/0.6" })
  end
  -- With several accounts, each account's group starts with a small name tag so its dots and
  -- limits can be told apart (shorten long names with the account_labels setting).
  local function accountTag(account)
    if not multi then return end
    if #children > 1 then divider() end
    children[#children + 1] = ui.row({ paddingH = 5, paddingV = 1, radius = 6, fill = "secondary/0.18", align = "center" }, {
      ui.label({ text = account.label, fontSize = 9, fontWeight = "bold", color = "secondary" }),
    })
  end
  local function addLimits(account)
    local nodes = limitNodes(account, vertical)
    if #nodes > 0 then
      if #children > 1 then divider() end
      for _, n in ipairs(nodes) do children[#children + 1] = n end
    end
  end

  if style == "counts" or #sessions > MAX_DOTS then
    if waiting > 0 then children[#children + 1] = ui.label({ text = tostring(waiting), fontSize = 11, fontWeight = "bold", color = "error" }) end
    if #sessions > 0 then
      children[#children + 1] = ui.label({ text = `{busy}/{#sessions}`, fontSize = 11, color = busy > 0 and "primary" or "on_surface_variant" })
    end
    for _, a in ipairs(accounts) do
      if multi and #limitNodes(a, vertical) > 0 then accountTag(a) end
      addLimits(a)
    end
  else
    -- One dot per session (sessions arrive sorted waiting > busy > idle); with several accounts,
    -- one group of dots per account separated by a thin divider.
    -- Each account's limits follow its own dots.
    local groups = {}
    if multi then
      for _, a in ipairs(accounts) do groups[#groups + 1] = a end
    else
      groups[1] = { dir = false, limits = accounts[1] and accounts[1].limits }
    end
    for _, account in ipairs(groups) do
      local dots = {}
      for _, s in ipairs(sessions) do
        if not account.dir or s.account == account.dir then
          dots[#dots + 1] = ui.box({ width = 7, height = 7, radius = 4, fill = COLOR[s.status] or COLOR.idle })
        end
      end
      local nodes = limitNodes(account, vertical)
      if #dots > 0 or #nodes > 0 then
        accountTag(account)
        if vertical then
          -- Pairs side by side: a new row starts only once the current one holds two dots.
          for i = 1, #dots, 2 do
            children[#children + 1] = ui.row({ gap = 4, align = "center" }, { dots[i], dots[i + 1] })
          end
        else
          for _, d in ipairs(dots) do children[#children + 1] = d end
        end
        if #dots > 0 and #nodes > 0 then divider() end
        for _, n in ipairs(nodes) do children[#children + 1] = n end
      end
    end
  end
  rest, restVertical = {}, vertical
  for i = 2, #children do rest[#rest + 1] = children[i] end
  setIconState(waiting > 0 and "waiting" or busy > 0 and (tool and "tool" or "busy")
    or #sessions == 0 and "none"
    or noctalia.nowMs() - doneAt < DONE_MS and "done" or "idle")
  paint()

  if #rows == 0 then rows[1] = { "Claude", "no sessions" } end
  for _, a in ipairs(accounts) do
    for _, w in ipairs(a.limits and a.limits.windows or {}) do
      local resets = resetsIn(w.resetsAt)
      rows[#rows + 1] = { multi and `{a.label} · {w.label} limit` or `{w.label} limit`,
        `{math.floor(w.percent + 0.5)}%` .. (resets and ` · resets in {resets}` or "") }
    end
  end
  barWidget.setTooltip(rows)
end

noctalia.state.watch("sessions", function(v) sessions = v or {}; render() end)
noctalia.state.watch("accounts", function(v) accounts = v or {}; render() end)
noctalia.state.watch("elsewhere", function(v) elsewhere = v or {}; render() end)
-- Breath clock: advance the phase and repaint only the icon; the session data is cached in `rest`.
function update()
  local v = VISUAL[iconState]
  noctalia.setUpdateInterval(v.period and TICK_MS or IDLE_TICK_MS) -- re-armed every tick, as in claude-companion
  ticks += 1
  if ticks % 128 == 1 then resolveAccents() end -- follow theme changes
  if iconState == "done" and noctalia.nowMs() - doneAt >= DONE_MS then return render() end
  if v.period then
    phase += TICK_MS / 1000 * SPEED
    paint()
  end
end

function onClick() noctalia.togglePanel("lfdominguez/claude-sessions:panel") end
-- `noctalia msg plugin lfdominguez/claude-sessions:bar focused click` toggles the panel (e.g. from a keybind)
function onIpc(ev) if ev == "click" then onClick() end end
resolveAccents()
noctalia.setUpdateInterval(IDLE_TICK_MS)
render()
