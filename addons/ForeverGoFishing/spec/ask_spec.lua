-- Run from the repo root: lua addons/ForeverGoFishing/spec/ask_spec.lua
-- The question as the phone is turned: when it comes and when not, that only its tap puts anything on, and that nothing else loses its taps.
local world = dofile("addons/ForeverGoFishing/spec/world.lua")
local function item(id, name) return ("|cff|Hitem:%d::::::::60:::::::|h[%s]|h|r"):format(id, name) end
local SWORD, SHIELD, HELM, HAT, POLE = item(10, "Sword"), item(11, "Shield"), item(30, "Helm"), item(19972, "Lucky Hat"), item(20, "Fishing Pole")
world.items = { [11] = { class = 4, sub = 6 }, [20] = { sub = 20 }, [30] = { class = 4, sub = 1, loc = "INVTYPE_HEAD" }, [19972] = { class = 4, sub = 1, loc = "INVTYPE_HEAD" } }
local BOX, FOR_POLE, FOR_WEAPONS, NO = "ForeverGoFishingAsk", "ForeverGoFishingAskPole", "ForeverGoFishingAskWeapons", "ForeverGoFishingAskNo"
local mine, ns, did

local function f(name) return world.named[name] end
local function shown(name) return f(name) ~= nil and f(name):IsVisible() end
-- What is asked, by the button that is there.
local function asked() return shown(BOX) and (shown(FOR_POLE) and "pole" or shown(FOR_WEAPONS) and "weapons") or nil end
local function wait(seconds) for _ = 1, (seconds or 1) * 10 do world.tick(0.1) end end
local function tap(name) world.tap(f(name)) return table.concat(did, ", ") end
local function inHand() return world.idOf(world.worn[16]) end
local function interact() return ForeverGoInteractQuestion ~= nil and ForeverGoInteractQuestion:IsVisible() end

-- The game's own part of a tap: what goes on swaps its place, and a pole takes both hands.
function world.macro(line)
	local slot, what = line:match("^/equipslot (%d+) (.+)$")
	slot = assert(tonumber(slot), line)
	local bags, at = world.bags[0], tonumber(what:match("^0 (%d+)$"))
	for i = 1, world.sizes[0] do if not at and bags[i] and bags[i]:find("[" .. what .. "]", 1, true) then at = i end end
	local link = assert(at and bags[at], line)
	did[#did + 1] = link:match("%[(.-)%]")
	bags[at], world.worn[slot] = world.worn[slot], link
	if link == POLE and world.worn[17] then
		table.insert(bags, world.worn[17])
		world.worn[17] = nil
	end
	for _, one in ipairs({ slot, 17 }) do world.fire("PLAYER_EQUIPMENT_CHANGED", one) end
	world.fire("BAG_UPDATE_DELAYED")
end
local function start(o)
	did = {}
	-- asks: the player has not said anything about Interact yet.
	if not o.asks then o.allow = true end
	o.main, o.off, o.bag = o.main or SWORD, o.off, o.bag or { POLE }
	mine, ns = world.start(o)
	wait()
end
-- Same gear, a new interface.
local function load(o)
	o.main, o.off, o.bag, o.armor = world.worn[16], world.worn[17], world.bags[0], { [1] = world.worn[1] }
	o.fishingDb, o.fishingChar, o.reload = ForeverGoFishingDB, ForeverGoFishingCharDB, o.reload ~= false
	start(o)
end
local function turn(on)
	world.turn(on)
	wait()
end
local function nothing(what) assert(not asked() and #did == 0, what) end

local CHARS = { wheel = function() end, grid = world.grid }
for what, char in pairs(CHARS) do
	local go = { char = char(), forms = 3 }
	-- There and back: each question once, each tap one change, and the buttons come as they do without it.
	start({ off = SHIELD, armor = { [1] = HELM }, bag = { POLE, HAT }, go = go })
	nothing(what .. ": not in landscape")
	world.turn(true)
	nothing("not before the turn is over")
	wait()
	assert(asked() == "pole" and f(BOX).text.text == "Do you want to fish?" and f(FOR_POLE).text == "Yes" and f(NO).text == "Not now" and #did == 0 and not world.ours(), what .. ": asked")
	assert(f(BOX):GetWidth() == 248 and f(BOX):GetHeight() == 104)
	wait(60)
	assert(#did == 0 and inHand() == 10, "nothing without the tap")
	assert(tap(FOR_POLE) == "Fishing Pole, Lucky Hat" and not asked() and mine.Fishing() and shown("ForeverGoFishingSwitch") and shown("ForeverGoFishingInfo"), what .. ": the pole and the buttons")
	local gear = ForeverGoFishingCharDB.gear
	assert(gear.main == SWORD and gear.off == SHIELD and gear.armor[1].old == HELM)
	assert(world.temp.Sound_SFXVolume == "1.000" and mine.Loud() == 1 and ForeverGoFishingDB.bite ~= false, "the sound and the vibration with it")
	wait(60)
	did = {}
	nothing("once")
	turn(false)
	assert(asked() == "weapons" and f(BOX).text.text == "Back to your weapons?" and f(NO).text == "Keep pole" and inHand() == 20, what .. ": asked on the way back")
	assert(tap(FOR_WEAPONS) == "Sword, Shield, Helm" and not asked() and not mine.Fishing() and not ForeverGoFishingCharDB.gear and not world.ours(), what .. ": the weapons, and the player's own sound")
	wait(60)
	assert(not asked() and #did == 3)
	world.fine()

	-- Not now, until Portrait mode goes on the next time. The same with the pole kept.
	turn(true)
	did = {}
	tap(NO)
	for _, event in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_ENTERING_WORLD" }) do world.fire(event) end
	ns.Fire("FWT_SCREEN")
	wait(60)
	nothing(what .. ": not again by itself")
	load({ upright = true, go = go })
	nothing("nor after a UI load")
	turn(false)
	nothing("and not on the way back without the pole")
	turn(true)
	assert(asked() == "pole", "the next time")
	tap(FOR_POLE)
	turn(false)
	did = {}
	tap(NO)
	wait(60)
	nothing("the pole is kept")
	load({ go = go })
	nothing("after a UI load too")
	assert(inHand() == 20 and mine.Fishing())
	turn(true)
	nothing("the pole is on already")
	turn(false)
	assert(asked() == "weapons")
	world.fine()
end

-- A login in Portrait mode asks once, a UI load there does not, one with another screen than before does.
start({ upright = true })
assert(asked() == "pole", "at a login")
load({ upright = true })
nothing("a UI load")
load({ upright = true, reload = false })
assert(asked() == "pole", "the next login")
load({})
nothing("without the pole there is no way back")
load({ upright = true })
assert(asked() == "pole", "a UI load with the screen turned")
start({ main = POLE, bag = { SWORD }, fishingChar = { gear = { main = SWORD, on = true } } })
nothing("a login in landscape with the pole on")
-- The bags come late at a login.
start({ upright = true, bag = {} })
nothing()
world.bags[0][1] = POLE
world.fire("BAG_UPDATE_DELAYED")
wait()
assert(asked() == "pole", "late bags")

-- Nothing to ask for.
for what, o in pairs({ ["no pole"] = { bag = { HAT } }, ["the pole on"] = { main = POLE, bag = {} } }) do
	start(o)
	turn(true)
	wait(10)
	nothing(what)
end
start({ main = POLE, bag = {}, upright = true })
turn(false)
nothing("no weapons to go back to")
start({})
world.profession = nil
turn(true)
nothing("no profession")
-- The fishing hat still on from the last time: the yes is for the pole, not for the way back.
start({ armor = { [1] = HAT }, bag = { POLE, HELM }, fishingChar = { gear = { armor = { [1] = { old = HELM, piece = HAT, on = true } } } } })
turn(true)
assert(asked() == "pole" and tap(FOR_POLE) == "Fishing Pole" and ForeverGoFishingCharDB.gear.armor[1].old == HELM)
turn(false)
did = {}
assert(asked() == "weapons" and tap(FOR_WEAPONS) == "Sword, Helm")
-- Full bags: the tap says so.
start({ off = SHIELD, size = 1 })
turn(true)
assert(asked() == "pole" and tap(FOR_POLE) == "" and world.red == "Bags are full" and inHand() == 10)

-- The same from ForeverGo's menu, in landscape and both ways.
start({ off = SHIELD, armor = { [1] = HELM }, bag = { POLE, HAT } })
world.click(f("ForeverywhereTouchMenu"))
local entry = ns.Buttons.railEntries["addon:forevergofishing:pole"]
world.tap(entry)
assert(table.concat(did, ", ") == "Fishing Pole, Lucky Hat" and mine.Fishing() and world.temp.Sound_SFXVolume and shown("ForeverGoFishingSwitch"))
did = {}
world.click(f("ForeverywhereTouchMenu"))
world.tap(entry)
assert(table.concat(did, ", ") == "Sword, Shield, Helm" and not mine.Fishing() and not world.ours() and not ForeverGoFishingCharDB.gear)
-- Some of the fishing gear is on already, some in the bags, some with nothing worn before: each piece as far as it can come back.
local GLOVES, ANGLER, BOOTS = item(33, "Gloves"), item(34, "Angler Gloves"), item(19969, "Fishing Boots")
world.items[33], world.items[19969] = { class = 4, sub = 1, loc = "INVTYPE_HAND" }, { class = 4, sub = 1, loc = "INVTYPE_FEET" }
world.items[34] = { class = 4, sub = 1, loc = "INVTYPE_HAND", lines = { { leftText = "+5 " .. world.FISHING } } }
start({ armor = { [1] = HAT, [10] = GLOVES }, bag = { POLE, ANGLER, BOOTS } })
turn(true)
assert(tap(FOR_POLE) == "Fishing Pole, Fishing Boots, Angler Gloves" and world.worn[1] == HAT)
did = {}
turn(false)
assert(tap(FOR_WEAPONS) == "Sword, Gloves" and world.worn[1] == HAT and world.worn[8] == BOOTS, "a macro can take nothing off")
-- Full bags on the way back: each piece takes the place of the one that comes on.
start({ armor = { [1] = HELM }, bag = { POLE, HAT, GLOVES }, size = 3 })
turn(true)
tap(FOR_POLE)
assert(world.bags[0][1] and world.bags[0][2] and world.bags[0][3], "full")
did = {}
turn(false)
assert(tap(FOR_WEAPONS) == "Sword, Helm" and inHand() == 10 and world.worn[1] == HELM and not ForeverGoFishingCharDB.gear and not world.red)
-- A fight starts while the gear goes on: the game takes the pole and refuses the hat. What is not on is not taken back later.
start({ armor = { [1] = HELM }, bag = { POLE, HAT } })
turn(true)
local macro = world.macro
function world.macro(line)
	if world.combat then return end

	macro(line)
	world.fight(true)
end
tap(FOR_POLE)
assert(table.concat(did, ", ") == "Fishing Pole" and world.worn[1] == HELM and not asked())
world.macro = macro
world.fine()
world.fight(false)
wait()
assert(mine.Fishing() and shown("ForeverGoFishingSwitch") and not asked(), "the buttons after the fight")
did = {}
turn(false)
assert(tap(FOR_WEAPONS) == "Sword" and world.worn[1] == HELM and not ForeverGoFishingCharDB.gear)
world.fine()

-- A fight: not in it, after it only if still upright; one that starts puts the question away, and nothing is blocked.
start({})
world.fight(true)
turn(true)
nothing("in a fight")
world.fight(false)
nothing("the moment it ends")
wait()
assert(asked() == "pole", "after it")
world.fight(true)
nothing("a fight takes it away")
wait(5)
nothing()
world.fight(false)
wait()
assert(asked() == "pole", "and it is back")
world.fight(true)
turn(false)
world.fight(false)
wait()
nothing("turned back meanwhile")
turn(true)
tap(FOR_POLE)
did = {}
world.fight(true)
turn(false)
nothing()
world.fight(false)
wait()
assert(asked() == "weapons")
world.fight(true)
turn(true)
world.fight(false)
wait()
nothing("upright again after the fight, with the pole on")
world.fine()

-- Turned while it is open, and the pole by another way.
start({})
turn(true)
assert(asked() == "pole")
world.turn(false)
nothing("gone at once in landscape")
wait(5)
nothing()
turn(true)
world.bags[0] = { SWORD }
world.wield(POLE)
nothing("put on by hand")
-- Dead: after it.
start({})
world.dead = true
turn(true)
nothing("as a ghost")
world.dead = false
wait()
assert(asked() == "pole")

-- The player types: it waits. Begun while it is open, it stays, and has no keyboard of its own.
start({})
ns.Fire("FWT_FOCUS", {})
turn(true)
nothing("typing")
ns.Fire("FWT_FOCUS")
wait()
assert(asked() == "pole" and not rawget(f(BOX), "keyboard"))
ns.Fire("FWT_FOCUS", {})
wait()
assert(asked() == "pole")
ns.Fire("FWT_FOCUS")

-- The chat opens over it and has the taps; it is there again when the chat is closed.
start({})
turn(true)
ns.ToggleChat()
assert(ns.ChatOpen() and f("ForeverGoChatPanel"):IsVisible())
local CL, CT, CR, CB = world.rect(f("ForeverGoChatPanel"))
local l, t, r, b = world.rect(f(NO))
local cx, cy = (l + r) / 2, (t + b) / 2
assert(cx > CL and cx < CR and cy > CT and cy < CB and world.at(cx, cy) ~= f(NO), "the chat first")
ns.ToggleChat()
assert(asked() == "pole" and world.at(cx, cy) == f(NO))

-- Never beside another question: the Interact one comes after the pole, and ours waits for it. So it does for our own window and ForeverGo's others.
start({ asks = true })
turn(true)
assert(asked() == "pole" and not interact())
tap(FOR_POLE)
assert(interact() and not asked(), "the Interact question after the pole")
turn(false)
assert(interact() and not asked(), "one at a time")
world.answer(true)
wait()
assert(asked() == "weapons" and not interact(), "then ours")
start({})
mine.Open()
turn(true)
nothing("our own window")
mine.Open()
wait()
assert(asked() == "pole")
start({})
-- As Hub.lua makes it, which this client has not.
local confirm = CreateFrame("Frame", "ForeverGoConfirm", UIParent)
confirm:SetFrameStrata("FULLSCREEN_DIALOG")
confirm:EnableMouse(true)
turn(true)
nothing("a question of ForeverGo's")
confirm:Hide()
wait()
assert(asked() == "pole")
-- The saved gear of an older ForeverGo first.
start({ upright = true, go = { char = { fishGear = { main = SWORD, on = true } } } })
assert(f("ForeverGoFishingWindow").page == "gear" and not asked())
ForeverGoFishingWindow:Hide()
wait()
assert(asked() == "pole")

-- Another mode: nothing in it, and an open question goes.
start({})
turn(true)
ns.SetSession(false, "pad")
nothing("the Virtual pad")
turn(false)
wait(10)
nothing()
start({ desktop = true, upright = true })
nothing("with a controller")

-- Where it is. Nothing of ForeverGo's lies under it, the stick and Jump neither, and what the game opens over it has the taps.
local function windows()
	for name, size in pairs({ LootFrame = { 170, 240 }, PlayerCastingBarFrame = { 208, 11 }, ContainerFrameCombinedBags = { 420, 500 } }) do
		local one = CreateFrame("Frame", name, UIParent)
		one:SetSize(size[1], size[2])
		one:EnableMouse(true)
		one:SetPoint("CENTER")
		one:Hide()
	end
	UIPanelWindows = { LootFrame = { area = "left" } }
end
local function centre(one)
	local l, t, r, b = world.rect(one)
	return (l + r) / 2, (t + b) / 2
end
for what, char in pairs(CHARS) do
	for _, forms in ipairs({ 0, 3, 7 }) do
		for _, up in ipairs({ true, false }) do
			local where = ("%s, %d stances, %s"):format(what, forms, up and "upright" or "landscape")
			start({ go = { char = char(), forms = forms }, frames = windows })
			turn(true)
			if not up then
				tap(FOR_POLE)
				turn(false)
			end
			assert(asked() == (up and "pole" or "weapons"), where)
			local W, H = ns.Screen()
			local L, T, R, B = world.rect(f(BOX))
			assert(L >= 0 and T >= 0 and R <= W and B <= H, where .. ": on the screen")
			for _, name in ipairs({ up and FOR_POLE or FOR_WEAPONS, NO }) do
				local l, t, r, b = world.rect(f(name))
				assert(world.at(centre(f(name))) == f(name) and b - t >= ns.Dp(32) and l >= L and r <= R and b <= B, where .. ": " .. name)
			end
			local n = 0
			for _, one in ipairs(world.frames) do
				local name = type(one.name) == "string" and one.name or ""
				local key = name:find("^ForeverywhereTouchKey")
				if (key or one.mouse) and name:find("^Forever") and not name:find("^" .. BOX) and one:IsVisible() and world.rect(one) and one:GetEffectiveAlpha() > 0 then
					local l, t, r, b = world.rect(one)
					assert(l >= R or r <= L or t >= B or b <= T, ("%s: over %s %s"):format(where, name, world.text({ L, T, R, B, l, t, r, b })))
					n = n + 1
				end
			end
			assert(n >= 8, where .. ": looked at " .. n)
			for _, name in ipairs({ "LootFrame", "ContainerFrameCombinedBags" }) do
				local one, x, y = f(name), centre(f(NO))
				one:SetScale(1)
				one:ClearAllPoints()
				one:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x - 20, 20 - y)
				one:Show()
				assert(world.at(x, y) == one, where .. ": " .. name .. " has its taps")
				one:Hide()
				assert(world.at(x, y) == f(NO))
			end
			world.fine()
		end
	end
end
io.write("ask_spec ok\n")
