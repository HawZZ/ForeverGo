-- Run from the repo root: lua addons/ForeverGoFishing/spec/row_spec.lua
-- The buttons of the row and the way to the pole: one tap is one action, nothing is equipped or used without one, and no item is ever lost. The
-- catch list, the sound switch, the bite, and the gear an older ForeverGo had saved.
local world = dofile("addons/ForeverGoFishing/spec/world.lua")

local FISHING = world.FISHING
local function item(id, name, enchant) return ("|cff|Hitem:%d:%s:::::::60:::::::|h[%s]|h|r"):format(id, enchant or "", name) end
local SWORD, SHIELD, STAFF, AXE = item(10, "Sword", 7), item(11, "Shield"), item(12, "Staff"), item(13, "Axe")
local POOR, GOOD = item(20, "Fishing Pole"), item(21, "Big Iron Fishing Pole")
world.items = {
	[11] = { class = 4, sub = 6 }, [12] = { sub = 10, wide = true }, [20] = { sub = 20, wide = true },
	[21] = { sub = 20, wide = true, lines = { { leftText = "Item Level 20" }, { leftText = "Equip: Increased " .. FISHING .. " +20." } } },
}
local SWITCH, POLE = "ForeverGoFishingSwitch", "ForeverGoFishingPole"
local mine, ns, did, red, refuseOff

local function f(name) return world.named[name] end
local function shown(name) return f(name):IsVisible() end
local function tap(name)
	assert(shown(name), name .. " is there")
	did, world.red = {}, nil
	world.click(f(name))
	red = world.red
	return table.concat(did, ", ")
end
local function ids() return tostring(world.idOf(world.worn[16])) .. " " .. tostring(world.idOf(world.worn[17])) end

-- The game's macro commands. Two hands need both slots, and what comes off needs a place in the bags.
local function find(name)
	for bag, list in pairs(world.bags) do for slot = 1, world.sizes[bag] do if list[slot] and list[slot]:find("[" .. name .. "]", 1, true) then return bag, slot end end end
end
local function stow(link)
	for slot = 1, world.sizes[0] do if not world.bags[0][slot] then world.bags[0][slot] = link return true end end
end
local function wide(link) return link and (world.items[world.idOf(link)] or {}).wide end
local function equipped(slot) world.fire("PLAYER_EQUIPMENT_CHANGED", slot) end
local COMMANDS = {
	["/stopcasting"] = function() did[#did + 1] = "stop" world.channeling = false world.update() end,
	["/cast"] = function(spell) did[#did + 1] = "cast " .. spell world.channeling = spell world.update() end,
	["/equipslot"] = function(rest)
		local slot, name = rest:match("^(%d+) (.+)$")
		slot = tonumber(slot)
		did[#did + 1] = "equip " .. slot .. " " .. name
		local bag, at = name:match("^(%d+) (%d+)$")
		bag, at = tonumber(bag), tonumber(at)
		if bag then did[#did] = "equip " .. slot .. " " .. world.bags[bag][at]:match("%[(.-)%]") else bag, at = find(name) end
		if not bag or slot == 17 and (wide(world.worn[16]) or refuseOff) then return end

		local link, off = world.bags[bag][at], slot == 16 and wide(world.bags[bag][at]) and world.worn[17]
		world.bags[bag][at] = world.worn[slot]
		if off and not stow(off) then world.bags[bag][at] = link return end
		world.worn[slot] = link
		if off then world.worn[17] = nil equipped(17) end
		equipped(slot)
		world.fire("BAG_UPDATE_DELAYED")
	end,
}
function world.macro(line)
	local command, rest = line:match("^(%S+)%s*(.*)$")
	COMMANDS[command](rest)
end

function world.item(what, target) did[#did + 1] = ("use %s on %s"):format(what, target) end

local function boot(spec)
	did, red, refuseOff = {}, nil, false
	spec.allow = true
	spec.fishingChar = spec.fishingChar or {}
	mine, ns = world.start(spec)
	return mine
end
local turn = world.turn
local function saved() return ForeverGoFishingCharDB.gear end
local function icon() return f(SWITCH).icon:GetTexture() end
-- Our window, and its button for the pole.
local function window() if not (f("ForeverGoFishingWindow") and shown("ForeverGoFishingWindow")) then mine.Open() end end
local function entryIcon() return f(POLE).icon:GetTexture() end
local function menu()
	window()
	local what = tap(POLE)
	assert(shown("ForeverGoFishingWindow") == (what == ""), "the window closes, unless nothing happened")
	return what
end
local function minutes() for _ = 1, 120 do world.tick(1) end end

-- The way to the pole: a button in our window, on both screens. The row is there while the pole is on.
boot({ main = SWORD, off = SHIELD, bag = { POOR, GOOD, AXE } })
for _, up in ipairs({ false, true }) do
	if up then turn(true) end
	did = {}
	assert(not shown(SWITCH) and ids() == "10 11", "no pole, no buttons")
	minutes()
	assert(not shown(SWITCH) and ids() == "10 11" and #did == 0, "nothing by itself, and no question")
	assert(menu() == "equip 16 Big Iron Fishing Pole" and ids() == "21 nil" and shown(SWITCH), "the pole with the most Fishing")
	assert(saved().main == SWORD and saved().off == SHIELD and saved().on and icon() == "item10" and entryIcon() == "item10")
	if up then
		turn(false)
		assert(shown(SWITCH) and ids() == "21 nil" and #did == 1, "turning the phone changes no gear")
		turn(true)
	end
	assert(tap(SWITCH) == "equip 16 Sword, equip 17 Shield" and ids() == "10 11" and not saved() and not shown(SWITCH), "both back, forgotten, and the row is gone")
	assert(menu() ~= "" and menu() == "equip 16 Sword, equip 17 Shield" and ids() == "10 11", "and back by the menu too")
end
assert(find("Axe") and find("Fishing Pole") and find("Big Iron Fishing Pole"), "everything is still there")

-- And by the entry in ForeverGo's menu: one tap there and one back, on both screens. It shows what a tap puts on, and a ring while the pole is on.
local function entry() return ns.Buttons.railEntries["addon:forevergofishing:pole"] end
local function rail()
	world.click(f("ForeverywhereTouchMenu"))
	assert(ns.railOpen and entry():IsVisible(), "the menu is open")
	did, world.red = {}, nil
	world.click(entry())
	assert(not ns.railOpen, "and closes")
	red = world.red
	return table.concat(did, ", ")
end
boot({ main = SWORD, off = SHIELD, bag = { POOR, GOOD, AXE } })
for _, up in ipairs({ false, true }) do
	if up then turn(true) end
	minutes()
	assert(ids() == "10 11" and #did == (up and 2 or 0), "nothing by itself")
	assert(rail() == "equip 16 Big Iron Fishing Pole" and ids() == "21 nil" and shown(SWITCH) and saved().main == SWORD)
	assert(entry().icon:GetTexture() == "item10", "the way back")
	assert(rail() == "equip 16 Sword, equip 17 Shield" and ids() == "10 11" and not saved() and not shown(SWITCH))
	assert(entry().icon:GetTexture() == [[Interface\Icons\INV_Fishingpole_02]])
end
-- The window, the row and the menu are one switch, and what a fight changed is in the menu after it.
assert(menu() ~= "" and rail() == "equip 16 Sword, equip 17 Shield")
rail()
world.fight(true)
assert(tap(SWITCH) == "equip 16 Sword, equip 17 Shield")
world.fight(false)
assert(entry().icon:GetTexture() == [[Interface\Icons\INV_Fishingpole_02]] and rail() == "equip 16 Big Iron Fishing Pole")
boot({ main = SWORD, bag = { AXE } })
assert(rail() == "" and red == "No fishing pole" and ids() == "10 nil")
world.fine()

-- The pole is on through a login: the row is there and the way back too.
boot({ main = SWORD, off = SHIELD, bag = { GOOD } })
menu()
boot({ main = world.worn[16], off = world.worn[17], bag = world.bags[0], fishingChar = ForeverGoFishingCharDB })
world.fire("PLAYER_ENTERING_WORLD")
assert(shown(SWITCH) and #did == 0 and tap(SWITCH) == "equip 16 Sword, equip 17 Shield" and ids() == "10 11")

-- In a fight: there and back and there again, without a blocked call, and the row stays until it is over.
boot({ main = SWORD, off = SHIELD, bag = { GOOD } })
menu()
world.fight(true)
assert(tap(SWITCH) == "equip 16 Sword, equip 17 Shield" and ids() == "10 11")
assert(tap(SWITCH) == "equip 16 Big Iron Fishing Pole" and ids() == "21 nil" and saved().off == SHIELD)
assert(tap(SWITCH) == "equip 16 Sword, equip 17 Shield" and shown(SWITCH) and mine.Fishing())
world.fight(false)
assert(not shown(SWITCH) and not mine.Fishing() and not saved())

-- No room for the off hand: nothing moves. One free place is enough. A two-hander needs none.
boot({ main = SWORD, off = SHIELD, bag = { GOOD }, size = 1 })
assert(menu() == "" and red == "Bags are full" and ids() == "10 11" and not saved())
world.sizes[0] = 2
world.fire("BAG_UPDATE_DELAYED")
assert(menu() ~= "" and ids() == "21 nil")
boot({ main = STAFF, bag = { GOOD }, size = 1 })
assert(menu() ~= "" and ids() == "21 nil")
assert(tap(SWITCH) == "equip 16 Staff" and ids() == "12 nil" and not saved())

-- No pole, and a pole with nothing to go back to.
boot({ main = SWORD, bag = { AXE } })
assert(menu() == "" and red == "No fishing pole" and ids() == "10 nil")
boot({ main = GOOD, bag = { AXE } })
assert(tap(SWITCH) == "" and red == "No weapons to switch to" and ids() == "21 nil")

-- Bare hands.
boot({ bag = { GOOD } })
assert(menu() ~= "" and ids() == "21 nil" and not saved())

-- Another weapon by hand: the saved ones are forgotten.
boot({ main = SWORD, off = SHIELD, bag = { GOOD, AXE } })
menu()
world.macro("/equipslot 16 Axe")
assert(ids() == "13 nil" and not saved() and not shown(SWITCH))

-- The game refuses the off hand: the next tap is for it alone.
boot({ main = SWORD, off = SHIELD, bag = { GOOD, AXE } })
menu()
refuseOff = true
tap(SWITCH)
assert(ids() == "10 nil" and saved().off == SHIELD and entryIcon() == "item11")
refuseOff = false
assert(menu() == "equip 17 Shield" and ids() == "10 11" and not saved())

-- A saved weapon is sold: forgotten once, and the other one still goes back.
menu()
local bag, slot = find("Sword")
world.bags[bag][slot] = nil
world.fire("BAG_UPDATE_DELAYED")
assert(not saved().main and saved().off == SHIELD)
bag, slot = find("Shield")
world.bags[bag][slot] = nil
world.fire("BAG_UPDATE_DELAYED")
assert(not saved() and tap(SWITCH) == "" and red == "No weapons to switch to")

-- Two of the same weapon: each hand takes its own from its own place. One of them sold: only the other one is still wanted.
boot({ main = SWORD, off = SWORD, bag = { GOOD, AXE } })
menu()
local exact = {}
local macro = world.macro
world.macro = function(line) exact[#exact + 1] = line macro(line) end
tap(SWITCH)
world.macro = macro
assert(exact[1]:match("^/equipslot 16 %d+ %d+$") and exact[2]:match("^/equipslot 17 %d+ %d+$") and exact[1]:sub(14) ~= exact[2]:sub(14), "two places")
assert(not f(SWITCH).attrs.macrotext:find("%d+ %d+ %d+"), "by name while it waits")
assert(ids() == "10 10" and not saved(), ids())
menu()
bag, slot = find("Sword")
world.bags[bag][slot] = nil
world.fire("BAG_UPDATE_DELAYED")
assert(saved().main == SWORD and not saved().off)
assert(tap(SWITCH) == "equip 16 Sword" and ids() == "10 nil" and not saved())

-- The player reaches a new level with the pole on: the links change, the weapons are the same.
boot({ main = SWORD, off = SHIELD, bag = { GOOD } })
menu()
for at, link in pairs(world.bags[0]) do world.bags[0][at] = link:gsub(":60:", ":61:") end
world.fire("BAG_UPDATE_DELAYED")
assert(saved().main and tap(SWITCH) == "equip 16 Sword, equip 17 Shield" and not saved(), "levelled up")

-- The lure: the strongest one the character can use, on the pole, once a tap.
local LURE = "ForeverGoFishingLure"
-- What a tap on the main button casts.
local function fish() return ns.Wheel.main.attrs.type == "spell" and ns.Wheel.main.attrs.spell or ns.Wheel.main.attrs.type end
local function grey() return f(LURE).attrs.type == nil end
local function swipe() local cd for _, one in ipairs(world.frames) do if one.kind == "Cooldown" and one.parent == f(LURE) then cd = one end end return cd end
boot({ main = SWORD, bag = { GOOD }, counts = { [6533] = 1, [291005] = 2, [6530] = 3, [268880] = 1 }, fishingDb = { lure = false } })
C_Item.GetItemSpell = function(id) return "Lure", id * 10 end
local drawn
swipe().SetCooldown = function(_, from, lasts) drawn = { from, lasts } end
swipe().Clear = function() drawn = nil end
assert(grey(), "not on a weapon")
menu()
world.usable[6533] = false
world.fire("SKILL_LINES_CHANGED")
assert(tap(LURE) == "use item:291005 on 16" and not red)
world.usable[6533] = nil
world.fire("SKILL_LINES_CHANGED")
assert(tap(LURE) == "use item:6533 on 16")
-- Fish waits while it is being put on, and never longer.
for _, stop in ipairs({ "UNIT_SPELLCAST_STOP", "PLAYER_REGEN_DISABLED", "PLAYER_ENTERING_WORLD" }) do
	world.fire("UNIT_SPELLCAST_START", "player", "guid", 777)
	world.fire("UNIT_SPELLCAST_START", "party1", "guid", 65330)
	assert(fish() == FISHING)
	world.fire("UNIT_SPELLCAST_START", "player", "guid", 65330)
	assert(fish() == "none" and f("ForeverGoFishingFish").attrs.type == nil, "a tap on Fish does nothing")
	world.fire("UNIT_SPELLCAST_STOP", "party1")
	assert(fish() == "none")
	world.fire(stop, "player")
	assert(fish() == FISHING and f("ForeverGoFishingFish").attrs.type == "macro", "after " .. stop)
end
-- With one on: none is used, and the game's cooldown has the time left.
world.enchant = { enchantID = 266, remainingTimeMs = 120000, hasExpirationTime = true }
world.fire("WEAPON_ENCHANT_CHANGED")
assert(tap(LURE) == "" and not red and drawn[2] == 300 and math.abs(drawn[1] + 300 - (world.now + 120)) < 0.01)
world.enchant = nil
world.fire("WEAPON_ENCHANT_CHANGED")
assert(not drawn and not grey())
world.fight(true)
assert(tap(LURE) == "" and not red, "not in a fight")
world.fight(false)
world.counts = {}
world.fire("BAG_UPDATE_DELAYED")
assert(grey() and tap(LURE) == "" and red == "No lures")
-- The hat works from the head only: from the bags the tap would put it on.
world.counts = { [259846] = 1, [6529] = 1 }
world.fire("BAG_UPDATE_DELAYED")
assert(tap(LURE) == "use item:6529 on 16")
world.worn[1] = item(259846, "Wide-Brimmed Fishing Hat")
world.fire("PLAYER_EQUIPMENT_CHANGED", 1)
assert(tap(LURE) == "use 1 on 16")

-- The lure first: while one is missing and there is one, the main button's tap puts it on, and says so. The next one casts.
local LURE_LINES = "use item:6530, use 16"
local function main()
	local a = ns.Wheel.main.attrs
	local shown, caption = ns.MainOffer.Shown(), ""
	if shown then caption = shown.caption .. " " .. tostring(shown.icon) end
	return (a.type == "macro" and a.macrotext and a.macrotext:gsub("/", ""):gsub("\n", ", ") or a.type == "spell" and "cast " .. a.spell or a.type), caption
end
local function says(does, caption, what)
	local now, words = main()
	assert(now == does and words == caption, ("%s: %s (%s)"):format(what, now, words))
end
local ROD = [[Interface\Icons\Trade_Fishing]]
local function enchanted(on)
	world.enchant = on and { enchantID = 263, remainingTimeMs = 600000, hasExpirationTime = true } or nil
	world.fire("WEAPON_ENCHANT_CHANGED")
end
boot({ main = SWORD, bag = { GOOD }, counts = { [6530] = 2 } })
assert(ns.MainOffer.Shown() == nil)
menu()
says(LURE_LINES, "Lure item6530", "the first tap")
minutes()
says(LURE_LINES, "Lure item6530", "nothing by itself")
assert(#did == 1 and did[1]:find("equip 16"), "and nothing used")
world.fire("UNIT_SPELLCAST_START", "player", "guid", 65300)
says("none", "Lure item6530", "while it is being put on")
world.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 65300)
world.fire("UNIT_SPELLCAST_STOP", "player")
says("cast " .. FISHING, "Fish " .. ROD, "on, and the game has not told yet: no second lure")
world.counts = { [6530] = 1 }
enchanted(true)
says("cast " .. FISHING, "Fish " .. ROD, "with the lure on")
-- It runs out while the line is out: the reel-in stays, and the next tap after it is the lure's.
world.channel(FISHING)
says("none", "Reel in " .. ROD, "the line out")
enchanted(false)
says("none", "Reel in " .. ROD, "the lure ran out meanwhile")
assert(world.bindings["CTRL-SHIFT-F2"] == "INTERACTTARGET")
world.channel(false)
says(LURE_LINES, "Lure item6530", "then the lure")
-- Broken off by a step: the same tap again.
world.fire("UNIT_SPELLCAST_START", "player", "guid", 65300)
world.fire("UNIT_SPELLCAST_STOP", "player")
says(LURE_LINES, "Lure item6530", "broken off")
-- A fight that starts while it is being put on: the player's own button, and after it the lure again.
world.fire("UNIT_SPELLCAST_START", "player", "guid", 65300)
world.fight(true)
assert(ns.MainOffer.Shown() == nil and (main()) ~= "none" and (main()) ~= LURE_LINES, "the own button in a fight")
world.fire("UNIT_SPELLCAST_STOP", "player")
enchanted(false)
assert(ns.MainOffer.Shown() == nil)
world.fight(false)
says(LURE_LINES, "Lure item6530", "after the fight")
-- The last one used, none left: it just casts. The switch turns it off and on.
world.counts = {}
world.fire("BAG_UPDATE_DELAYED")
says("cast " .. FISHING, "Fish " .. ROD, "no lure")
world.counts = { [6530] = 1 }
world.fire("BAG_UPDATE_DELAYED")
says(LURE_LINES, "Lure item6530", "one again")
mine.LureFirst(false)
says("cast " .. FISHING, "Fish " .. ROD, "switched off")
assert(ForeverGoFishingDB.lure == false and tap(LURE) == "use item:6530 on 16", "its own button still works")
mine.LureFirst(true)
says(LURE_LINES, "Lure item6530", "and on")
world.setTarget(true)
assert(ns.MainOffer.Shown() == nil, "not with a target")
world.setTarget(false)
-- The hat's own, from the head.
world.counts = {}
world.worn[1] = item(259846, "Wide-Brimmed Fishing Hat")
world.fire("PLAYER_EQUIPMENT_CHANGED", 1)
says("use 1, use 16", "Lure item259846", "the hat")
world.worn[1] = nil
world.fire("PLAYER_EQUIPMENT_CHANGED", 1)
-- Without the main button the row's Fish does the same.
boot({ main = GOOD, counts = { [6530] = 1 }, go = { char = world.grid() } })
local FISH = f("ForeverGoFishingFish")
local GUARD = ("/stopmacro [@target,exists][combat][channeling:%s]\n"):format(FISHING)
assert(FISH.attrs.macrotext == GUARD .. "/use item:6530\n/use 16" and FISH.icon:GetTexture() == "item6530")
enchanted(true)
assert(FISH.attrs.macrotext == GUARD .. "/cast " .. FISHING and FISH.icon:GetTexture() == ROD)
enchanted(false)
world.fine()

-- Throw again: there while the line is out, in a fight too, and one tap throws once.
local AGAIN = "ForeverGoFishingAgain"
boot({ main = GOOD })
assert(not shown(AGAIN))
for _, fight in ipairs({ false, true }) do
	if fight then world.fight(true) end
	world.channeling = "Hearthstone"
	world.update()
	assert(not shown(AGAIN))
	world.channeling = FISHING
	world.update()
	assert(tap(AGAIN) == "stop, cast " .. FISHING and shown(AGAIN))
	did = {}
	minutes()
	assert(#did == 0)
	world.channeling = false
	world.update()
	assert(not shown(AGAIN))
end
world.fight(false)
world.channeling = FISHING
world.wield(SWORD)
assert(not shown(AGAIN), "not without the pole")
world.channeling = false

-- The info line.
local INFO = "ForeverGoFishingInfo"
local function line() return shown(INFO) and f(INFO).text:GetText() or nil end
local fishing = true
IsFishingLoot = function() return fishing end
GetNumLootItems = function() return 0 end
boot({ main = SWORD })
local function catch() world.fire("LOOT_READY") world.fire("LOOT_READY") world.fire("LOOT_CLOSED") end
catch()
assert(not line())
for _, up in ipairs({ false, true }) do
	if up then turn(true) end
	local plain = ns.HudRects().loot.b
	world.wield(GOOD)
	assert(ns.HudRects().loot.b == plain, "nothing of the screen moves for a pole")
	assert(line() == "Fishing 143/150 · 0 caught · 0 got away", line())
	catch() catch()
	world.fire("UI_ERROR_MESSAGE", 1, ERR_FISH_ESCAPED)
	world.fire("UI_ERROR_MESSAGE", 1, "Something else")
	fishing = false
	catch()
	fishing = true
	assert(line() == "Fishing 143/150 · 2 caught · 1 got away", line())
	local _, top, _, bottom = world.rect(f(INFO))
	assert(world.at((world.rect(f(INFO))) + 5, (top + bottom) / 2) == f(INFO))
	if up then
		local rects = ns.HudRects()
		assert(bottom <= rects.cast.t + 0.01 and top >= rects.loot.b and top >= rects.party.b and top >= rects.tracker.b and rects.errors.b < top, "over the cast bar, under the loot window and the rest")
	end
	f(INFO).scripts.OnMouseUp(f(INFO))
	assert(shown("ForeverGoFishingWindow"), "a tap opens the window")
	mine.Open()
	-- Weapons for a fight, and the pole again: it goes on. A long break ends it.
	world.wield(SWORD)
	assert(not line())
	world.now = world.now + 300
	world.wield(GOOD)
	assert(line() == "Fishing 143/150 · 2 caught · 1 got away" and mine.Row.Minutes() == 0, line())
	world.wield(SWORD)
	world.now = world.now + 601
end
world.wield(GOOD)
assert(line() == "Fishing 143/150 · 0 caught · 0 got away", "from zero")
-- Away while the chat covers its place.
ns.ChatOpen = function() return world.chat end
world.chat = true
ns.Fire("FWT_CHAT")
assert(f(INFO):GetEffectiveAlpha() == 0)
world.chat = false
ns.Fire("FWT_CHAT")
assert(f(INFO):GetEffectiveAlpha() == 1)
-- The other fishing addon has a display and soft targets of its own; our buttons work beside it.
boot({ main = SWORD, bag = { GOOD }, addons = { "SchmendrickFishingForever" }, fishingDb = { quiet = true } })
menu()
assert(not f(INFO) and not world.ours() and shown(SWITCH) and fish() == FISHING)
mine.Open()
mine.Open()
world.fine()

-- Hat, boots and gloves go with the pole, and only for a tap outside a fight.
local HELM, LUCKY, WORN, BOOTS, ANGLER, MITTS, GRIPS, CAP = item(30, "Helm"), item(19972, "Lucky Fishing Hat"), item(7996, "Worn Fishing Hat"), item(31, "Boots"), item(19969, "Angler Boots"), item(32, "Mitts"), item(33, "Grips", 846), item(34, "Cap")
for id, loc in pairs({ [30] = "HEAD", [19972] = "HEAD", [7996] = "HEAD", [34] = "HEAD", [31] = "FEET", [19969] = "FEET", [32] = "HAND", [33] = "HAND" }) do world.items[id] = { class = 4, sub = 1, loc = "INVTYPE_" .. loc } end
world.items[19972].lines = { { leftText = "+5 " .. FISHING } }
world.items[33].lines = { { leftText = FISHING .. " +2" } }
-- A number after "Equip:" that is not Fishing, and a skill it only asks for.
world.items[34].lines = { { leftText = "Equip: +40 Attack Power." }, { leftText = "Requires " .. FISHING .. " (100)" } }
local function armor() return ("%s %s %s"):format(tostring(world.idOf(world.worn[1])), tostring(world.idOf(world.worn[8])), tostring(world.idOf(world.worn[10]))) end
local function geared(bag) boot({ main = SWORD, off = SHIELD, armor = { [1] = HELM, [8] = BOOTS, [10] = MITTS }, bag = bag or { GOOD, CAP, WORN, LUCKY, ANGLER, GRIPS } }) end
geared()
assert(menu() == "equip 16 Big Iron Fishing Pole, equip 1 Lucky Fishing Hat, equip 8 Angler Boots, equip 10 Grips" and ids() == "21 nil" and armor() == "19972 19969 33", armor())
assert(tap(SWITCH) == "equip 16 Sword, equip 17 Shield, equip 1 Helm, equip 8 Boots, equip 10 Mitts" and ids() == "10 11" and armor() == "30 31 32" and not saved(), "all of the old ones")
-- In a fight the weapons only. The armour comes with the next tap after it, on the menu's entry: the row is gone by then.
menu()
world.fight(true)
assert(tap(SWITCH) == "equip 16 Sword, equip 17 Shield" and armor() == "19972 19969 33" and icon():find("Fishingpole"))
assert(tap(SWITCH) == "equip 16 Big Iron Fishing Pole" and tap(SWITCH) == "equip 16 Sword, equip 17 Shield")
world.fight(false)
assert(not shown(SWITCH) and entryIcon() == "item30" and menu() == "equip 1 Helm, equip 8 Boots, equip 10 Mitts" and not saved() and entryIcon():find("Fishingpole"))
-- Changed by hand: left alone. Sold: forgotten. A UI load keeps the rest.
geared()
menu()
world.macro("/equipslot 1 Cap")
assert(not saved().armor[1] and saved().armor[8].on)
bag, slot = find("Boots")
if world.bags[bag][slot] ~= BOOTS then for at, link in pairs(world.bags[bag]) do if link == BOOTS then slot = at end end end
world.bags[bag][slot] = nil
world.fire("BAG_UPDATE_DELAYED")
assert(not saved().armor[8] and tap(SWITCH) == "equip 16 Sword, equip 17 Shield, equip 10 Mitts" and armor() == "34 19969 32")
-- Nothing better in the bags, or nothing worn there before: that piece stays on and is not asked for.
boot({ main = SWORD, armor = { [1] = LUCKY }, bag = { GOOD, WORN, ANGLER } })
assert(menu() == "equip 16 Big Iron Fishing Pole, equip 8 Angler Boots" and tap(SWITCH) == "equip 16 Sword" and armor() == "19972 19969 nil" and not saved())

-- What ForeverGo up to Beta 6 saved is offered once, and only read. A yes: it goes back as if we had saved it.
local function press(words) for _, one in ipairs(world.frames) do if one.kind == "Button" and one:IsVisible() and one.text == words then return world.click(one) end end error(words) end
local function theirs() return { fishGear = { main = SWORD, off = SHIELD, on = true, keep = true, armor = { [1] = { old = HELM, piece = LUCKY, on = true }, [8] = "broken" } } } end
local function older(o)
	o = o or {}
	boot({ main = GOOD, armor = { [1] = LUCKY }, bag = { SWORD, SHIELD, HELM }, go = { char = theirs() }, fishingChar = o.char, fishingDb = o.db })
	return world.text(ForeverGoCharDB.fishGear)
end
local function asked() return f("ForeverGoFishingWindow") and shown("ForeverGoFishingWindow") and f("ForeverGoFishingWindow").page == "gear" end
local was = older()
assert(asked() and not saved(), "offered at the login")
press(YES)
assert(not asked() and saved().main == SWORD and tap(SWITCH) == "equip 16 Sword, equip 17 Shield, equip 1 Helm" and not saved())
assert(world.text(ForeverGoCharDB.fishGear) == was, "never written")
local mineNow = ForeverGoFishingCharDB
older({ char = mineNow })
assert(not asked(), "once")
older()
press(NO)
assert(not saved() and tap(SWITCH) == "" and red == "No weapons to switch to")
older({ char = ForeverGoFishingCharDB })
assert(not asked(), "a No counts too")
-- A fight closes it, and that is no answer. Gear of our own is worth more.
older()
world.fight(true)
world.fight(false)
assert(not asked())
mine.Open()
assert(asked())
older({ char = { gear = { main = AXE, on = true } } })
assert(not asked() and saved().main == AXE)
for _, broken in ipairs({ "text", { main = 5 }, {} }) do
	boot({ main = GOOD, go = { char = { fishGear = broken } } })
	assert(not asked())
end

-- Food: a button only when there was some as the pole went on. One tap eats one, none while eating or with the bonus on.
local FOOD, BONUS = "ForeverGoFishingFood", 1249521
local spells = C_Item.GetItemSpell
C_Item.GetItemSpell = function(id) return "Food", id * 10 end
boot({ main = GOOD, counts = { [8957] = 1 } })
assert(tap(FOOD) == "use item:8957 on nil")
world.counts[6316] = 2
world.fire("BAG_UPDATE_DELAYED")
assert(tap(FOOD) == "use item:6316 on nil", "the simplest one")
world.auras[63160] = { duration = 21, expirationTime = world.now + 21 }
world.fire("UNIT_AURA", "player")
assert(tap(FOOD) == "" and not red, "while eating")
world.auras = { [BONUS] = { duration = 900, expirationTime = world.now + 900 } }
world.fire("UNIT_AURA", "player")
assert(tap(FOOD) == "" and not red, "with the bonus on")
world.auras = {}
world.fire("UNIT_AURA", "player")
world.fight(true)
assert(tap(FOOD) == "", "not in a fight")
world.fight(false)
world.counts = {}
world.fire("BAG_UPDATE_DELAYED")
assert(shown(FOOD) and tap(FOOD) == "" and red == "No fishing food", "the row stays as it is")
world.wield(SWORD)
world.wield(GOOD)
assert(not shown(FOOD) and shown(SWITCH))
C_Item.GetItemSpell = spells

-- Two notices, once each.
boot({ main = GOOD, bag = { SWORD }, size = 2, counts = { [6529] = 1 } })
local function throw(spell) world.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "guid", spell or 7620) end
local function notice(what) local was = world.red world.red = nil return was == what end
notice()
throw()
assert(notice(nil))
world.bags[0][2] = AXE
throw()
assert(notice("Bags are full"))
throw()
assert(notice(nil), "not on every cast")
world.bags[0][2] = nil
throw()
world.bags[0][2] = AXE
throw(99)
assert(notice(nil), "another channel")
throw()
assert(notice("Bags are full"))
local function lure(ms) world.enchant = ms and { enchantID = 263, remainingTimeMs = ms, hasExpirationTime = true } or nil world.fire("WEAPON_ENCHANT_CHANGED") end
lure(60000)
world.now = world.now + 30
lure()
assert(notice(nil), "gone before its time")
lure(60000)
world.now = world.now + 60
world.fight(true)
lure()
assert(notice("Lure is off"))
world.fire("WEAPON_ENCHANT_CHANGED")
assert(notice(nil))
world.fight(false)
lure(60000)
world.worn[16] = SWORD
world.now = world.now + 60
lure()
assert(notice(nil), "no pole on")

-- The catch list: what went into the bags, for this visit, and still there to read afterwards.
local slots
GetNumLootItems = function() return #slots end
GetLootSlotInfo = function(i) return "icon", "name", slots[i][2] end
GetLootSlotLink = function(i) return slots[i][1] end
local TROUT, BOOT = item(40, "Trout"), item(41, "Old Boot")
local function list()
	if not (f("ForeverGoFishingWindow") and shown("ForeverGoFishingWindow")) then mine.Open() end
	local out = {}
	for _, one in ipairs(world.frames) do if rawget(one, "count") and rawget(one, "name") and type(one.name) == "table" and one:IsVisible() then out[#out + 1] = one.name:GetText():match("%[(.-)%]") .. " " .. one.count:GetText() end end
	return table.concat(out, ", ")
end
local function land(what, taken)
	slots = what
	world.fire("LOOT_READY", true)
	world.fire("LOOT_READY", true)
	for i = 1, taken or #what do world.fire("LOOT_SLOT_CLEARED", i) end
	world.fire("LOOT_CLOSED")
end
slots = {}
boot({ main = GOOD })
assert(list() == "")
throw() throw()
land({ { TROUT, 1 } })
land({ { TROUT, 2 }, { BOOT, 1 } })
land({ { BOOT, 1 }, { TROUT, 1 } }, 1)
land({ { nil, 5 } })
-- The loot told of again after a slot was emptied.
slots = { { BOOT, 0 }, { BOOT, 0 } }
world.fire("LOOT_READY", true)
world.fire("LOOT_SLOT_CLEARED", 1)
slots[1][2] = 9
world.fire("LOOT_READY", true)
world.fire("LOOT_SLOT_CLEARED", 1)
world.fire("LOOT_CLOSED")
fishing = false
land({ { AXE, 1 } })
fishing = true
assert(list() == "Trout 3, Old Boot 2", list())
world.fire("UI_ERROR_MESSAGE", 1, ERR_FISH_ESCAPED)
world.now = world.now + 65
world.wield(SWORD)
throw()
land({ { TROUT, 1 } })
world.fire("UI_ERROR_MESSAGE", 1, ERR_FISH_ESCAPED)
world.now = world.now + 600
local C = mine.Row.Catches
assert(mine.Row.Minutes() == 2 and C.casts == 2 and C.away == 1 and C.caught == 5 and list() == "Trout 3, Old Boot 2")
world.now = world.now + 1
world.wield(GOOD)
assert(list() == "", "from zero with the next time")

-- The sound switch. world.cvars: what is saved, world.temp: over it. Only what a temp value covers can change, and only with the switch on.
local player, temp = {}, world.temp
local MUSIC, SFX, MASTER = "Sound_MusicVolume", "Sound_SFXVolume", "Sound_MasterVolume"
local function volumes() local out = {} for name, v in pairs(temp) do if name:find("^Sound_") then out[#out + 1] = name:match("_(%a+)Volume") .. "=" .. v end end table.sort(out) return table.concat(out, " ") end
world.cvars = { [MUSIC] = "0.4", Sound_AmbienceVolume = "0.6", Sound_DialogVolume = "0", [SFX] = "0.5", [MASTER] = "0.8" }
player = world.cvars
local volumesSaved = "0.4 0.6 0 0.5 0.8"
local function own() return ("%s %s %s %s %s"):format(player[MUSIC], player.Sound_AmbienceVolume, player.Sound_DialogVolume, player[SFX], player[MASTER]) end
for name in pairs(temp) do temp[name] = nil end
boot({ main = SWORD, fishingDb = { quiet = false } })
world.reads = 0
world.wield(GOOD)
assert(volumes() == "" and world.reads == 0 and not mine.Quiet(), "a No: nothing is even read")
world.wield(SWORD)
boot({ main = SWORD })
assert(volumes() == "", "on at first, but not before the pole")
world.wield(GOOD)
assert(volumes() == "Ambience=0.150 Music=0.100 SFX=1.000" and mine.Loud() == 1 and own() == volumesSaved, volumes())
world.wield(SWORD)
assert(volumes() == "" and not mine.Loud() and own() == volumesSaved, "back with the weapons")
world.wield(GOOD)
mine.Quiet(false)
assert(volumes() == "" and own() == volumesSaved and not ForeverGoFishingDB.quiet, "back with the switch")
mine.Quiet(true)
world.fight(true)
world.wield(SWORD)
assert(volumes() ~= "", "it follows after the fight")
world.fight(false)
assert(volumes() == "")
world.wield(GOOD)
-- The player's own change while the pole is on wins.
player[MUSIC] = "0.9"
world.fire("CVAR_UPDATE", MUSIC, "0.9")
assert(volumes() == "Ambience=0.150 SFX=1.000" and GetCVar(MUSIC) == "0.9")
world.wield(SWORD)
assert(volumes() == "" and player[MUSIC] == "0.9")
-- Ours still there after a UI load: taken off first, never made quieter twice.
world.wield(GOOD)
boot({ main = GOOD, upright = true, fishingDb = ForeverGoFishingDB })
assert(volumes() == "Ambience=0.150 Music=0.225 SFX=1.000", volumes())
world.wield(SWORD)
assert(volumes() == "")
assert(own() == "0.9 0.6 0 0.5 0.8", "the player's own, exactly")

-- A bite: one strong haptic, once a line and only on the player's own line, out of a fight, with the switch in our window on. It is the one sound
-- about as loud as a splash; a throw is louder, the lake quieter.
local SPLASH, THROW, LAKE = 0.78, 1, 0.33
local function box(words)
	for _, one in ipairs(world.frames) do if one.kind == "CheckButton" and one:IsVisible() and rawget(one, "words") and one.words.text == words then return one end end
	error("no check box: " .. words)
end
local newest, loud, muted, played = 100, {}, false, 0
PlaySound = function(_, _, _, _, _, level)
	assert(level == 0, "heard by nobody")
	played = played + 1
	if muted then return end

	newest = newest + 1
	return true, newest
end
StopSound = function(handle) assert(handle == newest) end
C_Sound = { GetSoundScaledVolume = function(handle) return loud[handle] or 0 end }
local SFX = "Sound_SFXVolume"
local function flip() return math.floor(ns.BeaconPayload()[1] / 32) % 2 end
-- The haptics after a sound this loud, half a second long.
local function felt(level)
	local count, last = 0, flip()
	if level then
		newest = newest + 1
		loud[newest] = level * GetCVar("Sound_MasterVolume") * GetCVar(SFX)
	end
	for _ = 1, 5 do
		world.tick(0.1)
		if flip() ~= last then count, last = count + 1, flip() end
	end
	return count
end
local function wait() for _ = 1, 31 do world.tick(0.1) end end
local function cast(what)
	world.channel(false)
	world.channel(what)
	wait()
end
for _, up in ipairs({ false, true }) do
	for _, on in ipairs({ true, false }) do
		player["Sound_MasterVolume"], player[SFX], muted, played = "1", "1", false, 0
		boot({ main = GOOD, upright = up })
		mine.Open()
		assert(box(mine.T.bite):GetChecked() and box(mine.T.quiet):GetChecked() and mine.Loud() == 1, "both on at first")
		mine.Quiet(false)
		if not on then
			local one = box(mine.T.bite)
			one:SetChecked(false)
			world.click(one)
			assert(ForeverGoFishingDB.bite == false)
		end
		mine.Open()
		local bites = on and 1 or 0
		assert(felt(SPLASH) == 0 and played == 0, "no line out: nothing runs")
		cast("Hearthstone")
		assert(felt(SPLASH) == 0 and played == 0, "another channel")
		world.channel(false)
		world.channel(FISHING)
		assert(felt() == 0 and felt(SPLASH) == 0, "a splash in the first seconds of the throw")
		wait()
		assert(felt() == 0 and felt(THROW) == 0 and felt(LAKE) == 0, "other sounds")
		did = {}
		assert(felt(SPLASH) == bites, "the bite")
		assert(felt(SPLASH) == 0 and #did == 0 and world.channeling == FISHING, "once, and nothing but the haptic")
		-- Throw again: the line stays out, and it is a new one.
		world.fire("UNIT_SPELLCAST_CHANNEL_START", "party1")
		wait()
		assert(felt(SPLASH) == 0, "another player's channel")
		world.fire("UNIT_SPELLCAST_CHANNEL_START", "player")
		assert(felt(SPLASH) == 0, "its first seconds")
		wait()
		assert(felt(SPLASH) == bites, "a new throw")
		cast(false)
		assert(felt(SPLASH) == 0, "the line is in")
		player[SFX] = "0.2"
		cast(FISHING)
		assert(felt(LAKE) == 0 and felt(SPLASH) == bites, "the game turned down")
		mine.Quiet(true)
		cast(FISHING)
		assert(GetCVar(SFX) == "1.000" and felt(LAKE) == 0 and felt(SPLASH) == bites, "with our own volumes")
		mine.Quiet(false)
		muted = true
		cast(FISHING)
		assert(felt(SPLASH) == 0, "the game muted")
		muted = false
		cast(FISHING)
		world.fight(true)
		assert(felt(SPLASH) == 0, "not in a fight")
		world.fight(false)
		assert(on == (played > 0), "with the switch off nothing listens")
		world.channel(false)
		world.fine()
	end
end

-- The switches keep what the player chose, a No over a UI load too, and ForeverGo's menu shows that the pole is on.
boot({ main = GOOD, fishingDb = { bite = true } })
mine.Open()
assert(box(mine.T.bite):GetChecked() and box(mine.T.quiet):GetChecked() and box(mine.T.lureFirst):GetChecked())
for _, words in ipairs({ mine.T.bite, mine.T.quiet, mine.T.lureFirst }) do
	local one = box(words)
	one:SetChecked(false)
	world.click(one)
end
assert(volumes() == "")
boot({ main = GOOD, fishingDb = ForeverGoFishingDB, reload = true })
mine.Open()
assert(not box(mine.T.bite):GetChecked() and not box(mine.T.quiet):GetChecked() and not box(mine.T.lureFirst):GetChecked() and volumes() == "")
local ring
ns.Slot.Selected = function(button, on) if button == ns.Buttons.railEntries["addon:forevergofishing"] then ring = not not on end end
world.wield(SWORD)
assert(ring == false, "no ring without the pole")
world.wield(GOOD)
assert(ring == true, "the ring with it")
world.fine()

io.write("row_spec ok\n")
