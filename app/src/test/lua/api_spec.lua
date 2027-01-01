-- Run: lua app/src/test/lua/api_spec.lua (from the repo root). ForeverGoAPI with the real Core, Beacon, Buttons and Windows, and an addon
-- that uses every function, misuses each one and fails while it holds the player's controls.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
local M = world.methods

-- What the frames of this client also have. Show and Hide reach the children, as in the game.
local function eachVisible(f, script)
	for _, child in ipairs(f:GetChildList({})) do
		if child.shown then
			if child.scripts[script] then child.scripts[script](child) end
			eachVisible(child, script)
		end
	end
end
local show, hide = M.Show, M.Hide
function M:Show()
	if self.shown then return end
	show(self)
	if self.isFrame and self:IsVisible() then eachVisible(self, "OnShow") end
end
function M:Hide()
	if not self.shown then return end
	local was = self:IsVisible()
	hide(self)
	if self.isFrame and was then eachVisible(self, "OnHide") end
end
local calls = {}
local visible, rect = M.IsVisible, M.GetRect
function M:IsVisible() calls[self] = (calls[self] or 0) + 1 return visible(self) end
function M:GetRect()
	if rawget(self, "broken") then error("Interface/AddOns/TestAddon/Main.lua:9: broken frame", 0) end
	return rect(self)
end
function M:GetSize() return self:GetWidth(), self:GetHeight() end
function M:GetEffectiveAlpha()
	local a, f = 1, self
	while f do a, f = a * f.alpha, rawget(f, "parent") end
	return a
end
function M:IsObjectType(kind) return self.kind == kind or kind == "Frame" and self.isFrame == true end
function M:GetSize() return self:GetWidth(), self:GetHeight() end
function M:GetChildren() return table.unpack(self:GetChildList({})) end
function M:GetNumPoints() return #self.points end
function M:GetSourceLocation() return rawget(self, "src") end
function M:IsToplevel() return rawget(self, "top") or false end
function M:SetToplevel(v) self.top = v end
function M:Raise() self.raised = (rawget(self, "raised") or 0) + 1 end
function M:Lower() end
function M:IsPassword() return rawget(self, "password") or false end
function M:GetTextInsets() return unpack(rawget(self, "insets") or { 3, 5, 0, 0 }) end
function M:SetTextInsets(...) self.insets = { ... } end
function M:GetHitRectInsets() return unpack(rawget(self, "hit") or { 0, 0, 0, 0 }) end
local focus
function M:HasFocus() return focus == self end
function GetCurrentKeyBoardFocus() return focus end
local function setFocus(box)
	local old = focus
	focus = box
	if old and old ~= box and old.scripts.OnEditFocusLost then old.scripts.OnEditFocusLost(old) end
end
function UpdateWindow() end
C_CVar = { SetTempCVar = function() end, RemoveTempCVar = function() end }
SetOverrideBinding = function() end
UIPanelWindows, UISpecialFrames, STANDARD_TEXT_FONT = {}, {}, "font"
function issecurevariable(name) return type(name) == "string" and name:find("^Auction") ~= nil end

-- The game's error handler, and an error tool in front of it.
local reported
local function gameHandler(text) reported[#reported + 1] = text end
local handler
function geterrorhandler() return handler end
function seterrorhandler(fn) handler = fn end
-- A script of an addon that fails: the game hands the error to the handler.
local function script(fn, ...) local ok, err = pcall(fn, ...) if not ok then handler(err) end end

local escape
function SetOverrideBindingClick(owner, _, key, target) if key == "ESCAPE" and owner.name == "ForeverGoWindowEscape" then escape = target end end
function ClearOverrideBindings(owner) if owner.name == "ForeverGoWindowEscape" then escape = nil end end

local SIGNAL = { asks = 1, controls = true, digits = true, voice = true, areas = true }
local FILES = {}
for _, file in ipairs(world.FILES) do FILES[#FILES + 1] = file end
FILES[#FILES + 1] = "Windows"
local ns, API, heard
local function boot(options)
	options = options or {}
	focus, escape, heard, reported, handler = nil, nil, {}, {}, gameHandler
	world.addons = { TestAddon = true, Other = true, testaddon = true }
	ns = world.boot({ files = FILES, char = options.char, screen = options.screen, pixels = options.pixels, screens = options.screens, portrait = options.portrait, core = { "Line", "Control", "Beacon", "Haptics", "API" }, setup = function(n)
		n.Hub = { AddPage = function() end, Refresh = function() end, Open = function() end, Close = function() end, IsOpen = function() return false end }
		n.ChatOpen = function() return false end
		n.app.signal = options.signal == nil and SIGNAL or options.signal or nil
		if options.setup then options.setup(n) end
	end })
	API = ForeverGoAPI
end
local function listen(addon)
	API.RegisterCallback(addon or "TestAddon", "STATUS", function(what, state, reason, frame)
		heard[#heard + 1] = ("%s %s%s"):format(what, state, reason and " " .. reason or "")
	end)
end
local function told(...)
	local want, got = table.concat({ ... }, ", "), table.concat(heard, ", ")
	heard = {}
	assert(got == want, ("heard: %s; wanted: %s"):format(got, want))
end
local function ticks(seconds) for _ = 1, math.floor(seconds / 0.05 + 0.5) do world.tick(0.05) end end

local function frame(w, h, x, y, parent, kind)
	local f = CreateFrame(kind or "Frame", nil, parent or UIParent)
	f.src = "Interface/AddOns/TestAddon/Main.lua:5"
	f:EnableMouse(true)
	f:SetSize(w or 400, h or 400)
	f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x or 700, -(y or 100))
	return f
end

-- What the app reads: the block, or an empty one.
local function asked() return ns.Asks and ns.Asks(focus) or { 0x41, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 } end
local function flags() return asked()[2] end

-- An error at the line of the caller, with the function's name, and nothing else changes.
local function wrong(name, text, ...)
	local args = table.pack(...)
	-- Not a tail call, which would drop the line.
	local fn = assert(load("local api, args = ...\n\nlocal a = api." .. name .. "(table.unpack(args, 1, args.n))\nreturn a", "@Interface/AddOns/TestAddon/Bad.lua"))
	local ok, err = pcall(fn, API, args)
	assert(not ok, name .. " took it: " .. text)
	assert(err:find("^Interface/AddOns/TestAddon/Bad%.lua:3: ForeverGoAPI%." .. name .. ": "), name .. ": the caller's line: " .. err)
	assert(err:find(text, 1, true), name .. ": " .. err .. "; wanted: " .. text)
end
local function refused(reason, ok, why) assert(ok == false and why == reason, ("%s %s; wanted: %s"):format(tostring(ok), tostring(why), reason)) end

-- Nobody uses it: no frame, no error handler, nothing on the line ----------------------------------------------------------------
boot()
assert(API.version == 1 and handler == gameHandler and ns.Asks == nil and not ForeverGoWindowEscape, "nothing until it is used")
local before = #world.frames
for _, name in ipairs({ "GetMode", "GetScreen" }) do API[name]() end
assert(API.Supports("HideControls") and API.Supports("numbers") and API.Supports("voice") and API.Supports("AddScrollArea") and API.Supports("RegisterWindow"))
assert(not API.Supports("SetInteractKey") and not API.Supports("version"), "not in it: the app has the key switched off")
assert(#world.frames == before and ns.Asks == nil and handler == gameHandler, "reading makes nothing")

-- Facts
assert(API.GetMode() == "touch")
local screen = API.GetScreen()
assert(screen.width == UIParent:GetWidth() and screen.height == 768 and screen.portrait == false and screen.dp == ns.Dp(1) and screen.area.left < screen.area.right)
screen.area.left = -1
assert(API.GetScreen().area.left ~= -1, "a table of its own each time")

-- Wrong arguments, each function -------------------------------------------------------------------------------------------------
local mine = frame()
local blizzard = CreateFrame("Frame", "AuctionHouseFrame", UIParent)
local inBlizzard = CreateFrame("Frame", nil, blizzard)
inBlizzard.src = "Interface/AddOns/Blizzard_AuctionHouseUI/Blizzard_AuctionHouse.lua:3"
local ours = frame()
ours.src = "Interface/AddOns/ForeverGo_Touch/Hub.lua:3"
local forbidden = setmetatable({}, { __index = function() error("forbidden object") end })
local box = frame(200, 30, 700, 200, nil, "EditBox")

for _, name in ipairs({ "RegisterCallback", "UnregisterCallback", "HideControls", "RegisterWindow", "AddScrollArea", "AddEditBox", "Vibrate", "AddMenuEntry", "RemoveMenuEntry" }) do
	for _, addon in ipairs({ "Unknown", 5, false }) do wrong(name, "addon must be the folder name of a loaded addon", addon) end
	wrong(name, "addon must be the folder name")
end
wrong("RegisterCallback", "event must be", "TestAddon", "FIGHT", print)
wrong("RegisterCallback", "event must be", "TestAddon")
wrong("RegisterCallback", "fn must be a function", "TestAddon", "MODE", "print")
wrong("UnregisterCallback", "event must be", "TestAddon", "x")
wrong("Supports", "feature must be a string")
for _, name in ipairs({ "HideControls", "RegisterWindow", "AddScrollArea" }) do
	for _, bad in ipairs({ false, 5, "UIParent", {}, forbidden }) do wrong(name, "frame must be a Frame", "TestAddon", bad, { stick = true }) end
	for _, bad in ipairs({ UIParent, WorldFrame, blizzard, inBlizzard, ours }) do wrong(name, "an addon's own", "TestAddon", bad, { stick = true }) end
end
wrong("HideControls", "what must be a table", "TestAddon", mine)
wrong("HideControls", 'no field "jump"', "TestAddon", mine, { jump = true })
wrong("HideControls", "what.stick must be a boolean", "TestAddon", mine, { stick = 1 })
wrong("HideControls", "stick or buttons", "TestAddon", mine, { stick = false })
wrong("ShowControls", "frame must be a Frame")
wrong("RegisterWindow", "options must be a table", "TestAddon", mine, "scale")
wrong("RegisterWindow", 'no field "size"', "TestAddon", mine, { size = 1 })
wrong("RegisterWindow", 'must be "scale" or "own"', "TestAddon", mine, { fit = "big" })
wrong("RegisterWindow", "child of UIParent", "TestAddon", frame(100, 100, 0, 0, mine))
local through = frame()
through:EnableMouse(false)
wrong("RegisterWindow", "mouse must be enabled", "TestAddon", through)
wrong("RegisterWindow", "must have a size", "TestAddon", frame(0, 0))
wrong("UnregisterWindow", "frame must be a Frame", 1)
wrong("RemoveScrollArea", "frame must be a Frame", {})
wrong("AddEditBox", "editBox must be a EditBox", "TestAddon", mine)
wrong("AddEditBox", 'no field "email"', "TestAddon", box, { email = true })
wrong("AddEditBox", "options.voice must be a boolean", "TestAddon", box, { voice = "yes" })
box.password = true
wrong("AddEditBox", "password", "TestAddon", box, { voice = true })
box.password = nil
ACTIVE_CHAT_EDIT_BOX = box
wrong("AddEditBox", "chat box", "TestAddon", box)
ACTIVE_CHAT_EDIT_BOX = nil
wrong("RemoveEditBox", "editBox must be a EditBox", mine)
wrong("Vibrate", "kind must be", "TestAddon", "long")
wrong("Vibrate", "kind must be", "TestAddon")
local function entry(changes)
	local e = { name = "Test", icon = "icon", onClick = function() end }
	for k, v in pairs(changes or {}) do if v == "none" then e[k] = nil else e[k] = v end end
	return e
end
wrong("AddMenuEntry", "entry must be a table", "TestAddon")
wrong("AddMenuEntry", "1 to 24 characters", "TestAddon", entry({ name = "" }))
wrong("AddMenuEntry", "1 to 24 characters", "TestAddon", entry({ name = ("n"):rep(25) }))
wrong("AddMenuEntry", "entry.icon must be", "TestAddon", entry({ icon = "none" }))
wrong("AddMenuEntry", "onClick or secure", "TestAddon", entry({ onClick = "none" }))
wrong("AddMenuEntry", "onClick or secure", "TestAddon", entry({ secure = function() end }))
wrong("AddMenuEntry", 'no field "key"', "TestAddon", entry({ key = "F" }))
assert(ns.Asks == nil and handler == gameHandler and not ForeverGoWindowEscape and flags() == 0, "a wrong call leaves nothing behind")
-- A frame with a name the game doesn't know, or none, and no file: an addon's.
-- Nor is each folder that begins with our name ours.
for _, src in ipairs({ false, "Interface/AddOns/ForeverGo_AuctionHouse/Window.lua:3" }) do
	mine.src = src or nil
	assert(API.HideControls("TestAddon", mine, { stick = true }) and API.ShowControls(mine))
end

-- The controls ---------------------------------------------------------------------------------------------------------------------
boot()
listen()
local panel = frame()
assert(API.HideControls("testaddon", panel, { stick = true }) == true and flags() == 1, "hidden, whatever the case of the name")
assert(API.HideControls("TestAddon", panel, { buttons = true }) and flags() == 2, "the later call counts")
assert(API.HideControls("Other", mine and frame(), { stick = true }) and flags() == 3, "two addons")
assert(API.ShowControls(panel) and flags() == 1)
API.HideControls("TestAddon", panel, { stick = true, buttons = true })
told()
panel:Hide()
assert(flags() == 1, "given back when it closes, at once")
told("HideControls revoked hidden")
panel:Show()
assert(flags() == 3)
told("HideControls active")

-- Not seen any more, without a script that says so.
local holder = frame(600, 600)
local inner = frame(400, 400, 700, 100, holder)
boot() listen()
holder = frame(600, 600)
inner = frame(400, 400, 700, 100, holder)
for name, change in pairs({
	["parent hidden"] = { function() holder:Hide() end, function() holder:Show() end, true },
	["parent faded"] = { function() holder:SetAlpha(0) end, function() holder:SetAlpha(1) end },
	["faded"] = { function() inner:SetAlpha(0.001) end, function() inner:SetAlpha(1) end },
	["off the screen"] = { function() inner:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 5000, 0) end, function() inner:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 700, -100) end },
	["tiny"] = { function() inner:SetSize(5, 5) end, function() inner:SetSize(400, 400) end },
}) do
	heard = {}
	assert(API.HideControls("TestAddon", inner, { stick = true, buttons = true }) and flags() == 3, name)
	change[1]()
	if not change[3] then ticks(0.7) end
	assert(flags() == 0, name .. ": given back")
	told("HideControls revoked hidden")
	refused("hidden", API.HideControls("TestAddon", inner, { stick = true }))
	change[2]()
	API.ShowControls(inner)
end

-- A hold is renewed, and only while there is one.
API.HideControls("TestAddon", inner, { stick = true })
local count = asked()[3]
ticks(2)
local renewed = (asked()[3] - count) % 256
assert(renewed >= 3 and renewed <= 5, "about two a second: " .. renewed)
API.ShowControls(inner)
ticks(0.3)
count = asked()[3]
ticks(2)
assert(flags() == 0 and asked()[3] == count, "nothing left to renew")

-- A fight ends it before the lockdown, and it does not come back by itself.
heard = {}
API.HideControls("TestAddon", inner, { stick = true })
world.fight(true)
assert(flags() == 0)
told("HideControls revoked fight")
refused("fight", API.HideControls("TestAddon", inner, { stick = true }))
inner:Hide() inner:Show()
told("HideControls refused fight")
world.fight(false)
assert(flags() == 0)
inner:Hide() inner:Show()
assert(flags() == 1)
told("HideControls active")
ns.SetSession(false, "pad")
assert(flags() == 0 and API.GetMode() == "controller")
told("HideControls revoked mode")
refused("mode", API.HideControls("TestAddon", inner, { stick = true }))

-- The icons go with what the app draws.
boot()
local keys = {}
for _, key in ipairs(ns.Buttons.keyFrames) do keys[key.key] = key end
panel = frame()
API.HideControls("TestAddon", panel, { stick = true })
assert(keys.CHAT.face.alpha == 0 and keys.JUMP.face.alpha == 1)
API.HideControls("TestAddon", panel, { buttons = true })
assert(keys.CHAT.face.alpha == 1 and keys.JUMP.face.alpha == 0)
API.ShowControls(panel)
assert(keys.CHAT.face.alpha == 1 and keys.JUMP.face.alpha == 1)

-- Failing while it holds ------------------------------------------------------------------------------------------------------------
-- The controls are back before the error handler runs, and the error arrives there, once.
local function failing(what, make)
	boot() listen()
	local p = frame()
	API.HideControls("TestAddon", p, { stick = true, buttons = true })
	API.HideControls("Other", frame(), { stick = true })
	local at
	local old = handler
	handler = function(text) at = flags() return old(text) end
	make(p)
	assert(#reported == 1 and reported[1]:find("boom") or reported[1]:find("broken"), what .. ": reported once: " .. #reported)
	assert(at == 1 or flags() == 1, what .. ": Other's stays, TestAddon's is gone")
	assert(flags() == 1, what)
	p:Hide() p:Show()
	assert(flags() == 1, what .. ": a new call is needed")
end
local function boom() error("Interface/AddOns/TestAddon/Main.lua:7: boom", 0) end
failing("its own script", function() script(boom) end)
failing("a callback", function()
	API.RegisterCallback("TestAddon", "MODE", boom)
	ns.kindWas = true
	local kind = ns.SessionKind
	ns.SessionKind = function() return "desktop" end
	ns.Fire("FWT_ENABLED")
	ns.SessionKind = kind
end)
failing("a menu entry", function()
	API.AddMenuEntry("TestAddon", entry({ onClick = boom }))
	world.click(ns.Buttons.railEntries["addon:testaddon"])
end)
failing("a frame that raises", function(p) p.broken = true ticks(0.7) p.broken = nil end)
failing("STATUS itself", function(p)
	API.RegisterCallback("TestAddon", "STATUS", boom)
	p:Hide() p:Show()
end)
-- One without a file in its text: a callback's own addon is known.
boot()
API.HideControls("TestAddon", frame(), { stick = true })
API.RegisterCallback("TestAddon", "SCREEN", function() error("no file", 0) end)
ns.Fire("FWT_SCREEN")
assert(flags() == 0 and #reported == 1)
-- Somebody else's error is not ours to act on.
boot()
API.HideControls("TestAddon", frame(), { stick = true })
script(function() error("Interface/AddOns/Third/Main.lua:1: boom", 0) end)
script(function() error({}) end)
assert(flags() == 1 and #reported == 2, "passed on, nothing dropped")
-- An error inside a call of the API is the caller's as well.
script(function() error("Interface/AddOns/testaddon/Main.lua:1: boom", 0) end)
assert(flags() == 0, "whatever the case of the folder")

-- Windows ---------------------------------------------------------------------------------------------------------------------------
boot() listen()
local window = frame(500, 400, 900, 50)
window:Hide()
assert(API.RegisterWindow("TestAddon", window) == true and escape == nil and ns.PanelRight() == nil)
window:Show()
ticks(0.2)
told("RegisterWindow active")
local left, _, right = world.rect(window)
assert(left < 60 and math.abs(ns.PanelRight() - right) < 1 and escape == "ForeverGoWindowEscape", "docked at the left, and Escape is its own")
assert(window.scale > 1 and window.top and asked()[7] == 0, "scaled; the docked edge is on the line already, so no area")

-- Open and closed: no tables, and one look at a closed one.
collectgarbage() collectgarbage()
window:Hide()
ticks(0.3)
assert(escape == nil and ns.PanelRight() == nil, "closed: gone from the line, Escape is the game's")
heard = {}
local more = {}
for i = 1, 20 do
	more[i] = frame()
	more[i]:Hide()
	API.RegisterWindow("TestAddon", more[i])
end
local getters = 0
local getWidth = M.GetWidth
M.GetWidth = function(self) if self == more[3] then getters = getters + 1 end return getWidth(self) end
ticks(0.2)
calls = {}
world.tick(0.02)
assert((calls[more[3]] or 0) <= 2 and getters == 0, "a closed window: IsVisible and nothing else")
M.GetWidth = getWidth

window:Show()
ticks(0.5)
local poll
for _, f in ipairs(world.frames) do
	local fn = f.scripts.OnUpdate
	local info = fn and debug.getinfo(fn, "S")
	if info and info.source:find("Windows.lua", 1, true) then poll = f end
end
-- The mock's own frames make tables (points), so what the poller makes is measured with frames that only give numbers.
for _, name in ipairs({ "GetWidth", "GetHeight", "GetLeft", "GetTop" }) do local v = window[name](window) window[name] = function() return v end end
local visibleWas = M.IsVisible
M.IsVisible = visible
poll.scripts.OnUpdate(poll, 0.02)
local function garbage()
	collectgarbage() collectgarbage() collectgarbage("stop")
	local kb = collectgarbage("count")
	for _ = 1, 10 do poll.scripts.OnUpdate(poll, 0.001) end
	local made = (collectgarbage("count") - kb) * 1024
	collectgarbage("restart")
	return made
end
local open = garbage()
window.shown = false
poll.scripts.OnUpdate(poll, 0.02)
local closed = garbage()
window.shown = true
poll.scripts.OnUpdate(poll, 0.02)
M.IsVisible = visibleWas
assert(open <= closed, ("an open window makes nothing per frame: %d bytes in ten frames, %d without it"):format(open, closed))
for _, name in ipairs({ "GetWidth", "GetHeight", "GetLeft", "GetTop" }) do window[name] = nil end

-- Escape closes the one in front.
local second = more[1]
second:Show()
ticks(0.2)
second.level, window.level = 1, 50
world.click(ForeverGoWindowEscape)
assert(second.shown and not window.shown, "the front one")
window:Show()
ticks(0.1)
second.level = 60
world.click(ForeverGoWindowEscape)
assert(not second.shown and window.shown, "the front one")
ticks(0.1)
assert(escape, "one is still open")
world.click(ForeverGoWindowEscape)
ticks(0.1)
assert(not window.shown and not escape)

-- A fight takes the dock and Escape, the window stays; opened again after the fight it docks again.
window:Show()
ticks(0.2)
heard = {}
world.fight(true)
assert(ns.PanelRight() == nil and window.shown and not escape)
told("RegisterWindow revoked fight")
ticks(0.5)
assert(ns.PanelRight() == nil and not escape)
world.fight(false)
ticks(0.5)
assert(ns.PanelRight() == nil, "not by itself")
window:Hide() ticks(0.1) window:Show() ticks(0.2)
assert(ns.PanelRight() and escape)
told("RegisterWindow active")
-- Opened in a fight: usable, but it takes nothing.
window:Hide() ticks(0.1) heard = {}
world.fight(true)
window:Show() ticks(0.2)
assert(ns.PanelRight() == nil)
told("RegisterWindow refused fight")
world.fight(false)
window:Hide() ticks(0.1) window:Show() ticks(0.2)

-- Faded, it doesn't keep the stick away.
heard = {}
window:SetAlpha(0)
ticks(0.5)
assert(ns.PanelRight() == nil, "nobody sees it")
told("RegisterWindow revoked hidden")
window:SetAlpha(1)
ticks(0.5)
assert(ns.PanelRight())
told("RegisterWindow active")
-- An error of its addon gives the stick back.
script(boom)
assert(ns.PanelRight() == nil)
told("RegisterWindow revoked error")
-- Its place, scale and layer are the addon's again.
local scaled = frame(500, 400, 900, 50)
scaled.scale, scaled.strata = 0.8, "HIGH"
API.RegisterWindow("TestAddon", scaled)
ticks(0.2)
assert(scaled.scale ~= 0.8)
API.UnregisterWindow(scaled)
assert(scaled.scale == 0.8 and scaled.strata == "HIGH" and scaled.top == false, "as it was")
assert(API.UnregisterWindow(scaled) and API.UnregisterWindow(frame()), "again, or never registered: nothing")

-- fit "own": the addon's place counts, at the right it is an area.
local own = frame(300, 300, 20, 100)
API.RegisterWindow("TestAddon", own, { fit = "own", escape = false })
window:Hide() ticks(0.3)
assert(own.scale == 1 and math.abs(ns.PanelRight() - 320) < 1 and not escape)
own:ClearAllPoints() own:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 1200, -100)
ticks(0.5)
assert(ns.PanelRight() == nil and asked()[7] > 0, "at the right")
-- A frame that raises takes its window out; the others go on.
reported = {}
own.broken = true
ticks(0.5)
own.broken = nil
assert(#reported == 1 and reported[1]:find("broken frame"), "reported once, not every frame")
window:Hide() ticks(0.1) window:Show() ticks(0.3)
assert(ns.PanelRight(), "the next one still docks")
UIPanelWindows = { TestPanel = { area = "left" } }
local listed = frame()
_G.TestPanel, listed.name = listed, "TestPanel"
ns.Fire("ADDON_LOADED", "TestAddon")
assert(ns.WindowTaken(listed))
wrong("RegisterWindow", "UIPanelWindows", "TestAddon", listed)
UIPanelWindows, TestPanel = {}, nil

-- The player has our windows off.
boot({ setup = function(n) local on = n.On n.On = function(k) return k ~= "dockLeft" and on(k) end end })
refused("setting", API.RegisterWindow("TestAddon", frame()))

-- Lists that scroll ------------------------------------------------------------------------------------------------------------------
boot() listen()
local W, H = UIParent:GetWidth(), UIParent:GetHeight()
-- left, top, right, bottom in 63rds of the screen.
local function area(n)
	local a = asked()
	local at = n == 2 and 8 or 5
	local v = a[at] * 65536 + a[at + 1] * 256 + a[at + 2]
	return math.floor(v / 262144), math.floor(v / 4096) % 64, math.floor(v / 64) % 64, v % 64
end
local lists = {}
for i = 1, 3 do
	lists[i] = frame(W / 63 * 10, H / 63 * 20, W / 63 * (10 * i), H / 63 * 7)
	lists[i]:Hide()
	assert(API.AddScrollArea("TestAddon", lists[i]))
end
lists[1]:Show() ticks(0.2)
assert(table.concat({ area(1) }, " ") == "10 7 20 27" and area(2) == 0, table.concat({ area(1) }, " "))
lists[2]:Show() ticks(0.2)
lists[3]:Show() ticks(0.2)
assert(area(1) == 30 and area(2) == 20, "the two opened last")
lists[3]:Hide() ticks(0.2)
assert(area(1) == 20 and area(2) == 10)
world.fight(true)
assert(asked()[7] == 0 and asked()[10] == 0, "none in a fight")
world.fight(false) ticks(0.2)
assert(area(1) == 20, "back after it")
lists[2]:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 3000, 0) ticks(0.2)
assert(asked()[7] == 0, "off the screen")
API.RemoveScrollArea(lists[1]) API.RemoveScrollArea(lists[2]) API.RemoveScrollArea(lists[3]) ticks(0.2)
assert(asked()[10] == 0 and asked()[7] == 0)
told()

-- Our own buttons over the app's controls (ns.SetOverlay: heal mode's arch and its toolbar): flag 16 and two areas, in a fight too, before
-- the areas of other addons. Nothing for an app that can't read the flag.
boot({ signal = { asks = 1, controls = true, digits = true, voice = true, areas = true, over = 1 } })
local function at(n) return frame(W / 63 * 10, H / 63 * 20, W / 63 * (10 * n), H / 63 * 7) end
local arch, second, list = at(1), at(2), at(3)
assert(API.AddScrollArea("TestAddon", list)) ticks(0.2)
assert(area(1) == 30 and flags() == 0)
world.fight(true)
ns.SetOverlay("heal", arch, second)
assert(flags() == 16 and area(1) == 10 and area(2) == 20, "at once, in a fight")
ns.SetOverlay("edit")
assert(flags() == 16, "only its owner takes it away")
local told16 = asked()[3] ticks(1)
assert(asked()[3] ~= told16, "renewed while it is open")
ns.SetOverlay("heal")
assert(flags() == 0 and asked()[7] == 0 and asked()[10] == 0, "gone at once, and the list stays away in the fight")
world.fight(false) ticks(0.2)
assert(area(1) == 30, "the addon's list is back")
ns.SetOverlay("edit", second) ns.SetOverlay("heal", arch) ns.SetOverlay("edit")
assert(flags() == 16 and area(1) == 10 and area(2) == 0, "the newer one stays")
boot()
ns.SetOverlay("heal", at(1))
assert(flags() == 0 and asked()[7] == 0, "an older app")

-- Edit boxes --------------------------------------------------------------------------------------------------------------------------
boot()
box = frame(200, 40, 700, 200, nil, "EditBox")
assert(API.AddEditBox("TestAddon", box, { numbers = true, voice = true }))
local mic = math.max(ns.Dp(32), math.min(ns.Dp(44), 40))
assert(math.abs(select(2, box:GetTextInsets()) - 5 - mic) < 0.01, "room for the microphone at its right end")
API.AddEditBox("TestAddon", box, { numbers = true, voice = true })
assert(math.abs(select(2, box:GetTextInsets()) - 5 - mic) < 0.01, "once")
assert(flags() == 0, "only with the focus")
setFocus(box) ticks(0.1)
assert(flags() == 12)
count = asked()[4]
setFocus(nil) setFocus(box) ticks(0.1)
assert(asked()[4] ~= count, "out and in again between two looks: another focus")
box.password = true
assert(flags() == 4, "a password box has no microphone")
box.password = nil
local plain = frame(200, 40, 700, 300, nil, "EditBox")
count = asked()[4]
setFocus(plain) ticks(0.1)
assert(flags() == 0 and asked()[4] ~= count, "another box gets nothing of it")
count = asked()[4]
API.AddEditBox("TestAddon", box, { voice = true })
assert(asked()[4] == count, "a call for a box without the focus drops nobody's words")
setFocus(box) ticks(0.1)
assert(flags() == 8)
API.RemoveEditBox(box)
assert(flags() == 0 and select(2, box:GetTextInsets()) == 5, "its own inset again")
assert(API.RemoveEditBox(box) and API.AddEditBox("TestAddon", plain), "no wish is fine")

-- Events ------------------------------------------------------------------------------------------------------------------------------
boot()
local log = {}
API.RegisterCallback("TestAddon", "SCREEN", function(...) log[#log + 1] = "screen" .. select("#", ...) end)
API.RegisterCallback("TestAddon", "MODE", function(mode) log[#log + 1] = mode end)
API.RegisterCallback("TestAddon", "TYPING", function(on) log[#log + 1] = tostring(on) end)
API.RegisterCallback("Other", "TYPING", function() log[#log + 1] = "other" API.UnregisterCallback("Other", "TYPING") end)
box = frame(200, 40, 700, 200, nil, "EditBox")
plain = frame(200, 40, 700, 300, nil, "EditBox")
setFocus(box) ticks(0.1)
setFocus(plain) ticks(0.1)
setFocus(nil) ticks(0.1)
ns.Fire("FWT_SCREEN")
ns.Fire("FWT_ENABLED")
ns.SetSession(false, "pad")
assert(table.concat(log, " ") == "true other false screen0 controller", table.concat(log, " "))
log = {}
for _, event in ipairs({ "SCREEN", "MODE", "TYPING", "STATUS" }) do assert(API.UnregisterCallback("TestAddon", event)) end
ns.Fire("FWT_SCREEN")
assert(#log == 0)

-- Vibration ---------------------------------------------------------------------------------------------------------------------------
boot()
local felt = {}
for _, name in ipairs({ "BeaconPress", "BeaconError", "BeaconStrong" }) do
	local real = ns[name]
	ns[name] = function() felt[#felt + 1] = name real() end
end
assert(API.Vibrate("TestAddon", "tap"))
refused("limit", API.Vibrate("Other", "strong"))
world.now = world.now + 0.2
assert(API.Vibrate("Other", "strong"))
world.now = world.now + 0.2
assert(API.Vibrate("TestAddon", "double"))
world.now = world.now + 0.1
refused("limit", API.Vibrate("TestAddon", "tap"))
assert(table.concat(felt, " ") == "BeaconPress BeaconStrong BeaconError", "one gate for all: " .. table.concat(felt, " "))
world.now = world.now + 0.75
assert(API.Vibrate("TestAddon", "tap"), "a second after the first")
world.now = world.now + 2
for _ = 1, 3 do assert(API.Vibrate("TestAddon", "tap")) world.now = world.now + 0.12 end
refused("limit", API.Vibrate("TestAddon", "double"))
assert(API.Vibrate("TestAddon", "tap"), "four are allowed, a double is two of them")
world.now = world.now + 2
world.fight(true)
refused("fight", API.Vibrate("TestAddon", "tap"))
world.fight(false)
ns.SetSession(false, "pad")
refused("mode", API.Vibrate("TestAddon", "tap"))

-- The menu ----------------------------------------------------------------------------------------------------------------------------
boot() listen()
local clicked, prepared = 0, 0
assert(API.AddMenuEntry("TestAddon", entry({ name = "Größe", active = true, onClick = function() clicked = clicked + 1 end })))
local button = ns.Buttons.railEntries["addon:testaddon"]
assert(button and button.text.text == "Größe" and button.shown ~= false, "in the menu")
world.click(button)
assert(clicked == 1)
API.AddMenuEntry("TestAddon", entry({ name = "New", onClick = function() clicked = clicked + 10 end }))
world.click(ns.Buttons.railEntries["addon:testaddon"])
assert(clicked == 11 and ns.Buttons.railEntries["addon:testaddon"] == button and button.text.text == "New", "the same button, changed")
wrong("AddMenuEntry", "made with onClick and stays so", "TestAddon", entry({ onClick = "none", secure = function() end }))
assert(API.AddMenuEntry("Other", { name = "Sec", icon = 5, secure = function(b) prepared = prepared + 1 b:SetAttribute("type", "macro") end }))
assert(prepared == 1 and ns.Buttons.railEntries["addon:other"].attrs.type == "macro", "a secure one, prepared once")
heard = {}
world.fight(true)
API.AddMenuEntry("TestAddon", entry({ name = "First" }))
API.AddMenuEntry("TestAddon", entry({ name = "Second" }))
assert(button.text.text == "New")
world.fight(false)
assert(button.text.text == "Second", "the last call counts")
told("AddMenuEntry waiting fight", "AddMenuEntry waiting fight", "AddMenuEntry active")
world.fight(true)
API.RemoveMenuEntry("TestAddon")
world.fight(false)
assert(not button.shown and ns.Buttons.railEntries["addon:other"].shown, "taken back")
-- Asked and taken back in the same fight.
heard = {}
world.fight(true)
API.AddMenuEntry("TestAddon", entry())
API.RemoveMenuEntry("TestAddon")
world.fight(false)
assert(not button.shown)
-- What waits ends with the mode.
world.fight(true)
API.AddMenuEntry("TestAddon", entry())
heard = {}
ns.SetSession(false, "pad")
told("AddMenuEntry revoked mode")
world.fight(false)
assert(not button.shown)
refused("mode", API.AddMenuEntry("TestAddon", entry()))

-- Two entries of one addon: each is changed, moved and taken back alone, one with onClick and one secure. A third is refused.
boot() listen()
clicked, prepared = 0, 0
local rail = ns.Buttons.railEntries
assert(API.AddMenuEntry("TestAddon", entry({ name = "Window", onClick = function() clicked = clicked + 1 end })))
assert(API.AddMenuEntry("TestAddon", { id = "pole", name = "Pole", icon = 5, secure = function(b) prepared = prepared + 1 b:SetAttribute("type", "macro") end }))
local first, second = rail["addon:testaddon"], rail["addon:testaddon:pole"]
assert(first and second and first ~= second and first.name ~= second.name and first.shown and second.shown)
assert(first.attrs.type == nil and second.attrs.type == "macro" and prepared == 1)
world.click(second)
assert(clicked == 0)
world.click(first)
assert(clicked == 1)
refused("limit", API.AddMenuEntry("TestAddon", entry({ id = "third" })))
assert(rail["addon:testaddon:third"] == nil and API.AddMenuEntry("Other", entry({ id = "pole" })), "another addon has its own two")
assert(API.AddMenuEntry("TestAddon", { id = "pole", name = "Weapons", icon = 6, active = true, secure = function() prepared = prepared + 1 end }))
assert(second.text.text == "Weapons" and first.text.text == "Window" and prepared == 1, "only this one is changed")
wrong("AddMenuEntry", "made with secure and stays so", "TestAddon", entry({ id = "pole" }))
wrong("AddMenuEntry", "entry.id must be a string", "TestAddon", entry({ id = 5 }))
for _, id in ipairs({ "", "two words", "a:b", ("n"):rep(25) }) do wrong("AddMenuEntry", "entry.id must be a word", "TestAddon", entry({ id = id })) end
wrong("RemoveMenuEntry", "id must be a word", "TestAddon", 5)
-- Each has its own place in the player's order, also after a reload.
-- The place in the list: row by row, from the left.
local function top(b) local l, t = world.rect(b) return t * 1e4 + l end
assert(top(first) < top(second), "in the order they came")
ns.char.menuOrder = { "addon:testaddon:pole", "gamemenu", "addon:testaddon" }
ns.Buttons.QueueRail()
world.update()
assert(top(second) < top(first), "the player's order")
API.RemoveMenuEntry("TestAddon", "pole")
assert(not second.shown and first.shown)
assert(API.AddMenuEntry("TestAddon", entry({ id = "third" })) and rail["addon:testaddon:third"].shown, "there is room again")
API.RemoveMenuEntry("TestAddon")
assert(not first.shown and rail["addon:testaddon:third"].shown and rail["addon:other:pole"].shown)
-- What waits in a fight counts too, and what is taken back there does not.
heard = {}
world.fight(true)
assert(API.AddMenuEntry("TestAddon", entry()))
refused("limit", API.AddMenuEntry("TestAddon", entry({ id = "fourth" })))
API.RemoveMenuEntry("TestAddon", "third")
assert(API.AddMenuEntry("TestAddon", entry({ id = "fourth" })))
world.fight(false)
assert(first.shown and rail["addon:testaddon:fourth"].shown and not rail["addon:testaddon:third"].shown)
told("AddMenuEntry waiting fight", "AddMenuEntry waiting fight", "AddMenuEntry active", "AddMenuEntry active")

-- An older app -------------------------------------------------------------------------------------------------------------------------
-- It has no `signal`: what needs it says so, what doesn't works, and nothing is painted beside the message.
for _, signal in ipairs({ false, { asks = 2, controls = true, digits = true, voice = true, areas = true }, { asks = 1 } }) do
	boot({ signal = signal })
	panel, box = frame(), frame(200, 40, 700, 200, nil, "EditBox")
	for _, feature in ipairs({ "HideControls", "AddScrollArea", "numbers", "voice" }) do assert(not API.Supports(feature), feature) end
	refused("app", API.HideControls("TestAddon", panel, { stick = true }))
	refused("app", API.AddScrollArea("TestAddon", panel))
	refused("app", API.AddEditBox("TestAddon", box, { voice = true }))
	assert(API.Supports("RegisterWindow") and API.RegisterWindow("TestAddon", panel) and API.Vibrate("TestAddon", "tap") and API.AddMenuEntry("TestAddon", entry()))
	ticks(1)
	assert(ns.PanelRight() and flags() == 0 and asked()[7] == 0 and select(2, box:GetTextInsets()) == 5)
end

-- The addon for the phone checks ----------------------------------------------------------------------------------------------------------
-- tools/ForeverGo_ApiTest, as the client loads it: each step of the list that this mock can do.
local TEST = "ForeverGo_ApiTest"
assert(not io.open("app/src/main/assets/wow/addons/" .. TEST .. "/ApiTest.lua"), "never packed into the app")
local file = assert(io.open("tools/" .. TEST .. "/ApiTest.lua"))
local source = file:read("*a")
file:close()
for _, word in ipairs({ "CastSpell", "RunMacro", "SendChat", "SecureHandler", "C_ChatInfo", "SetAttribute", "UseAction", "Target" }) do assert(not source:find(word, 1, true), "it does nothing in the world: " .. word) end
local chunk = assert(load(source, "@Interface/AddOns/" .. TEST .. "/ApiTest.lua"))

local realCreate = CreateFrame
local function start(options)
	CreateFrame = realCreate
	boot(options)
	world.addons[TEST] = true
	local made = {}
	CreateFrame = function(...)
		local f = realCreate(...)
		-- What a click on a menu button makes comes from the addon's file as well; ours are made by our files.
		if debug.getinfo(2, "S").source:find(TEST, 1, true) then
			f.src = "Interface/AddOns/" .. TEST .. "/ApiTest.lua:1"
			made[#made + 1] = f
		end
		return f
	end
	chunk(TEST, {})
	made[1].scripts.OnEvent(made[1], "PLAYER_LOGIN")
	local entryButton = ns.Buttons.railEntries["addon:forevergo_apitest"]
	assert(entryButton and #made == 1, "one entry, and nothing else before it is opened")
	return entryButton, made
end
local function testWindow(options)
	local menu, made = start(options)
	world.click(menu)
	local t = { menu = menu, window = made[2], boxes = {} }
	for _, f in ipairs(made) do
		if f.kind == "EditBox" then t.boxes[#t.boxes + 1] = f elseif f.kind == "ScrollFrame" then t.list = f elseif f.kind == "Button" then t[f.label.text] = f end
	end
	-- Its two lines of text are the only regions the spec can't reach by a frame.
	t.says = function(text) for _, f in ipairs(t.texts) do if f.text == text then return true end end return false end
	return t
end
local texts = {}
local createText = M.CreateFontString
function M:CreateFontString(...)
	local f = createText(self, ...)
	texts[#texts + 1] = f
	return f
end
local function says(t, text)
	t.texts = texts
	assert(t.says(text), "it shows: " .. text)
end

-- A and B: free, the controls go with it, and a fight brings them back.
local t = testWindow()
assert(t.window:IsShown() and flags() == 3 and ns.PanelRight() == nil)
says(t, "Answer: HideControls true")
local l, top, r, b = world.rect(t.window)
local room = API.GetScreen().area
assert(math.abs(l - room.left) < 1 and math.abs(r - room.right) < 1 and math.abs(top - room.top) < 1 and math.abs(b - room.bottom) < 1, "over the room for windows")
world.click(t.X)
assert(not t.window:IsShown() and flags() == 0)
says(t, "STATUS: HideControls revoked hidden")
world.click(t.menu)
assert(flags() == 3)
says(t, "STATUS: HideControls active")
world.fight(true)
assert(flags() == 0 and t.window:IsShown())
says(t, "STATUS: HideControls revoked fight")
world.fight(false)
assert(flags() == 0)
world.click(t.menu) world.click(t.menu)
assert(flags() == 3, "opened again")

-- D and E: digits in one box, the microphone in the other.
ticks(0.2)
setFocus(t.boxes[1]) ticks(0.1)
assert(flags() == 3 + 4)
setFocus(t.boxes[2]) ticks(0.1)
assert(flags() == 3 + 8)
setFocus(nil) ticks(0.1)

-- F: the list is an area right of the middle, and follows the finger within its ends.
local a = asked()
assert(a[7] > 0 and a[10] == 0, "one area")
local _, listTop, listRight = world.rect(t.list)
assert(listRight > UIParent:GetWidth() / 2, "it reaches into the right half")
t.list:SetVerticalScroll(0)
world.mouse = { listRight - 20, listTop + 200 }
t.list.scripts.OnMouseDown(t.list)
world.mouse = { listRight - 20, listTop + 80 }
world.tick(0.02)
assert(math.abs(t.list:GetVerticalScroll() - 120) < 1, "up by as much as the finger")
world.mouse = { listRight - 20, listTop + 900 }
world.tick(0.02)
assert(t.list:GetVerticalScroll() == 0)
t.list.scripts.OnMouseUp(t.list)

-- The vibrations show their answer.
world.now = world.now + 2
for _, kind in ipairs({ "tap", "double", "strong" }) do
	world.click(t[kind])
	says(t, "Answer: Vibrate " .. kind .. " true")
	world.now = world.now + 0.5
end

-- H: the error arrives under its name, the controls are back, and it has to ask again.
local errorButton = t["Raise an error"]
script(errorButton.scripts.OnClick, errorButton)
assert(#reported == 1 and reported[1]:find("AddOns/ForeverGo_ApiTest/ApiTest.lua:%d+: on purpose") and flags() == 0)
world.click(t.menu) world.click(t.menu)
assert(flags() == 0, "not by itself")

-- C and G: docked, Escape closes it; and free again it asks anew.
world.click(t["Now free"])
ticks(0.3)
assert(ns.PanelRight() and flags() == 0 and escape and t.window.scale ~= 1)
says(t, "Answer: RegisterWindow true")
world.fight(true)
assert(ns.PanelRight() == nil and t.window:IsShown() and not escape)
world.fight(false)
world.click(t.menu) ticks(0.1) world.click(t.menu) ticks(0.3)
assert(ns.PanelRight())
world.click(ForeverGoWindowEscape) ticks(0.1)
assert(not t.window:IsShown())
world.click(t.menu) ticks(0.1)
world.click(t["Now free"]) ticks(0.3)
assert(ns.PanelRight() == nil and flags() == 3 and t.window.scale == 1 and not escape)
assert(math.abs(world.rect(t.window) - room.left) < 1, "at its own place again")

-- J: the offer does nothing, and a fight has the player's own button back at once.
heard = {}
world.click(t.Offer)
says(t, "Answer: SetMainAction true")
local own = ns.Wheel.main.attrs
assert(own.type == "none" and ns.Wheel.Picked() == "1" and own.spell == nil and own.macrotext == nil)
world.combat = true world.update()
assert(own.type == "macro" and ns.Wheel.Picked() == "own")
world.combat = false world.update()
world.click(t.Offer)
says(t, "Answer: ClearMainAction true")
assert(ns.Wheel.Picked() == "own")

-- K: with this app the key is not there. L: three buttons, of which only the first says something.
world.click(t.Interact)
says(t, "Answer: SetInteractKey false needs Row first")
world.click(t.Row)
says(t, "Answer: AddElement true")
local row = world.named.ForeverGoAddon_forevergo_apitest_row
local buttons = { row:GetChildren() }
assert(row:IsVisible() and #buttons == 3 and buttons[2]:IsProtected())
for i, one in ipairs(buttons) do assert(math.abs(one:GetWidth() - ns.Dp(32)) < 1 and (i == 1 or world.rect(one) >= select(3, world.rect(buttons[i - 1])))) end
assert(next(buttons[2].attrs or {}) == nil, "the secure one has no action")
world.click(buttons[1])
says(t, "Answer: plain button, tap 1")
world.click(t.Interact)
says(t, "Answer: SetInteractKey false app")
world.click(t.Row)
assert(not row:IsVisible())
world.click(t.Row)
assert(row:IsVisible())

-- Everything stays in the window and apart, also upright.
for _, screen in ipairs({ { w = 3120, h = 1440, density = 3.75, cutout = 0 }, { w = 1440, h = 3120, density = 3.75, cutout = 0 } }) do
	local upright = screen.h > screen.w
	local menu, made = start({ screen = screen, pixels = { screen.w, screen.h }, portrait = upright, screens = upright and { { w = 3120, h = 1440, density = 3.75, cutout = 0 } } or nil })
	assert(API.GetScreen().portrait == upright)
	world.click(menu)
	local wl, wt, wr, wb = world.rect(made[2])
	local seen = {}
	for i = 3, #made do
		local f = made[i]
		if f.parent == made[2] then
			local fl, ft, fr, fb = world.rect(f)
			assert(fl >= wl - 1 and ft >= wt - 1 and fr <= wr + 1 and fb <= wb - 36 * ns.Dp(1) + 1, "inside, over the two lines of text")
			assert(fr - fl >= ns.Dp(32) and fb - ft >= ns.Dp(32), "big enough for a finger")
			for _, o in ipairs(seen) do assert(fr <= o[1] + 1 or fl >= o[3] - 1 or fb <= o[2] + 1 or ft >= o[4] - 1, "apart") end
			seen[#seen + 1] = { fl, ft, fr, fb }
		end
	end
	assert(#seen == 12, #seen)
end
-- K with an app that sends the key: the question, then Interact on the third button, and never in a fight.
t = testWindow({ signal = { asks = 1, controls = true, digits = true, voice = true, areas = true, interact = true } })
world.click(t.Row)
world.click(t.Interact)
says(t, "STATUS: SetInteractKey waiting asked")
assert(ns.InteractKey.Bytes() == nil and world.named.ForeverGoInteractQuestion:IsShown())
world.click(world.named.ForeverGoInteractQuestion.yes)
says(t, "STATUS: SetInteractKey active")
local place, third = ns.InteractKey.Bytes(), select(3, world.named.ForeverGoAddon_forevergo_apitest_row:GetChildren())
assert(math.abs((place[5] * 256 + place[6]) / 65535 * UIParent:GetWidth() - world.rect(third)) < 1)
assert(world.bindings["CTRL-SHIFT-F2"] == "INTERACTTARGET")
world.fight(true)
assert(ns.InteractKey.Bytes() == nil and world.bindings["CTRL-SHIFT-F2"] == "CLICK ForeverGoInteractNothing:LeftButton")
world.fight(false)
world.click(t.Interact)
says(t, "Answer: ClearInteractKey true")
assert(ns.InteractKey.Bytes() == nil)
CreateFrame = realCreate
-- Without ForeverGo, as on a PC, it does nothing.
ForeverGoAPI = nil
chunk(TEST, {})

io.write("api_spec ok\n")
