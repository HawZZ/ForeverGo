-- Run from the repo root: lua app/src/test/lua/hubsettings_spec.lua
-- Hub groups Screen, Windows, Game and About: pages register, rows bind to ns.Get/Set, parent greying, app keys read-only, save.
dofile("app/src/test/lua/guard.lua")
local DIR = "app/src/main/assets/wow/addons/ForeverGo/"
local TOUCH = "app/src/main/assets/wow/addons/ForeverGo_Touch/"

local noop = function() end
local made = {}
local frame
local methods = {
	Show = function(self) self.shown = true end,
	Hide = function(self) self.shown = false end,
	IsShown = function(self) return self.shown end,
	SetShown = function(self, v) self.shown = not not v end,
	SetScript = function(self, k, fn) self.scripts[k] = fn end,
	SetSize = function(self, w, h) self.w, self.h = w, h end,
	SetHeight = function(self, h) self.h = h end,
	SetWidth = function(self, w) self.w = w end,
	GetHeight = function(self) return self.h or 0 end,
	GetWidth = function(self) return self.w or 0 end,
	SetText = function(self, t) self.text = t end,
	GetText = function(self) return self.text end,
	SetFontObject = function(self, f) self.fontObject = f end,
	SetEnabled = function(self, v) self.enabled = not not v end,
	IsEnabled = function(self) return self.enabled ~= false end,
	LockHighlight = function(self) self.lit = true end,
	UnlockHighlight = function(self) self.lit = false end,
	SetVerticalScroll = function(self, y) self.scroll = y end,
	GetVerticalScroll = function(self) return self.scroll or 0 end,
	SetPoint = function(self, ...) self.point = { ... } end,
	GetTexCoord = function() return 0, 0, 0, 1, 1, 0, 1, 1 end,
	GetFrameLevel = function() return 1 end,
	IsMouseOver = function() return false end,
	Click = function(self) self.scripts.OnClick(self) end,
}
local function create() return frame() end
frame = function(template)
	local f = setmetatable({ shown = true, scripts = {}, template = template }, {
		__index = function(_, k)
			if methods[k] then return methods[k] end
			if type(k) ~= "string" or not k:find("^%u") then return nil end
			if k:find("^Create") then return create end
			return noop
		end,
	})
	if template == "SettingsFrameTemplate" then
		f.Bg, f.NineSlice, f.ClosePanelButton = frame(), frame(), frame()
		f.NineSlice.Text = frame()
	end
	if template == "InsetFrameTemplate" then f.Bg = frame() end
	return f
end

function CreateFrame(kind, name, parent, template)
	local f = frame(template)
	f.kind, f.name, f.parent = kind, name, parent
	made[#made + 1] = f
	return f
end
local lockdown, prints, timers = false, {}, {}
function InCombatLockdown() return lockdown end
function time() return os.time() end
function print(msg) prints[#prints + 1] = msg end
function GetCursorPosition() return 0, 0 end
C_Timer = { After = function(t, fn) if t == 0 then fn() else timers[#timers + 1] = fn end end }
SlashCmdList = {}
UIParent = frame()
UIParent.h, UIParent.w = 768, 1664
UIParent.GetEffectiveScale = function() return 1 end
function ClearOverrideBindings() end
function SetOverrideBindingClick() end
function GetCVar() end
local reloads = 0
function ReloadUI() reloads = reloads + 1 end
unpack = unpack or table.unpack

local ns = { WindowStrata = function() end }
-- Core files from ForeverGo/, touch files from ForeverGo_Touch/.
local function load(name) assert(loadfile((name == "Settings.lua" and "app/src/test/lua/" or io.open(TOUCH .. name) and TOUCH or DIR) .. name))("ForeverGo", ns) end
for _, name in ipairs({ "Settings.lua", "Core.lua", "TouchCore.lua", "Control.lua", "Camera.lua", "Options.lua", "Hub.lua" }) do load(name) end
ForeverGoDB, ForeverGoCharDB = nil, nil
ns.Fire("ADDON_LOADED", "ForeverGo")
local Hub = ns.Hub

-- Every row a page builds through the real widgets, by its key, or label for Info, Button and Section.
local rows = {}
local addPage = Hub.AddPage
function Hub.AddPage(id, spec)
	local build = spec.build
	rows[id] = {}
	spec.build = function(page, ui)
		local spy = {}
		for name, fn in pairs(ui) do
			spy[name] = function(a, b, ...)
				local row = fn(a, b, ...)
				rows[id][a] = row
				row.args = { name, a, b, ... }
				return row
			end
		end
		build(page, spy)
	end
	addPage(id, spec)
end
local scale, sets, debug = 100, 0, 0
ns.HUD_GROUP_SCALE = { min = 50, max = 150, default = 100 }
function ns.HudGroupScale(v)
	if v == nil then return scale end
	sets, scale = sets + 1, math.max(50, math.min(150, v))
	return true
end
function ns.HudPartyDebug() debug = debug + 1 end
load("HubSettings.lua")

local function open(id)
	assert(Hub.Open(id), "opens " .. id)
	return rows[id]
end

-- Windows and Screen: rows bind to ns.Get/Set, steppers take Options.lua ranges, children grey under every master above them.
open("windows") open("dockwindows") open("screen")
local w = setmetatable({}, { __index = function(_, key) return rows.windows[key] or rows.dockwindows[key] or rows.screen[key] end })
-- Each page reads its rows while it is open.
local function refresh() for _, id in ipairs({ "windows", "dockwindows", "screen" }) do Hub.Open(id) end end
for _, key in ipairs({ "dockLeft", "windowScale", "winBank", "bags", "bagScale", "hudTracker", "questBox", "hudUnitFrames", "chatPreviewLines" }) do assert(w[key], "windows row " .. key) end
assert(w["Which windows"].kind == "link", "the ten windows are a page further")
assert(w.combinedBags.desc.text == "From the next game start", "one combined bag says when it applies")
-- Window scale reads in percent of the size that fits: 70 to 100, 100 by default.
local scaleRow = w.windowScale
assert(scaleRow.kind == "stepper" and scaleRow.args[4].min == 70 and scaleRow.args[4].max == 100 and scaleRow.value.text == "100%", "window scale range " .. tostring(scaleRow.value.text))
assert(not scaleRow.plus.enabled, "100% is the largest")
for _ = 1, 8 do scaleRow.minus:Click() end
assert(scaleRow.value.text == "70%" and math.abs(ns.Get("windowScale") - 0.7) < 1e-9 and not scaleRow.minus.enabled, "down to 70%")
for _ = 1, 8 do scaleRow.plus:Click() end
assert(scaleRow.value.text == "100%" and ns.Get("windowScale") == 1, "and back")
-- /fgo scale: the same percent; the older way to type it (1 to 2.4) is 100%.
for _, case in ipairs({ { "80", 0.8 }, { "10", 0.7 }, { "300", 1 }, { "1.4", 1 }, { "0.75", 0.75 }, { "100", 1 } }) do
	SlashCmdList.FTUI("scale " .. case[1])
	assert(math.abs(ns.Get("windowScale") - case[2]) < 1e-9, "/fgo scale " .. case[1] .. " gave " .. tostring(ns.Get("windowScale")))
end
w.winBank:Click()
assert(ns.Get("winBank") == false and ns.IsDirty(), "toggle sets the key")
w.dockLeft:Click()
refresh()
assert(ns.Get("dockLeft") == false and not w.winBank:IsEnabled() and not w.dimAlpha.plus.enabled, "dockLeft off greys its tree")
w.dockLeft:Click()
w.dim:Click()
refresh()
assert(w.winBank:IsEnabled() and not w.dimAlpha.plus.enabled and w.dimAlpha.label.fontObject == "GameFontDisableMed2", "dim off greys only dim strength")
w.dim:Click()
w.hud:Click()
refresh()
assert(not w.questBox:IsEnabled() and w.hudUnitFrames:IsEnabled(), "questBox greys through hudTracker under hud")
w.hud:Click()
refresh()
assert(w.questBox:IsEnabled(), "hud on again")
assert(w.bagScale.value.text == "150%" and w.dimAlpha.value.text == "35%", "in percent")
w.bagScale.plus:Click()
assert(math.abs(ns.Get("bagScale") - 1.55) < 1e-9, "stepper sets the key: " .. tostring(ns.Get("bagScale")))


-- Group frames: our stored size, 5% a tap, greyed while the unit frames are off; the details button opens the party box.
local size = w.groupScale
assert(size.value.text == "100%", "shows our stored scale: " .. tostring(size.value.text))
size.plus:Click()
assert(scale == 105 and size.value.text == "105%", "steps by 5%")
for _ = 1, 20 do size.plus:Click() end
assert(scale == 150 and not size.plus.enabled and sets == 10, "stops at 150%, one write per change: " .. sets)
ns.Set("hudUnitFrames", false)
refresh()
assert(not size.plus.enabled and size.desc.text:find("Player, target"), "greyed while the unit frames are off")
ns.Set("hudUnitFrames", true)
refresh()
assert(size.minus.enabled, "enabled again")
w["Show details"].button:Click()
assert(debug == 1, "details button opens the party box")

-- Game: launch CVar keys are editable and their section says when they apply; haptics is the app's.
local f = open("game")
assert(f.autoLoot.kind == "toggle" and f.Play.note.text == "From the next game start", "launch keys' note")
f.autoLoot:Click()
assert(ns.Get("autoLoot") == false and ns.db.settings.at.autoLoot, "shared key stamped")
ns.Set("bags", false)
refresh()
assert(not w.combinedBags:IsEnabled(), "combined bags greys with bags")
ns.Set("bags", true)
assert(f.haptics.kind == "info", "haptics read-only")

-- From the app: read-only, every app-owned key shown with its value but kbSwipe, whose choice in the app is more than On or Off; About saves only when dirty and out of combat.
local a = open("app")
local shown = {}
for _, row in pairs(a) do if row.kind == "info" then shown[row.args[2]] = row end end
local appCount, infoCount = 0, 0
for _, owner in pairs(ns.OWNER) do if owner == "app" then appCount = appCount + 1 end end
for _, row in pairs(shown) do if row.args[2] ~= "" then infoCount = infoCount + 1 end end
-- The four lines of the session are not the app's settings.
infoCount = infoCount - 4
assert(not shown["Keyboard swipe"], "no On or Off for a choice of taps and buttons")
assert(infoCount == appCount - 1, "one read-only row per app key: " .. infoCount .. " vs " .. appCount)
assert(shown["Movement stick"].value.text == "On" and shown["UI mode"].value.text == "auto", "app values")
for _, row in pairs(a) do assert(row.kind ~= "toggle" and row.kind ~= "stepper" and row.kind ~= "choice", "nothing editable on From the app") end
assert(ns.Set("stick", false) == false, "app key refused")

local about = open("about")
local saveRow = about["Save & reload"]
shown = { Changes = about.Changes }
assert(about["What's new"] and about["From the app"] and about["Re-sync"], "the rest of About")
ns.Dirty(false)
Hub.Refresh()
assert(not saveRow.button.enabled and shown.Changes.value.text == "All saved", "clean: save off")
ns.Dirty(true)
Hub.Refresh()
assert(saveRow.button.enabled and shown.Changes.value.text == "Not saved yet", "dirty: save on")
lockdown = true
saveRow.button:Click()
assert(reloads == 0, "no reload in combat")
lockdown = false
local asked, accept
ns.Confirm = function(text, onAccept) asked, accept = text, onAccept end
saveRow.button:Click()
assert(asked and accept == ReloadUI and reloads == 0, "save asks first: the confirm's secure /reload button takes the tap (ReloadUI is forbidden to addons)")
io.write("hubsettings_spec ok\n")
