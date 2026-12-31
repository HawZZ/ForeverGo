-- Run from the repo root: lua app/src/test/lua/fishing_row_spec.lua
-- The fishing buttons and the way to the pole: one tap is one action, nothing is equipped or used without one, no item is ever lost, and
-- without the pole nothing of it is left. The two screens, the grid and the places are pole_spec.lua's.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
table.insert(world.FILES, "Quests")
table.insert(world.FILES, "Upright")

local FISHING = "Spell 7620"
local function item(id, name, enchant) return ("|cff|Hitem:%d:%s:::::::60:::::::|h[%s]|h|r"):format(id, enchant or "", name) end
local SWORD, SHIELD, STAFF, AXE = item(10, "Sword", 7), item(11, "Shield"), item(12, "Staff"), item(13, "Axe")
local POOR, GOOD = item(20, "Fishing Pole"), item(21, "Big Iron Fishing Pole")
world.items = {
	[11] = { class = 4, sub = 6 }, [12] = { sub = 10, wide = true }, [20] = { sub = 20, wide = true },
	[21] = { sub = 20, wide = true, lines = { { leftText = "Item Level 20" }, { leftText = "Equip: Increased " .. FISHING .. " +20." } } },
}
local SWITCH, POLE = "ForeverGoFishingSwitch", "ForeverywhereTouchRailPole"
local ns, chords, did, red, refuseOff

local function flat() return { w = 2340, h = 1080, density = 2.8125, heightIn = 2.7, cutout = 34, follows = true } end
local function upright() return { w = 1080, h = 2340, density = 2.8125, heightIn = 5.9, cutout = 0, top = 34, middle = true, rects = {} } end
local function f(name) return world.named[name] end
local function shown(name) return f(name):IsVisible() end
local function tap(name)
	assert(shown(name), name .. " is there")
	did, red = {}, nil
	world.click(f(name))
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
	world.enchant, world.counts, world.usable, world.auras = nil, spec.counts or {}, {}, {}
	for slot, link in pairs(spec.armor or {}) do spec[slot] = link end
	chords, did, red, refuseOff = {}, {}, nil, false
	world.worn, world.bags, world.sizes = { [16] = spec.main, [17] = spec.off, [1] = spec[1], [8] = spec[8], [10] = spec[10] }, { [0] = spec.bag or {} }, { [0] = spec.size or 16 }
	C_CVar = { SetTempCVar = function() end, RemoveTempCVar = function() end }
	GetProfessions = function() return nil, nil, nil, 4 end
	GetCurrentKeyBoardFocus, UpdateWindow = function() end, function() end
	SetOverrideBindingClick = function(_, _, key, target, button) chords[key] = { target, button } end
	SetOverrideBinding = function() end
	RegisterAttributeDriver = nil
	local up = spec.upright
	ns = world.boot({
		char = spec.char or { layout = { wheel = { point = "BOTTOMRIGHT", x = 100, y = 130, scale = 1.1, visible = true } } }, forms = spec.forms or 3, fishing = spec.fishing ~= false,
		screen = up and upright() or flat(), pixels = up and { 1080, 2340 } or { 1360, 628 }, screens = { up and flat() or upright() }, core = { "Line", "Control", "Beacon" },
		setup = function(n) n.Hub = { AddPage = function(id, page) world.page = page end, Refresh = function() end, Open = function(id) world.opened = id end, Close = function() end, IsOpen = function() return false end } end,
	})
	function UIErrorsFrame:AddMessage(text) red = text end
	return ns
end
local function turn(on)
	world.resize(on and 628 or 1360, on and 1360 or 628)
	local target = chords[on and "CTRL-SHIFT-F6" or "CTRL-SHIFT-F7"]
	world.click(f(target[1]), target[2])
end
local function icon() return f(SWITCH).fwtSlot.icon:GetTexture() end
local function entryIcon() return f(POLE).fwtSlot.icon:GetTexture() end
-- The gear's menu, and its entry for the pole.
local function menu()
	if not ns.railOpen then world.click(f("ForeverywhereTouchMenu")) end
	local what = tap(POLE)
	assert(not ns.railOpen, "the menu closes")
	return what
end
local function minutes() for _ = 1, 120 do world.tick(1) end end

-- Without the setting nothing of it is there.
boot({ main = SWORD, bag = { GOOD }, fishing = false })
world.click(f("ForeverywhereTouchMenu"))
assert(not f(SWITCH) and not f(POLE) and not ns.Fishing)

-- The way to the pole: an entry in the gear's menu, on both screens. The row is there while the pole is on.
boot({ main = SWORD, off = SHIELD, bag = { POOR, GOOD, AXE } })
for _, up in ipairs({ false, true }) do
	if up then turn(true) end
	did = {}
	assert(not shown(SWITCH) and ids() == "10 11", "no pole, no buttons")
	minutes()
	assert(not shown(SWITCH) and ids() == "10 11" and #did == 0, "nothing by itself, and no question")
	assert(menu() == "equip 16 Big Iron Fishing Pole" and ids() == "21 nil" and shown(SWITCH), "the pole with the most Fishing")
	assert(ns.char.fishGear.main == SWORD and ns.char.fishGear.off == SHIELD and ns.char.fishGear.on and icon() == "item10" and entryIcon() == "item10")
	if up then
		turn(false)
		assert(shown(SWITCH) and ids() == "21 nil" and #did == 1, "turning the phone changes no gear")
		turn(true)
	end
	assert(tap(SWITCH) == "equip 16 Sword, equip 17 Shield" and ids() == "10 11" and not ns.char.fishGear and not shown(SWITCH), "both back, forgotten, and the row is gone")
	assert(menu() ~= "" and menu() == "equip 16 Sword, equip 17 Shield" and ids() == "10 11", "and back by the menu too")
end
assert(find("Axe") and find("Fishing Pole") and find("Big Iron Fishing Pole"), "everything is still there")

-- The pole is on through a login: the row is there and the way back too.
boot({ main = SWORD, off = SHIELD, bag = { GOOD } })
menu()
local function again(char) boot({ main = world.worn[16], off = world.worn[17], bag = world.bags[0], char = char }) end
again(ns.char)
world.fire("PLAYER_ENTERING_WORLD")
assert(shown(SWITCH) and #did == 0 and tap(SWITCH) == "equip 16 Sword, equip 17 Shield" and ids() == "10 11")

-- In a fight: there and back and there again, without a blocked call, and the row stays until it is over.
boot({ main = SWORD, off = SHIELD, bag = { GOOD } })
menu()
world.fight(true)
assert(tap(SWITCH) == "equip 16 Sword, equip 17 Shield" and ids() == "10 11")
assert(tap(SWITCH) == "equip 16 Big Iron Fishing Pole" and ids() == "21 nil" and ns.char.fishGear.off == SHIELD)
assert(tap(SWITCH) == "equip 16 Sword, equip 17 Shield" and shown(SWITCH) and ns.Fishing())
world.fight(false)
assert(not shown(SWITCH) and not ns.Fishing() and not ns.char.fishGear)

-- No room for the off hand: nothing moves. One free place is enough. A two-hander needs none.
boot({ main = SWORD, off = SHIELD, bag = { GOOD }, size = 1 })
assert(menu() == "" and red == "Bags are full" and ids() == "10 11" and not ns.char.fishGear)
world.sizes[0] = 2
world.fire("BAG_UPDATE_DELAYED")
assert(menu() ~= "" and ids() == "21 nil")
boot({ main = STAFF, bag = { GOOD }, size = 1 })
assert(menu() ~= "" and ids() == "21 nil")
assert(tap(SWITCH) == "equip 16 Staff" and ids() == "12 nil" and not ns.char.fishGear)

-- No pole, and a pole with nothing to go back to.
boot({ main = SWORD, bag = { AXE } })
assert(menu() == "" and red == "No fishing pole" and ids() == "10 nil")
boot({ main = GOOD, bag = { AXE } })
assert(tap(SWITCH) == "" and red == "No weapons to switch to" and ids() == "21 nil")

-- Bare hands.
boot({ bag = { GOOD } })
assert(menu() ~= "" and ids() == "21 nil" and not ns.char.fishGear)

-- Another weapon by hand: the saved ones are forgotten.
boot({ main = SWORD, off = SHIELD, bag = { GOOD, AXE } })
menu()
world.macro("/equipslot 16 Axe")
assert(ids() == "13 nil" and not ns.char.fishGear and not shown(SWITCH))

-- The game refuses the off hand: the next tap is for it alone.
boot({ main = SWORD, off = SHIELD, bag = { GOOD, AXE } })
menu()
refuseOff = true
tap(SWITCH)
assert(ids() == "10 nil" and ns.char.fishGear.off == SHIELD and entryIcon() == "item11")
refuseOff = false
assert(menu() == "equip 17 Shield" and ids() == "10 11" and not ns.char.fishGear)

-- A saved weapon is sold: forgotten once, and the other one still goes back.
menu()
local bag, slot = find("Sword")
world.bags[bag][slot] = nil
world.fire("BAG_UPDATE_DELAYED")
assert(not ns.char.fishGear.main and ns.char.fishGear.off == SHIELD)
bag, slot = find("Shield")
world.bags[bag][slot] = nil
world.fire("BAG_UPDATE_DELAYED")
assert(not ns.char.fishGear and tap(SWITCH) == "" and red == "No weapons to switch to")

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
assert(ids() == "10 10" and not ns.char.fishGear, ids())
menu()
bag, slot = find("Sword")
world.bags[bag][slot] = nil
world.fire("BAG_UPDATE_DELAYED")
assert(ns.char.fishGear.main == SWORD and not ns.char.fishGear.off)
assert(tap(SWITCH) == "equip 16 Sword" and ids() == "10 nil" and not ns.char.fishGear)

-- The player reaches a new level with the pole on: the links change, the weapons are the same.
boot({ main = SWORD, off = SHIELD, bag = { GOOD } })
menu()
for at, link in pairs(world.bags[0]) do world.bags[0][at] = link:gsub(":60:", ":61:") end
world.fire("BAG_UPDATE_DELAYED")
assert(ns.char.fishGear.main and tap(SWITCH) == "equip 16 Sword, equip 17 Shield" and not ns.char.fishGear, "levelled up")

-- The lure: the strongest one the character can use, on the pole, once a tap.
local LURE, KEYCAST = "ForeverGoFishingLure", "ForeverGoFishingKey"
local function grey() return f(LURE).attrs.type == nil end
local function swipe() local cd for _, one in ipairs(world.frames) do if one.kind == "Cooldown" and one.parent == f(LURE) then cd = one end end return cd end
boot({ main = SWORD, bag = { GOOD }, counts = { [6533] = 1, [291005] = 2, [6530] = 3, [268880] = 1 } })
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
for _, stop in ipairs({ "UNIT_SPELLCAST_STOP", "PLAYER_REGEN_DISABLED", "FWT_TURN" }) do
	world.fire("UNIT_SPELLCAST_START", "player", "guid", 777)
	world.fire("UNIT_SPELLCAST_START", "party1", "guid", 65330)
	assert(tap(KEYCAST) == "cast " .. FISHING)
	world.channeling = false
	world.update()
	world.fire("UNIT_SPELLCAST_START", "player", "guid", 65330)
	assert(tap(KEYCAST) == "", "a tap on Fish does nothing")
	world.fire("UNIT_SPELLCAST_STOP", "party1")
	assert(tap(KEYCAST) == "")
	world.fire(stop, "player")
	assert(tap(KEYCAST) == "cast " .. FISHING, "after " .. stop)
	world.channeling = false
	world.update()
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
ERR_FISH_ESCAPED = "Your fish got away!"
GetProfessionInfo = function(i) assert(i == 4) return "Fishing", 1, 143, 150 end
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
	world.click(f(INFO))
	assert(world.opened == "fishing", "a tap opens the page")
	-- Weapons for a fight, and the pole again: it goes on. A long break ends it.
	world.wield(SWORD)
	assert(not line())
	world.now = world.now + 300
	world.wield(GOOD)
	assert(line() == "Fishing 143/150 · 2 caught · 1 got away" and ns.FishRow.Minutes() == 0, line())
	world.wield(SWORD)
	world.now = world.now + 601
end
world.wield(GOOD)
assert(line() == "Fishing 143/150 · 0 caught · 0 got away", "from zero")
-- Away while the chat covers its place.
world.click(f(chords["CTRL-SHIFT-F9"][1]), chords["CTRL-SHIFT-F9"][2])
assert(ns.ChatOpen() and not line())
world.click(f(chords["CTRL-SHIFT-F9"][1]), chords["CTRL-SHIFT-F9"][2])
assert(line())
-- The other fishing addon has a display and soft targets of its own; our buttons work beside it.
local feel
world.addons = { SchmendrickFishingForever = true }
boot({ main = SWORD, bag = { GOOD } })
C_CVar.SetTempCVar = function(name) if name:find("SoftTarget") then feel = name end end
menu()
assert(not line() and not feel and shown(SWITCH))
world.addons = nil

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
assert(tap(SWITCH) == "equip 16 Sword, equip 17 Shield, equip 1 Helm, equip 8 Boots, equip 10 Mitts" and ids() == "10 11" and armor() == "30 31 32" and not ns.char.fishGear, "all of the old ones")
-- In a fight the weapons only. The armour comes with the next tap after it, on the menu's entry: the row is gone by then.
menu()
world.fight(true)
assert(tap(SWITCH) == "equip 16 Sword, equip 17 Shield" and armor() == "19972 19969 33" and icon():find("Fishingpole"))
assert(tap(SWITCH) == "equip 16 Big Iron Fishing Pole" and tap(SWITCH) == "equip 16 Sword, equip 17 Shield")
world.fight(false)
assert(not shown(SWITCH) and entryIcon() == "item30" and menu() == "equip 1 Helm, equip 8 Boots, equip 10 Mitts" and not ns.char.fishGear and entryIcon():find("Fishingpole"))
-- Changed by hand: left alone. Sold: forgotten. A UI load keeps the rest.
geared()
menu()
world.macro("/equipslot 1 Cap")
assert(not ns.char.fishGear.armor[1] and ns.char.fishGear.armor[8].on)
bag, slot = find("Boots")
if world.bags[bag][slot] ~= BOOTS then for at, link in pairs(world.bags[bag]) do if link == BOOTS then slot = at end end end
world.bags[bag][slot] = nil
world.fire("BAG_UPDATE_DELAYED")
assert(not ns.char.fishGear.armor[8] and tap(SWITCH) == "equip 16 Sword, equip 17 Shield, equip 10 Mitts" and armor() == "34 19969 32")
-- Nothing better in the bags, or nothing worn there before: that piece stays on and is not asked for.
boot({ main = SWORD, armor = { [1] = LUCKY }, bag = { GOOD, WORN, ANGLER } })
assert(menu() == "equip 16 Big Iron Fishing Pole, equip 8 Angler Boots" and tap(SWITCH) == "equip 16 Sword" and armor() == "19972 19969 nil" and not ns.char.fishGear)
-- What an older version saved still goes back.
boot({ main = GOOD, bag = { SWORD, SHIELD }, char = { fishGear = { main = SWORD, off = SHIELD, on = true, keep = true } } })
assert(tap(SWITCH) == "equip 16 Sword, equip 17 Shield" and not ns.char.fishGear)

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
local function notice(what) local was = red red = nil return was == what end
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
local page
local function build()
	local rows, ui = {}, {}
	for _, kind in ipairs({ "Section", "Info", "Toggle" }) do ui[kind] = function(a, b, c) rows[#rows + 1] = { kind, a, b, c } end end
	page = { content = CreateFrame("Frame", nil, UIParent), y = 100, rows = {} }
	page.content:SetSize(400, 100)
	world.page.build(page, ui)
	page.rows[1].refresh()
	return rows
end
local function list()
	page.rows[1].refresh()
	local out = {}
	for _, one in ipairs(world.frames) do if one.parent == page.content and one.count and one:IsVisible() then out[#out + 1] = one.name:GetText():match("%[(.-)%]") .. " " .. one.count:GetText() end end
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
local rows = build()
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
local values = {}
for _, row in ipairs(rows) do if row[1] == "Info" then values[#values + 1] = row[2] .. " " .. row[3]() end end
assert(table.concat(values, ", ") == "Time 2 min, Casts 2, Got away 1, Caught 5" and list() == "Trout 3, Old Boot 2", table.concat(values, ", "))
world.now = world.now + 1
world.wield(GOOD)
assert(list() == "", "from zero with the next time")

-- The sound switch. player: what is saved, temp: over it. Only what a temp value covers can change, and only with the switch on.
local player, temp, reads = {}, {}, 0
local getCVar = GetCVar
GetCVar = function(name)
	if name:find("^Sound_") then reads = reads + 1 end
	return temp[name] or player[name] or "1"
end
local MUSIC, SFX, MASTER = "Sound_MusicVolume", "Sound_SFXVolume", "Sound_MasterVolume"
local function cvars()
	C_CVar = { SetTempCVar = function(name, v) temp[name] = v world.fire("CVAR_UPDATE", name, v) end, RemoveTempCVar = function(name) temp[name] = nil world.fire("CVAR_UPDATE", name, player[name] or "1") end }
end
local function volumes() local out = {} for name, v in pairs(temp) do if name:find("^Sound_") then out[#out + 1] = name:match("_(%a+)Volume") .. "=" .. v end end table.sort(out) return table.concat(out, " ") end
player = { [MUSIC] = "0.4", Sound_AmbienceVolume = "0.6", Sound_DialogVolume = "0", [SFX] = "0.5", [MASTER] = "0.8" }
local saved = "0.4 0.6 0 0.5 0.8"
local function own() return ("%s %s %s %s %s"):format(player[MUSIC], player.Sound_AmbienceVolume, player.Sound_DialogVolume, player[SFX], player[MASTER]) end
boot({ main = SWORD })
cvars()
world.wield(GOOD)
assert(volumes() == "" and reads == 0 and not ns.FishingQuiet(), "off at first, and then nothing is even read")
ns.FishingQuiet(true)
assert(volumes() == "Ambience=0.150 Music=0.100 SFX=1.000" and ns.FishingLoud() == 1 and own() == saved, volumes())
world.wield(SWORD)
assert(volumes() == "" and not ns.FishingLoud() and own() == saved, "back with the weapons")
world.wield(GOOD)
ns.FishingQuiet(false)
assert(volumes() == "" and own() == saved and not ns.db.fishQuiet, "back with the switch")
ns.FishingQuiet(true)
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
local db = ForeverGoDB
local early = C_CVar
local boots = world.boot
world.boot = function(spec) spec.db = db C_CVar = early return boots(spec) end
boot({ main = GOOD, upright = true })
world.boot = boots
cvars()
assert(volumes() == "Ambience=0.150 Music=0.225 SFX=1.000", volumes())
world.wield(SWORD)
assert(volumes() == "")
-- Beside the other addon, which writes back what it finds.
world.addons = { SchmendrickFishingForever = true }
world.wield(GOOD)
assert(volumes() == "")
world.addons = nil
GetCVar = getCVar

-- Their places: in line, clear of the stick, the wheel, the stances and the custom buttons, and a tap reaches them.
for _, forms in ipairs({ 0, 3, 7 }) do
	for _, n in ipairs({ 0, 2, 6 }) do
		local list = {}
		for i = 1, n do list[i] = { kind = "spell", id = 100 + i, name = "Spell " .. 100 + i } end
		boot({ main = GOOD, forms = forms, counts = n == 2 and { [4594] = 1 } or nil, char = { quickSeed = 1, quick = { n = n, v = 3, slotless = 1, list = list }, wheelSets = { v = 1, migrated = 1 }, layout = {} } })
		turn(true)
		world.channeling = FISHING
		world.update()
		local boxes, W, H = {}, ns.Screen()
		local L = ns.UPRIGHT_DP
		for i = 1, 4 do
			local button = ns.FishRow.buttons[i]
			if n == 2 or i ~= 3 then
				local l, t, r, b = world.rect(button)
				assert(l >= ns.Dp(L.latch) - 0.01 and b <= H - ns.Dp(L.wheel) and t >= H - ns.Dp(L.controls), "over the stick and the wheel, under the cast bar")
				assert(world.at((l + r) / 2, (t + b) / 2) == button)
				boxes[#boxes + 1] = { l, t, r, b }
			end
		end
		for i = 1, forms do boxes[#boxes + 1] = { world.rect(f("ForeverywhereTouchStance" .. i)) } end
		for i = 1, n do boxes[#boxes + 1] = { world.rect(f("ForeverywhereTouchQuick" .. i)) } end
		assert(#boxes == forms + n + (n == 2 and 4 or 3))
		for i, a in ipairs(boxes) do
			assert(a[1], ("%d stances, %d buttons: %d has no place"):format(forms, n, i))
			assert(a[1] >= 0 and a[3] <= W + 0.01)
			for j = i + 1, #boxes do
				local b = boxes[j]
				assert(a[3] <= b[1] + 0.01 or b[3] <= a[1] + 0.01 or a[4] <= b[2] + 0.01 or b[4] <= a[2] + 0.01, ("%d stances, %d buttons: %d and %d"):format(forms, n, i, j))
			end
		end
	end
end

-- Behind an open window as faint as the wheel: the row is one of the elements Windows.lua fades.
ns.SHEET_ALPHA = 0.25
for _, open in ipairs({ true, false }) do
	ns.Fire("FWT_SHEET", open)
	assert(f(INFO):GetAlpha() == (open and ns.SHEET_ALPHA or 1), "faint: " .. tostring(open))
end

-- Any window of the game lies over them.
for _, name in ipairs({ SWITCH, LURE, AGAIN, FOOD, "ForeverGoFishingFish", INFO }) do assert(f(name):GetFrameStrata() == "LOW", name) end

-- Every language has every text.
for code, texts in pairs(ns.FishRow.STRINGS) do for key in pairs(ns.FishRow.STRINGS.enUS) do assert(texts[key], code .. ": " .. key) end end

-- Nothing runs by itself, looks at the bobber or the sound, or moves items other than by equipping them.
for _, name in ipairs(world.FISHING) do
	if name ~= "Button" and name ~= "Bite" then
		local source = assert(io.open("app/src/main/assets/wow/addons/ForeverGo_Fishing/" .. name .. ".lua")):read("a"):gsub("%-%-[^\n]*", "")
		for _, word in ipairs({ "OnUpdate", "C_Timer", "NewTicker", "softinteract", "SOUND", "PlaySound", "EquipItemByName", "PickupContainerItem", "PickupInventoryItem", "UseContainerItem", "DeleteCursorItem", "UseInventoryItem", "Binding", "EnableKeyboard" }) do
			assert(not source:find(word), name .. ": " .. word)
		end
	end
end

io.write("fishing_row_spec ok\n")
