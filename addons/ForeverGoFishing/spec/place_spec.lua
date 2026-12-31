-- Run from the repo root: lua addons/ForeverGoFishing/spec/place_spec.lua
-- Where the row and the line stand, and that everything of the player's stays as it was and takes its taps: both screens, wheel and grid, pole on and
-- off, turned in a fight, in Edit Mode and after a UI load. With it the two faults of the row that ForeverGo up to Beta 6 had.
local world = dofile("addons/ForeverGoFishing/spec/world.lua")
local SWORD, POLE, FISHING = "|cff|Hitem:10|h[Sword]|h|r", world.POLE, world.FISHING
local ID = "addon:forevergofishing:row"
local mine, ns
local function f(name) return world.named[name] end
local function shown(name) return f(name) ~= nil and f(name):IsVisible() end
local function row() return world.element("row") end
local function box(frame) return { world.rect(frame) } end
local function hits(a, b) return a[1] < b[3] - 0.5 and b[1] < a[3] - 0.5 and a[2] < b[4] - 0.5 and b[2] < a[4] - 0.5 end
local function near(a, b, what) for i = 1, 4 do assert(math.abs(a[i] - b[i]) < 0.6, ("%s: %s, was %s"):format(what, world.text(a), world.text(b))) end end

local function wheel(extra)
	local char = { quickSeed = 1, quick = { n = 2, v = 3, slotless = 1, list = { { kind = "spell", id = 101, name = "Spell 101" }, { kind = "spell", id = 102, name = "Spell 102" } } }, wheelSets = { v = 1, migrated = 1 }, layout = {} }
	for k, v in pairs(extra or {}) do char[k] = v end
	return char
end
-- The game's own frames the row must keep off, as large as in the game.
local function blizzard()
	for name, size in pairs({ LootFrame = { 170, 240 }, PlayerCastingBarFrame = { 208, 11 }, MainMenuBarVehicleLeaveButton = { 32, 32 }, CharacterFrame = { 338, 424 } }) do
		local one = CreateFrame("Frame", name, UIParent)
		one:SetSize(size[1], size[2])
		one:SetPoint("CENTER")
		one:Hide()
	end
	UIPanelWindows = { CharacterFrame = { area = "left" }, LootFrame = { area = "left" } }
end
local function start(o)
	o.accepted, o.allow, o.frames = true, true, blizzard
	o.go = { char = o.char or wheel(), forms = o.forms or 3 }
	mine, ns = world.start(o)
end

-- Every button and frame of ForeverGo's with a name, without what is ours or only passes by.
local function others()
	return world.snapshot(function(name)
		return name:find("[Ff]orever[Gg]o[Ff]ishing") or name:find("Upright") or name:find("Line$") or name:find("Tip") or name:find("Tooltip") or name:find("Rail") or name:find("Interact") or name == "ForeverywhereTouchWheelMain" or name == "ForeverywhereTouchWheel"
			or name == "ForeverGoChatPanel" or not (f(name) and f(name):IsVisible())
	end)
end
local function same(a, b, what) for name in pairs(a) do assert(a[name] == b[name], what .. ": " .. name .. "\n" .. a[name] .. "\n" .. tostring(b[name])) end end
-- Each of them that is a button takes the tap in its middle, with the row and the line up.
local function usable(what)
	local n = 0
	for _, one in ipairs(world.frames) do
		if one.mouse and not rawget(one, "src") and type(one.name) == "string" and one.name:find("^Forever") and not one.name:find("FishingWindow") and one:IsVisible() and world.rect(one) and one:GetEffectiveAlpha() > 0 then
			local l, t, r, b = world.rect(one)
			local top = world.at((l + r) / 2, (t + b) / 2)
			assert(not (top and rawget(top, "src")), what .. ": " .. one.name .. " is under " .. tostring(top and top.name))
			n = n + 1
		end
	end
	assert(n >= 8, what .. ": looked at " .. n)
end

-- Fault 1: the first place covered the character and the Loot window. ------------------------------------------------------------------------
for what, char in pairs({ wheel = wheel, grid = world.grid }) do
	start({ main = POLE, char = char() })
	local W, H = ns.Screen()
	local at, loot = box(row()), ns.HudRects().loot
	assert(at[1] >= 0 and at[2] >= 0 and at[3] <= W and at[4] <= H, what .. ": on the screen")
	-- One line beside the grid, two columns beside the wheel, where a line would be over the character.
	local first, last = box(mine.Row.buttons[mine.MainFishes() and 1 or 0]), box(mine.Row.buttons[4])
	assert((math.abs(first[2] - last[2]) < 0.5) == (what == "grid"), what .. ": its shape")
	assert(math.abs(at[4] - at[2] - (what == "grid" and 1 or 2) * (first[4] - first[2])) < ns.Dp(16), what .. ": its height")
	local side = 0.2 * H
	assert(not hits(at, { W / 2 - side, 0.25 * H, W / 2 + side, 0.85 * H }), what .. ": over the character " .. world.text(at))
	assert(not hits(at, { loot.l, loot.t, loot.r, loot.b }), what .. ": over the Loot window " .. world.text(at))
	assert(ns.LootRect and ns.LootRect(), "the game's window is known")
	assert(not hits(at, { ns.LootRect() }), what .. ": over the docked Loot window")
	for _, name in ipairs({ "player", "target", "minimap", "cast", "tracker", "party" }) do
		local one = ns.HudRects()[name]
		assert(not hits(at, { one.l, one.t, one.r, one.b }), what .. ": over the " .. name)
	end
	for _, def in ipairs(ns.Elements()) do
		if def.frame ~= row() and not def.blizz and def.frame:IsVisible() and def.frame ~= ns.Wheel.header then
			local one = { ns.Rect(def.id) }
			assert(not one[1] or not hits(at, one), what .. ": over " .. def.id)
		end
	end
	usable(what)
end

-- The player switches between wheel and grid with the pole on: the row has the shape and the place of each, and the first one again. One the player
-- moved stays where it is, with the shape of the layout in use.
start({ main = POLE, char = world.grid() })
local line = box(row())
assert(ns.Grid.SetMode("wheel"))
world.update()
local block = box(row())
assert(block[4] - block[2] > line[4] - line[2] + ns.Dp(30) and block[3] - block[1] < line[3] - line[1])
usable("the wheel after the grid")
assert(ns.Grid.SetMode("grid"))
world.update()
near(box(row()), line, "the grid again")
usable("the grid again")
ns.SetPlace(ID, { point = "TOPLEFT", x = 60, y = 100, scale = 1, visible = true })
local put = box(row())
assert(ns.Grid.SetMode("wheel") and ns.Grid.SetMode("grid"))
world.update()
near(box(row()), put, "moved by the player")
world.fine()

-- Fault 2: after a UI load with a saved place, Reset position showed another place than the player got. ---------------------------------------
start({ main = POLE })
local first = box(row())
ns.EditMode.Enter()
ns.EditMode.MoveTo(ID, 400, 60)
local moved = box(row())
assert(math.abs(moved[1] - 400) < 3 and math.abs(moved[2] - 60) < 3)
ns.EditMode.Save()
local char = ForeverGoCharDB
assert(char.layout[ID] and not shown("ForeverGoEditModeBar"))
start({ main = POLE, char = char })
near(box(row()), moved, "the place survives a UI load")
ns.EditMode.Enter()
ns.EditMode.Select(ID)
ns.EditMode.Reset(ID)
local reset = box(row())
near(reset, first, "Reset position is the first place")
ns.EditMode.Save()
near(box(row()), reset, "after Save")
if ns.EditMode.IsOpen() then ns.EditMode.Exit() end
near(box(row()), reset, "after Exit")
start({ main = POLE, char = ForeverGoCharDB })
near(box(row()), reset, "and after the next UI load")
world.fine()

-- Edit Mode without a pole: all buttons, moved, sized, standing, hidden, and none of it stays by itself. ---------------------------------------
start({ main = SWORD })
assert(not row():IsVisible())
ns.EditMode.Enter()
assert(row():IsVisible() and shown("ForeverGoFishingSwitch") and shown("ForeverGoFishingFood") and not mine.Fishing())
if ns.EditMode.IsOpen() then ns.EditMode.Exit() end
ns.Fire("FWT_EDIT", false)
assert(not row():IsVisible())
world.wield(POLE)
ns.SetPlace(ID, { point = "TOPLEFT", x = 60, y = 100, scale = 0.6, visible = true, vertical = true })
local a, b = box(f("ForeverGoFishingSwitch")), box(f("ForeverGoFishingLure"))
assert(math.abs(a[1] - b[1]) < 0.5 and b[2] > a[4] and a[3] - a[1] >= ns.Dp(32) - 0.01, "standing, never under 32 dp")
ns.SetPlace(ID, { point = "TOPLEFT", x = 60, y = 100, scale = 1, visible = false })
assert(not row():IsVisible() and mine.Fishing(), "hidden by the player")
world.wield(SWORD)
world.wield(POLE)
assert(not row():IsVisible(), "and it stays so")
world.fine()

-- The player's buttons, on both screens, pole on and off, out of a fight and in one. --------------------------------------------------------------
for what, char in pairs({ wheel = wheel, grid = world.grid }) do
	for _, up in ipairs({ false, true }) do
		for _, forms in ipairs({ 0, 3, 7 }) do
			local where = ("%s, %s, %d stances"):format(what, up and "upright" or "landscape", forms)
			start({ main = SWORD, char = char(), forms = forms, counts = { [6316] = 1, [6533] = 1 } })
			if up then world.turn(true) end
			local before, places = world.text(ForeverGoCharDB), others()
			usable(where)
			for _, fight in ipairs({ false, true }) do
				if fight then world.fight(true) end
				local fighting = others()
				world.wield(POLE)
				if fight then
					same(fighting, others(), where .. ": the pole on in a fight")
					assert(not row():IsVisible())
					world.fight(false)
				end
				assert(row():IsVisible() and shown("ForeverGoFishingFood") and shown("ForeverGoFishingInfo"), where)
				same(places, others(), where .. ": the pole on")
				world.channel(FISHING)
				usable(where)
				-- Each of ours takes its own tap, on the screen.
				local W, H = ns.Screen()
				for i = 0, 4 do
					local one = mine.Row.buttons[i]
					if one:IsVisible() then
						local l, t, r, b = world.rect(one)
						assert(l >= 0 and t >= 0 and r <= W + 0.5 and b <= H + 0.5 and world.at((l + r) / 2, (t + b) / 2) == one, where .. ": " .. one.name)
						assert(r - l >= ns.Dp(32) - 0.5, where .. ": large enough")
						assert(one:GetFrameStrata() == "LOW", "under the game's windows")
					end
				end
				world.channel(false)
				if up then
					local rects, at = ns.HudRects(), box(world.element("info"))
					for _, name in ipairs({ "loot", "party", "tracker", "player", "target" }) do assert(not hits(at, { rects[name].l, rects[name].t, rects[name].r, rects[name].b }), where .. ": the line over the " .. name) end
					assert(at[4] <= rects.cast.t + 0.5 and at[4] - at[2] <= ns.Dp(20) + 0.5, where .. ": the line over the cast bar")
				end
				if fight then world.fight(true) end
				world.wield(SWORD)
				if fight then
					assert(row():IsVisible(), "it stays until the fight is over")
					world.fight(false)
				end
				assert(not row():IsVisible() and not shown("ForeverGoFishingInfo"))
				same(places, others(), where .. ": the pole off")
			end
			assert(world.text(ForeverGoCharDB) == before, where .. ": nothing saved")
			world.fine()
		end
	end
end

-- Turned with the pole on, there and back, in a fight too: the row and each button of it are at their places at once. ------------------------------
start({ main = POLE, counts = { [6316] = 1 } })
local home, names = box(row()), { "ForeverGoFishingSwitch", "ForeverGoFishingLure", "ForeverGoFishingFood" }
local spots = {}
for i, name in ipairs(names) do spots[i] = box(f(name)) end
for _, fight in ipairs({ false, true }) do
	world.turn(true)
	assert(row():IsVisible() and math.abs(box(row())[1] - ns.Dp(48)) < 1, "upright over the stick")
	if fight then world.fight(true) end
	world.turn(false)
	near(box(row()), home, "back, in a fight " .. tostring(fight))
	for i, name in ipairs(names) do near(box(f(name)), spots[i], name .. " back, in a fight " .. tostring(fight)) end
	if fight then world.fight(false) end
	near(box(row()), home, "after it")
end
world.fine()
-- A place of the player's is only for landscape.
ns.SetPlace(ID, { point = "TOPLEFT", x = 60, y = 100, scale = 1.3, visible = true })
local own = box(row())
world.turn(true)
assert(math.abs(box(row())[1] - ns.Dp(48)) < 1)
world.turn(false)
near(box(row()), own, "the player's own place after a turn")
-- A UI load upright, and a login there in a fight.
start({ main = POLE, upright = true })
assert(row():IsVisible() and shown("ForeverGoFishingInfo"))
world.turn(false)
world.fine()

-- What the game opens over the row takes the taps there: the button to leave a vehicle or a flight, which stands on the row's place upright, and a window.
-- Both have the game's normal strata, the row is under it.
start({ main = POLE })
for _, up in ipairs({ false, true }) do
	if up then world.turn(true) end
	for name, at in pairs({ MainMenuBarVehicleLeaveButton = ns.HudRects().vehicle, CharacterFrame = { l = box(row())[1], t = box(row())[2] } }) do
		local one = f(name)
		one:EnableMouse(true)
		one:SetScale(1)
		one:ClearAllPoints()
		one:SetPoint("TOPLEFT", UIParent, "TOPLEFT", at.l, -at.t)
		one:Show()
		local l, t, r, b = world.rect(one)
		assert(up == hits(box(row()), { l, t, r, b }) or name == "CharacterFrame", "the button is over the row upright only")
		assert(world.at(l + 10, t + 10) == one, name .. " takes its tap, upright " .. tostring(up))
		one:Hide()
	end
	assert(world.at(box(row())[1] + 10, box(row())[2] + 10) == f("ForeverGoFishingSwitch"), "and then the row again")
end
world.fine()

io.write("place_spec ok\n")
