-- Run from the repo root: lua app/src/test/lua/heal_spec.lua
-- Heal mode's secure part: which buttons open an arch, where the friends stand, whom a tap casts on, in a fight as out of one, in a party
-- and a raid, and everything that closes it. The player's target stays what it is.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function near(a, b, msg) if math.abs(a - b) > 1 then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function spell(id, heal) return { kind = "spell", id = id, name = "Spell " .. id, heal = heal } end

-- The places of the agreed drawing -------------------------------------------------------------------------------------------------------
local casts
local function tap(f) assert(not world.stuck, "the client holds the pointer: no tap reaches anything") assert(f:IsVisible(), f.name .. " is not on the screen") world.click(f) end
world.cast = function(kind, what, unit) casts[#casts + 1] = ("%s %s on %s"):format(kind, tostring(what), tostring(unit)) end
local ns, H
local function boot(spec)
	spec = spec or {}
	casts, world.stuck = {}, false
	local list = spec.quick or {}
	local _, max = 0, 0
	for i in pairs(list) do max = math.max(max, i) end
	ns = world.boot({ forms = 3, screen = spec.screen, screens = spec.screens, portrait = spec.portrait, pixels = spec.pixels, height = spec.height, db = spec.db, char = { mode = spec.mode, quickSeed = 1, buttonPlaces = 4, layout = {},
		quick = { n = max, v = 3, slotless = 1, list = list }, wheelLock = spec.lock, wheelSets = spec.wheel or { v = 1, migrated = 1, [1] = { spell(101, { stay = nil }), spell(102) }, [6] = { spell(601) } },
		grid = spec.mode and { v = 3, pages = 2, sets = { [1] = { spell(101, {}) } } } or nil } })
	H = ns.Heal
	return ns
end
local function friends(n) for i = 1, n do world.units["party" .. i] = { name = "Friend " .. i } end world.group = n > 0 and "party" or nil world.update() end
local function last() return casts[#casts] end
local function open() return H.arch:IsVisible() end

boot()
-- In the drawing's px. 125 % of the setting is a size of 1: the arch as it was before there was a setting.
local function arc(size, way, raid, x, y, w, h, cut) return H.Solve(way, raid, x, y, w or 1600, h or 738, cut or 0, cut or 0, size) end
local function shape(want, ...)
	local got = { arc(...) }
	for i, v in ipairs(want) do if type(v) == "number" then near(got[i], v, "value " .. i) else eq(got[i], v) end end
end
shape({ "S", 1293, 247, 1, 215, 92, 240, 38 }, 1, "S", 0, 1293, 247)
shape({ "S", 800, 88, 1, 215, 164, 16, 38 }, 1, "S", 0, 800, 88)
shape({ "S", 1440, 598, 1, 255, 170, 292, 38 }, 1, "S", 0, 1440, 598)
shape({ "R", 1480, 138, 1, 330, 85, 190, 45 }, 1, "R", 0, 300, 300)
shape({ "L", 120, 138, 1, 330, 95, -10, 45 }, 1, "L", 0, 1300, 300)
shape({ "R", 1480, 138, 1, 310, 85, 190, 33 }, 1, "R", 1, 1300, 300)
eq((arc(1, "S", 1, 1300, 300)), "R", "a raid around a spell on the right") eq((arc(1, "S", 1, 300, 300)), "L")
local function place(size, i, raid, ...) return H.Spot(i, raid, arc(size, ...)) end
for i, want in pairs({ [7] = { 415, 85 }, [13] = { 415, 188 }, [14] = { 520, 84 }, [21] = { 520, 187 } }) do
	local x, y = place(1, i, 1, "R", 1, 1300, 300)
	near(x, 1480 + want[1] * math.cos(math.rad(want[2]))) near(y, 138 + want[1] * math.sin(math.rad(want[2])))
end
-- 100 %: a fifth smaller. Around the spell all of it, for a thumb from the inner edge of the leather, the middle and the centre as they were.
shape({ "S", 1293, 247, 1, 172, 92, 240, 30.4 }, 0.8, "S", 0, 1293, 247)
for _, v in ipairs({ { "R", 0, 1480, 275, 45 }, { "L", 0, 120, 275, 45 }, { "R", 1, 1480, 267, 33 }, { "L", 1, 120, 267, 33 } }) do
	for _, size in ipairs({ 0.64, 0.8, 1 }) do
		local way, x, y, k, R, from, to, r = arc(size, v[1], v[2], 300, 300)
		eq(way, v[1]) eq(x, v[3]) eq(y, 138) eq(k, 1) near(r, v[5] * size) near(R - r - 10 * size, v[4], "the inner edge") near((from + to) / 2, v[1] == "R" and 137.5 or 42.5, "the middle")
		near(math.rad(math.abs(to - from)) * R, math.rad(105) * (v[4] + v[5] + 10) * size, "the length")
	end
end

-- At every size, on every screen, for a spell anywhere on it: every face and name and both pieces of leather are on the screen, no two
-- faces touch, none is on the spell, a gap is between the pieces, and the order never changes.
local SCREENS = { { 1600, 738, 0, "phone" }, { 1560, 738, 65, "camera hole" }, { 1200, 738, 0, "short phone" }, { 1000, 840, 0, "foldable, open" }, { 840, 1000, 0, "foldable, upright" }, { 738, 1600, 0, "Portrait mode" }, { 620, 560, 0, "small window" } }
-- Half a small spell button, as the preview's example.
local SPELL = 32
for _, screen in ipairs(SCREENS) do for _, size in ipairs({ 0.64, 0.8, 1, 1.2 }) do
	local w, h, cut, name = unpack(screen)
	local function check(way, raid, x, y)
		local got = { arc(size, way, raid, x, y, w, h, cut) }
		local k, r, at = got[4], got[8], {}
		local what = ("%s, %d %%, %s%s, spell at %d %d"):format(name, size * 125, way, raid == 1 and " raid" or "", x, y)
		for i = 1, raid == 1 and 21 or 6 do
			local fx, fy = H.Spot(i, raid, unpack(got))
			-- At 125 % the top of a raid's outer row is a few px into the cutout's column, as it was.
			local free = i < 7 and cut - 1 or cut > 0 and cut - 8 or 0
			assert(fx - r * k >= free and fx + r * k <= w - free and fy + r * k <= h and fy - (r + 6 + 10 * size) * k >= -1, what .. ": place " .. i .. (" off the screen at %.0f %.0f"):format(fx, fy))
			for j, other in ipairs(at) do assert((other[1] - fx) ^ 2 + (other[2] - fy) ^ 2 > (2 * r * k) ^ 2, what .. ": " .. i .. " touches " .. j) end
			if got[1] == "S" then assert((x - fx) ^ 2 + (y - fy) ^ 2 > (r * k + SPELL) ^ 2, what .. ": " .. i .. " on the spell") end
			at[i] = { fx, fy }
		end
		-- Half the leather with its rim, which grows with it.
		local wide = (r + 10 * size) * 1.052
		local function apart(i) return math.sqrt((at[i + 1][1] - at[i][1]) ^ 2 + (at[i + 1][2] - at[i][2]) ^ 2) / k end
		for i = 1, 4 do near(apart(i), apart(5), what .. ": even places") end
		assert(apart(5) - 2 * wide > 4 * size, what .. (": a gap of %.1f beside the target"):format(apart(5) - 2 * wide))
		for i = 1, 6 do
			local px, py = unpack(at[i])
			assert(px - wide * k >= -1 and px + wide * k <= w + 1 and py - wide * k >= -1 and py + wide * k <= h + 1, what .. (": leather off the screen at %.0f %.0f"):format(px, py))
		end
		-- The page button of a raid (Heal.lua, LAY) and the target's piece.
		if raid == 1 then
			for _, a in ipairs(got[1] == "R" and { 137, 100 } or { 43, 80 }) do
				local px, py = got[2] + 190 * k * math.cos(math.rad(a)), got[3] + 190 * k * math.sin(math.rad(a))
				for i = 1, 6 do
					local dx, dy = math.max(0, math.abs(px - at[i][1]) - 42 * size * k), math.max(0, math.abs(py - at[i][2]) - 29 * size * k)
					assert(math.sqrt(dx * dx + dy * dy) > wide * k, what .. ": the page button on the leather")
				end
			end
		end
		-- From the top, or from the left where the arch opens upwards.
		if raid == 0 then assert(at[1][2] > at[6][2] or at[1][1] < at[6][1], what .. ": order") end
	end
	for x = 30 + cut, w - 30 - cut, 45 do for y = 30, h - 30, 45 do check("S", 0, x, y) end end
	for _, way in ipairs({ "R", "L" }) do check(way, 0, 300, 300) check(way, 1, 300, 300) end
end end

-- What can be a heal button -------------------------------------------------------------------------------------------------------------
for body, want in pairs({ ["#showtooltip\n/cast Spell 7"] = "Spell 7", ["/cast [@mouseover,help][] Spell 7"] = "Spell 7", ["/use Spell 7"] = "Spell 7",
	["/cast [mod] Spell 7; Spell 8"] = false, ["/cast Spell 7\n/cast Spell 8"] = false, ["/castsequence Spell 7, Spell 8"] = false, ["/say hi"] = false, ["/use 13"] = false, ["/stopcasting\n/cast Spell 7"] = false, [""] = false }) do
	eq(H.MacroSpell(body) or false, want, body)
end
eq(H.Can(spell(5)), true) eq(H.Can({ kind = "item", id = 5 }), true) eq(H.Can({ kind = "worn", id = 13 }), true) eq(H.Can(nil), false) eq(H.Can({ kind = "action", id = 1 }), false)
eq(H.Code(spell(5)), nil, "without Heal mode") eq(H.Code(spell(5, {})), "D00") eq(H.Code(spell(5, { place = "left", stay = true, again = true })), "L11")

-- Without Heal mode a button is as before -------------------------------------------------------------------------------------------------
local wheel = ns.Wheel.buttons
tap(wheel[2])
eq(#casts, 1) eq(last(), "spell Spell 102 on nil") eq(open(), false)

-- One tap opens, a tap on a friend casts and closes ------------------------------------------------------------------------------------------
friends(4)
tap(wheel[1])
eq(#casts, 1, "the first tap casts nothing") eq(open(), true) eq(H.arch.attrs.way, "S", "the setting's default: around the spell")
tap(H.outside) ns.Set("healPlace", "right") tap(wheel[1]) eq(H.arch.attrs.way, "R", "a chosen one stays") tap(H.outside) ns.Set("healPlace", nil) tap(wheel[1]) eq(H.arch.attrs.way, "S")
for i = 1, 6 do eq(H.faces[i]:IsVisible(), true) end
eq(H.faces[7]:IsVisible(), false)
for i, unit in ipairs({ "player", "party1", "party2", "party3", "party4", "target" }) do eq(H.faces[i].attrs.unit, unit) end
tap(H.faces[3])
eq(last(), "spell Spell 101 on party2") eq(open(), false) eq(world.target, false, "the target is as it was")
eq(#casts, 2)

-- Tapped in vain: somebody missing, and nothing else happens. Outside and the spell itself close it, and only that.
friends(2) world.units.party3, world.units.party4 = nil, nil
tap(wheel[1]) tap(H.faces[5])
eq(#casts, 2, "nobody there") eq(open(), true)
eq(H.faces[5].attrs.unit, "party4", "the place stays")
tap(H.outside) eq(open(), false) eq(#casts, 2)
tap(wheel[1]) tap(H.again) eq(open(), false) eq(#casts, 2)

-- The target: a friend is healed, an enemy only takes a harmful spell.
world.units.target = { name = "Wolf", enemy = true }
tap(wheel[1]) tap(H.faces[6]) eq(#casts, 2, "no heal on an enemy") eq(open(), true) tap(H.outside)
world.harmful = { [101] = true } ns.Fire("SPELLS_CHANGED")
tap(wheel[1]) tap(H.faces[6]) eq(last(), "spell 101 on target", "harmful: by its number") tap(wheel[1]) tap(H.faces[2]) eq(last(), "spell 101 on party1")
world.harmful, world.units.target = nil, nil ns.Fire("SPELLS_CHANGED")

-- A chosen lower rank stays that rank on the friend: by its name and rank, and by its number while the client has not loaded the rank.
do
	local real, loaded, HEAL = C_Spell, false, { [2054] = "Rank 1", [2055] = "Rank 2" }
	C_Spell = setmetatable({
		GetSpellName = function(id) return HEAL[id] and "Heal" or real.GetSpellName(id) end,
		GetSpellSubtext = function(id) return loaded and HEAL[id] or "" end,
		IsSpellDataCached = function(id) return loaded or not HEAL[id] end,
		RequestLoadSpellData = function() end,
		GetSpellInfo = function(name) return name:find("^Heal") and { spellID = name == "Heal(Rank 1)" and 2054 or 2055 } or real.GetSpellInfo(name) end,
	}, { __index = real })
	ns.Wheel.SetEntry(1, 1, { kind = "spell", id = 2054, name = "Heal", heal = {} })
	tap(wheel[1]) tap(H.faces[2]) eq(last(), "spell 2054 on party1", "not the highest rank by a bare name")
	loaded = true ns.Fire("SPELL_DATA_LOAD_RESULT", 2054, true)
	tap(wheel[1]) tap(H.faces[2]) eq(last(), "spell Heal(Rank 1) on party1") eq(H.arch.attrs.harm, 0)
	C_Spell = real
	ns.Wheel.SetEntry(1, 1, spell(101, {}))
end

-- A finger's tap is where the friend is drawn, and lands on them through nothing else.
tap(wheel[1])
for i = 1, 6 do local l, t, r, b = world.rect(H.faces[i]) eq(world.at((l + r) / 2, (t + b) / 2), H.faces[i]) end
eq(world.at(400, 300), H.outside)
-- A camera drag. Once the app knows of the arch it is the right button in the middle of the screen (GestureReducerTest.kt), before that the
-- left one under the finger, which does nothing. Neither is a tap, and the pointer comes back from both.
local function middle(f) local l, t, r, b = world.rect(f) return (l + r) / 2, (t + b) / 2 end
local function turns(what, between)
	local _, _, w, h = world.rect(UIParent)
	eq(world.turn("RightButton", w / 2, h / 2, between), true, what .. ": the camera turns") eq(world.stuck, false, what .. ": the pointer comes back")
end
local ours = { [H.outside] = true, [H.again] = true, [H.pager] = true }
for _, f in ipairs(H.faces) do ours[f] = true end
for _, f in ipairs({ H.faces[1], H.faces[6], H.again, H.outside }) do
	local x, y = 400, 300
	if f ~= H.outside then x, y = middle(f) end
	eq(world.at(x, y), f)
	local turned = world.turn("LeftButton", x, y)
	eq(world.stuck, false, "the pointer comes back") eq(turned, false) eq(open(), true, "no tap")
	eq(ours[world.at(x, y, "RightButton") or 0], nil, "the right button goes through the arch")
end
local ax, ay = middle(H.again)
eq(world.at(ax, ay, "RightButton"), wheel[1], "and meets the button under the spell, which is why it goes down in the middle")
turns("open") eq(open(), true) tap(H.outside) eq(open(), false)
-- Whatever closes the arch under the finger, in a fight too.
for _, fight in ipairs({ false, true }) do
	world.fight(fight)
	for what, change in pairs({ cast = function() world.click(H.faces[2]) end, ["a tap beside"] = function() world.click(H.outside) end,
		death = function() world.units.player.dead = true world.update() end, ["the group"] = function() world.group = nil world.update() end }) do
		friends(4) world.units.player.dead = nil world.update()
		tap(wheel[1]) turns(what, change) eq(open(), false, what)
		world.units.player.dead, world.group = nil, "party" world.update()
		tap(wheel[1]) world.turn("LeftButton", 400, 300, change) eq(open(), false, what) eq(world.stuck, false, what .. ": the pointer comes back")
		world.units.player.dead, world.group = nil, "party" world.update()
		tap(wheel[1]) eq(open(), true, "the next tap works") tap(H.outside)
	end
end
tap(wheel[1]) turns("a fight ends", function() world.fight(false) end) turns("Edit Mode", function() ns.Fire("FWT_EDIT", true) end) eq(open(), false) ns.Fire("FWT_EDIT", false)
tap(wheel[1]) turns("a fight begins", function() world.fight(true) end) eq(open(), true) tap(H.outside) world.fight(false)
casts = { "-", "-", "-", "-" }

-- The middle is the world on every screen (Portrait mode's: portrait_spec.lua).
for _, spec in ipairs({ { screen = { w = 2400, h = 1440, density = 3.75, cutout = 0 } }, { screen = { w = 2184, h = 1968, density = 2.6, cutout = 0 } } }) do
	boot(spec) friends(4) tap(ns.Wheel.buttons[1]) eq(open(), true) turns("screen " .. spec.screen.w)
end
boot() friends(4) wheel = ns.Wheel.buttons casts = { "-", "-", "-", "-" }

-- The choices of a button ------------------------------------------------------------------------------------------------------------------
local function give(heal) ns.Wheel.SetEntry(1, 1, spell(101, heal)) end
give({ stay = true }) tap(wheel[1]) tap(H.faces[2]) eq(open(), true, "Stay open") tap(H.faces[3]) eq(last(), "spell Spell 101 on party2") tap(H.again) eq(open(), false)
for _, place in ipairs({ "spell", "right", "left" }) do
	give({ place = place, again = true }) tap(wheel[1])
	eq(H.arch.attrs.way, ({ spell = "S", right = "R", left = "L" })[place])
	local l, t, r, b = world.rect(wheel[1])
	local l2, t2, r2, b2 = world.rect(H.again)
	near(l, l2) near(t, t2) near(r, r2) near(b, b2)
	local n = #casts
	tap(H.again) eq(last(), "spell Spell 101 on player", "Cast on me") eq(#casts, n + 1) eq(open(), false)
end
give({}) ns.Set("healPlace", "left") tap(wheel[1]) eq(H.arch.attrs.way, "L", "Default follows the setting") tap(H.outside) ns.Set("healPlace", nil)
-- The setting Size: 100 % without one, and no saved value is out of its range. The secure code gets it ahead of the tap, so a change in a
-- fight waits for its end.
local function size(v) ns.Set("healSize", v) tap(wheel[1]) local w = H.faces[1].w tap(H.outside) return w end
local full = size(125)
near(size(nil) / full, 0.8) eq(ns.Get("healSize"), 100) eq(H.Size(), 0.8) eq(size(150) > full, true)
eq(size(500), size(150)) eq(size(1), size(80)) eq(size("x"), size(100))
assert(math.abs(size(100) / full - 0.8) < 0.001 and math.abs(size(80) / full - 0.64) < 0.001, "the faces follow the setting")
ns.Set("healSize", nil) world.fight(true) assert(math.abs(size(150) / full - 0.8) < 0.001, "not in a fight") eq(ns.Get("healSize"), 150)
world.fight(false) assert(size(150) > full, "after it") eq(H.arch.attrs.size, 1.2) ns.Set("healSize", nil)
-- Saved values of an older version: no heal, nothing changes. Nobody's entry is changed in place.
local entry = spell(9)
local with = H.With(entry, { stay = true })
eq(entry.heal, nil) eq(with.id, 9) eq(with.heal.stay, true)
ns.Set("healStay", true) eq(H.New().stay, true) eq(H.New().again, nil) ns.Set("healStay", nil)

-- In a fight the same, page turns too ---------------------------------------------------------------------------------------------------------
ns.Wheel.SetEntry(6, 1, spell(601, { place = "spell", stay = true }))
world.fight(true)
tap(wheel[1]) eq(open(), true) tap(H.faces[2]) eq(last(), "spell Spell 101 on party1") eq(open(), false)
world.swipe(wheel[1], 1560, 640, 1500, 700)
eq(open(), false, "a page swipe over a heal button opens nothing") eq(ns.Wheel.page, 2)
tap(wheel[1]) eq(H.arch.attrs.way, "S") eq(H.faces[1].attrs.spell, "Spell 601") tap(H.outside)
-- Somebody joins: their place is theirs as soon as the game has them.
world.units.party3 = { name = "New" }
tap(wheel[1]) local n = #casts tap(H.faces[4]) eq(#casts, n + 1) eq(last():match("on (.+)"), "party3")
tap(H.outside)
-- Death, a vehicle, another kind of group and the controller close it.
local function closes(what, change, back)
	tap(wheel[1]) eq(open(), true, what) change() world.update() eq(open(), false, what) back() world.update() eq(open(), false, what .. ": and it stays closed") world.check()
end
closes("death", function() world.units.player.dead = true end, function() world.units.player.dead = nil end)
closes("vehicle", function() world.vehicle = true end, function() world.vehicle = false end)
closes("pet battle", function() world.petbattle = true end, function() world.petbattle = nil end)
closes("leaving the group", function() world.group = nil end, function() world.group = "party" end)
world.units.player.dead = true world.update() n = #casts tap(wheel[1]) eq(open(), false) eq(#casts, n + 1, "dead: a tap is the game's to answer") world.units.player.dead = nil
world.fight(false)
closes("the controller", function() ns.SetSessionOff(true) end, function() ns.SetSessionOff(false) end)
closes("a loading screen", function() ns.Fire("PLAYER_ENTERING_WORLD") end, function() end)
closes("Edit Mode", function() ns.Fire("FWT_EDIT", true) end, function() ns.Fire("FWT_EDIT", false) end)
closes("another screen size", function() ns.Fire("FWT_SCREEN") end, function() end)
closes("a window", function() ns.Fire("FWT_SHEET", true) end, function() ns.Fire("FWT_SHEET", false) end)

-- The grid and a quick button, an item and a macro --------------------------------------------------------------------------------------------------
GetMacroInfo = function(i) if i == 1 or i == "Heal" then return "Heal", 1, "#showtooltip\n/cast [@target] Spell 7" end if i == 2 or i == "Two" then return "Two", 1, "/cast A\n/cast B" end end
GetNumMacros = function() return 2, 0 end
boot({ mode = "grid", quick = {} }) friends(1)
local q = world.addQuick({ kind = "macro", id = "Heal", heal = { place = "spell" } })
world.update()
local grid = ns.Grid.Bar.buttons
tap(grid[1]) eq(open(), true) tap(H.faces[2]) eq(last(), "spell Spell 101 on party1")
tap(ns.Buttons.quick[q]) eq(open(), true) tap(H.faces[2]) eq(last(), "spell Spell 7 on party1", "a macro's spell")
eq(H.Can({ kind = "macro", id = "Two" }), false)
ns.Buttons.SetQuick(q, { kind = "item", id = 50, heal = { stay = true } })
tap(ns.Buttons.quick[q]) tap(H.faces[1]) eq(last(), "item item:50 on player") eq(open(), true) tap(H.outside)
ns.Buttons.SetQuick(q, { kind = "macro", id = "Two", heal = {} })
tap(ns.Buttons.quick[q]) eq(open(), false, "a macro that got a second spell runs as a macro")

-- A raid of 40 ------------------------------------------------------------------------------------------------------------------------------------
local function raid(groups)
	world.roster, world.group = {}, "raid"
	for group = 1, 8 do for _ = 1, groups[group] or 0 do
		local i = #world.roster + 1
		world.roster[i] = { name = "R" .. i, group = group }
		world.units["raid" .. i] = world.roster[i]
	end end
	world.units.raid1, world.units.player = world.units.player, world.units.player
	for i = 1, 4 do world.units["party" .. i] = world.units["raid" .. (i + 1)] end
	world.update() ns.Fire("GROUP_ROSTER_UPDATE")
end
boot() friends(0)
give = function(heal) ns.Wheel.SetEntry(1, 1, spell(101, heal)) end
give({ stay = true })
raid({ 5, 5, 5, 5 })
wheel = ns.Wheel.buttons
world.fight(true)
tap(wheel[1])
for i = 1, 21 do eq(H.faces[i]:IsVisible(), true) end
for i, unit in ipairs({ "player", "party1", "party2", "party3", "party4", "target", "raid6", "raid7" }) do eq(H.faces[i].attrs.unit, unit) end
eq(H.faces[21].attrs.unit, "raid20") eq(H.pager:IsVisible(), false, "20 have no second page")
tap(H.faces[21]) eq(last(), "spell Spell 101 on raid20") eq(open(), true)
-- The 21st joins in the fight.
world.units.raid21 = { name = "Late" }
tap(H.again) tap(wheel[1]) eq(H.pager:IsVisible(), true) local px, py = middle(H.pager) eq(world.at(px, py), H.pager) turns("a raid of two pages") eq(world.turn("LeftButton", px, py), false) eq(world.stuck, false)
tap(H.pager) eq(H.faces[1].attrs.unit, "raid21") tap(H.faces[1]) eq(last(), "spell Spell 101 on raid21")
tap(H.outside) world.fight(false)
raid({ 5, 5, 5, 5, 5, 5, 5, 5 })
world.fight(true) tap(wheel[1]) tap(H.pager)
for i = 1, 21 do eq(H.faces[i].attrs.unit, i == 6 and "target" or "raid" .. (i < 6 and 20 + i or 19 + i)) end
tap(H.pager) eq(H.faces[1].attrs.unit, "player") tap(H.outside) world.fight(false)
-- A group with a hole keeps its five places, and each number stands once.
raid({ 5, 3, 5 })
local seen, others = {}, H.Others()
for _, i in ipairs(others) do assert(not seen[i], "raid" .. i .. " twice") seen[i] = true end
eq(#others, 35) eq(others[1], 6) eq(others[3], 8) assert(others[4] > 13 and others[5] > 13) eq(others[6], 9)

-- The game's cast animation on the friend healed last: its frames come with scripts that call the button's own methods -----------------------------
boot() friends(4)
give = function(heal) ns.Wheel.SetEntry(1, 1, spell(101, heal)) end
wheel = ns.Wheel.buttons
local follower = ns.Slotless.follower
local anim = follower.SpellCastAnimFrame
local function casting(event) ns.Fire("UNIT_SPELLCAST_" .. event, "player", "guid", 101) end
local function begin()
	tap(wheel[1]) tap(H.faces[2]) casting("START")
	eq(anim:IsVisible(), true, "the cast shows on the friend")
end
-- Closed by the tap: nobody shows it, and the next friend has no old one.
give({}) tap(wheel[1]) tap(H.faces[2]) eq(open(), false) casting("START") eq(anim:IsShown(), false) tap(wheel[1]) casting("SUCCEEDED") eq(anim:IsVisible(), false) tap(H.outside)
give({ stay = true })
begin() casting("SUCCEEDED") eq(anim.EndBurst:IsShown(), true)
local finish = anim.EndBurst.FinishCastAnim
finish.scripts.OnFinished(finish) eq(anim:IsShown(), false, "finished") eq(follower.fgCast, nil) eq(open(), true) tap(H.outside)
begin() casting("INTERRUPTED") eq(anim:IsShown(), false) eq(follower.InterruptDisplay:IsVisible(), true, "interrupted") tap(H.outside)
begin() tap(H.outside) eq(open(), false)
tap(wheel[1]) eq(anim:IsVisible(), false, "the arch closed during the cast: no old one on the next friend") eq(follower.InterruptDisplay:IsVisible(), false) tap(H.outside)

-- The wheel's Lock: one spell on every page, in a fight too, and the spells under it are kept ---------------------------------------------------------------
boot()
local W = ns.Wheel
eq(W.Lock(1), true) eq(W.Home(1), 1)
W.header:SetAttribute("state-page", 2) world.update()
eq(W.buttons[1].attrs.spell, "Spell 101") eq(W.Entry(6, 1).id, 101) eq(W.Kept(6, 1).id, 601)
world.fight(true) world.swipe(W.buttons[1], 1560, 640, 1500, 700) eq(W.page, 3) eq(W.buttons[1].attrs.spell, "Spell 101") world.fight(false) W.header:SetAttribute("state-page", 2)
W.SetEntry(6, 1, spell(7)) eq(W.Kept(1, 1).id, 7, "a new spell goes to where it is locked") eq(W.Kept(6, 1).id, 601)
eq(W.Undo(), true) eq(W.Entry(6, 1).id, 101)
eq(W.Lock(1), true) eq(W.Home(1), nil) eq(W.buttons[1].attrs.spell, "Spell 601", "pages again")
W.Lock(1) eq(W.Home(1), 6)
W.header:SetAttribute("state-page", 1) eq(W.buttons[1].attrs.spell, "Spell 601")
-- The first grid takes it along.
ns.Grid.SetMode("grid") eq(ns.Grid.Bar.Home(1), 6) eq(ns.Grid.Data().sets[1][1].id, 101)
boot({ lock = { [2] = 1 } }) ns.Wheel.header:SetAttribute("state-page", 2) eq(ns.Wheel.buttons[2].attrs.spell, "Spell 102", "after a login")
io.write("heal_spec ok\n")
