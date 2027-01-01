-- Run: lua app/src/test/lua/api_buttons_spec.lua (from the repo root). The second part of ForeverGoAPI: buttons on the screen, the main button's
-- offers and the Interact key, with the real wheel, Portrait mode and Edit Mode, and an addon that fails and one that misuses it.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
local M = world.methods

-- What the frames of this client also have. Show and Hide reach the children.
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
function M:GetSize() return self:GetWidth(), self:GetHeight() end
function M:GetChildren() return table.unpack(self:GetChildList({})) end
function M:GetNumPoints() return #self.points end
function M:GetEffectiveAlpha()
	local a, f = 1, self
	while f do a, f = a * f.alpha, rawget(f, "parent") end
	return a
end
function M:IsObjectType(kind) return self.kind == kind or kind == "Frame" and self.isFrame == true end
function M:GetSourceLocation() return rawget(self, "src") end
function M:SetToplevel() end
function M:Raise() end
UIPanelWindows, UISpecialFrames, STANDARD_TEXT_FONT = {}, {}, "font"
C_CVar = { SetTempCVar = function() end, RemoveTempCVar = function() end }
SetOverrideBinding = function() end
SetOverrideBindingClick, ClearOverrideBindings = function() end, function() end
function GetCurrentKeyBoardFocus() end
function issecurevariable(name) return type(name) == "string" and name:find("^Blizzard") ~= nil end
local reported, handler
function geterrorhandler() return handler end
function seterrorhandler(fn) handler = fn end

local KEY, NOTHING = "CTRL-SHIFT-F2", "CLICK ForeverGoInteractNothing:LeftButton"
local LANDSCAPE, UPRIGHT = { w = 3120, h = 1440, density = 3.75, cutout = 0 }, { w = 1440, h = 3120, density = 3.75, cutout = 0 }
local ns, API, heard
local function boot(options)
	options = options or {}
	heard, reported, handler = {}, {}, function(text) reported[#reported + 1] = text end
	world.addons = { TestAddon = true, testaddon = true, Other = true, other = true }
	local screen = options.upright and UPRIGHT or LANDSCAPE
	ns = world.boot({
		char = options.char, db = options.db, forms = options.forms, screen = screen, pixels = { screen.w, screen.h }, screens = { LANDSCAPE }, portrait = true, core = { "Line", "Control", "Beacon", "Haptics", "API" },
		setup = function(n)
			n.Hub = { AddPage = function() end, Refresh = function() end, Open = function() end, Close = function() end, IsOpen = function() return false end }
			n.ChatOpen = function() return false end
			n.app.signal = { asks = 1, controls = true, digits = true, voice = true, areas = true, interact = options.key ~= false or nil }
		end,
	})
	API = ForeverGoAPI
	for _, addon in ipairs({ "TestAddon", "Other" }) do
		API.RegisterCallback(addon, "STATUS", function(what, state, reason) heard[#heard + 1] = ("%s%s %s%s"):format(addon == "Other" and "Other: " or "", what, state, reason and " " .. reason or "") end)
	end
end
local function told(...)
	local want, got = table.concat({ ... }, ", "), table.concat(heard, ", ")
	heard = {}
	assert(got == want, ("heard: %s; wanted: %s"):format(got, want))
end
-- Timers run at once, unless a part of this sets world.timers.
local function later()
	if world.timers then world.later(2) end
	world.update()
end
local function ticks(seconds) for _ = 1, math.floor(seconds / 0.05 + 0.5) do world.tick(0.05) end end
local function wrong(name, text, ...)
	local args = table.pack(...)
	local fn = assert(load("local api, args = ...\n\nlocal a = api." .. name .. "(table.unpack(args, 1, args.n))\nreturn a", "@Interface/AddOns/TestAddon/Bad.lua"))
	local ok, err = pcall(fn, API, args)
	assert(not ok, name .. " took it: " .. text)
	assert(err:find("^Interface/AddOns/TestAddon/Bad%.lua:3: ForeverGoAPI%." .. name .. ": "), name .. ": the caller's line: " .. err)
	assert(err:find(text, 1, true), name .. ": " .. err .. "; wanted: " .. text)
end
local function refused(reason, ok, why) assert(ok == false and why == reason, ("%s %s; wanted: %s"):format(tostring(ok), tostring(why), reason)) end
local function theirs(kind, parent, template)
	local f = CreateFrame(kind, nil, parent, template)
	f.src = "Interface/AddOns/TestAddon/Main.lua:5"
	return f
end
local function button(w, x, y, parent)
	local b = theirs("Button", parent or UIParent)
	b:SetSize(w or 80, w or 80)
	b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x or 700, -(y or 300))
	return b
end
local function copy(t, changes)
	local out = {}
	for k, v in pairs(t) do out[k] = v end
	for k, v in pairs(changes or {}) do if v == "none" then out[k] = nil else out[k] = v end end
	return out
end

-- The main button ------------------------------------------------------------------------------------------------------------------
local FREE = { when = "[@target,noexists]", spell = "Fishing", icon = 136245, caption = "Fish" }
local function main() return ns.Wheel.main.attrs end
local OWN
-- A quest window with one step in it, open or closed.
local function quest(on)
	ns.Context.QuestStep = function() return on and not world.combat and { caption = "Accept", icon = "quest" } or nil end
	ns.Context.Paint()
end

-- A fight first: the player's own button is back in the same moment, from the drivers alone, whatever normal code does.
boot()
OWN = ns.Wheel.CTX_MACRO
assert(main().type == "macro" and main().macrotext == OWN.none and ns.Wheel.Picked() == "own")
assert(API.SetMainAction("TestAddon", { FREE }) == true)
told()
assert(main().type == "spell" and main().spell == "Fishing" and main().macrotext == nil and ns.Wheel.Picked() == 1)
assert(ns.Context.Kind() == "offer" and ns.Wheel.main.icon.texture == 136245, "its picture")
local fire = ns.Fire
ns.Fire = function() end
world.combat = true
world.update()
assert(main().type == "macro" and main().macrotext == OWN.none and main().spell == nil, "own in the fight, without any event")
world.setTarget(true)
assert(main().macrotext == OWN.harm, "and it follows the target there")
world.target, world.combat = false, false
world.update()
ns.Fire = fire
assert(main().type == "spell", "back after it")
world.fight(true)
assert(ns.Context.Kind() ~= "offer", "nor its picture")
API.SetMainAction("TestAddon", { copy(FREE, { spell = 7620 }) })
told("SetMainAction waiting fight")
assert(main().type == "macro", "nothing in the fight")
world.fight(false)
assert(main().spell == "Spell 7620", "what is on ends with a second tap too (Slotless.ByName)")
world.harmful = { [7620] = true } ns.Fire("SPELLS_CHANGED")
assert(main().spell == 7620, "harmful: by its number")
world.harmful = nil ns.Fire("SPELLS_CHANGED")
told("SetMainAction active")
world.fight(true)
API.ClearMainAction("TestAddon")
world.fight(false)
assert(main().type == "macro" and ns.Wheel.Picked() == "own")
told()

-- The first condition that holds, each kind, and the own button without one.
API.SetMainAction("TestAddon", {
	{ when = "[channeling:Fishing]", none = true, icon = 1, caption = "Wait" },
	{ when = "[pet][group]", item = 6948, icon = 2 },
	{ when = "[@target,noexists]", macro = "/dance", icon = 3 },
})
assert(main().type == "macro" and main().macrotext == "/dance")
world.group = true world.update()
assert(main().type == "item" and main().item == "item:6948" and main().macrotext == nil)
world.channeling = "Fishing" world.update()
assert(main().type == "none" and main().item == nil, "a tap does nothing")
world.channeling, world.group = false, false
world.setTarget(true)
assert(main().type == "macro" and main().macrotext == OWN.harm)
world.setTarget(false)

-- A quest step is before it; Edit Mode keeps the type away and gives the right one back.
quest(true)
assert(main().type == "none" and ns.Wheel.Picked() == "quest")
quest(false)
assert(main().macrotext == "/dance")
ns.SetEditing(true)
assert(main().type == nil)
API.SetMainAction("TestAddon", { FREE })
assert(main().type == nil and main()["fwt-type"] == "spell", "no action while editing")
ns.SetEditing(false)
assert(main().type == "spell" and main().spell == "Fishing")

-- Two addons: the last one has it, a change keeps the order, and the other is back when it ends.
API.SetMainAction("Other", { copy(FREE, { spell = "Other spell" }) })
assert(main().spell == "Other spell")
told("SetMainAction displaced")
API.SetMainAction("TestAddon", { copy(FREE, { spell = "New" }) })
assert(main().spell == "Other spell")
API.ClearMainAction("Other")
assert(main().spell == "New")
told("SetMainAction active")

-- A failing addon loses it, the others don't.
API.SetMainAction("Other", { copy(FREE, { spell = "Other spell" }) })
told("SetMainAction displaced")
ns.AddonFault("other", "boom")
assert(main().spell == "New" and #reported == 1)
told("SetMainAction active", "Other: SetMainAction revoked error")

-- The wheel hidden, the grid, and another mode.
local mains = {}
API.RegisterCallback("TestAddon", "MAIN", function(on) mains[#mains + 1] = tostring(on) end)
ns.Set("wheel", false) world.update()
assert(main().type == "macro")
told("SetMainAction waiting hidden")
ns.Set("wheel", true) world.update()
assert(main().spell == "New")
told("SetMainAction active")
ns.Grid.SetMode("grid") world.update()
assert(main().type == "macro", "no button of the grid changes")
told("SetMainAction waiting hidden")
ns.Grid.SetMode("wheel") world.update()
told("SetMainAction active")
assert(table.concat(mains, " ") == "true false true false true", table.concat(mains, " "))
ns.SetSession(false, "pad")
told("SetMainAction revoked mode")
assert(mains[#mains] == "false")
refused("mode", API.SetMainAction("TestAddon", { FREE }))

-- What is wrong with it.
boot()
wrong("SetMainAction", "addon must be", "Unknown", { FREE })
wrong("SetMainAction", "actions must be a table", "TestAddon")
wrong("SetMainAction", "a list of 1 to 4", "TestAddon", {})
wrong("SetMainAction", "a list of 1 to 4", "TestAddon", { FREE, FREE, FREE, FREE, FREE })
wrong("SetMainAction", "a list of 1 to 4", "TestAddon", FREE)
for _, when in ipairs({ "", "combat", "[combat] 1; [pet]", "[pet]; own", "[pet", "[pe[t]]", "[pet] x", "[pet]\n/dance" }) do
	wrong("SetMainAction", "actions[1].when must be macro conditions", "TestAddon", { copy(FREE, { when = when }) })
	wrong("SetInteractKey", "when must be macro conditions", "TestAddon", button(), when)
end
wrong("SetMainAction", "actions[1].when", "TestAddon", { copy(FREE, { when = "none" }) })
wrong("SetMainAction", "actions[2] needs spell", "TestAddon", { FREE, copy(FREE, { spell = "none" }) })
wrong("SetMainAction", "may have only one", "TestAddon", { copy(FREE, { interact = true }) })
wrong("SetMainAction", "icon must be", "TestAddon", { copy(FREE, { icon = "none" }) })
wrong("SetMainAction", "at most 12", "TestAddon", { copy(FREE, { caption = "Thirteen char" }) })
wrong("SetMainAction", 'no field "key"', "TestAddon", { copy(FREE, { key = "F" }) })
assert(API.SetMainAction("TestAddon", { copy(FREE, { caption = ("Ö"):rep(12) }) }), "letters, not bytes")
API.ClearMainAction("TestAddon")
-- Text of an addon's is a value, never code of a snippet's.
API.SetMainAction("TestAddon", { copy(FREE, { spell = ']] error("x") [["' }) })
assert(main().spell == ']] error("x") [["')

-- The Interact key -----------------------------------------------------------------------------------------------------------------------
-- Switched off in the app: nothing of it is there.
boot({ key = false })
assert(not API.Supports("SetInteractKey"))
refused("app", API.SetInteractKey("TestAddon", button(), "[]"))
refused("app", API.SetMainAction("TestAddon", { { when = "[]", interact = true, icon = 1 } }))
assert(API.SetMainAction("TestAddon", { FREE }) and not ForeverGoInteract and world.bindings[KEY] == nil, "and an offer without it works")

local function bytes() return ns.InteractKey.Bytes() end
local function bound() return world.bindings[KEY] == "INTERACTTARGET" end
local function question() return ForeverGoInteractQuestion and ForeverGoInteractQuestion:IsShown() and ForeverGoInteractQuestion or nil end

boot()
assert(API.Supports("SetInteractKey") and not ForeverGoInteract)
local bobber = button()
assert(API.SetInteractKey("TestAddon", bobber, "[@target,noexists]") == true)
told("SetInteractKey waiting asked")
local q = question()
assert(q and q.text.text == "testaddon wants its buttons to press Interact." and not bound() and not bytes(), "nothing before the answer")
-- One question at a time; closing one grants and saves nothing.
API.SetInteractKey("Other", button(80, 900), "[@target,noexists]")
assert(q.text.text:find("^testaddon"))
world.click(q.close)
assert(ns.InteractKey.Answer("testaddon") == nil and question() and q.text.text:find("^other"), "then the next")
told("Other: SetInteractKey waiting asked", "SetInteractKey revoked asked")
refused("setting", API.SetInteractKey("TestAddon", bobber, "[@target,noexists]"))
world.click(q.no)
assert(ns.InteractKey.Answer("other") == false and not question() and not bound())
told("Other: SetInteractKey revoked setting")
refused("setting", API.SetInteractKey("Other", bobber, "[@target,noexists]"))
-- The saved Yes of another day.
local db = ns.db
boot({ db = db })
assert(ns.InteractKey.Answer("other") == false and ns.InteractKey.Answer("testaddon") == nil)
bobber = button()
API.SetInteractKey("TestAddon", bobber, "[@target,noexists]")
q = question()
-- A fight closes the question, and it is back after it.
world.fight(true)
assert(not question())
world.fight(false)
assert(question() and ns.InteractKey.Answer("testaddon") == nil)
heard = {}
world.click(q.yes)
assert(ns.InteractKey.Answer("testaddon") == true and bound() and bytes() and ns.IsDirty())
told("SetInteractKey active")

-- What the app reads: its own block, right of the asks, with the place of the button.
local b = bytes()
local l, t, r, bottom = world.rect(bobber)
local function share(n) return (b[n] * 256 + b[n + 1]) / 65535 end
assert(b[1] == 0x4B and b[2] == 1 and #b == 14)
for i, v in ipairs({ l / UIParent:GetWidth(), t / 768, r / UIParent:GetWidth(), bottom / 768 }) do assert(math.abs(share(3 + 2 * i) - v) < 1e-4, "edge " .. i) end
local owner, count = b[3], b[4]
ticks(2)
assert(b[3] == owner and (b[4] - count) % 256 >= 3 and (b[4] - count) % 256 <= 5, "renewed about twice a second")

-- A fight first: unbound by the driver alone, and nothing to tap at once.
fire = ns.Fire
ns.Fire = function() end
world.combat = true
world.update()
assert(world.bindings[KEY] == NOTHING, "a late key meets the button that does nothing")
world.combat = false
world.update()
ns.Fire = fire
world.fight(true)
assert(world.bindings[KEY] == NOTHING and not bytes())
API.SetInteractKey("TestAddon", bobber, "[]")
told("SetInteractKey waiting fight")
world.update()
assert(not bound() and not bytes())
world.fight(false)
assert(bound() and bytes())
told("SetInteractKey active")
API.SetInteractKey("TestAddon", bobber, "[@target,noexists]")
owner = bytes()[3]
world.setTarget(true)
assert(not bound() and not bytes(), "only while the condition holds")
world.setTarget(false)
assert(bound() and bytes()[3] ~= owner, "another owner number after a break")

-- Hidden, in Edit Mode, too small, too large, and another addon's.
bobber:Hide()
assert(not bound() and not bytes())
told("SetInteractKey waiting hidden")
bobber:Show()
assert(bound() and bytes())
ns.Fire("FWT_EDIT", true)
assert(not bound() and not bytes())
ns.Fire("FWT_EDIT", false)
assert(bound())
heard = {}
bobber:SetSize(20, 20) ticks(0.2)
assert(not bytes() and not bound(), "too small for a finger")
told("SetInteractKey waiting size")
ticks(1)
told()
API.SetInteractKey("TestAddon", bobber, "[@target,noexists]")
assert(not bytes() and not bound())
told()
bobber:Hide()
told("SetInteractKey waiting hidden")
bobber:Show()
told("SetInteractKey waiting size")
world.fight(true)
bobber:SetSize(700, 700) ticks(0.2)
told()
world.fight(false)
told("SetInteractKey active")
ticks(0.2)
b = bytes()
assert(math.abs(share(9) - share(5)) * UIParent:GetWidth() <= ns.Dp(120), "the middle of a large one")
bobber:SetSize(80, 80) ticks(0.2)
heard = {}
ns.InteractKey.SetAnswer("other", true)
local second = button(80, 900)
API.SetInteractKey("Other", second, "[]")
told("SetInteractKey displaced")
b = bytes()
assert(math.abs(share(5) * UIParent:GetWidth() - 900) < 1, "the last one that asked")

-- The main button is before both, and only while its action is Interact.
API.SetMainAction("TestAddon", { { when = "[channeling:Fishing]", interact = true, icon = 1, caption = "Reel in" }, FREE })
assert(math.abs(share(5) * UIParent:GetWidth() - 900) < 1 and main().type == "spell")
world.channeling = "Fishing" world.update()
assert(main().type == "none" and ns.Wheel.main.caption == nil and bound() and share(5) * UIParent:GetWidth() > 1000)
quest(true)
assert(math.abs(share(5) * UIParent:GetWidth() - 900) < 1, "a quest step takes it back")
quest(false)
world.channeling = false world.update()
API.ClearInteractKey("Other")
told("SetInteractKey active")

-- A main button too small for a finger: an offer with Interact waits, one without it stands.
API.SetMainAction("TestAddon", { { when = "[]", interact = true, icon = 1, caption = "Reel in" } })
assert(main().type == "none" and bound())
heard = {}
local insets, wide = ns.Wheel.mainInsets, ns.Wheel.main:GetWidth()
ns.Wheel.mainInsets = { left = wide / 2 - 5, right = wide / 2 - 5, top = 0, bottom = 0 }
ticks(0.2)
told("SetMainAction waiting size")
assert(main().type == "macro" and share(5) * UIParent:GetWidth() < 1000, "the own button, and the key is for the addon's button again")
API.SetMainAction("Other", { FREE })
assert(main().spell == "Fishing")
API.ClearMainAction("Other")
ns.Wheel.mainInsets = insets
ticks(0.2)
told("SetMainAction active")
assert(main().type == "none" and bound())
API.SetMainAction("TestAddon", { { when = "[channeling:Fishing]", interact = true, icon = 1, caption = "Reel in" }, FREE })

-- No on our page ends all of it, an offer without Interact stays, and a Yes counts from the next call.
API.SetMainAction("Other", { FREE })
heard = {}
ns.InteractKey.SetAnswer("testaddon", false)
assert(not bound() and not bytes() and main().spell == "Fishing")
told("SetInteractKey revoked setting", "SetMainAction revoked setting")
ns.InteractKey.SetAnswer("other", false)
told()
ns.InteractKey.SetAnswer("testaddon", true)
assert(not bound())
API.SetInteractKey("TestAddon", bobber, "[]")
assert(bound())
local names = {}
for _, entry in ipairs(ns.InteractKey.List()) do names[#names + 1] = entry.name .. " " .. tostring(entry.allow) end
assert(table.concat(names, ", ") == "other false, testaddon true")

-- A failing addon, and the mode.
heard = {}
ns.AddonFault("testaddon", "boom")
assert(not bound() and not bytes())
told("SetInteractKey revoked error")
API.SetInteractKey("TestAddon", bobber, "[]")
ns.SetSession(false, "pad")
assert(not bound() and not bytes())
told("SetInteractKey revoked mode", "Other: SetMainAction revoked mode")
wrong("SetInteractKey", "button must be a Button", "TestAddon", theirs("Frame", UIParent), "[]")
wrong("SetInteractKey", "an addon's own", "TestAddon", CreateFrame("Button", "BlizzardButton", UIParent), "[]")

-- Buttons on the screen -----------------------------------------------------------------------------------------------------------------
-- An addon with n buttons in a row, secure ones.
local function maker(n, log, size)
	local e = { made = 0, layouts = 0, buttons = {} }
	e.options = {
		name = "Test row",
		create = function(frame)
			e.made, e.frame = e.made + 1, frame
			for i = 1, n do e.buttons[i] = theirs("Button", frame, "SecureActionButtonTemplate") end
		end,
		layout = function(frame, info)
			e.layouts, e.info = e.layouts + 1, info
			local side = size and ns.Dp(size) or info.size
			local pitch = side + info.gap
			frame:SetSize(info.standing and side or n * pitch - info.gap, info.standing and n * pitch - info.gap or side)
			for i, b in ipairs(e.buttons) do
				b:SetSize(side, side)
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", frame, "TOPLEFT", info.standing and 0 or (i - 1) * pitch, info.standing and -(i - 1) * pitch or 0)
			end
		end,
	}
	return e
end
local function inside(a, b, what) assert(a[1] >= b[1] - 0.5 and a[2] >= b[2] - 0.5 and a[3] <= b[3] + 0.5 and a[4] <= b[4] + 0.5, what) end
local function apart(a, b, what) assert(a[3] <= b[1] + 0.5 or a[1] >= b[3] - 0.5 or a[4] <= b[2] + 0.5 or a[2] >= b[4] - 0.5, what) end

-- A fight first: made after it, and on the way back from portrait in a fight the buttons are at their places at once.
boot()
local row = maker(3)
world.fight(true)
assert(API.AddElement("TestAddon", "row", row.options) == true and row.made == 0)
told("AddElement waiting fight")
world.fight(false)
assert(row.made == 1 and row.layouts > 0 and row.frame:IsVisible())
told("AddElement active")
local W, H = ns.Screen()
local box = { world.rect(row.frame) }
inside(box, { 0, 0, W, H }, "on the screen")
apart(box, { W / 2 - 0.2 * H, 0.25 * H, W / 2 + 0.2 * H, 0.85 * H }, "off the character")
local loot = ns.HudRects().loot
apart(box, { loot.l, loot.t, loot.r, loot.b }, "off the loot window")
for _, f in ipairs(world.frames) do
	if f.mouse and f:IsVisible() and type(f.name) == "string" and world.rect(f) and f.parent ~= row.frame then apart(box, { world.rect(f) }, "off " .. f.name) end
end
assert(row.info.size == ns.Dp(32) and row.info.portrait == false and row.info.square == false and row.info.standing == false and row.info.editing == false)

local places = {}
for i, one in ipairs(row.buttons) do places[i] = { world.rect(one) } end
local function turn(on)
	world.resize(on and UPRIGHT.w or LANDSCAPE.w, on and UPRIGHT.h or LANDSCAPE.h)
	world.click(ForeverGoUprightSwap, on and "UPRIGHT_ON" or "UPRIGHT_OFF")
	if not world.combat then later() end
end
local function same(list, want, what)
	for i, one in ipairs(list) do for n, v in ipairs({ world.rect(one) }) do assert(math.abs(v - want[i][n]) < 0.6, ("%s: button %d edge %d: %.1f, was %.1f"):format(what, i, n, v, want[i][n])) end end
end
turn(true)
assert(row.info.portrait and row.frame:IsVisible())
local dp = ns.Dp(1)
W, H = ns.Screen()
box = { world.rect(row.frame) }
assert(math.abs(box[1] - 48 * dp) < 1 and math.abs(box[4] - (H - 250 * dp)) < 1, "the row over the stick")
world.fight(true)
turn(false)
same(row.buttons, places, "back in the fight")
world.fight(false)
later()
same(row.buttons, places, "and after it")
-- A button that is not secure stays where it is until then, and stops nothing.
local plain = theirs("Button", row.frame)
row.buttons[4] = plain
API.RequestLayout(row.frame)
later()
turn(true)
world.fight(true)
turn(false)
same({ row.buttons[1] }, places, "beside a plain one")
world.fight(false)
later()

-- A failing addon: only its own is affected, in create and in layout, and the way back from portrait still works for the rest.
boot()
local good, bad, worse = maker(2), maker(2), maker(2)
API.AddElement("Other", "good", good.options)
API.AddElement("TestAddon", "bad", copy(bad.options, { create = function() error("create fails", 0) end }))
told("AddElement revoked error")
assert(#reported == 1 and reported[1]:find("create fails"))
local fails = false
API.AddElement("TestAddon", "worse", copy(worse.options, { layout = function(...) if fails then error("layout fails", 0) end return worse.options.layout(...) end }))
fails = true
turn(true)
assert(reported[2] and reported[2]:find("layout fails") and good.info.portrait and good.frame:IsVisible() and worse.frame:IsVisible(), "it stays, with its buttons")
fails = false
turn(false)
for what, spoil in pairs({
	["size the frame"] = function(frame) frame:SetSize(0, 0) end,
	["one point, on the frame"] = function(frame) worse.buttons[1]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0) end,
	["one point, on the frame "] = function() worse.buttons[1]:ClearAllPoints() worse.buttons[1]:SetPoint("LEFT", UIParent, "LEFT", 0, 0) end,
}) do
	reported = {}
	local element = maker(1)
	local options = copy(element.options, { layout = function(frame, info) element.options.layout(frame, info) worse.buttons = element.buttons spoil(frame) end })
	API.AddElement("TestAddon", "spoilt", options)
	assert(reported[1] and reported[1]:find(what:match("^(.-) ?$"), 1, true), what .. ": " .. tostring(reported[1]))
	API.RemoveElement("TestAddon", "spoilt")
end
world.check()

-- What shows it: the addon's switch, its rule, the player.
boot()
row = maker(2)
API.AddElement("TestAddon", "row", copy(row.options, { visible = "[combat] hide; show", turns = true }))
world.fight(true)
assert(not row.frame:IsVisible())
world.fight(false)
assert(row.frame:IsVisible())
API.SetElementShown(row.frame, false) world.update()
assert(not row.frame:IsVisible())
ns.Fire("FWT_EDIT", true)
assert(row.frame:IsVisible() and row.info.editing, "all of it in Edit Mode")
ns.Fire("FWT_EDIT", false)
assert(not row.frame:IsVisible() and not row.info.editing)
API.SetElementShown(row.frame, true)
local id = "addon:testaddon:row"
ns.SetPlace(id, { point = "TOPLEFT", x = 60, y = 120, scale = 1, visible = false })
assert(not row.frame:IsVisible(), "the player hid it")
ns.SetPlace(id, { point = "TOPLEFT", x = 60, y = 120, scale = 0.6, visible = true, square = true, vertical = true })
assert(row.info.square and row.info.standing)
l, t, r, bottom = world.rect(row.buttons[1])
assert(r - l >= ns.Dp(32) - 0.01, "never under 32 dp")
assert(math.abs(world.rect(row.frame) - ns.Dp(60)) < 1, "where the player put it")
-- Several requests in one frame are one layout, and none in a fight.
world.timers = {}
local before = row.layouts
for _ = 1, 5 do API.RequestLayout(row.frame) end
later()
assert(row.layouts == before + 1)
world.fight(true)
API.RequestLayout(row.frame)
later()
assert(row.layouts == before + 1)
world.fight(false)
assert(row.layouts == before + 2)
ticks(5)
assert(row.layouts == before + 2, "nothing by itself")
world.timers = nil

-- Larger buttons may be made smaller, down to 32 dp.
local large = maker(1, nil, 50)
API.AddElement("TestAddon", "large", large.options)
ns.SetPlace("addon:testaddon:large", { point = "TOPLEFT", x = 60, y = 200, scale = 0.6, visible = true })
l, t, r = world.rect(large.buttons[1])
assert(math.abs((r - l) / ns.Dp(1) - 32.5) < 0.01, (r - l) / ns.Dp(1))

-- Upright, two addons side by side, stances and custom buttons right of them, then rows of their own; what has no room is not there.
for _, forms in ipairs({ 0, 3 }) do
	boot({ upright = true, forms = forms, char = { quick = { n = 3, slotless = 1 }, buttonPlaces = 4, quickSeed = 1 } })
	assert(ns.Upright())
	local extra, low = ns.UprightExtra(), ns.HudRects().party.b
	local made = {}
	for i, n in ipairs({ 2, 2, 5, 6 }) do
		made[i] = maker(n)
		assert(API.AddElement(i % 2 == 0 and "Other" or "TestAddon", "e" .. i, made[i].options))
	end
	later()
	dp = ns.Dp(1)
	W, H = ns.Screen()
	local shown = {}
	for i, e in ipairs(made) do
		if e.frame:IsVisible() then
			local rect = { world.rect(e.frame) }
			inside(rect, { 0, H / 2, W, H - 249 * dp }, "over the stick: " .. i)
			for _, other in ipairs(shown) do apart(rect, other, "two of them") end
			for _, f in ipairs(world.frames) do
				if f.mouse and f:IsVisible() and type(f.name) == "string" and world.rect(f) and f.parent ~= e.frame then apart(rect, { world.rect(f) }, ("%d off %s with %d forms"):format(i, f.name, forms)) end
			end
			for _, one in ipairs(e.buttons) do
				l, t, r = world.rect(one)
				assert(r - l >= 32 * dp - 0.5)
			end
			shown[#shown + 1] = rect
		end
	end
	assert(#shown >= 3 and ns.UprightExtra() > extra and ns.UprightExtra() <= extra + 2 * 38, "at most two more rows")
	assert(ns.HudRects().party.b < low, "what is over it makes room")
	-- The room stays while one is hidden, and goes when it is taken away.
	local with = ns.UprightExtra()
	for _, e in ipairs(made) do API.SetElementShown(e.frame, false) end
	later()
	assert(ns.UprightExtra() == with)
	for i = 1, 4 do API.RemoveElement(i % 2 == 0 and "Other" or "TestAddon", "e" .. i) end
	later()
	assert(ns.UprightExtra() == extra and math.abs(ns.HudRects().party.b - low) < 0.01)
end

-- Two buttons high, 32 dp each, is more than a row: not there upright, as one that is too wide, and it takes no room from the next.
local function tower(size)
	local e = maker(2)
	e.options.layout = function(frame)
		local side = ns.Dp(size)
		frame:SetSize(side, 2 * side + ns.Dp(4))
		for i, b in ipairs(e.buttons) do
			b:SetSize(side, side)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, (1 - i) * (side + ns.Dp(4)))
		end
	end
	return e
end
boot()
local high, beside, big = tower(32), maker(2), maker(1, nil, 50)
API.AddElement("TestAddon", "high", high.options)
API.AddElement("Other", "beside", beside.options)
API.AddElement("Other", "big", big.options)
assert(high.frame:IsVisible())
turn(true)
assert(not high.frame:IsVisible() and beside.frame:IsVisible())
told("AddElement refused limit")
assert(math.abs(world.rect(beside.frame) - ns.Dp(48)) < 1, "the next one is first in the row")
l, t, r, bottom = world.rect(big.frame)
assert(math.abs(bottom - t - ns.Dp(32)) < 0.1, "one larger button is made as small as it may be")
turn(false)
assert(high.frame:IsVisible())
told("AddElement active")
-- With small buttons of the player's a row is lower: 32 dp still fit into 28 and the gap, not into 26.
for slot, fits in pairs({ [28] = true, [26] = false }) do
	boot({ upright = true, char = { quick = { n = 0, slotless = 1, slot = slot }, buttonPlaces = 4, quickSeed = 1 } })
	local one = maker(1)
	API.AddElement("TestAddon", "one", one.options)
	later()
	assert(one.frame:IsVisible() == fits, "slot " .. slot)
end

-- The free place and info.fits: only the layout in use counts --------------------------------------------------------------------------------
local function char(mode, more)
	return copy({ mode = mode, quickSeed = 1, buttonPlaces = 4, layout = {}, quick = { n = 2, v = 3, slotless = 1, list = {} }, wheelSets = { v = 1, migrated = 1 }, grid = { v = 3, pages = 2, sets = { [1] = {} } } }, more)
end
local function rectOf(f) return { world.rect(f) } end
local function alike(a, b, what) for i = 1, 4 do assert(math.abs(a[i] - b[i]) < 0.6, ("%s: edge %d: %.1f, was %.1f"):format(what, i, a[i], b[i])) end end
-- Off the character, the loot and each visible button and box, or the first of them it covers.
local function covers(e)
	local b, SW, SH = rectOf(e.frame), ns.Screen()
	local own = ns.HudRects().loot
	local list = { { SW / 2 - 0.2 * SH, 0.25 * SH, SW / 2 + 0.2 * SH, 0.85 * SH, "the character" }, { own.l, own.t, own.r, own.b, "the loot" } }
	for _, f in ipairs(world.frames) do
		if f.mouse and f:IsVisible() and type(f.name) == "string" and f.name:find("^Forever") and world.rect(f) and f.parent ~= e.frame then list[#list + 1] = { world.rect(f) } list[#list][5] = f.name end
	end
	for _, key in ipairs({ "player", "target", "party", "tracker", "minimap", "chat", "cast" }) do local r = ns.HudRects()[key] list[#list + 1] = { r.l, r.t, r.r, r.b, key } end
	for _, o in ipairs(list) do if b[1] < o[3] - 0.5 and o[1] < b[3] - 0.5 and b[2] < o[4] - 0.5 and o[2] < b[4] - 0.5 then return o[5] end end
	return b[1] < 0 and "the edge" or nil
end
local function switch(mode)
	assert(ns.Grid.SetMode(mode))
	later()
end
-- A line of five has a place beside the grid, and none beside the wheel. A switch looks again, the way back gives the first place again.
boot({ char = char("grid") })
local five = maker(5)
API.AddElement("TestAddon", "row", five.options)
assert(not covers(five), "grid: over " .. tostring(covers(five)))
local onGrid = rectOf(five.frame)
switch("wheel")
local onWheel = rectOf(five.frame)
assert(covers(five) == nil or covers(five) == "the character", "wheel: over " .. tostring(covers(five)))
switch("grid")
alike(rectOf(five.frame), onGrid, "the grid again")
world.fight(true)
assert(not ns.Grid.SetMode("wheel"))
alike(rectOf(five.frame), onGrid, "nothing in a fight")
world.fight(false)
-- Small enough for the wheel too: clear of all on both, and at the place each layout alone would give.
local pair
for _, mode in ipairs({ "wheel", "grid" }) do
	boot({ char = char(mode == "grid" and "grid" or nil) })
	pair = maker(2)
	API.AddElement("TestAddon", "row", pair.options)
	assert(not covers(pair), mode .. ": over " .. tostring(covers(pair)))
	local alone = rectOf(pair.frame)
	switch(mode == "grid" and "wheel" or "grid")
	assert(not covers(pair), mode .. ", then the other: over " .. tostring(covers(pair)))
	switch(mode)
	alike(rectOf(pair.frame), alone, mode .. " again")
end
-- One the player moved stays, whatever the layout. After Reset it has the place of the layout in use.
boot({ char = char("grid") })
five = maker(5)
API.AddElement("TestAddon", "row", five.options)
ns.SetPlace("addon:testaddon:row", { point = "TOPLEFT", x = 60, y = 100, scale = 1.2, visible = true })
local own = rectOf(five.frame)
switch("wheel")
alike(rectOf(five.frame), own, "the player's place on the wheel")
switch("grid")
alike(rectOf(five.frame), own, "and on the grid")
-- The Action bars switch: its buttons still count while it hides them, so nothing moves and nothing is covered when they are back. On the wheel
-- with custom buttons and a target button of the player's beside it, where the element would be.
local function besides(mode)
	local list = {}
	for i = 1, 8 do list[i] = { kind = "spell", id = i, name = "Spell " .. i } end
	return char(mode, mode == nil and { quick = { n = 8, v = 3, slotless = 1, list = list }, layout = { ["target:clear"] = { link = "wheel", x = -201, y = 0, scale = 1, visible = true } } } or nil)
end
for _, mode in ipairs({ "wheel", "grid" }) do
	boot({ char = besides(mode == "grid" and "grid" or nil) })
	pair = maker(2)
	API.AddElement("TestAddon", "row", pair.options)
	assert(not covers(pair), mode .. ": over " .. tostring(covers(pair)))
	local on = rectOf(pair.frame)
	boot({ char = besides(mode == "grid" and "grid" or nil) })
	ns.Set("wheel", false)
	later()
	assert(not ns.Wheel.main:IsVisible(), "the bars are off")
	pair = maker(2)
	API.AddElement("TestAddon", "row", pair.options)
	alike(rectOf(pair.frame), on, mode .. " with the bars off")
	ns.Set("wheel", true)
	later()
	alike(rectOf(pair.frame), on, mode .. " and on again")
	assert(ns.Wheel.main:IsVisible() and not covers(pair), mode .. ": over " .. tostring(covers(pair)))
end

-- info.fits: an addon that takes one line where that has a place, and two columns where not. n buttons.
local function shaper(n)
	local e = maker(n)
	e.options.layout = function(frame, info)
		local pitch = info.size + info.gap
		e.info, e.line = info, info.fits(n * pitch - info.gap, info.size)
		local columns = (info.portrait or e.line) and n or 2
		frame:SetSize(columns * pitch - info.gap, math.ceil(n / columns) * pitch - info.gap)
		for i, b in ipairs(e.buttons) do
			b:SetSize(info.size, info.size)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", frame, "TOPLEFT", (i - 1) % columns * pitch, -math.floor((i - 1) / columns) * pitch)
		end
	end
	return e
end
local function again(e)
	API.RequestLayout(e.frame)
	later()
end
boot({ char = char("grid") })
local shape = shaper(5)
API.AddElement("TestAddon", "row", shape.options)
assert(shape.line == true and not covers(shape), "one line on the grid: over " .. tostring(covers(shape)))
local home = rectOf(shape.frame)
again(shape)
assert(shape.line, "its own place does not count against it")
switch("wheel")
assert(shape.line == false and not covers(shape), "two columns on the wheel: over " .. tostring(covers(shape)))
switch("grid")
assert(shape.line)
alike(rectOf(shape.frame), home, "one line again")
-- What comes later changes no answer: another addon's button on its place, a window, the player's own place and scale.
local block = maker(6)
API.AddElement("Other", "block", copy(block.options, { place = { "BOTTOMLEFT", ns.Unit(home[1]), ns.Unit(select(2, ns.Screen()) - home[4]) } }))
again(shape)
assert(shape.line, "another button")
alike(rectOf(shape.frame), home, "and it stays")
ns.SetPlace("addon:testaddon:row", { point = "TOPLEFT", x = 60, y = 100, scale = 1.4, visible = true })
again(shape)
local moved = rectOf(shape.frame)
assert(shape.line, "moved and scaled")
again(shape)
assert(shape.line)
alike(rectOf(shape.frame), moved, "the player's place")
-- Upright it is false, and true again after the way back. A turn in a fight too.
boot({ char = char("grid") })
shape = shaper(5)
API.AddElement("TestAddon", "row", shape.options)
home = rectOf(shape.frame)
for _, fight in ipairs({ false, true }) do
	turn(true)
	assert(shape.info.portrait and shape.line == false)
	if fight then world.fight(true) end
	turn(false)
	if fight then world.fight(false) later() end
	assert(shape.line)
	alike(rectOf(shape.frame), home, "back from upright")
end
-- No question for another place, too large is false, and wrong sizes are the addon's error.
assert(shape.info.fits(1e6, 10) == false)
for _, place in ipairs({ "castbar", { "CENTER", 0, 0 } }) do
	local other = shaper(2)
	API.AddElement("Other", type(place) == "table" and "point" or "line", copy(other.options, { place = place }))
	assert(other.line == false, "another place")
end
assert(#reported == 0, reported[1])
local bad = maker(1)
API.AddElement("TestAddon", "bad", copy(bad.options, { layout = function(_, info) info.fits(10) end }))
assert(reported[1] and reported[1]:find("fits needs a width and a height", 1, true))

-- The line over the cast bar.
boot({ upright = true })
local line = maker(1, nil, 40)
local chatOpen = false
ns.ChatOpen = function() return chatOpen end
local low = ns.HudRects().party.b
API.AddElement("TestAddon", "line", copy(line.options, { place = "castbar", upright = "castbar" }))
later()
local cast = ns.HudRects().cast
l, t, r, bottom = world.rect(line.frame)
assert(bottom <= cast.t + 0.5 and bottom - t <= ns.Dp(20) + 0.5 and ns.HudRects().party.b < low - ns.Dp(15), "at most 20 dp, and the rest is over it")
chatOpen = true
ns.Fire("FWT_CHAT")
assert(line.frame.alpha == 0, "not over the chat")
chatOpen = false
ns.Fire("FWT_CHAT")
assert(line.frame.alpha == 1)
boot()
line = maker(1, nil, 40)
API.AddElement("TestAddon", "line", copy(line.options, { place = "castbar" }))
cast = ns.HudRects().cast
l, t, r, bottom = world.rect(line.frame)
assert(bottom <= cast.t and bottom > cast.t - ns.Dp(10) and math.abs((l + r) / 2 - (cast.l + cast.r) / 2) < 1, "over it in landscape")

-- Wrong arguments, the limits, and the mode.
row = maker(1)
wrong("AddElement", "addon must be", "Unknown", "x", row.options)
wrong("AddElement", "id must be a word", "TestAddon", "two words", row.options)
wrong("AddElement", "options must be a table", "TestAddon", "x")
for change, text in pairs({ name = "1 to 24 characters", create = "create and layout", layout = "create and layout" }) do wrong("AddElement", text, "TestAddon", "x", copy(row.options, { [change] = "none" })) end
wrong("AddElement", "options.place must be", "TestAddon", "x", copy(row.options, { place = "row" }))
wrong("AddElement", "options.place must be", "TestAddon", "x", copy(row.options, { place = { "MIDDLE", 1, 2 } }))
wrong("AddElement", "options.upright must be", "TestAddon", "x", copy(row.options, { upright = "free" }))
for _, visible in ipairs({ "", "[combat]", "[combat] hide; maybe", "[combat hide; show", "show; [x] hide [y]" }) do wrong("AddElement", "options.visible must be", "TestAddon", "x", copy(row.options, { visible = visible })) end
wrong("AddElement", "options.minScale must", "TestAddon", "x", copy(row.options, { minScale = 0.1 }))
wrong("AddElement", "options.minScale must not", "TestAddon", "x", copy(row.options, { minScale = 2 }))
wrong("AddElement", "has an element", "TestAddon", "line", row.options)
wrong("RequestLayout", "frame must be one", button())
wrong("SetElementShown", "shown must be a boolean", line.frame)
wrong("SkinButton", "an addon's own", CreateFrame("Button", "BlizzardButton", UIParent))
wrong("SetButtonActive", "SkinButton had", button())
for i = 1, 3 do assert(API.AddElement("TestAddon", "more" .. i, maker(1).options)) end
refused("limit", API.AddElement("TestAddon", "fifth", maker(1).options))
assert(API.RemoveElement("TestAddon", "more1") and API.AddElement("TestAddon", "more1", maker(1).options), "and again under the same id")

-- Our look: its picture and cooldown, the limit on its vibration, none in a fight.
local mine = button(60)
local icon, cooldown = API.SkinButton(mine)
assert(icon.kind == "Texture" and cooldown.kind == "Cooldown" and API.SkinButton(mine) == icon)
API.SetButtonActive(mine, true)
assert(rawget(mine, "fwtSlot").selected.shown)
local taps = 0
ns.HapticTap = function() taps = taps + 1 end
world.now = world.now + 5
for _ = 1, 10 do world.click(mine) world.now = world.now + 0.11 end
assert(taps == 4, "at most four a second: " .. taps)
taps = 0
world.fight(true)
world.now = world.now + 5
world.click(mine)
assert(taps == 0)
refused("fight", API.SkinButton(button()))
world.fight(false)
ns.SetSession(false, "pad")
refused("mode", API.AddElement("TestAddon", "x", row.options))
refused("mode", API.SkinButton(button()))

-- Nobody uses it: none of it costs a frame or a driver.
boot()
assert(not world.named.ForeverGoInteract and ns.InteractKey.Bytes() == nil and world.drivers[ns.Wheel.header].offer == nil)
boot({ upright = true })
assert(API.GetScreen().portrait == true)

-- Also without the app's Portrait mode, and with a controller.
boot({ upright = true, db = ns.db })
ns.app.portrait = nil
assert(API.GetScreen().portrait == true)
ns.SetSession(false, "pad")
assert(API.GetScreen().portrait == true)
world.resize(LANDSCAPE.w, LANDSCAPE.h)
assert(API.GetScreen().portrait == false)

io.write("api_buttons_spec ok\n")
