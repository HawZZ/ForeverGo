-- Run from the repo root: lua app/src/test/lua/healhold_spec.lua
-- Hold, then drag on a spell button with heal mode's toolbar in the game, in the order the app sends it (world.finger in grid_world.lua). Every
-- gesture runs twice, without HealEdit.lua and with it, and has to end the same: the toolbar comes only when a still finger lifts.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function spell(id) return { kind = "spell", id = id, name = "Spell " .. id } end
local finger, casts = world.finger, 0
world.cast = function() casts = casts + 1 end

local BEFORE = {}
for _, file in ipairs(world.FILES) do if file ~= "HealEdit" then BEFORE[#BEFORE + 1] = file end end

local ns
local function boot(mode, files)
	casts, world.cursor = 0, nil
	ns = world.boot({ files = files, char = { mode = mode, quickSeed = 1, buttonPlaces = 4, layout = {}, quick = { n = 1, v = 3, slotless = 1, list = { spell(50) } }, wheelSets = { v = 1, migrated = 1, [1] = { spell(101), spell(102) } },
		grid = mode and { v = 3, pages = 2, sets = { [1] = { spell(101), spell(102) } } } or nil }, setup = function(n)
			n.Hub = { AddPage = function() end, Refresh = function() end, Open = function() end, Close = function() end, IsOpen = function() return false end }
			n.SetOverlay, n.HapticTap, n.BindEscape, n.WindowStrata = function() end, function() end, function() end, function() end
		end })
	if mode then world.addQuick(spell(50)) end
	ns.Actions.Load = function() return { class = {}, racial = {}, professions = {}, macros = {}, go = {}, items = {} } end
end

local function dump(v, depth)
	if type(v) ~= "table" then return tostring(v) end
	local keys, out = {}, {}
	for k in pairs(v) do keys[#keys + 1] = tostring(k) end
	table.sort(keys)
	for _, k in ipairs(keys) do out[#out + 1] = k .. "=" .. dump(v[k] == nil and v[tonumber(k)] or v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end
local function centre(f) local l, t, r, b = world.rect(f) return (l + r) / 2, (t + b) / 2 end
local function toolbar() return ns.HealEdit ~= nil and ns.HealEdit.Button() or nil end
local function buttons(mode)
	local list = mode and ns.Grid.Bar.buttons or ns.Wheel.buttons
	local quick = ns.Buttons.quick[1]
	return { spell = { list[1], list[2] }, quick = { quick, list[2] } }
end

-- What a move changes: the spells of the wheel, the places on the grid.
local start
local function places() return dump(ns.char.mode == "grid" and ns.char.grid.items or ns.char.wheelSets) end

-- What is left of a hold and a drag to another button: the saved places, the cursor, the casts, and what the finger met on its way.
local function play(mode, which, files, set)
	boot(mode, files)
	for key, value in pairs(set) do ns.Set(key, value) end
	local from, to = unpack(buttons(mode)[which])
	local x, y = centre(from)
	local log = {}
	start = places()
	local under = finger.hold(x, y)
	log[#log + 1] = "under the finger " .. tostring(under and under.name) .. " tooltip " .. tostring(GameTooltip:IsVisible()) .. " toolbar " .. tostring(toolbar() ~= nil)
	local pressed = finger.drag(centre(to))
	log[#log + 1] = "the drag's press on " .. tostring(pressed and pressed.name) .. " toolbar " .. tostring(toolbar() ~= nil) .. " casts " .. casts .. " cursor " .. dump(world.cursor)
	log[#log + 1] = dump(ns.char)
	return table.concat(log, "\n"), from
end

local moved = 0
for _, mode in ipairs({ false, "grid" }) do
	mode = mode or nil
	for _, which in ipairs({ "spell", "quick" }) do
		for _, holdMove in ipairs({ true, false }) do
			for _, lock in ipairs({ false, true }) do
				-- Which of the two the client sends first is not known: each way in half of the runs.
				world.globalLast = (mode ~= nil) ~= holdMove
				local what = ("%s %s, Hold to move %s, Lock %s"):format(mode or "wheel", which, tostring(holdMove), tostring(lock))
				local set = { wheelHoldMove = holdMove, lockButtons = lock }
				local was, now = play(mode, which, BEFORE, set), play(mode, which, nil, set)
				eq(now, was, what .. ": as without the toolbar")
				assert(now:find("tooltip true toolbar false", 1, true), what .. ": the hold shows its tooltip alone")
				eq(casts, 0, what)
				-- With Hold to move the spell is in its new place, and with Lock nothing moved.
				if holdMove then
					eq(places() ~= start, not lock, what .. ": moved")
					if not mode then eq(ns.Wheel.Entry(1, 2).id, lock and 102 or which == "spell" and 101 or 50, what) end
					moved = moved + (lock and 0 or 1)
				end

				-- A still hold and a lift: the toolbar, no cast. The next hold closes it, and its drag moves as the first would have.
				boot(mode)
				for key, value in pairs(set) do ns.Set(key, value) end
				local from, to = unpack(buttons(mode)[which])
				local x, y = centre(from)
				finger.tap(x, y) eq(casts, 1, what .. ": a tap") eq(toolbar(), nil, what)
				casts = 0
				eq(finger.hold(x, y), from, what) eq(toolbar(), nil, what .. ": not while the finger is down") eq(GameTooltip:IsVisible(), true, what)
				finger.up()
				eq(toolbar(), from, what .. ": it opens with the lift") eq(GameTooltip:IsVisible(), false, what) eq(casts, 0, what .. ": the lift casts nothing")
				eq(world.at(x, y), from, what .. ": the picture of the button does not take the finger from it")
				eq(finger.hold(x, y), from, what) eq(toolbar(), nil, what .. ": a new hold closes it")
				eq(finger.drag(centre(to)), from, what .. ": the drag's press is the button's") eq(toolbar(), nil, what)
				eq(dump(ns.char), now:match("\n([^\n]*)$"), what .. ": the same move as without it") eq(casts, 0, what)
			end
		end
	end
end
eq(moved, 4)

-- What begins while the finger is down: a fight, Edit Mode. No toolbar after the lift.
boot()
local wheel = ns.Wheel.buttons
finger.hold(centre(wheel[1])) world.fight(true) finger.up() eq(toolbar(), nil, "a fight began during the hold") world.fight(false)
finger.hold(centre(wheel[1])) ns.EditMode.Enter() finger.up() eq(toolbar(), nil, "Edit Mode opened during the hold")
io.write("healhold_spec ok\n")
