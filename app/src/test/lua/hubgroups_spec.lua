-- Run from the repo root: lua app/src/test/lua/hubgroups_spec.lua
-- Every option of the settings has its control in one of the groups and shows its saved value; a page of another addon works as before;
-- a fight with the window, a question or the Reload button open blocks nothing; the secure Reload button covers Yes exactly.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
for _, name in ipairs({ "Quests", "Upright", "Hub", "HubSettings", "HubLayout", "HubWheel", "HubWhatsNew", "HubButtons" }) do table.insert(world.FILES, name) end
GetCurrentKeyBoardFocus = function() end
YES, NO = "Yes", "No"

local flat = { w = 3120, h = 1440, density = 3.75, heightIn = 2.7, cutout = 37 }
local up = { w = 1440, h = 3120, density = 3.75, heightIn = 5.9, cutout = 0, top = 37, middle = true, rects = {} }
local ns
local function boot(upright, char)
	ns = world.boot({
		char = char, forms = 3, portrait = true, core = { "Line", "Control", "Camera", "Options", "Beacon" }, screen = upright and up or flat,
		pixels = upright and { 816, 1766 } or { 1766, 816 }, height = upright and 1200 or 725,
		setup = function(n) n.WindowStrata = function() end CreateFrame("Frame", "EditModeManagerFrame", UIParent) end,
	})
end
local GROUPS = { "controls", "buttons", "shape", "each", "heal", "camera", "camerazoom", "screen", "windows", "dockwindows", "game", "about", "whatsnew", "app" }
local function row(text)
	for i = #world.frames, 1, -1 do
		local f = world.frames[i]
		if rawget(f, "refresh") and f:IsVisible() then
			local name = f.button and f.button:GetText() or f.text and f.text:GetText() or f.label and f.label:GetText()
			if name == text then return f end
		end
	end
end
local function tap(text)
	local f = assert(row(text), text)
	world.click(f.button or f)
end

-- 1. A control for every key of the addon, which writes that key. Without one: what the app owns, the signal line, and what Edit Mode sets. Heal mode's four are
-- choices: hubwheel_spec.lua taps them. The camera's four: camera_spec.lua.
local ELSEWHERE = { touch = true, addonUi = true, beacon = true, questBg = true, questBgFade = true }
local AT = {
	controls = { wheel = "Show action bars", wheelHoldMove = "Hold to move", lockButtons = "Lock buttons", questSteps = "Quest steps", blizzInteract = "Blizzard interact", stickLock = "Lock the stick" },
	buttons = { wheelFold = "Hide inner row with no target", wheelRow3Hide = "Hide outer row with no target", wheelEmptyFade = "Show empty slots", wheelShadow = "Shadow", quickButtons = "Show quick buttons", petCluster = "Pet ring" },
	screen = { hud = "Use the touch layout", hudTracker = "Quest tracker", questBox = "ForeverGo quest box", hudMinimap = "Minimap", hudBuffs = "Buffs and debuffs", hudChat = "Chat window", hudMicroMenu = "Micro menu and bags bar",
		hudUnitFrames = "Player, target and cast bar", hudOneBox = "Party, raid and quests in one box", hudHideBars = "Hide the game's action bars", chatPreview = "Short preview", chatPreviewLines = "Lines" },
	windows = { oneWindow = "One at a time", dim = "Dim the game behind", dimAlpha = "Dim strength", bigClose = "Bigger close button", winSideFit = "Shrink wide windows", itemMenu = "Large item menu", combinedBags = "One combined bag",
		dockLeft = false, windowScale = false, bags = false, bagScale = false },
	dockwindows = { winCharacter = "Character and inspect", winSpells = "Spellbook, talents, trainer", winMap = "World map and quest log", winSocial = "Friends, guild, communities", winGroup = "Group finder",
		winCollections = "Collections, journal, achievements", winNpc = "Vendors, quests, mail, trade", winBank = "Bank and auction house", winMenus = "Game menu, options, popups", winOther = "Other windows" },
	game = { feelTargeting = "Touch targeting", feelCamera = "Direct camera", autoLoot = "Auto loot", castOnDown = "Cast on press", bigNameplates = "Large nameplates", hideTutorials = "Hide tutorials",
		touchStyle = "Mouse style while touching", padStyle = "Gamepad style with a controller" },
}
for _, upright in ipairs({ false, true }) do
	boot(upright)
	assert(ns.Upright() == upright)
	local seen = {}
	for page, keys in pairs(AT) do
		ns.Hub.Open(page)
		for key, label in pairs(keys) do
			seen[key] = true
			if label then
				local f, was = assert(row(label), page .. ": " .. label), ns.Get(key)
				assert(was == ns.DEFAULTS[key], key .. " starts at its default")
				if type(was) == "boolean" then
					assert(f.check:IsShown() == was, key .. " shows its value")
					tap(label)
					assert(ns.Get(key) == not was and row(label).check:IsShown() == not was, key .. " is switched by " .. label)
					tap(label)
				else
					world.click(f.plus)
					assert(ns.Get(key) > was, key .. " goes up")
					world.click(f.minus)
				end
				assert(ns.Get(key) == was or math.abs(ns.Get(key) - was) < 1e-9, key .. " back")
			end
		end
	end
	for key in pairs(ns.DEFAULTS) do assert(seen[key] or ELSEWHERE[key] or key:find("^heal") or key:find("^camera"), "no control for " .. key) end
	-- The two that say "Dock on the left" and "Size", for windows and for bags.
	ns.Hub.Open("windows")
	tap("Dock on the left") assert(ns.Get("bags") == false and ns.Get("dockLeft"), "the lower one is the bags'") tap("Dock on the left")

	-- What is no key: the actions, and what the wheel and the character keep.
	for page, labels in pairs({
		controls = { "Layout", "Edit Mode", "Assign spells", "Undo", "Copy from bars", "Reset menu order", "Reset layout" },
		buttons = { "Size", "Main button", "Same size in both rows", "Spell buttons", "Inner row buttons", "Outer row buttons", "Pages", "Shape", "How many", "Button size", "Gap", "Each button" },
		heal = { "Where friends show", "Size", "After a cast", "Tap the spell again" },
		shape = { "Main to inner row", "Between rows", "Arc start", "Arc span", "Reset wheel" }, screen = { "Group frames size", "Show details", "Blizzard Edit Mode" },
		windows = { "Which windows" }, camera = { "Quick setup", "Action camera", "Distance to the side", "Tilt", "Turn to target", "Turn to soft target", "Calmer indoors", "Zoom out farther", "Zoom by situation", "Close-up when talking", "Strength" },
		camerazoom = { "In fights", "Mounted", "In dungeons" }, game = { "Combat, low health and alerts" }, about = { "What's new", "From the app", "Changes", "Save & reload", "Re-sync" },
		app = { "Mode", "App settings", "Screen", "Beacon", "Touch mode", "Touch-friendly windows and HUD", "UI mode", "Movement stick", "Stick auto-run", "Voice button", "Jump and Use buttons", "Shift, Ctrl and Alt buttons",
			"Two-finger turn", "Hide controls with a controller", "Vibration", "Controller keyboard", "Controller voice" },
		each = { "Target enemy", "Target friend", "Clear target", "Menu", "Bags", "Jump", "Pet" },
	}) do
		ns.Hub.Open(page)
		for _, label in ipairs(labels) do assert(row(label), page .. ": " .. label) end
	end

	-- Every control takes its tap: the page scrolls it into view, and nothing lies over it.
	for _, page in ipairs(GROUPS) do
		ns.Hub.Open(page)
		local scroll
		for _, f in ipairs(world.frames) do if rawget(f, "strip") and f:IsVisible() then scroll = f end end
		local _, top, _, bottom = world.rect(scroll)
		for _, f in ipairs(world.frames) do
			if rawget(f, "refresh") and f:IsVisible() then
				local list = { f.button, f.minus, f.plus, f.bar, unpack(f.buttons or {}) }
				if f.kind == "toggle" or f.kind == "link" then list[1] = f end
				for _, b in pairs(list) do
					if b:IsVisible() then
						scroll:SetVerticalScroll(0)
						local l, t, r, low = world.rect(b)
						scroll:SetVerticalScroll(math.max(0, (t + low) / 2 - (top + bottom) / 2) / scroll:GetEffectiveScale())
						l, t, r, low = world.rect(b)
						assert(world.at((l + r) / 2, (t + low) / 2) == b, page .. ": " .. tostring((f.label or f.button):GetText()) .. " takes its tap")
						local _, a, _, z = world.touch(b)
						assert(z - a >= ns.Dp(44) - 1e-6, page .. ": at least 44 dp")
					end
				end
			end
		end
	end
end

-- 2. Controls: undo, copying the bars after a question, the addons that asked for Interact, Reset layout.
boot()
local did = {}
ns.Wheel.CanUndo, ns.Wheel.Undo = function() return not did.undo end, function() did.undo = true end
local refusal
ns.Wheel.SyncBars = function() did.sync = (did.sync or 0) + 1 return refusal == nil, refusal end
ns.Hub.Open("controls")
tap("Undo")
assert(did.undo and not row("Undo").button:IsEnabled(), "undo, and off again")
tap("Copy from bars")
local box = world.named.ForeverGoConfirm
assert(box:IsShown() and box.text:GetText():find("^Copy the spells on your action bars") and not did.sync and box.yes:GetText() == "Copy" and box.no:GetText() == "Cancel", "asks, copies nothing yet")
world.click(box.no)
assert(not box:IsShown() and not did.sync, "cancel copies nothing")
tap("Copy from bars") world.click(box.yes)
assert(did.sync == 1 and world.prints[#world.prints]:find("synced from your action bars", 1, true), "accept copies once")
refusal = "Sync after combat"
tap("Copy from bars") world.click(box.yes)
assert(world.prints[#world.prints]:find(refusal, 1, true), "a refusal prints why")
assert(not row("Addons that may press Interact"), "nobody was asked about")
local answers = { { who = "TestAddon", name = "Test Addon", allow = true } }
ns.InteractKey = { App = function() return true end, List = function() return answers end, Allowed = function() return answers[1].allow end, SetAnswer = function(_, on) answers[1].allow = on end }
ns.Fire("FWT_INTERACT_ASKED")
assert(row("Addons that may press Interact") and row("Test Addon").check:IsShown(), "listed after its question, on the open page")
tap("Test Addon") assert(answers[1].allow == false, "taken back")
tap("Test Addon") assert(answers[1].allow == true, "given again")

-- 3. The order of the gear's menu: Reset greys and lights up on the open page.
assert(not row("Reset menu order").button:IsEnabled())
ns.char.menuOrder = { "map", "gamemenu" }
ns.Fire("FWT_MENU_ORDER")
tap("Reset menu order")
assert(ns.char.menuOrder == nil and not row("Reset menu order").button:IsEnabled())

-- On portrait mode's screen Edit Mode, Reset layout and Blizzard's Edit Mode are off, and a note says where they work.
local NOTE, BLIZZ = "Edit Mode works in Landscape mode only.", "Blizzard Edit Mode"
assert(row("Edit Mode").button:IsEnabled() and row("Reset layout").button:IsEnabled() and not row(NOTE))
boot(true)
ns.Hub.Open("controls")
assert(not row("Edit Mode").button:IsEnabled() and not row("Reset layout").button:IsEnabled() and row(NOTE) and row("Assign spells").button:IsEnabled(), "upright")
-- Blizzard's is a secure button over the row's own, which is hidden; upright there is only the grey one.
local function secure() for _, f in ipairs(world.frames) do if f:IsVisible() and f:GetAttribute("macrotext") == "/editmode" then return f end end end
ns.Hub.Open("screen")
assert(not secure() and row(BLIZZ).button:IsVisible() and not row(BLIZZ).button:IsEnabled() and row(NOTE), "Blizzard's, upright")
boot()
ns.Hub.Open("screen")
assert(secure() and not row(BLIZZ).button:IsVisible() and not row(NOTE), "Blizzard's, landscape")

-- 4. A page that is none of the groups, as another addon's: under them, with its own rows, read again when asked.
for _, upright in ipairs({ false, true }) do
	boot(upright)
	local quiet, other, casts = false, false, 3
	ns.Hub.AddPage("guest", { title = "Guest", icon = 1, order = 65, build = function(_, ui)
		ui.Toggle("guestQuiet", "Quiet", {
			desc = "No sound", get = function() return quiet end, set = function(v) quiet = v end, disabled = function() return other and "Another addon" or nil end,
		})
		ui.Section("This time")
		ui.Info("Casts", function() return casts end)
	end })
	ns.Hub.Open()
	local last
	for _, f in ipairs(world.frames) do if (rawget(f, "active") or f.kind == "link") and f:IsVisible() then last = f end end
	assert(last.label:GetText() == "Guest", "the last of the list")
	world.click(last)
	assert(row("Casts").value:GetText() == "3" and row("Quiet").desc:GetText() == "No sound" and world.named.ForeverGoHub.title:GetText() == (upright and "Guest" or "ForeverGo"))
	tap("Quiet")
	assert(quiet and row("Quiet").check:IsShown(), "its switch")
	other, casts = true, 4
	ns.Hub.Refresh()
	assert(row("Casts").value:GetText() == "4" and not row("Quiet"):IsEnabled() and row("Quiet").desc:GetText() == "Another addon", "read again, and greyed with its reason")
end

-- 5. A fight with each surface open: gone without a blocked call (world.check), nothing opens in it, and it comes back where it was.
for _, upright in ipairs({ false, true }) do
	boot(upright)
	local hub
	for _, page in ipairs({ "list", "controls", "buttons", "shape", "each", "heal", "camera", "camerazoom", "screen", "windows", "dockwindows", "game", "about", "whatsnew", "app" }) do
		ns.Hub.Open(page)
		hub = world.named.ForeverGoHub
		local title = hub.title:GetText()
		world.fight(true)
		assert(not hub:IsShown(), page .. ": closed in a fight")
		ns.Hub.Open(page)
		assert(not hub:IsShown(), page .. ": nothing opens in it")
		-- The offer's ten seconds have not passed.
		world.timers = {}
		world.fight(false)
		world.timers = nil
		local offer
		for _, f in ipairs(world.frames) do if f:IsVisible() and rawget(f, "text") == "Resume ForeverGo settings" then offer = f end end
		world.click(assert(offer, page .. ": offered"))
		assert(hub:IsShown() and hub.title:GetText() == title, page .. ": back on it: " .. hub.title:GetText())
	end

	-- The question with the secure Reload button: it lies on Yes exactly, and leaves before the lock.
	ns.Dirty(true)
	ns.Hub.Open("about")
	tap("Save & reload")
	local box, reload = world.named.ForeverGoConfirm, world.named.ForeverGoReload
	local function rects(f) return table.concat({ world.rect(f) }, " ") end
	assert(box:IsShown() and rects(reload) == rects(box.yes) and reload:IsVisible(), "on Yes, exactly")
	local l, t, r, b = world.rect(box.yes)
	for _, at in ipairs({ { l + 1, t + 1 }, { r - 1, b - 1 }, { (l + r) / 2, (t + b) / 2 } }) do assert(world.at(at[1], at[2]) == reload, "it takes the whole button's taps") end
	assert(b - t >= ns.Dp(44) - 1e-6)
	local nl, _, nr = world.rect(box.no)
	assert(nl >= r and world.at((nl + nr) / 2, (t + b) / 2) == box.no, "not the other one's")
	world.fight(true)
	assert(not box:IsShown() and not hub:IsShown() and reload:GetParent() == UIParent, "a fight takes the question away first")
	world.fight(false)
	ns.Hub.Open("controls")
	tap("Reset layout")
	assert(box:IsShown() and world.at((l + r) / 2, (t + b) / 2) ~= reload, "another question has no Reload on it")
	world.fight(true)
	assert(not box:IsShown())
	world.fight(false)
end

-- 6. The phone turned with the window open: the page stays, and the list alone is only for the narrow window.
boot(false)
ns.Hub.Open("shape")
local hub = world.named.ForeverGoHub
local wide = hub:GetWidth()
local upright = ns.Upright
ns.Upright = function() return true end
ns.Fire("FWT_SCREEN")
assert(hub.title:GetText() == "Shape" and hub:GetWidth() < wide and row("Arc start"), "upright: the same page, narrower")
ns.Hub.Back() ns.Hub.Back()
assert(row("Controls") and row("About"), "back to the list")
ns.Upright = upright
ns.Fire("FWT_SCREEN")
assert(hub:GetWidth() == wide and row("Shape") and not row("Controls"), "flat again: the last group beside the list")

io.write("hubgroups_spec ok\n")
