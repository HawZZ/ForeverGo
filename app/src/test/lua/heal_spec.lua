-- Run from the repo root: lua app/src/test/lua/heal_spec.lua
-- Heal mode's secure part: which buttons open an arch, where the friends stand, whom a tap casts on, in a fight as out of one, in a party
-- and a raid, and everything that closes it. The player's target stays what it is.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function near(a, b, msg) if math.abs(a - b) > 1 then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function spell(id, heal) return { kind = "spell", id = id, name = "Spell " .. id, heal = heal } end

-- The places of the agreed drawing -------------------------------------------------------------------------------------------------------
local casts, looks
local function tap(f) assert(f:IsVisible(), f.name .. " is not on the screen") world.click(f) end
world.cast = function(kind, what, unit) casts[#casts + 1] = ("%s %s on %s"):format(kind, tostring(what), tostring(unit)) end
MouselookStart, MouselookStop = function() looks = looks + 1 end, function() looks = looks - 1 end
local ns, H
local function boot(spec)
	spec = spec or {}
	casts, looks = {}, 0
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
-- Around the spell: to the middle of the screen, six places, in the drawing's px.
local function arc(way, raid, x, y, w, h, cut) return H.Solve(way, raid, x, y, w or 1600, h or 738, cut or 0, cut or 0) end
local function shape(want, ...)
	local got = { arc(...) }
	for i, v in ipairs(want) do if type(v) == "number" then near(got[i], v, "value " .. i) else eq(got[i], v) end end
end
shape({ "S", 1293, 247, 1, 215, 92, 240, 38 }, "S", 0, 1293, 247)
shape({ "S", 800, 88, 1, 215, 164, 16, 38 }, "S", 0, 800, 88)
shape({ "S", 1440, 598, 1, 255, 170, 292, 38 }, "S", 0, 1440, 598)
shape({ "R", 1480, 138, 1, 330, 85, 190, 45 }, "R", 0, 300, 300)
shape({ "L", 120, 138, 1, 330, 95, -10, 45 }, "L", 0, 1300, 300)
shape({ "R", 1480, 138, 1, 310, 85, 190, 33 }, "R", 1, 1300, 300)
eq((arc("S", 1, 1300, 300)), "R", "a raid around a spell on the right") eq((arc("S", 1, 300, 300)), "L")

-- On every screen, for a spell anywhere on it: every face and name is on the screen, no two faces touch, and the order never changes.
local SCREENS = { { 1600, 738, 0, "phone" }, { 1560, 738, 65, "camera hole" }, { 1200, 738, 0, "short phone" }, { 1000, 840, 0, "foldable, open" }, { 840, 1000, 0, "foldable, upright" }, { 738, 1600, 0, "Portrait mode" }, { 620, 560, 0, "small window" } }
for _, screen in ipairs(SCREENS) do
	local w, h, cut, name = unpack(screen)
	local function check(way, raid, x, y)
		local got = { arc(way, raid, x, y, w, h, cut) }
		local k, r, at = got[4], got[8], {}
		local what = ("%s, %s%s, spell at %d %d"):format(name, way, raid == 1 and " raid" or "", x, y)
		for i = 1, raid == 1 and 21 or 6 do
			local fx, fy = H.Spot(i, raid, unpack(got, 1, 7))
			assert(fx - r * k >= 0 and fx + r * k <= w and fy + r * k <= h and fy - (r + 16) * k >= -1, what .. ": place " .. i .. (" off the screen at %.0f %.0f"):format(fx, fy))
			for j, other in ipairs(at) do assert((other[1] - fx) ^ 2 + (other[2] - fy) ^ 2 > (2 * r * k) ^ 2, what .. ": " .. i .. " touches " .. j) end
			at[i] = { fx, fy }
		end
		-- From the top, or from the left where the arch opens upwards.
		if raid == 0 then assert(at[1][2] > at[6][2] or at[1][1] < at[6][1], what .. ": order") end
	end
	for x = 30 + cut, w - 30 - cut, 45 do for y = 30, h - 30, 45 do check("S", 0, x, y) end end
	for _, way in ipairs({ "R", "L" }) do check(way, 0, 300, 300) check(way, 1, 300, 300) end
end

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
eq(#casts, 1) eq(last(), "spell 102 on nil") eq(open(), false)

-- One tap opens, a tap on a friend casts and closes ------------------------------------------------------------------------------------------
friends(4)
tap(wheel[1])
eq(#casts, 1, "the first tap casts nothing") eq(open(), true) eq(H.arch.attrs.way, "R", "the setting's default: right thumb")
for i = 1, 6 do eq(H.faces[i]:IsVisible(), true) end
eq(H.faces[7]:IsVisible(), false)
for i, unit in ipairs({ "player", "party1", "party2", "party3", "party4", "target" }) do eq(H.faces[i].attrs.unit, unit) end
tap(H.faces[3])
eq(last(), "spell 101 on party2") eq(open(), false) eq(world.target, false, "the target is as it was")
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
world.harmful = { [101] = true }
tap(wheel[1]) tap(H.faces[6]) eq(last(), "spell 101 on target") tap(wheel[1]) tap(H.faces[2]) eq(last(), "spell 101 on party1")
world.harmful, world.units.target = nil, nil

-- A finger's tap is where the friend is drawn, and lands on them through nothing else.
tap(wheel[1])
for i = 1, 6 do local l, t, r, b = world.rect(H.faces[i]) eq(world.at((l + r) / 2, (t + b) / 2), H.faces[i]) end
eq(world.at(400, 300), H.outside)
-- A drag turns the camera and is no tap.
H.faces[2].scripts.OnDragStart(H.faces[2]) eq(looks, 1) H.faces[2].scripts.OnDragStop(H.faces[2]) eq(looks, 0) eq(open(), true)
H.outside.scripts.OnDragStart(H.outside) eq(looks, 1) tap(H.outside) eq(looks, 0, "closing gives the camera back")

-- The choices of a button ------------------------------------------------------------------------------------------------------------------
local function give(heal) ns.Wheel.SetEntry(1, 1, spell(101, heal)) end
give({ stay = true }) tap(wheel[1]) tap(H.faces[2]) eq(open(), true, "Stay open") tap(H.faces[3]) eq(last(), "spell 101 on party2") tap(H.again) eq(open(), false)
for _, place in ipairs({ "spell", "right", "left" }) do
	give({ place = place, again = true }) tap(wheel[1])
	eq(H.arch.attrs.way, ({ spell = "S", right = "R", left = "L" })[place])
	local l, t, r, b = world.rect(wheel[1])
	local l2, t2, r2, b2 = world.rect(H.again)
	near(l, l2) near(t, t2) near(r, r2) near(b, b2)
	local n = #casts
	tap(H.again) eq(last(), "spell 101 on player", "Cast on me") eq(#casts, n + 1) eq(open(), false)
end
give({}) ns.Set("healPlace", "left") tap(wheel[1]) eq(H.arch.attrs.way, "L", "Default follows the setting") tap(H.outside) ns.Set("healPlace", nil)
-- Saved values of an older version: no heal, nothing changes. Nobody's entry is changed in place.
local entry = spell(9)
local with = H.With(entry, { stay = true })
eq(entry.heal, nil) eq(with.id, 9) eq(with.heal.stay, true)
ns.Set("healStay", true) eq(H.New().stay, true) eq(H.New().again, nil) ns.Set("healStay", nil)

-- In a fight the same, page turns too ---------------------------------------------------------------------------------------------------------
ns.Wheel.SetEntry(6, 1, spell(601, { place = "spell", stay = true }))
world.fight(true)
tap(wheel[1]) eq(open(), true) tap(H.faces[2]) eq(last(), "spell 101 on party1") eq(open(), false)
world.swipe(wheel[1], 1560, 640, 1500, 700)
eq(open(), false, "a page swipe over a heal button opens nothing") eq(ns.Wheel.page, 2)
tap(wheel[1]) eq(H.arch.attrs.way, "S") eq(H.faces[1].attrs.spell, 601) tap(H.outside)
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
tap(grid[1]) eq(open(), true) tap(H.faces[2]) eq(last(), "spell 101 on party1")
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
tap(H.faces[21]) eq(last(), "spell 101 on raid20") eq(open(), true)
-- The 21st joins in the fight.
world.units.raid21 = { name = "Late" }
tap(H.again) tap(wheel[1]) eq(H.pager:IsVisible(), true) tap(H.pager) eq(H.faces[1].attrs.unit, "raid21") tap(H.faces[1]) eq(last(), "spell 101 on raid21")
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

-- The wheel's Lock: one spell on every page, in a fight too, and the spells under it are kept ---------------------------------------------------------------
boot()
local W = ns.Wheel
eq(W.Lock(1), true) eq(W.Home(1), 1)
W.header:SetAttribute("state-page", 2) world.update()
eq(W.buttons[1].attrs.spell, 101) eq(W.Entry(6, 1).id, 101) eq(W.Kept(6, 1).id, 601)
world.fight(true) world.swipe(W.buttons[1], 1560, 640, 1500, 700) eq(W.page, 3) eq(W.buttons[1].attrs.spell, 101) world.fight(false) W.header:SetAttribute("state-page", 2)
W.SetEntry(6, 1, spell(7)) eq(W.Kept(1, 1).id, 7, "a new spell goes to where it is locked") eq(W.Kept(6, 1).id, 601)
eq(W.Undo(), true) eq(W.Entry(6, 1).id, 101)
eq(W.Lock(1), true) eq(W.Home(1), nil) eq(W.buttons[1].attrs.spell, 601, "pages again")
W.Lock(1) eq(W.Home(1), 6)
W.header:SetAttribute("state-page", 1) eq(W.buttons[1].attrs.spell, 601)
-- The first grid takes it along.
ns.Grid.SetMode("grid") eq(ns.Grid.Bar.Home(1), 6) eq(ns.Grid.Data().sets[1][1].id, 101)
boot({ lock = { [2] = 1 } }) ns.Wheel.header:SetAttribute("state-page", 2) eq(ns.Wheel.buttons[2].attrs.spell, 102, "after a login")
io.write("heal_spec ok\n")
