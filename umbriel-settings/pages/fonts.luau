--!nonstrict
-- Desktop fonts (org.gnome.desktop.interface font-name and monospace-font-name) through gsettings, so they can
-- be changed without a GTK settings app. Apps that follow the desktop font read them (Luciole, the Noctalia
-- apps); the shell's bar and widgets use Noctalia's own font. Applied right away, one font at a time.
local kit = require("../ui/kit.luau")

local M = {}

local FONTS = {
  { "interface", "Interface font", "Text inside apps that follow the desktop font, such as Luciole." },
  { "monospace", "Monospace font", "Code and fixed-width text in those apps." },
}

local function load(ctx, force)
  local view = ctx.view
  if view.fontsLoading or (view.fonts and view.fontFamilies and not force) then return end
  view.fontsLoading = true
  ctx.helper.call("fonts", { families = true }, function(err, data)
    view.fontsLoading = false
    if err then view.fontsError = err.error
    else view.fontsError, view.fonts, view.fontFamilies = nil, data.fonts, data.families end
    ctx.render()
  end)
end

local function sizeText(size) return size and string.format("%g", size) or "" end

-- The draft for one font: the saved value until a family or size is edited.
local function draft(view, which)
  view.fontDraft = view.fontDraft or {}
  local saved = view.fonts[which]
  local d = view.fontDraft[which]
  if not d then
    d = { family = saved.family, size = sizeText(saved.size) }
    view.fontDraft[which] = d
  end
  return d, d.family ~= saved.family or d.size ~= sizeText(saved.size)
end

local function apply(ctx, which, request, done)
  local view = ctx.view
  if view.fontBusy then return end
  view.fontBusy = true
  request.which = which
  ctx.helper.call("fonts-set", request, function(err, data)
    view.fontBusy = false
    if err then ctx.flash(err.error, "error"); return end
    view.fonts = data.fonts
    view.fontDraft[which] = nil
    ctx.bump("font-size-" .. which)
    ctx.flash(done, "info")
  end)
end

local function fontsPage(ctx)
  local view = ctx.view
  load(ctx)
  local header = { kit.header(ctx, "Fonts", "Desktop fonts for apps that follow them. The bar and widgets use Noctalia's font.") }
  if not view.fonts then
    return { header = header, content = { view.fontsError and kit.notice(view.fontsError, "error", nil, "fonts-error")
                                          or kit.loading() } }
  end
  local content = {}
  for _, item in ipairs(FONTS) do
    local which, title, help = item[1], item[2], item[3]
    local d, changed = draft(view, which)
    local badges = changed and { kit.badge("unsaved", "primary", "fontb-" .. which) } or {}
    table.insert(content, kit.card({ key = "font-" .. which }, {
      ui.row({ gap = 6, align = "center" }, {
        ui.label({ text = title, fontSize = kit.FONT.body, fontWeight = "bold", flexGrow = 1 }),
        ui.row({ gap = 4 }, badges),
      }),
      kit.muted(help),
      ui.row({ gap = 6, align = "center" }, {
        ui.button({ key = "font-family-" .. which, text = d.family ~= "" and d.family or "Choose a font",
                    glyph = "typography", controlSize = "sm", variant = "ghost", flexGrow = 1,
                    tooltip = "Choose the font family",
                    onClick = function() ctx.go({ name = "fontPicker", which = which }) end }),
        ui.input({ key = "font-size-" .. which .. "-" .. ctx.gen("font-size-" .. which), value = d.size,
                   width = 64, controlSize = "sm", placeholder = "Size",
                   onChange = function(text) d.size = noctalia.string.trim(text); ctx.render() end }),
        ui.button({ text = "Apply", glyph = "check", controlSize = "sm", variant = "primary",
                    enabled = changed and not view.fontBusy,
                    onClick = function()
                      apply(ctx, which, { family = d.family, size = tonumber(d.size) }, title .. " applied.")
                    end }),
        kit.iconButton("restore", "Reset to the desktop default", function()
          apply(ctx, which, { reset = true }, title .. " reset to the default.")
        end, not view.fontBusy, "font-reset-" .. which),
      }),
    }))
  end
  return { header = header, content = content }
end

local function pickerPage(ctx, route)
  local view = ctx.view
  load(ctx)
  local header = { kit.header(ctx, "Choose a font"),
                   kit.filterBox(ctx, "fontQuery", { focus = true, placeholder = "Search installed fonts" }) }
  if not view.fonts or not view.fontFamilies then return { header = header, content = { kit.loading() } } end
  local d = draft(view, route.which)
  local query = kit.filterText(ctx, "fontQuery")
  local content, shown = {}, 0
  for _, family in ipairs(view.fontFamilies) do
    if shown < kit.LIST_CAP and (query == "" or kit.contains(family, query)) then
      shown = shown + 1
      table.insert(content, kit.navRow({ key = "fam-" .. family, glyph = "typography", title = family,
        trailing = family == d.family and "check" or "chevron-right",
        fill = family == d.family and "primary_container" or nil, onClick = function()
          d.family = family
          view.fontQuery = nil
          ctx.bump("fontQuery")
          ctx.back()
        end }))
    end
  end
  if shown == kit.LIST_CAP then table.insert(content, kit.muted("Type to find more fonts.")) end
  if shown == 0 then table.insert(content, kit.empty("No installed font matches.", "typography")) end
  return { header = header, content = content }
end

function M.render(ctx, route)
  if route.name == "fontPicker" then return pickerPage(ctx, route) end
  return fontsPage(ctx)
end

return M
