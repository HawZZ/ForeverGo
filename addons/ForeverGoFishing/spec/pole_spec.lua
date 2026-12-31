-- Run from the repo root: lua app/src/test/lua/pole_spec.lua
-- Portrait mode and Fishing apart: the fishing buttons come with the pole and go with it, on both screens, on the wheel and the grid, at a login
-- and after a fight; each of the two works without the other; and what a player saved is the same afterwards, byte for byte.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
table.insert(world.FILES, "Quests")
table.insert(world.FILES, "Upright")

local MAIN, ROW, FISH, KEY, FISHING = "ForeverywhereTouchWheelMain", "ForeverGoFishingRow", "ForeverGoFishingFish", "CTRL-SHIFT-F8", "Spell 7620"
local CAST = "CLICK ForeverGoFishingKey:LeftButton"
local SWORD = "|Hitem:10|h[Sword]|h"
local ns, chords, cvars
local function f(name) return world.named[name] end
local function shown(name) return f(name) ~= nil and f(name):IsVisible() end

local function flat() return { w = 2340, h = 1080, density = 2.8125, heightIn = 2.7, cutout = 34, follows = true } end
local function upright() return { w = 1080, h = 2340, density = 2.8125, heightIn = 5.9, cutout = 0, top = 34, middle = true, rects = {} } end
local function text(v)
	if type(v) ~= "table" then return tostring(v) end
	local keys, out = {}, {}
	for k in pairs(v) do keys[#keys + 1] = tostring(k) end
	table.sort(keys)
	for _, k in ipairs(keys) do out[#out + 1] = k .. "=" .. text(v[k] == nil and v[tonumber(k)] or v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end
-- Without the client's own log of map changes.
local function saved() return text(ForeverGoCharDB) .. (text(ForeverGoDB):gsub("layoutDiag=%b{}", "")) end
local function boot(spec)
	ForeverGoUprightSwap, ForeverGoFishingFish = nil, nil
	chords, cvars = {}, {}
	C_CVar = { SetTempCVar = function(name, v) cvars[name] = v end, RemoveTempCVar = function(name) cvars[name] = nil end }
	GetProfessions = function() return nil, nil, nil, 4 end
	GetCurrentKeyBoardFocus, UpdateWindow = function() end, function() end
	SetOverrideBindingClick = function(_, _, key, target, button) chords[key] = { target, button } end
	SetOverrideBinding, RegisterAttributeDriver = function() end, nil
	world.worn = { [16] = spec.main }
	local up = spec.up
	ns = world.boot({ char = spec.char, db = spec.db, forms = spec.forms or 3, fishing = spec.fishing ~= false, portrait = spec.portrait ~= false, screen = up and upright() or flat(),
		pixels = up and { 628, 1360 } or { 1360, 628 }, screens = { up and flat() or upright() }, core = { "Line", "Control", "Beacon", "Haptics" }, setup = function(n)
			n.Hub = { AddPage = function() end, Refresh = function() end, Open = function() end, Close = function() end, IsOpen = function() return false end }
		end })
end
local function turn(on)
	world.resize(on and 628 or 1360, on and 1360 or 628)
	local target = chords[on and "CTRL-SHIFT-F6" or "CTRL-SHIFT-F7"]
	world.click(f(target[1]), target[2])
end
local function channel(what) world.channeling = what world.update() world.check() end
-- What the app reads: the area it lays its Use view over, and whether that is the fishing key's.
local function app()
	local p = ns.BeaconPayload()
	local W, H = ns.Screen()
	local function at(n) return (p[n] * 256 + p[n + 1]) / 65535 end
	return math.floor(p[1] / 64) % 2 == 1, ns.BeaconBits():sub(20, 20) == "1", { at(2) * W, at(4) * H, at(6) * W, at(8) * H }
end
local function over(name)
	local _, _, box = app()
	local l, t, r, b = world.rect(f(name))
	local x, y = (box[1] + box[3]) / 2, (box[2] + box[4]) / 2
	return x > l and x < r and y > t and y < b
end

local function wheel() return { layout = { wheel = { point = "BOTTOMRIGHT", x = 100, y = 130, scale = 1.1, visible = true }, stance = { point = "CENTER", x = 20, y = 40, scale = 1.2, visible = true } } } end
local function grid()
	return { mode = "grid", buttonPlaces = 4, quickSeed = 1, quick = { n = 0, slotless = 1 }, wheelSets = { v = 1, migrated = 1 },
		grid = { v = 3, pages = 2, sets = { [1] = { { kind = "spell", id = 101, name = "Spell 101" } } } } }
end
local LAYOUTS = { wheel = wheel, grid = grid }

-- Every button of ours that shows, without the fishing ones: a pole moves none of them.
local function others()
	return world.snapshot(function(name) return name:find("Fishing") or name:find("Upright") or name:find("Line$") or name:find("Tip") or name:find("Tooltip") or name:find("Rail") or name == MAIN or name == "ForeverGoChatPanel"
		-- A grid lays out the wheel's own rows only upright: there only what shows counts.
		or ns.char.mode == "grid" and (name == "ForeverywhereTouchWheel" or not (f(name) and f(name):IsVisible())) end)
end
local function same(a, b, what) for name in pairs(a) do assert(a[name] == b[name], what .. ": " .. name .. "\n" .. a[name] .. "\n" .. tostring(b[name])) end end

local function on(what, mainFishes)
	assert(ns.Fishing() and shown(ROW) and shown("ForeverGoFishingInfo") and cvars.SoftTargetInteractRange == "40", what .. ": the buttons are up")
	assert(shown(FISH) == not mainFishes, what .. ": Fish in the row")
	assert((ns.Context.Kind() == "line") == mainFishes and (ns.MainLine() ~= nil) == mainFishes, what .. ": the main button")
	local own, use = app()
	assert(own == mainFishes and (not mainFishes or use), what .. ": the app's key")
	assert(world.bindings[KEY] == CAST, what .. ": and what it does")
	channel(FISHING)
	own, use = app()
	assert(own and use and over(mainFishes and MAIN or FISH) and world.bindings[KEY] == "INTERACTTARGET", what .. ": the reel-in is the game's own key, over the right button")
	channel(false)
end
local function off(what)
	assert(not ns.Fishing() and not shown(ROW) and not shown("ForeverGoFishingInfo") and not shown(FISH) and not cvars.SoftTargetInteractRange, what .. ": no fishing button or text")
	assert(ns.Context.Kind() ~= "line" and not ns.MainLine() and not app() and world.bindings[KEY] == "INTERACTTARGET", what .. ": the main button is the normal one")
end

for layout, char in pairs(LAYOUTS) do
	for _, up in ipairs({ false, true }) do
		local what = layout .. (up and ", upright" or ", landscape")
		local mainFishes = up or layout == "wheel"
		boot({ char = char(), main = SWORD })
		if up then turn(true) end
		local before, places = saved(), others()
		off(what)
		for _ = 1, 2 do
			world.wield(world.POLE)
			on(what, mainFishes)
			same(places, others(), what .. ": the pole on")
			world.fire("PLAYER_ENTERING_WORLD")
			on(what .. ", another map", mainFishes)
			world.wield(SWORD)
			off(what)
			same(places, others(), what .. ": the pole off")
		end

		-- In a fight nothing changes, both ways; it follows after it.
		world.fight(true)
		world.wield(world.POLE)
		assert(not ns.Fishing() and not shown(ROW))
		world.fight(false)
		on(what .. ", after the fight", mainFishes)
		world.fight(true)
		assert(ns.Context.Kind() ~= "line" and not app(), what .. ": the main button in a fight")
		world.wield(SWORD)
		assert(ns.Fishing() and shown(ROW), what .. ": the row stays")
		world.fight(false)
		off(what)

		-- The hand is changed while the game shows another map: only the look afterwards finds it.
		world.worn[16] = world.POLE
		world.fire("PLAYER_ENTERING_WORLD")
		on(what .. ", at the map", mainFishes)
		assert(saved() == before, what .. ": nothing saved")

		-- A login with the pole on, the item known late, and one in a fight.
		boot({ char = char(), main = world.POLE, up = up })
		on(what .. ", at a login", mainFishes)
		boot({ char = char(), up = up })
		off(what)
		world.worn[16] = world.POLE
		world.fire("BAG_UPDATE_DELAYED")
		on(what .. ", a late item", mainFishes)
	end

	-- Turned with the pole on, there and back, in a fight too: every button of the player's where it was, and the row.
	boot({ char = char(), main = world.POLE })
	local before, places, row = saved(), others(), { world.rect(f(ROW)) }
	for _, fight in ipairs({ false, true }) do
		turn(true)
		on(layout .. ", turned", true)
		if fight then world.fight(true) end
		turn(false)
		for i, v in ipairs({ world.rect(f(ROW)) }) do assert(math.abs(v - row[i]) < 0.6, ("%s: the row, %s: %s, was %s"):format(layout, tostring(fight), v, row[i])) end
		local l, _, r = world.rect(ns.FishRow.buttons[1])
		assert(l >= row[1] - 0.6 and r <= row[3] + 0.6, "its buttons in it")
		if fight then world.fight(false) end
		on(layout .. ", back", layout == "wheel")
		same(places, others(), layout .. ": back, fight " .. tostring(fight))
	end
	assert(saved() == before, layout .. ": nothing saved by the turns")
end

-- The row's place in landscape: free, never saved, and the player's from the first move on.
local function hits(a, b) return a[1] < b[3] - 0.01 and b[1] < a[3] - 0.01 and a[2] < b[4] - 0.01 and b[2] < a[4] - 0.01 end
for layout, char in pairs(LAYOUTS) do
	boot({ char = char(), main = world.POLE })
	local W, H = ns.Screen()
	local before, row = saved(), { world.rect(f(ROW)) }
	assert(row[1] >= 0 and row[2] >= 0 and row[3] <= W and row[4] <= H, "on the screen")
	for _, def in ipairs(ns.Elements()) do
		if def.frame ~= f(ROW) and not def.blizz and def.frame:IsVisible() and def.frame ~= ns.Wheel.header then
			local box = { ns.Rect(def.id) }
			assert(not box[1] or not hits(row, box), layout .. ": over " .. def.id)
		end
	end
	for _, name in ipairs({ "player", "target", "minimap", "chat", "cast", "tracker" }) do
		local box = ns.HudRects()[name]
		assert(not hits(row, { box.l, box.t, box.r, box.b }), layout .. ": over the " .. name)
	end
	for i = 0, 4 do
		local b = ns.FishRow.buttons[i]
		if b:IsVisible() then
			local l, t, r, bottom = world.rect(b)
			assert(world.at((l + r) / 2, (t + bottom) / 2) == b, layout .. ": takes taps, " .. i)
		end
	end

	ns.EditMode.MoveTo("fishing", 400, 60)
	assert(ns.char.layout.fishing and saved() ~= before)
	local l, t = world.rect(f(ROW))
	assert(math.abs(l - 400) < 2 and math.abs(t - 60) < 2, "moved")
	local place = ns.Place("fishing")
	place.scale, place.vertical = 1.3, true
	ns.SetPlace("fishing", place)
	l, t = world.rect(f(ROW))
	local mine = text(ns.char.layout.fishing)
	turn(true)
	assert(f(ROW):GetScale() == 1 and select(3, world.rect(f(ROW))) - world.rect(f(ROW)) > ns.Dp(100), "upright it is the row over the stick")
	turn(false)
	local l2, t2 = world.rect(f(ROW))
	assert(math.abs(l - l2) < 0.6 and math.abs(t - t2) < 0.6 and text(ns.char.layout.fishing) == mine, "and back on the player's place")
	place.visible = false
	ns.SetPlace("fishing", place)
	assert(not shown(ROW) and ns.Fishing(), "hidden by the player")
end

-- The Fish button on the grid: one tap casts once. With the line out it does nothing itself, and with a target or in a fight neither.
local did
function world.macro(line)
	local command, rest = line:match("^(%S+)%s*(.*)$")
	if command == "/stopmacro" then
		if world.target or world.combat or world.channeling then return "stop" end
	else did[#did + 1] = command .. " " .. rest end
end
boot({ char = grid(), main = world.POLE })
local macro = f(FISH).attrs.macrotext
assert(macro == "/stopmacro [@target,exists][combat][channeling:" .. FISHING .. "]\n/cast " .. FISHING, macro)
did = {}
world.click(f(FISH))
assert(did[#did] == "/cast " .. FISHING)
world.setTarget(true)
channel(FISHING)
assert(not app() and not over(FISH), "with a target the app's key stays on the grid's own button")
channel(false)
world.setTarget(false)

-- The wheel hidden or the Action bars off: Fish is in the row then too, in landscape.
boot({ char = wheel(), main = world.POLE })
ns.Set("wheel", false)
assert(shown(FISH) and not ns.MainLine())
ns.Set("wheel", true)
assert(not shown(FISH) and ns.MainLine())

-- Edit Mode has a box for it without a pole, and none of that stays.
boot({ char = wheel(), main = SWORD })
local layout = text(ns.char.layout)
ns.Fire("FWT_EDIT", true)
assert(shown(ROW) and not ns.Fishing())
ns.Fire("FWT_EDIT", false)
assert(not shown(ROW) and text(ns.char.layout) == layout)

-- Portrait without Fishing: upright as ever, a pole changes nothing, and no way to one is offered.
for layoutName, char in pairs(LAYOUTS) do
	boot({ char = char(), main = SWORD, fishing = false })
	turn(true)
	assert(ns.Upright() and not ns.Fishing and ns.Wheel.Shown() and not f(ROW) and not ns.RowTaken and not ns.CastTaken)
	local places = others()
	world.wield(world.POLE)
	same(places, others(), layoutName .. ": a pole without Fishing")
	assert(ns.Context.Kind() ~= "line" and math.floor(ns.BeaconPayload()[1] / 8) == 1 and not world.bindings[KEY])
	world.click(f("ForeverywhereTouchMenu"))
	assert(shown("ForeverywhereTouchRailPortrait") and not f("ForeverywhereTouchRailPole"))
	turn(false)
end

-- Fishing without Portrait: the screen never counts as upright, and there is no entry to turn it.
boot({ char = wheel(), main = SWORD, portrait = false })
assert(not chords["CTRL-SHIFT-F6"] and not ns.UPRIGHT_DP)
world.wield(world.POLE)
on("fishing alone", true)
world.click(f("ForeverywhereTouchMenu"))
assert(shown("ForeverywhereTouchRailPole") and not f("ForeverywhereTouchRailPortrait"))
world.click(f("ForeverywhereTouchMenuOutside"))
world.resize(628, 1360)
assert(not ns.Upright())

-- Neither: nothing of both, and the saved order of the menu stays with either.
boot({ char = wheel(), main = world.POLE, portrait = false, fishing = false })
assert(not ns.Fishing and not ns.UPRIGHT_DP and not f(ROW))
local mine = wheel()
mine.menuOrder = { "quest", "fishing", "map" }
boot({ char = mine, main = SWORD })
world.click(f("ForeverywhereTouchMenu"))
local function top(name) return select(2, world.rect(f(name))) end
assert(top("ForeverywhereTouchRailQuest") < top("ForeverywhereTouchRailPortrait") and top("ForeverywhereTouchRailPortrait") < top("ForeverywhereTouchRailMap"))
assert(text(ns.char.menuOrder) == "{1=quest,2=fishing,3=map}")

io.write("pole_spec ok\n")
