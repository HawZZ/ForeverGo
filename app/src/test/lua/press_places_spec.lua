-- Run from the repo root: lua app/src/test/lua/press_places_spec.lua
-- What the app is told of the places of our buttons (PressPlaces.lua): in every layout a finger on a place reaches a button whose tap is a
-- tick, every such button has its place, and nothing else has one. The app's side reads the same pixels (PressPlacesTest.kt).
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
table.insert(world.FILES, "Upright")
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function spell(id, heal) return { kind = "spell", id = id, name = "Spell " .. id, heal = heal } end
local function copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = copy(x) end
	return out
end

local ns, painted, paints, windows
local SIGNAL = { asks = 1, places = 1 }
local function boot(char, options)
	options = options or {}
	painted, paints, windows = nil, 0, {}
	GetCurrentKeyBoardFocus = function() end
	C_CVar = { SetTempCVar = function() end, RemoveTempCVar = function() end }
	ns = world.boot({ char = char, db = options.db, forms = 3, pixels = options.pixels or { 1360, 628 }, screen = options.screen, core = { "Line", "Beacon", "Haptics" },
		setup = function(n)
			n.app.signal = options.signal == nil and SIGNAL or options.signal or nil
			n.Hub = { AddPage = function() end, Refresh = function() end, IsOpen = function() return false end, Close = function() end }
			n.EachWindow = function(fn) for _, frame in ipairs(windows) do fn(frame) end end
			local cells = n.LineCells
			n.LineCells = function(first, count)
				local paint = cells(first, count)
				if first ~= 466 then return paint end
				eq(count, 224)
				return function(values) painted, paints = values and { unpack(values) } or nil, paints + 1 paint(values) end
			end
		end })
	return ns
end

-- One page of pixels, read as the app reads it.
local function page()
	if not painted then return end
	local bytes, n = {}, 0
	for i = 1, #painted, 8 do
		local v = 0
		for k = 0, 7 do v = v * 8 + painted[i + k] end
		bytes[n + 1], bytes[n + 2], bytes[n + 3] = math.floor(v / 65536), math.floor(v / 256) % 256, v % 256
		n = n + 3
	end
	eq(#bytes, 84) eq(bytes[1], 0x50) eq(bytes[2], 1)
	local a, b = 0, 0
	for i = 1, 80 do a = a + bytes[i] b = (b + a) % 65536 end
	eq(bytes[81] * 256 + bytes[82], b, "sum of sums") eq(bytes[83] * 256 + bytes[84], a, "sum")
	local out = { set = bytes[3], page = math.floor(bytes[4] / 16), pages = bytes[4] % 16 }
	for i = 0, bytes[5] - 1 do
		local v = 0
		for k = 1, 5 do v = v * 256 + bytes[5 + 5 * i + k] end
		out[#out + 1] = { math.floor(v / 2 ^ 30) / 1023, math.floor(v / 2 ^ 20) % 1024 / 1023, math.floor(v / 2 ^ 10) % 1024 / 1023, v % 1024 / 1023 }
	end
	return out
end

-- Every place, in UIParent units from the top left, after the pages had their turn.
local function told()
	world.tick(0.2)
	local first = page()
	if not first then return {} end
	local all, seen, W, H = {}, 0, ns.Screen()
	local pages = {}
	for _ = 1, 2 * first.pages do
		local now = page()
		eq(now.set, first.set, "one set")
		if not pages[now.page] then pages[now.page], seen = now, seen + 1 end
		world.tick(0.5)
	end
	eq(seen, first.pages, "every page was there")
	for _, p in pairs(pages) do for _, r in ipairs(p) do all[#all + 1] = { r[1] * W, r[2] * H, r[3] * W, r[4] * H } end end
	return all
end
local function at(places, x, y, edge) for _, r in ipairs(places) do if x >= r[1] + edge and x < r[3] - edge and y >= r[2] + edge and y < r[4] - edge then return true end end return false end

-- Whether a tap on it ends in the haptic.
local function ticks(f)
	if f and f.scripts.PostClick then for _, button in ipairs(ns.Slot.tapped) do if button == f then return true end end end
	return false
end
-- The whole screen, point by point. Another frame of ours over a button (a page dot) is the one thing a place can't know, so those are counted.
local function sweep(name, want)
	local places = told()
	local W, H = ns.Screen()
	local on, over, missed = 0, 0, 0
	for x = 2, W, 17 do
		for y = 2, H, 17 do
			local f = world.at(x, y)
			local button = ticks(f) and f:GetEffectiveAlpha() > 0.01
			if at(places, x, y, 1.5) then
				on = on + 1
				if not button then over = over + 1 end
			elseif button and not at(places, x, y, -1.5) then missed = missed + 1 end
		end
	end
	assert(on > 0 or want == 0, name .. ": no place")
	eq(over, 0, name .. ": a place where no tap ticks")
	eq(missed, 0, name .. ": a button without its place")
	if want then eq(#places, want, name) end
	return places
end

-- The layouts -----------------------------------------------------------------------------------------------------------------------------
local quick = { n = 3, v = 3, slotless = 1, list = { spell(201), spell(202), spell(203) } }
local wheel = { v = 1, migrated = 1, [1] = {}, [6] = { spell(601) } }
for i = 1, 12 do wheel[1][i] = i ~= 4 and spell(100 + i, i == 1 and {} or nil) or nil end
local function char(more)
	local out = { quickSeed = 1, buttonPlaces = 4, layout = {}, quick = copy(quick), wheelSets = copy(wheel) }
	for k, v in pairs(more or {}) do out[k] = v end
	return out
end

boot(char(), { db = { wheelEmptyFade = false } })
local all = sweep("the wheel")
local shown = #all
world.click(ns.Wheel.buttons[1])
ns.Heal.Close()
local x, y = (function() local l, t, r, b = world.touch(ns.Wheel.buttons[4]) return (l + r) / 2, (t + b) / 2 end)()
if ns.Wheel.buttons[4]:GetEffectiveAlpha() == 0 then assert(not at(told(), x, y, 0), "an empty button nobody sees") end

-- The tap itself: one press for the app each time, in the game's own time.
local presses, press = 0, ns.BeaconPress
ns.BeaconPress = function() presses = presses + 1 press() end
for i, button in ipairs({ ns.Wheel.buttons[2], ns.Wheel.buttons[3], ns.Wheel.main, ns.Buttons.quick[1] }) do
	world.now = world.now + 1
	assert(ticks(button)) world.click(button)
	eq(presses, i, "one press")
end
ns.BeaconPress = press

-- Nothing changes: nothing is painted but the turn of the pages.
local before = paints
for _ = 1, 100 do world.tick(0.016) end
assert(paints - before <= 5, "painted " .. paints - before .. " times in 1.6 s with nothing new")

-- A page turn and a target come and go.
ns.Wheel.header:SetAttribute("state-page", 2)
sweep("the wheel's second page")
ns.Wheel.header:SetAttribute("state-page", 1)
world.setTarget(true) sweep("with a target") world.setTarget(false)
world.fight(true) sweep("in a fight") world.fight(false)
world.pet = true world.update() sweep("with a pet") world.pet = false world.update()

-- Moved and resized.
boot(char({ layout = { wheel = { point = "BOTTOMRIGHT", x = 60, y = 40, scale = 1.3, visible = true }, quick1 = { point = "TOPLEFT", x = 300, y = 120, scale = 1.4, visible = true } } }))
sweep("moved and larger")

-- The grid, and upright.
boot(char({ mode = "grid", grid = { v = 3, pages = 2, sets = { [1] = copy(wheel[1]) } } }))
ns.Grid.SetMode("wheel") ns.char.grid = nil
assert(ns.Grid.SetMode("grid"))
sweep("the grid")
ns.Grid.Bar.header:SetAttribute("state-page", 2)
sweep("the grid's second page")
boot(char(), { pixels = { 628, 1360 }, screen = { w = 1080, h = 2340, density = 2.8125, cutout = 0 } })
assert(painted == nil and #told() == 0, "a picture too narrow for it")
boot(char(), { pixels = { 816, 1766 }, screen = { w = 1080, h = 2340, density = 2.8125, cutout = 0 } })
sweep("a tall screen")

-- What lies over the buttons ----------------------------------------------------------------------------------------------------------------
boot(char())
world.units.party1, world.group = { name = "Friend" }, "party"
world.update()
world.click(ns.Wheel.buttons[1])
assert(ns.Heal.IsOpen(), "the arch is open")
local arch = told()
local faces = 0
for _, face in ipairs(ns.Heal.faces) do
	if face:IsVisible() then
		faces = faces + 1
		local l, t, r, b = world.touch(face)
		assert(at(arch, (l + r) / 2, (t + b) / 2, 0), "a friend's place")
	end
end
eq(#arch, faces + (ns.Heal.pager:IsVisible() and 1 or 0), "the friends and nothing under the arch")
ns.Heal.Close()
eq(#told(), shown, "the arch is gone, the buttons are back")

local window = CreateFrame("Frame", "TestWindow", UIParent)
window:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
window:SetSize(ns.Screen())
windows = { window }
eq(#told(), 0, "under a window")
window:SetSize(ns.Screen() / 2, 300)
local half = told()
assert(#half > 0 and #half <= shown, "beside it")
for _, r in ipairs(half) do assert(r[1] >= ns.Screen() / 2 - 1 or r[2] >= 299, "none under it") end
windows = {}
ns.railOpen = true
eq(#told(), 0, "the gear's column")
ns.railOpen = nil
eq(#told(), shown)
UIParent:Hide()
eq(#told(), 0, "no interface on the screen") assert(painted == nil)
UIParent:Show()
eq(#told(), shown)
ns.SetSessionOff(true)
eq(#told(), 0, "a controller has the game")

-- An app that does not know it: not a pixel.
for _, signal in ipairs({ false, { asks = 1 }, { asks = 1, places = 2 } }) do
	boot(char(), { signal = signal })
	world.tick(0.2)
	eq(paints, 0, "an older app")
end

-- The same pixels for the app's test: WRITE=1 makes the file again.
boot(char())
world.tick(0.2)
local lines = { "# pixels of a page, then its places in 1023rds of the screen. Made by press_places_spec.lua with WRITE=1." }
local function cells()
	local out = {}
	for i, v in ipairs(painted) do out[i] = ("%d"):format(v) end
	return table.concat(out)
end
local first = page()
for _ = 1, first.pages do
	local p, out = page(), {}
	for _, r in ipairs(p) do for _, v in ipairs(r) do out[#out + 1] = math.floor(v * 1023 + 0.5) end end
	lines[#lines + 1] = ("%d %d %d %s %s"):format(p.set, p.page, p.pages, cells(), table.concat(out, ","))
	world.tick(0.01)
end
local path = "app/src/test/lua/press_places_fixture.txt"
if os.getenv("WRITE") then local f = assert(io.open(path, "w")) f:write(table.concat(lines, "\n"), "\n") f:close() end
local f = assert(io.open(path))
eq(f:read("a"), table.concat(lines, "\n") .. "\n", "the app reads what is painted")
f:close()
io.write("press_places_spec ok\n")
