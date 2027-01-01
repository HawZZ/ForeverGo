-- Run from the repo root: lua app/src/test/lua/hubfit_spec.lua
-- The ForeverGo window stays inside the game's picture, upright, in landscape, at the Virtual pad's size and on a fold: the list beside the
-- page where both fit, else the list first. Nothing else on the screen moves, and turning the phone keeps the page.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
for _, name in ipairs({ "Quests", "Upright", "Hub", "HubSettings", "HubLayout", "HubWheel", "HubWhatsNew", "HubButtons" }) do table.insert(world.FILES, name) end
GetCurrentKeyBoardFocus = function() end

local MARGIN = 16
-- A Galaxy S26 Ultra. The interface heights are the ones the game reported on that phone.
local flat = { w = 3120, h = 1440, density = 3.75, heightIn = 2.7, cutout = 37 }
local up = { w = 1440, h = 3120, density = 3.75, heightIn = 5.9, cutout = 0, top = 37, middle = true, rects = {} }
local SIZES = {
	{ name = "upright", w = 816, h = 1766, height = 1200, screen = up },
	{ name = "landscape", w = 1766, h = 816, height = 725, screen = flat, wide = true, scrolls = true },
	{ name = "pad", w = 1342, h = 1074, height = 820, screen = flat },
	-- A phone 360 dp high, and one lower still.
	{ name = "small", w = 1600, h = 720, height = 725, screen = { w = 1600, h = 720, density = 2, heightIn = 2.5, cutout = 0 }, wide = true, scrolls = true },
	{ name = "low", w = 1600, h = 640, height = 725, screen = { w = 1600, h = 640, density = 2, heightIn = 2.2, cutout = 0 }, wide = true, scrolls = true },
	{ name = "fold", w = 2184, h = 1968, height = 1000, screen = { w = 2184, h = 1968, density = 2.6, heightIn = 5, cutout = 0 }, wide = true },
}

local function check(size)
	local mine = { wheel = { point = "BOTTOMRIGHT", x = 100, y = 130, scale = 1.1, visible = true } }
	local ns = world.boot({ char = { layout = mine }, portrait = true, screen = size.screen, pixels = { size.w, size.h }, height = size.height, core = { "Line", "Control", "Camera", "Options", "Beacon" }, setup = function(n) n.WindowStrata = function() end end })
	assert(ns.Upright() == (size.h > size.w), size.name)
	local function skip(name) return name:find("^ForeverGoHub") end
	local before = world.snapshot(skip)
	ns.Hub.Open()
	assert(ns.Hub.IsOpen(), size.name .. " opens")

	local W, H = ns.Screen()
	local hub = world.named.ForeverGoHub
	local function inside(f, what, within)
		local l, t, r, b = world.rect(f)
		local L, T, R, B = 0, 0, W - MARGIN, H
		if within then L, T, R, B = world.rect(within) end
		assert(l >= L - 1e-6 and t >= T - 1e-6 and r <= R + 1e-6 and b <= B + 1e-6, ("%s: %s at %.1f %.1f %.1f %.1f of %.1f %.1f %.1f %.1f"):format(size.name, what, l, t, r, b, L, T, R, B))
	end
	inside(hub, "the window")
	assert(hub:GetScale() <= ns.Dp(1) + 1e-9 and (size.name == "pad" or math.abs(hub:GetScale() - ns.Dp(1)) < 1e-9), size.name .. ": full size text")
	if size.wide then assert(math.abs(world.rect(hub) - ns.Dock().left) < 1e-6 and hub.w == 574, size.name .. ": 574 dp at the left") end

	local entries, links = {}, {}
	for _, f in ipairs(world.frames) do
		if rawget(f, "active") and f:IsVisible() then entries[#entries + 1] = f end
		if f.kind == "link" and f:IsVisible() then links[#links + 1] = f end
	end
	assert(#entries == (size.wide and 8 or 0), size.name .. ": the list beside the page: " .. #entries)
	assert(size.wide or #links == 8 and not hub.back:IsShown(), size.name .. ": else the list first: " .. #links)
	-- One under the other, all the same.
	for i, f in ipairs(entries) do
		local l, t, r = world.rect(f)
		local L, _, R, B = world.rect(entries[i - 1] or f)
		assert(f.h == 44 and f.w == 150 and l == L and r == R and (i == 1 or math.abs(t - B) < 1e-6) and select(4, f.label:GetPoint()) == 16, size.name .. ": " .. f.label:GetText() .. " stands apart")
	end
	if size.wide then
		local list = entries[1]:GetParent():GetParent()
		local page
		for _, f in ipairs(world.frames) do if f ~= list and rawget(f, "strip") and f:IsVisible() then page = f end end
		inside(list, "the list", hub)
		local room = list:GetHeight()
		assert(list.strip:IsShown() == (#entries * 44 > room) and list.strip:IsShown() == not not size.scrolls, size.name .. ": a bar where there is more")
		local function seen(f) local _, t, _, b = world.rect(f) local _, T, _, B = world.rect(list) return t >= T - 1e-6 and b <= B + 1e-6 end
		local function open() for _, f in ipairs(entries) do if f.active:IsShown() then return f end end end
		local u = world.rect(hub) and hub:GetScale()
		-- A finger on the list, dp: down, to there, up, and the click the client sends for it.
		local function drag(f, by, steps)
			ns.Hub.Track(true, true, 500, 50, true)
			for i = 1, steps or 2 do ns.Hub.Track(true, true, 500 + by * u * i / (steps or 2), 50, true) end
			ns.Hub.Track(false, false, 500, 50, true)
			f.scripts.OnClick(f)
			ns.Hub.Track(false, false, 500, 50, true)
		end
		-- Every page opened from elsewhere has its entry in view, and a page below its group's.
		for _, id in ipairs({ "about", "controls", "whatsnew", "shape", "game", "dockwindows", "buttons", "camerazoom" }) do ns.Hub.Open(id) assert(seen(open()), size.name .. ": " .. id .. " is out of view") end
		ns.Hub.Open("controls")
		assert(list:GetVerticalScroll() == 0, size.name .. ": at the top")
		page:SetVerticalScroll(7)
		drag(entries[2], 1000)
		local max = math.max(0, #entries * 44 - room)
		assert(math.abs(list:GetVerticalScroll() - max) < 1e-6 and page:GetVerticalScroll() == 7, size.name .. ": the list alone, to its end")
		assert(open().label:GetText() == "Controls" and (max == 0 or seen(entries[#entries])), size.name .. ": a drag opens nothing")
		ns.Hub.Refresh() ns.Set("autoLoot", false)
		assert(math.abs(list:GetVerticalScroll() - max) < 1e-6, size.name .. ": stays where it was left")
		ns.Hub.Close() ns.Hub.Open()
		assert(open().label:GetText() == "Controls" and seen(open()), size.name .. ": in view when the settings open")
		drag(entries[2], 1000)
		drag(entries[#entries], 3, 1)
		assert(open() == entries[#entries] and math.abs(list:GetVerticalScroll() - max) < 1e-6, size.name .. ": a tap opens, and the list stays")
		-- On the page the finger moves the page.
		local was = list:GetVerticalScroll()
		ns.Hub.Open("controls") was = list:GetVerticalScroll()
		ns.Hub.Track(true, true, 500, 300, false) ns.Hub.Track(true, true, 600, 300, false) ns.Hub.Track(false, false, 600, 300, false) ns.Hub.Track(false, false, 600, 300, false)
		assert(list:GetVerticalScroll() == was and page:GetVerticalScroll() > 0, size.name .. ": the page alone")
		list.scripts.OnMouseWheel(list, -1)
		assert(math.abs(list:GetVerticalScroll() - math.min(max, 44)) < 1e-6, size.name .. ": the wheel")
	end
	for _, f in ipairs(size.wide and {} or links) do assert(f.h >= 44, size.name .. ": a link") end
	-- Every row of every group is inside the window's width; the page scrolls.
	local hubLeft, _, hubRight = world.rect(hub)
	for _, id in ipairs({ "controls", "buttons", "shape", "each", "heal", "camera", "camerazoom", "screen", "windows", "dockwindows", "game", "about", "whatsnew", "app" }) do
		ns.Hub.Open(id)
		local rows = 0
		for _, f in ipairs(world.frames) do
			if type(f.kind) == "string" and f.y and f:IsVisible() then
				local l, t, r, b = world.rect(f)
				rows = rows + 1
				assert(l >= hubLeft and r <= hubRight and b > t, size.name .. ": a row of " .. id)
			end
		end
		assert(rows > 0 and hub.back:IsShown() == (not size.wide or id == "shape" or id == "each" or id == "dockwindows" or id == "camerazoom" or id == "whatsnew" or id == "app"), size.name .. ": " .. id .. " and its way back")
	end
	if not size.wide then
		ns.Hub.Open("shape") ns.Hub.Back()
		assert(hub.title:GetText() == "Buttons") ns.Hub.Back()
		assert(hub.title:GetText() == "ForeverGo" and not hub.back:IsShown(), size.name .. ": back to the list")
	end

	local after = world.snapshot(skip)
	for name, line in pairs(before) do assert(after[name] == line, size.name .. " moved " .. name) end
	io.write(("%-9s %.0f x %.0f dp\n"):format(size.name, hub.w, hub.h))
end
for _, size in ipairs(SIZES) do check(size) end
io.write("hubfit_spec ok\n")
