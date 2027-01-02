-- Run from the repo root: /opt/homebrew/bin/lua app/src/test/lua/hub_spec.lua
-- Hub shell: page registry, open/close, combat close and resume offer, widget binding (app keys read-only), swipe guard.
dofile("app/src/test/lua/guard.lua")
local DIR = "app/src/main/assets/wow/addons/ForeverGo/"
local TOUCH = "app/src/main/assets/wow/addons/ForeverGo_Touch/"

local noop = function() end
local made = {}
-- Raise and Lower order the frames of one strata; the last raised is in front.
local raised = 0
local frame
local methods = {
	EnableKeyboard = function(self, on) self.keyboard = on end,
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
	SetTexture = function(self, t) self.texture = t end,
	SetVertexColor = function(self, r, g, b) self.color = { r, g, b } end,
	GetTexCoord = function() return 0, 0, 0, 1, 1, 0, 1, 1 end,
	GetFrameLevel = function() return 1 end,
	IsMouseOver = function() return false end,
	SetFrameStrata = function(self, s) self.strata = s end,
	GetFrameStrata = function(self) return self.strata end,
	SetToplevel = function(self, v) self.toplevel = v end,
	Raise = function(self) raised = raised + 1 self.order = raised end,
	Lower = function(self) self.order = -raised end,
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
local binds = {}
function ClearOverrideBindings(owner) binds[owner] = {} end
function SetOverrideBindingClick(owner, _, key, target) binds[owner][key] = target end
function GetCVar() end
local tooltip = { shown = false }
GameTooltip = {
	SetOwner = function(_, owner) tooltip.owner, tooltip.shown = owner, true end,
	SetText = function(_, text) tooltip.text = text end,
	Hide = function() tooltip.shown = false end,
}

local ns = {}
-- Core files from ForeverGo/, touch files from ForeverGo_Touch/.
local function load(name) assert(loadfile((name == "Settings.lua" and "app/src/test/lua/" or io.open(TOUCH .. name) and TOUCH or DIR) .. name))("ForeverGo", ns) end
for _, name in ipairs({ "Settings.lua", "Core.lua", "TouchCore.lua", "Control.lua", "Options.lua", "Hub.lua" }) do load(name) end
ForeverGoDB, ForeverGoCharDB = nil, nil
ns.Fire("ADDON_LOADED", "ForeverGo")
local Hub = ns.Hub
-- Windows.lua's, not loaded here: no other window is open until the layering checks at the end.
ns.WindowStrata = noop
function GetMouseFoci() return {} end

local function hubFrame() for _, f in ipairs(made) do if f.name == "ForeverGoHub" then return f end end end
local function title() return hubFrame().NineSlice.Text.text end

-- The groups, as the real pages register them; the old page names open them.
for i, id in ipairs({ "controls", "buttons", "screen", "windows", "game", "about" }) do
	Hub.AddPage(id, { title = id:gsub("^%l", string.upper), order = i, build = function(_, ui) ui.Info("Nothing") end })
end
-- The first group (Controls) opens the first time; /ftui and /forevergo open it.
local function entries()
	local out = {}
	for _, f in ipairs(made) do if f.active and f.shown then out[#out + 1] = f end end
	return out
end
local function openEntry() for _, f in ipairs(entries()) do if f.active.shown then return f.label.text end end end
assert(not Hub.IsOpen() and hubFrame() == nil, "built on first open")
assert(SLASH_FTUI2 == "/forevergo", "/forevergo alias")
SlashCmdList.FTUI("")
assert(Hub.IsOpen() and title() == "ForeverGo" and openEntry() == "Controls", "opens on Controls: " .. tostring(openEntry()))
local hub = hubFrame()
assert(#entries() == 6, "one word for each group, got " .. #entries())

-- A hidden page has no entry, opens by id, and is never the page a plain Open comes back to.
Hub.AddPage("picker", { title = "Picker", hidden = true, build = function(_, ui) ui.Info("Pick") end })
assert(Hub.Open("picker") and openEntry() == nil and #entries() == 6, "a hidden page opens by id, without an entry")
Hub.Close()
assert(Hub.Open() and openEntry() == "Controls", "a plain Open skips the hidden page")

-- The names from before the groups open the right one.
for old, now in pairs({ layout = "Controls", wheel = "Buttons", party = "Screen", feel = "Game", buttons = "Buttons", windows = "Windows" }) do
	assert(Hub.Open(old) and openEntry() == now, old .. " opens " .. now)
	Hub.Close()
	ns.db.hub.page = old
	assert(Hub.Open() and openEntry() == now, "a saved " .. old .. " comes back as " .. now)
end

-- A further page: its own name in the title and the way back, its group lit, and the group is what a plain Open comes back to.
Hub.AddPage("shape", { title = "Shape", parent = "buttons", build = function(_, ui) ui.Info("Arc") end })
Hub.AddPage("buttons", { title = "Buttons", order = 2, build = function(page, ui) page.way = ui.Link("Shape", "shape", { value = function() return "126" end }) end })
Hub.Open("buttons")
local way
for _, f in ipairs(made) do if f.kind == "link" then way = f end end
assert(way.value.text == "126" and not hub.back.shown, "a link with its value; no way back from a group")
way:Click()
assert(title() == "Shape" and hub.back.shown and openEntry() == "Buttons" and #entries() == 6, "the further page")
hub.back:Click()
assert(title() == "ForeverGo" and not hub.back.shown and openEntry() == "Buttons", "and back")
Hub.Open("shape")
Hub.Close()
Hub.Open()
assert(title() == "ForeverGo" and openEntry() == "Buttons", "reopens on the group")

-- A page registered again replaces the first; its rows bind to settings.
local rows = {}
Hub.AddPage("buttons", { title = "Buttons", order = 2, build = function(_, ui)
	rows.section = ui.Section("Windows")
	rows.dim = ui.Toggle("dim", "Dim behind windows", { desc = "Darkens the world" })
	rows.dimAlpha = ui.Stepper("dimAlpha", "Dim strength", { min = 0.1, max = 0.8, step = 0.05, parent = "dim" })
	rows.haptics = ui.Toggle("haptics", "Haptics")
	rows.refused = ui.Toggle("bags", "Bags", { get = function() return true end, set = function() return false end })
	rows.guard = ui.Stepper("x", "Guarded", { min = 0, max = 10, step = 2, get = function() return 4 end, set = function() return false, "Too close" end })
	rows.scale = ui.Stepper("bagScale", "Bag scale", { min = 1, max = 1.55, step = 0.05 })
	rows.choice = ui.Choice("chatPreviewLines", "Lines", { 1, 3, 5 }, { "One", "Three", "Five" })
	rows.beside = ui.Button("Undo", noop)
	rows.half = ui.Button("Copy", noop, { beside = true })
	rows.button = ui.Button("Reset", function() rows.pressed = true end)
	rows.info = ui.Info("Version", function() return "4" end)
end })
assert(Hub.Open("wheel") and openEntry() == "Buttons" and ns.db.hub.page == "buttons", "open by id")
assert(rows.section.text.text == "Windows" and rows.info.value.text == "4", "section and info")

-- Toggle: a tap anywhere on the row flips the setting.
assert(ns.Get("dim") == true and rows.dim.check.shown, "dim on")
rows.dim:Click()
assert(ns.Get("dim") == false and not rows.dim.check.shown, "toggle flips")
-- Parent off greys the child stepper.
Hub.Refresh()
assert(not rows.dimAlpha.plus.enabled and not rows.dimAlpha.minus.enabled and rows.dimAlpha.label.fontObject == "GameFontDisableMed2", "parent greys")
rows.dim:Click()
assert(rows.dimAlpha.plus.enabled, "parent on enables")

-- App keys render as read-only Info; a refused Set locks the row.
assert(rows.haptics.kind == "info" and rows.haptics.value.text == "On" and rows.haptics.desc.text == "Change in the ForeverGo app", "app key read-only")
rows.refused:Click()
assert(rows.refused.locked and not rows.refused.enabled and rows.refused.desc.text == "Change in the ForeverGo app", "refused set -> read-only")

-- Stepper: tap only, clamped, value with format; a refusing set keeps the value and shows why.
rows.scale.plus:Click()
assert(math.abs(ns.Get("bagScale") - 1.55) < 1e-9 and rows.scale.value.text == "1.55", "step up: " .. tostring(rows.scale.value.text))
assert(not rows.scale.plus.enabled and rows.scale.minus.enabled, "plus off at max")
rows.guard.plus:Click()
assert(rows.guard.value.text == "4" and rows.guard.desc.text == "Too close" and rows.guard.desc.fontObject == "GameFontRed", "guard reason")

-- Choice: segmented buttons, the current one lit.
rows.choice.buttons[3]:Click()
assert(ns.Get("chatPreviewLines") == 5 and rows.choice.buttons[3].lit and not rows.choice.buttons[2].lit, "choice")

-- Two buttons on one line.
assert(rows.half.y == rows.beside.y and rows.half.w == rows.beside.w and rows.half.point[2] == rows.half.w and rows.button.y == rows.half.y + rows.half.h, "side by side")

-- Slider: the bar between the arrows. A finger that leaves it sideways drags the value, in steps; one that leaves it down scrolls.
do
	local bar = rows.dimAlpha.bar
	UIParent.GetEffectiveScale, bar.GetEffectiveScale, bar.GetLeft = function() return 1 end, function() return 1 end, function() return 100 end
	local function drag(x, y)
		bar.scripts.OnMouseDown(bar)
		Hub.Track(true, true, 300, 130)
		Hub.Track(true, true, y, x)
		Hub.Track(false, false, y, x)
		if bar:IsEnabled() then bar:Click() end
		Hub.Track(false, false, y, x)
	end
	ns.Set("dimAlpha", 0.35)
	drag(100 + bar.w, 302)
	assert(math.abs(ns.Get("dimAlpha") - 0.8) < 1e-9, "to the right end: " .. ns.Get("dimAlpha"))
	drag(100, 302)
	assert(math.abs(ns.Get("dimAlpha") - 0.1) < 1e-9, "to the left end")
	drag(100 + bar.w / 2, 300)
	assert(math.abs(ns.Get("dimAlpha") - 0.45) < 1e-9, "the middle: " .. ns.Get("dimAlpha"))
	drag(135, 200)
	assert(math.abs(ns.Get("dimAlpha") - 0.45) < 1e-9, "a swipe over it changes nothing")
	ns.Set("dim", false)
	Hub.Refresh()
	drag(100, 300)
	assert(math.abs(ns.Get("dimAlpha") - 0.45) < 1e-9 and not bar.enabled, "nor does a greyed one")
	ns.Set("dim", true)
	ns.Set("dimAlpha", 0.35)
	Hub.Refresh()
end

-- Swipe: past the slop the rows ignore taps until a frame after the finger lifts.
Hub.Track(true, true, 100)
Hub.Track(true, true, 104)
rows.button.button:Click()
assert(rows.pressed, "a small move is still a tap")
rows.pressed = nil
Hub.Track(true, true, 130)
rows.button.button:Click()
assert(not rows.pressed, "swipe ignores taps")
Hub.Track(false, false, 130)
rows.button.button:Click()
assert(not rows.pressed, "the lift's own click is ignored")
Hub.Track(false, false, 130)
rows.button.button:Click()
assert(rows.pressed, "taps work again")

-- Escape closes the hub through a binding that goes with it: with the keyboard enabled the app's Reload key did nothing.
assert(not hub.keyboard, "the hub leaves the keyboard alone")
hub.scripts.OnShow(hub)
assert(binds[hub].ESCAPE == "ForeverGoHubEscape", "Escape is bound while the hub shows")
for _, f in ipairs(made) do if f.name == "ForeverGoHubEscape" then f:Click() end end
assert(not Hub.IsOpen(), "Escape closes the hub")
local closes = 0
ns.Listen("FWT_HUB_CLOSED", function() closes = closes + 1 end)
hub.scripts.OnHide(hub)
assert(next(binds[hub]) == nil, "Escape goes back to the game")
assert(closes == 1, "the others hear that the hub closed")
Hub.Open()
hub.scripts.OnHide(hub)
assert(closes == 1, "a movie hides the whole interface: the hub is not closed")

-- Close, then reopen on the last page.
Hub.Close()
assert(not Hub.IsOpen())
Hub.Open()
assert(openEntry() == "Buttons" and hub.point[1] == "TOPLEFT", "last page, docked left")
-- The window in dp at full scale, in the dock: 574 wide, the list, a line, the page.
local s = ns.Dp(1)
assert(hub.w == 574 and math.abs(-hub.point[5] * s - ns.Dock().top) < 1e-9 and math.abs(hub.point[4] * s - ns.Dock().left) < 1e-9, "574 dp at the dock's corner")
assert(math.abs(hub.h - math.min(500, (ns.Dock().bottom - ns.Dock().top) / s)) < 1e-9, "no taller than it needs")
for i, entry in ipairs(entries()) do assert(entry.w == 150 and entry.h == 44 and entry.point[3] == -(i - 1) * 44, "44 dp entries") end
for name, row in pairs(rows) do if type(row) == "table" and row.kind ~= "section" and row.kind ~= "info" then assert(row.h >= 44, "44 dp rows: " .. name) end end
-- Quick Options' glyph, for the gear's menu, is a 64 x 64 uncompressed 32-bit TGA with alpha, bottom-left origin, as Crest.tga.
do
	local file = assert(io.open(DIR .. "Art/tab_quickoptions.tga", "rb"))
	local head = file:read(18)
	local size = file:seek("end")
	file:close()
	assert(head:byte(3) == 2 and head:byte(13) + head:byte(14) * 256 == 64 and head:byte(15) + head:byte(16) * 256 == 64, "64 x 64 truecolor")
	assert(head:byte(17) == 32 and head:byte(18) == 8 and size == 18 + 64 * 64 * 4, "32-bit with 8 alpha bits")
end

-- Portrait: the ForeverGo crest, 128 x 128 bottom-left 32-bit TGA on an opaque #101C25 field (the mask rounds it).
do
	local file = assert(io.open(DIR .. "Crest.tga", "rb"))
	local head, body = file:read(18), file:read("a")
	file:close()
	assert(head:byte(3) == 2 and head:byte(13) + head:byte(14) * 256 == 128 and head:byte(15) + head:byte(16) * 256 == 128, "crest 128 x 128")
	assert(head:byte(17) == 32 and head:byte(18) == 8 and #body == 128 * 128 * 4, "crest 32-bit, bottom-left")
	for i = 4, #body, 4 do assert(body:byte(i) == 255, "crest is opaque") end
	assert(body:byte(1) == 0x25 and body:byte(2) == 0x1C and body:byte(3) == 0x10, "crest field is #101C25")

	-- In the round portrait (Core.lua ns.CrestPortrait): every pixel of the artwork (not the plain field) stays inside the
	-- 58 unit circle less 12% of its width, and the disc behind it is the field's own colour, so the square never shows.
	local made = {}
	local function region(kind)
		local r = { kind = kind, points = {}, masks = {} }
		function r:SetTexture(t) self.texture = t end
		function r:SetSize(w, h) self.w, self.h = w, h end
		function r:SetPoint(...) self.points[#self.points + 1] = { ... } end
		function r:SetAllPoints(to) self.all = to end
		function r:SetColorTexture(...) self.color = { ... } end
		function r:AddMaskTexture(m) self.masks[#self.masks + 1] = m end
		made[#made + 1] = r
		return r
	end
	local owner = { CreateMaskTexture = function() return region("mask") end, CreateTexture = function() return region("texture") end }
	local crest, back, mask = ns.CrestPortrait(owner)
	local ml, mr = mask.points[1], mask.points[2]
	local circle = mr[4] - ml[4]
	assert(circle == 58 and ml[5] - mr[5] == 58, "the mask: PortraitFrameTemplate's 58 unit circle, unchanged")
	assert(crest.texture == [[Interface\AddOns\ForeverGo\Crest]] and crest.points[1][2] == mask and crest.points[1][1] == "CENTER", "crest centred")
	assert(crest.masks[1] == mask and back.masks[1] == mask and back.all == mask, "both inside the round mask")
	local reach = 0
	for y = 0, 127 do
		for x = 0, 127 do
			local i = (y * 128 + x) * 4
			local d = math.abs(body:byte(i + 1) - 0x25) + math.abs(body:byte(i + 2) - 0x1C) + math.abs(body:byte(i + 3) - 0x10)
			if d > 30 then reach = math.max(reach, math.sqrt((x + 0.5 - 64) ^ 2 + (y + 0.5 - 64) ^ 2)) end
		end
	end
	local artwork = reach / 64 * crest.w / 2
	assert(artwork <= circle / 2 - 0.12 * circle + 1e-9, ("the artwork %.2f inside the circle less 12%%"):format(artwork))
	assert(artwork >= circle / 2 - 0.12 * circle - 1, "and no smaller than that: the crest stays as large as it can")
	assert(math.abs(back.color[1] - 0x10 / 255) < 1e-9 and math.abs(back.color[2] - 0x1C / 255) < 1e-9 and math.abs(back.color[3] - 0x25 / 255) < 1e-9, "disc in the field colour")
end

-- The close X is Blizzard's with a 44 dp target.
local close = hub.ClosePanelButton
assert(close.w == 28 and close.h == 28 and close.point[1] == "TOPRIGHT", "28 dp close in the corner")

-- Values: dp prints whole whatever the row's format; other units keep theirs.
assert(Hub.Format(32.4, " dp", "%.1f", 1) == "32 dp" and Hub.Format(24.8, " dp", nil, 0.5) == "25 dp", "whole dp")
assert(Hub.Format(85, "%", "%.0f", 5) == "85%" and Hub.Format(0.25, "", nil, 0.05) == "0.25", "other units keep their format")

-- Confirm: ForeverGo's own dialog, centred, Yes runs the action once and closes.
local accepted = 0
ns.Confirm("Reset?", function() accepted = accepted + 1 end)
local box
for _, f in ipairs(made) do if f.name == "ForeverGoConfirm" then box = f end end
assert(box and box.shown and box.text.text == "Reset?" and box.point[1] == "CENTER" and box.point[3] == "CENTER", "centred confirm")
box.yes:Click()
assert(accepted == 1 and not box.shown, "Yes accepts and closes")
ns.Confirm("Again?", function() accepted = accepted + 1 end, "Reload UI", "Cancel")
assert(box.yes.text == "Reload UI" and box.no.text == "Cancel", "custom labels")
box.no:Click()
assert(accepted == 1 and not box.shown, "No just closes")

-- Combat closes it, refuses to open, then offers to resume on the same page.
ns.Fire("PLAYER_REGEN_DISABLED")
lockdown = true
assert(not Hub.IsOpen(), "combat closes")
assert(Hub.Open() == false and not Hub.IsOpen(), "no open in combat")
lockdown = false
ns.Fire("PLAYER_REGEN_ENABLED")
local offer
for _, f in ipairs(made) do if f.text == "Resume ForeverGo settings" then offer = f end end
assert(offer and offer.shown, "resume offer shown")
Hub.Open("layout")
assert(not offer.shown, "opening hides the offer")
Hub.Open("wheel")
ns.Fire("PLAYER_REGEN_DISABLED")
ns.Fire("PLAYER_REGEN_ENABLED")
assert(offer.shown, "offer again")
offer:Click()
assert(Hub.IsOpen() and openEntry() == "Buttons", "resume reopens the page")
-- An offer that times out is gone, and a later fight without the hub offers nothing.
Hub.Close()
ns.Fire("PLAYER_REGEN_DISABLED")
ns.Fire("PLAYER_REGEN_ENABLED")
assert(not offer.shown, "no offer without an open hub")
Hub.Open()
ns.Fire("PLAYER_REGEN_DISABLED")
ns.Fire("PLAYER_REGEN_ENABLED")
for _, fn in ipairs(timers) do fn() end
assert(not offer.shown, "offer expires")
ns.Fire("PLAYER_REGEN_DISABLED")
ns.Fire("PLAYER_REGEN_ENABLED")
assert(not offer.shown, "resume used once")

-- Session off (/ftui off, a pad) closes it; other /ftui subcommands still work.
Hub.Open()
SlashCmdList.FTUI("off")
assert(not Hub.IsOpen() and not ns.Session(), "/ftui off closes the hub")
SlashCmdList.FTUI("on")
assert(ns.Session(), "/ftui on")
assert(type(ns.OPTION_ROWS) == "table" and #ns.OPTION_ROWS > 0, "option rows kept for pages")

-- Badge: a page's badge() shows the dot on its entry when the hub opens, and Refresh re-reads it.
local fresh = true
Hub.AddPage("about", { title = "About", order = 7, badge = function() return fresh end, build = function(_, ui) ui.Info("News") end })
local function dots() local n = 0 for _, f in ipairs(entries()) do if f.badge.shown then n = n + 1 end end return n end
Hub.Open("layout")
assert(dots() == 1 and entries()[6].badge.shown, "badge on the page that has one")
fresh = false
Hub.Refresh()
assert(dots() == 0, "refresh clears the badge")

-- stamp: a page is built again when what it is made of changed, where it was scrolled to.
do
	local kind, builds = "wheel", 0
	Hub.AddPage("screen", { title = "Screen", order = 3, stamp = function() return kind end, build = function(page) builds = builds + 1 page.content:SetHeight(5000) end })
	Hub.Open("screen")
	Hub.Refresh()
	assert(builds == 1, "once")
	Hub.Track(true, true, 100) Hub.Track(true, true, 300) Hub.Track(false, false, 300) Hub.Track(false, false, 300)
	kind = "grid"
	ns.Fire("FWT_GRID")
	local at
	for _, f in ipairs(made) do if f.kind == "ScrollFrame" then at = f.scroll end end
	assert(builds == 2 and at > 0, "again for the grid, still at " .. tostring(at))
end

-- Layering, with the client's rules: a higher strata covers a lower one, in one strata the window raised last is in front,
-- and a toplevel window is raised by showing it and by a press on it.
do
	local RANK = { LOW = 1, MEDIUM = 2, HIGH = 3, DIALOG = 4, FULLSCREEN_DIALOG = 5 }
	local raise = methods.Raise
	local function window(name, strata)
		local f = { strata = strata, shown = false }
		function f:IsShown() return self.shown end
		function f:GetFrameStrata() return self.strata end
		function f:Open() self.shown = true raise(self) end
		_G[name] = f
		return f
	end
	local function above(a, b)
		local x, y = RANK[a.strata], RANK[b.strata]
		if x ~= y then return x > y end
		return a.order > b.order
	end
	local shown = {}
	ns.WindowStrata = function()
		local best
		for _, f in ipairs(shown) do if f.shown and RANK[f.strata] > (RANK[best] or 0) then best = f.strata end end
		return best
	end
	local focus
	GetMouseFoci = function() return { focus } end
	local function tap(f)
		focus = f
		if f == hub and hub.toplevel then raise(hub) end
		ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
	end
	local function poll() for _, f in ipairs(made) do if f.kind == "ScrollFrame" and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0) end end end
	local character, options = window("CharacterFrame", "MEDIUM"), window("SettingsPanel", "HIGH")
	shown = { character, options }

	character:Open()
	Hub.Open("layout")
	poll()
	assert(above(hub, character), "the hub opens in front of an open window")
	character:Open()
	poll()
	assert(above(character, hub), "a window opened after the hub is in front of it")
	tap(character)
	assert(above(character, hub), "a tap on the window leaves it in front")
	tap(hub)
	assert(above(hub, character), "a tap on the hub brings it back")

	-- Blizzard's Options and Collections are one strata up; the Options page has a button that opens the hub.
	options:Open()
	poll()
	assert(above(options, hub), "Options opened after the hub is in front of it")
	tap(hub)
	assert(above(hub, options), "a tap brings it back over Options")
	Hub.Close()
	Hub.Open()
	assert(above(hub, options), "the hub opens in front of Options")
	options.shown = false
	character:Open()
	poll()
	assert(above(character, hub), "with Options gone a new window is in front again")
	character.shown = false

	ns.Confirm("Sure?", noop)
	assert(RANK[box.strata] > RANK.HIGH and box.toplevel, "the hub's own dialog stays above all of them")
	box:Hide()
	Hub.Close()
end
io.write("hub_spec ok\n")
