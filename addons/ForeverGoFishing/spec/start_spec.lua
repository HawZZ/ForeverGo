-- Run from the repo root: lua addons/ForeverGoFishing/spec/start_spec.lua
-- Nothing before the player accepted the warning, one plain line without the API, and the main button: Fish and Reel in with the player's yes, the
-- rest without it, on both screens, on the grid, in a fight, as a ghost and in a vehicle.
local world = dofile("addons/ForeverGoFishing/spec/world.lua")
local SWORD, POLE, FISHING = "|cff|Hitem:10|h[Sword]|h|r", world.POLE, world.FISHING
local KEY = "CTRL-SHIFT-F2"
local mine, ns

local function f(name) return world.named[name] end
local function shown(name) return f(name) ~= nil and f(name):IsVisible() end
local function main() return ns.Wheel.main.attrs end
local function window() return f("ForeverGoFishingWindow") end
local function page() return window() and window():IsShown() and window().page or nil end
local function press(words)
	for _, one in ipairs(world.frames) do
		if one.kind == "Button" and one:IsVisible() and one.text == words then return world.click(one) end
	end
	error("no button " .. words)
end
local function check(words)
	for _, one in ipairs(world.frames) do
		if one.kind == "CheckButton" and one:IsVisible() and rawget(one, "words") and one.words.text == words then
			one:SetChecked(not one:GetChecked())
			return world.click(one)
		end
	end
	error("no box " .. words)
end
local function printed() return table.concat(world.prints, "|") end

-- Without the API: one plain line, no error, and nothing else. The same beside the folder of Beta 6.
for what, o in pairs({ ["an older ForeverGo"] = { old = true }, ["the old folder too"] = { addons = { "ForeverGo_Fishing" } } }) do
	o.main = POLE
	mine = world.start(o)
	assert(printed() == "ForeverGo Fishing needs a newer ForeverGo.", what .. ": " .. printed())
	assert(not mine.Go and not world.element("row") and not window() and not world.ours(), what)
	world.fire("PLAYER_ENTERING_WORLD")
	world.fight(true)
	world.fight(false)
	assert(printed() == "ForeverGo Fishing needs a newer ForeverGo.", "once")
	world.fine()
end
-- With a controller there is nothing to do and nothing to say.
mine = world.start({ main = POLE, desktop = true, accepted = true })
assert(printed() == "" and not world.element("row"))

-- The warning: by itself the first time only, and nothing of the addon before the yes. Its box has to be ticked.
mine, ns = world.start({ main = POLE })
assert(page() == "warning" and not world.element("row") and not ForeverGoInteractQuestion and not world.ours() and main().type == "macro")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED" }) do world.fire(event) end
assert(not world.element("row") and not mine.Fishing())
local go
for _, one in ipairs(world.frames) do if one.text == "Turn on" then go = one end end
assert(go and not go:IsEnabled(), "not without the box")
check(mine.T.understand)
assert(go:IsEnabled())
world.click(window().CloseButton)
assert(not page() and not ForeverGoFishingDB.accepted and not world.element("row"), "closing it is no yes")
local db = ForeverGoFishingDB
mine, ns = world.start({ main = POLE, fishingDb = db })
assert(not page() and not world.element("row"), "it does not come by itself again")
-- A fight closes it: nothing is blocked.
mine.Open()
assert(page() == "warning")
world.fight(true)
assert(not page())
mine.Open()
assert(not page())
world.fight(false)
mine.Open()
check(mine.T.understand)
press("Turn on")
world.fine()
assert(ForeverGoFishingDB.accepted and not page() and shown("ForeverGoFishingSwitch") and mine.Fishing(), "from the yes on, without a UI load")
-- Its words, in every language: a may, never a promise.
for code, texts in pairs(mine.STRINGS) do
	for key in pairs(mine.STRINGS.enUS) do assert(texts[key], code .. ": " .. key) end
	for _, key in ipairs({ "fish", "reel" }) do assert(select(2, texts[key]:gsub("[^\128-\191]", "")) <= 12, code .. ": " .. key) end
	assert(select(2, (texts.title .. ": " .. texts.caught):gsub("[^\128-\191]", "")) <= 24, code .. ": the line's name")
	assert(texts.warning:find("Blizzard") or texts.warning:find("暴雪"), code)
end

-- The main button. cast: what a tap casts, "reel" the game's Interact through ForeverGo, "own" the player's own.
local function does()
	if main().type == "spell" then return main().spell end
	if world.bindings[KEY] == "INTERACTTARGET" then return "reel" end
	return main().type == "macro" and "own" or main().type
end
local function is(want, what) assert(does() == want, ("%s: %s, wanted %s"):format(what, does(), want)) end

for _, up in ipairs({ false, true }) do
	local what = up and "upright" or "landscape"
	mine, ns = world.start({ main = SWORD, accepted = true, allow = true, upright = up })
	is("own", what)
	assert(not world.element("row"):IsVisible() and not world.ours())
	world.wield(POLE)
	is(FISHING, what .. ", the pole on")
	assert(shown("ForeverGoFishingSwitch") and not shown("ForeverGoFishingFish") and shown("ForeverGoFishingInfo") and world.temp.SoftTargetInteractRange == "40")
	world.channel(FISHING)
	is("reel", what .. ", the line out")
	assert(shown("ForeverGoFishingAgain"))
	world.channel("Hearthstone")
	is(FISHING, what .. ", another channel")
	world.channel(false)
	world.setTarget(true)
	is("own", what .. ", a target")
	assert(world.temp.SoftTargetInteractRange == nil)
	world.setTarget(false)
	is(FISHING, what .. ", without it again")
	-- In a fight the own button is back at once, from the drivers alone.
	world.combat = true
	world.update()
	is("own", what .. ", a fight")
	world.combat = false
	world.update()
	world.fight(true)
	is("own", what .. ", a fight")
	assert(world.temp.SoftTargetInteractRange == nil and shown("ForeverGoFishingSwitch"), "the row stays")
	world.wield(SWORD)
	assert(mine.Fishing() and shown("ForeverGoFishingSwitch"))
	world.fight(false)
	is("own", what .. ", the pole off in it")
	assert(not mine.Fishing() and not shown("ForeverGoFishingSwitch") and not shown("ForeverGoFishingInfo"))
	world.fight(true)
	world.wield(POLE)
	assert(not mine.Fishing())
	world.fight(false)
	is(FISHING, what .. ", the pole on in one")
	-- As a ghost and in a vehicle the main button is the player's.
	world.dead = true
	world.fire("PLAYER_DEAD")
	is("own", what .. ", dead")
	assert(not shown("ForeverGoFishingSwitch"))
	world.dead = false
	world.fire("PLAYER_UNGHOST")
	is(FISHING, what .. ", alive")
	world.vehicle = true
	world.update()
	is("own", what .. ", a vehicle")
	assert(not shown("ForeverGoFishingSwitch") and not shown("ForeverGoFishingInfo"))
	world.vehicle = false
	world.update()
	is(FISHING, what .. ", out of it")
	-- A character that can't fish.
	world.profession = nil
	world.fire("SKILL_LINES_CHANGED")
	is("own", what .. ", no profession")
	world.profession = 4
	world.fire("SKILL_LINES_CHANGED")
	is(FISHING, what .. ", learned")
	-- Time alone does nothing.
	for _, line in ipairs({ false, FISHING }) do
		world.channel(line)
		local before, bound = world.text(main()), world.text(world.bindings)
		for _ = 1, 120 do world.tick(1) end
		assert(world.text(main()) == before and world.text(world.bindings) == bound and world.channeling == line)
	end
	world.channel(false)
	world.wield(SWORD)
	is("own", what .. ", the pole off")
	assert(not world.ours(), "nothing of it stays")
	world.fine()
end

-- A login with the pole on, one in which the item is known late, and an old temporary value of ours.
world.temp.SoftTargetInteractRange = "40"
mine, ns = world.start({ accepted = true, allow = true })
is("own", "at a login")
assert(not world.ours(), "what a UI load left is gone")
world.worn[16] = POLE
world.fire("BAG_UPDATE_DELAYED")
is(FISHING, "a late item")
mine, ns = world.start({ main = POLE, accepted = true, allow = true })
is(FISHING, "at a login with the pole")
world.wield(nil)

-- The question comes with the first pole and only once. No, closing it, or an app that can't: all of it but the reel-in, and while the line is
-- out the main button is the player's own, not a second cast.
for what, yes in pairs({ yes = true, no = false, closed = 0 }) do
	mine, ns = world.start({ main = SWORD, accepted = true })
	assert(not (ForeverGoInteractQuestion and ForeverGoInteractQuestion:IsShown()), "not before a pole")
	world.wield(POLE)
	if yes == 0 then world.answer() else world.answer(yes) end
	world.fine()
	for _ = 1, 2 do
		is(FISHING, what)
		world.channel(FISHING)
		is(yes == true and "reel" or "own", what .. ", the line out")
		assert(shown("ForeverGoFishingSwitch") and shown("ForeverGoFishingAgain") and shown("ForeverGoFishingInfo"))
		world.channel(false)
		world.wield(SWORD)
		world.wield(POLE)
		assert(not ForeverGoInteractQuestion:IsShown(), "asked once")
	end
	world.fine()
end
mine, ns = world.start({ main = POLE, accepted = true, key = false })
is(FISHING, "an app without the key")
world.channel(FISHING)
is("own", "an app without the key, the line out")
world.channel(false)

-- On the grid no button of the player's changes: Fish is in the row, casts once a tap, and is Interact while the line is out.
mine, ns = world.start({ main = POLE, accepted = true, allow = true, go = { char = world.grid() } })
local fish = f("ForeverGoFishingFish")
assert(shown("ForeverGoFishingFish") and main().type ~= "spell" and does() ~= "reel")
assert(fish.attrs.type == "macro" and fish.attrs.macrotext == ("/stopmacro [@target,exists][combat][channeling:%s]\n/cast %s"):format(FISHING, FISHING), "nothing itself while the line is out")
world.channel(FISHING)
assert(world.bindings[KEY] == "INTERACTTARGET" and ns.InteractKey.Bytes(), "the reel-in")
world.setTarget(true)
assert(world.bindings[KEY] ~= "INTERACTTARGET")
world.setTarget(false)
world.channel(false)
assert(world.bindings[KEY] ~= "INTERACTTARGET")
-- The wheel hidden and back: the button moves between the two.
mine, ns = world.start({ main = POLE, accepted = true, allow = true })
ns.Set("wheel", false)
assert(shown("ForeverGoFishingFish"))
ns.Set("wheel", true)
assert(not shown("ForeverGoFishingFish"))
is(FISHING, "the wheel again")

-- ForeverGo's mode changes: all of it goes, nothing is blocked.
ns.SetSession(false, "pad")
world.update()
world.fine()
assert(not mine.Fishing() and not world.ours())

-- The menu's entry: a ring while the pole is on, and it opens the window, which gives way to a fight.
mine, ns = world.start({ main = SWORD, accepted = true, allow = true })
world.click(f("ForeverywhereTouchMenu"))
local entry = ns.Buttons.railEntries["addon:forevergofishing"]
assert(ns.railOpen and entry.text.text == "Fishing")
world.tap(entry)
assert(page() == "main" and not ns.railOpen)
world.fight(true)
assert(not page())
world.fight(false)
mine.Open()
assert(page() == "main")
mine.Open()
assert(not page())
world.fine()

-- The pole's own entry is there only once the warning was accepted, right under the window's.
mine, ns = world.start({ main = SWORD, bag = { POLE } })
local rail = ns.Buttons.railEntries
assert(rail["addon:forevergofishing"] and not rail["addon:forevergofishing:pole"], "not before the yes")
check(mine.T.understand)
press("Turn on")
assert(rail["addon:forevergofishing:pole"].shown and rail["addon:forevergofishing:pole"].text.text == "Fishing pole", "from the yes on")
assert(select(2, world.rect(rail["addon:forevergofishing"])) < select(2, world.rect(rail["addon:forevergofishing:pole"])))
for code, texts in pairs(mine.STRINGS) do assert(select(2, texts.pole:gsub("[^\128-\191]", "")) <= 24, code .. ": the entry's name") end
world.fine()

-- Only ForeverGoAPI: no private name of ForeverGo but the one read of its old gear, and nothing that could act by itself.
for line in io.lines("addons/ForeverGoFishing/ForeverGoFishing.toc") do
	local file = line:match("^(%w+)%.lua")
	if file then
		local code = assert(io.open("addons/ForeverGoFishing/" .. file .. ".lua")):read("a"):gsub("%-%-[^\n]*", "")
		for _, word in ipairs({ "ForeverGoUI", "ns%.app", "ForeverGoDB", "FWT_", "ForeverywhereTouch", "C_Timer", "NewTicker", "softinteract", "EquipItemByName", "PickupContainerItem", "PickupInventoryItem", "UseContainerItem", "DeleteCursorItem",
			"UseInventoryItem", "SetBinding", "SetOverrideBinding", "EnableKeyboard", "InteractUnit", ":Click%(", "SetCVar" }) do assert(not code:find(word), file .. ": " .. word) end
		assert(file == "Gear" or not code:find("ForeverGoCharDB"), file)
		assert(not code:find("ForeverGoCharDB[%w%.]*%s*=[^=]"), file .. ": writes ForeverGo's data")
		assert(file == "Bite" or file == "Window" or not code:find("OnUpdate"), file .. ": OnUpdate")
	end
end
io.write("start_spec ok\n")
