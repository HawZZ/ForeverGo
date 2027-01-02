local ns = ForeverGoUI
if not (ns and ns.app) then return end

-- The hub's groups Screen, Windows, Game and About, and ns.HubRow for the others. Labels and ranges come from ns.OPTION_ROWS
-- (Options.lua). A row greys while any master above it is off: the parent chain of the app's Touch controls screen
-- (AccountSettingsScreens.kt TOUCH_GROUPS). Launch CVar keys are only stored here: the app writes them to Config.wtf before the next
-- launch (Feel.lua), never SetCVar.
local Hub = ns.Hub

local LAUNCH_NOTE = "From the next game start"
local WINDOWS = { "winCharacter", "winSpells", "winMap", "winSocial", "winGroup", "winCollections", "winNpc", "winBank", "winMenus", "winOther" }

local PARENT = { oneWindow = "dockLeft", windowScale = "dockLeft", dim = "dockLeft", dimAlpha = "dim", bigClose = "dockLeft", winSideFit = "dockLeft" }
for _, key in ipairs(WINDOWS) do PARENT[key] = "dockLeft" end
for _, key in ipairs({ "hudTracker", "hudMinimap", "hudBuffs", "hudChat", "hudMicroMenu", "hudOneBox" }) do PARENT[key] = "hud" end
PARENT.questBox, PARENT.combinedBags, PARENT.bagScale, PARENT.chatPreviewLines = "hudTracker", "bags", "bags", "chatPreview"
-- Set in under the row that greys them.
local SUB = { dimAlpha = true, questBox = true, chatPreviewLines = true, bagScale = true, combinedBags = true }
local PERCENT = { windowScale = true, dimAlpha = true, bagScale = true }

local APP_ROWS = {
	{ "touch", ns.L("Touch mode") }, { "addonUi", ns.L("Touch-friendly windows and HUD") }, { "uiMode", ns.L("UI mode") },
	{ "stick", ns.L("Movement stick") }, { "stickAutoRun", ns.L("Stick auto-run") }, { "mic", ns.L("Voice button") },
	{ "keyButtons", ns.L("Jump and Use buttons") }, { "modLatch", ns.L("Shift, Ctrl and Alt buttons") },
	{ "twoFingerTurn", ns.L("Two-finger turn") }, { "padHandoff", ns.L("Hide controls with a controller") }, { "haptics", ns.L("Vibration") },
	{ "padKeyboard", ns.L("Controller keyboard") }, { "padVoice", ns.L("Controller voice") },
}

local OPTION = {}
for _, row in ipairs(ns.OPTION_ROWS) do if row.key then OPTION[row.key] = row end end

local function active(key)
	local parent = PARENT[key]

	return not parent or (not not ns.Get(parent) and active(parent))
end

function ns.HubRow(ui, key, desc)
	local spec = OPTION[key]
	local opts = { desc = desc, sub = SUB[key], disabled = PARENT[key] and function() return not active(key) and "" or nil end }
	if spec.kind ~= "slider" then return ui.Toggle(key, spec.label, opts) end

	opts.min, opts.max, opts.step = spec.min, spec.max, spec.step
	if PERCENT[key] then
		opts.min, opts.max, opts.step, opts.unit = spec.min * 100, spec.max * 100, spec.step * 100, "%"
		opts.get, opts.set = function() return ns.Get(key) * 100 end, function(v) return ns.Set(key, v / 100) end
	end
	return ui.Stepper(key, spec.label, opts)
end

local function rows(ui, keys) for _, key in ipairs(keys) do ns.HubRow(ui, key) end end

-- Screen: the touch layout of the game's own HUD. The group frames' size is our own storage (ns.HudGroupScale, per character); their
-- style, width and border stay whatever the active Blizzard Edit Mode layout says.
local function noFrames() if not (ns.On("hud") and ns.On("hudUnitFrames")) then return "Needs Player, target and cast bar" end end

-- Blizzard's own Edit Mode (unit frames, minimap and the rest) through a secure /editmode macro, so opening it taints nothing.
-- It acts on release only (Buttons.lua onRelease), and not at the end of a swipe that scrolled the page.
local function blizzardButton(ui, scroll)
	if not EditModeManagerFrame then return end

	-- Greyed on portrait mode's screen, as our own Edit Mode (HubLayout.lua).
	local row = ui.Button("Blizzard Edit Mode", function() end, { disabled = function() return ns.Upright() and "" or nil end })
	if ns.Upright() then return ui.Info("", nil, { desc = "Edit Mode works in Landscape mode only." }) end

	row.button:Hide()
	local b = CreateFrame("Button", nil, row, "SecureActionButtonTemplate,UIPanelButtonTemplate")
	b:SetAllPoints(row.button)
	b:SetNormalFontObject("GameFontNormalMed2")
	b:SetHighlightFontObject("GameFontHighlightMed2")
	b:SetText("Blizzard Edit Mode")
	b:RegisterForClicks("LeftButtonUp")
	b:SetAttribute("useOnKeyDown", false)
	b:SetAttribute("macrotext", "/editmode")
	b:SetScript("OnMouseDown", function() b.from = scroll:GetVerticalScroll() end)
	b:SetScript("PreClick", function() b:SetAttribute("type", b.from == scroll:GetVerticalScroll() and "macro" or nil) end)
	b:SetScript("PostClick", function() if b:GetAttribute("type") then Hub.Close() end end)
end

Hub.AddPage("screen", { title = "Screen", order = 4, stamp = function() return ns.Upright() end, build = function(page, ui)
	ui.Section("Touch layout")
	rows(ui, { "hud", "hudTracker", "questBox", "hudMinimap", "hudBuffs", "hudChat", "hudMicroMenu", "hudUnitFrames", "hudOneBox", "hudHideBars" })

	local range = ns.HUD_GROUP_SCALE
	ui.Section("Party and raid")
	ui.Stepper("groupScale", "Group frames size", {
		min = range.min, max = range.max, step = 5, unit = "%", disabled = noFrames,
		get = function() return ns.HudGroupScale() end, set = function(v) return ns.HudGroupScale(v) end,
	})
	ui.Button("Show details", function() ns.HudPartyDebug() end)

	ui.Section("Chat")
	rows(ui, { "chatPreview", "chatPreviewLines" })

	ui.Section("The game's own layout")
	blizzardButton(ui, page.content:GetParent())
end })

Hub.AddPage("windows", { title = "Windows", order = 5, build = function(_, ui)
	ui.Section("Windows")
	rows(ui, { "dockLeft" })
	ui.Link("Which windows", "dockwindows")
	rows(ui, { "oneWindow", "windowScale", "dim", "dimAlpha", "bigClose", "winSideFit", "itemMenu" })

	ui.Section("Bags")
	rows(ui, { "bags", "bagScale" })
	ns.HubRow(ui, "combinedBags", LAUNCH_NOTE)
end })

Hub.AddPage("dockwindows", { title = "Which windows", parent = "windows", build = function(_, ui) rows(ui, WINDOWS) end })

-- The client's own action camera (ForeverGo/Camera.lua).
-- The title is the camera's own word in the game's language, as the rows are.
Hub.AddPage("camera", { title = ns.Camera.T.camera, order = 3.5, build = function(_, ui)
	local T, other = ns.Camera.T, ns.Camera.Other
	local function taken() return other() and "" or nil end
	local function idle() return ns.Get("cameraSide") == "off" and "" or taken() end
	ui.Section(T.camera, other())
	ui.Choice("cameraSetup", T.setup, { "calm", "act", "cinema" }, { T.calm, T.act, T.cinema }, { disabled = taken, get = ns.Camera.Preset, set = ns.Camera.Use })
	ui.Choice("cameraSide", T.action, { "off", "left", "right" }, { T.off, T.left, T.right }, { disabled = taken })
	ui.Stepper("cameraDistance", T.distance, { min = 50, max = 250, step = 25, unit = "%", slide = false, sub = true, disabled = idle })
	ui.Choice("cameraTilt", T.tilt, { "off", "light", "strong" }, { T.off, T.light, T.strong }, { sub = true, disabled = idle })
	ui.Choice("cameraFocus", T.focus, { "off", "gentle", "lock" }, { T.off, T.gentle, T.lock }, { sub = true, disabled = idle })
	ui.Choice("cameraCast", T.cast, { "off", "gentle", "lock" }, { T.off, T.gentle, T.lock }, { sub = true, disabled = idle })
	ui.Choice("cameraSoft", T.soft, { "off", "gentle", "lock" }, { T.off, T.gentle, T.lock }, { sub = true, disabled = idle })
	local function straight() return not ns.Camera.Turns() and "" or idle() end
	ui.Choice("cameraDrag", T.drag, { "letgo", "nudge" }, { T.letgo, T.nudge }, { sub = true, disabled = straight })
	ui.Toggle("cameraIndoors", T.indoors, { sub = true, disabled = idle })

	ui.Section(T.zoom)
	ui.Toggle("cameraFar", T.further, { desc = T.furtherNote, disabled = taken })
	ui.Link(T.situation, "camerazoom")
	ui.Toggle("cameraTalk", T.talk, { disabled = taken })

	ui.Section(T.head, T.headNote)
	ui.Choice("cameraHead", T.strength, { "off", "light", "strong" }, { T.off, T.light, T.strong }, { disabled = taken })
end })

Hub.AddPage("camerazoom", { title = ns.Camera.T.situation, parent = "camera", build = function(_, ui)
	local T, other = ns.Camera.T, ns.Camera.Other
	ui.Section(T.situation, other())
	for _, row in ipairs({ { "cameraFight", T.fight }, { "cameraMount", T.mount }, { "cameraDungeon", T.dungeon } }) do
		ui.Choice(row[1], row[2], { "off", "near", "middle", "far" }, { T.off, T.near, T.middle, T.far }, { disabled = function() return other() and "" or nil end })
	end
end })

Hub.AddPage("game", { title = "Game", order = 6, build = function(_, ui)
	ui.Section("Play", LAUNCH_NOTE)
	rows(ui, { "feelTargeting", "feelCamera", "autoLoot", "castOnDown", "bigNameplates", "hideTutorials" })

	ui.Section("Interface")
	rows(ui, { "touchStyle", "padStyle" })

	ui.Section("Vibration")
	ui.Toggle("haptics", "Combat, low health and alerts")
end })

local function show(v)
	if type(v) == "boolean" then return v and ns.L("On") or ns.L("Off") end

	return tostring(v)
end

local function save()
	if InCombatLockdown() then return ns.Print(ns.L("Save & reload after combat")) end

	-- ReloadUI from a hub button is forbidden on this client; the confirm's secure /reload button is not.
	ns.Confirm(ns.L("Reload the UI to save these settings?"), ReloadUI, RELOADUI or ns.L("Reload UI"), CANCEL)
end

local function isNew() return ns.WhatsNew ~= nil and ns.WhatsNew.IsNew() end

Hub.AddPage("about", { title = "About", order = 7, badge = isNew, build = function(_, ui)
	ui.Section("ForeverGo")
	ui.Link("What's new", "whatsnew", { badge = isNew })
	ui.Link("From the app", "app")

	ui.Section("Save")
	ui.Info("Changes", function() return ns.IsDirty() and "Not saved yet" or "All saved" end, { desc = "Saved on a reload or logout" })
	ui.Button("Save & reload", save, { disabled = function() return not ns.IsDirty() and "" or nil end })
	ui.Button("Re-sync", function() ns.Fire("FWT_ENABLED", ns.Session()) end, { beside = true })
end })

Hub.AddPage("app", { title = "From the app", parent = "about", build = function(_, ui)
	local app = ns.app
	local screen = type(app.screen) == "table" and app.screen or {}
	ui.Section(ns.L("Session"))
	ui.Info(ns.L("Mode"), function() return ns.SessionMode and ns.SessionMode() or ns.Session() and ns.L("Touch") or ns.L("Controller or desktop") end)
	ui.Info(ns.L("App settings"), function() return (ns.L("v%s, stamp %s")):format(tostring(app.v or 3), tostring(app.stamp or 0)) end)
	ui.Info(ns.L("Screen"), function() return ("%sx%s, %s"):format(tostring(screen.w or "?"), tostring(screen.h or "?"), tostring(screen.density or "?")) end)
	ui.Info(ns.L("Beacon"), function() return ns.BeaconBits and ns.BeaconBits() or "-" end)

	ui.Section("Touch controls")
	ui.Info("", nil, { desc = "Change these in the ForeverGo app: Settings > Touch controls" })
	for _, row in ipairs(APP_ROWS) do ui.Info(row[2], function() return show(ns.Get(row[1])) end) end
end })
