-- Run from the repo root: lua app/src/test/lua/hudmoves_spec.lua
-- Each of the game's frames the player can move in our Edit Mode is where it was put, also after the game placed it anew: on opening, and on a
-- layout update. With everything that places frames loaded together (Hud.lua and Windows.lua).
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
local files = {}
for _, name in ipairs(world.FILES) do files[#files + 1] = name end
for _, name in ipairs({ "Quests", "Upright", "Windows" }) do files[#files + 1] = name end
local SIZES = {
	PlayerFrame = { 232, 100 }, TargetFrame = { 232, 100 }, FocusFrame = { 232, 100 }, BuffFrame = { 378, 92 }, DebuffFrame = { 276, 44 }, ChatFrame1 = { 400, 100 },
	PlayerCastingBarFrame = { 208, 11 }, LootFrame = { 220, 150 }, MainMenuBarVehicleLeaveButton = { 32, 32 }, CharacterFrame = { 338, 424 },
}
-- A frame of the game's has the plain methods beside Edit Mode's own (ns.Raw).
local function made(name, w, h, parent)
	local f = CreateFrame("Frame", name, parent or UIParent)
	for _, method in ipairs({ "SetPoint", "ClearAllPoints", "SetScale" }) do f[method .. "Base"] = f[method] end
	function f:GetNumPoints() return self:GetPoint(1) and 1 or 0 end
	f:SetSize(w, h)
	return f
end
local ns
local function stock(f) f:ClearAllPoints() f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116) end
local leading
GetUIPanel = function(slot) return slot == "left" and leading or nil end
local function frames()
	UIPanelWindows = { LootFrame = { area = "left", pushable = 7 }, CharacterFrame = { area = "left" } }
	for name, size in pairs(SIZES) do
		stock(made(name, size[1], size[2]))
	end
	LootFrame:Hide() CharacterFrame:Hide()
	stock(made("MinimapCluster", 200, 200)) made("Minimap", 200, 200, MinimapCluster):SetPoint("CENTER")
end
local function edit(what, ...)
	ns.EditMode.Enter() ns.EditMode[what](...) ns.EditMode.Save()
	if ns.EditMode.IsOpen() then ns.EditMode.Exit() end
	world.tick(1)
end
local function near(a, b, what) assert(math.abs(a - b) < 1, ("%s: %.1f, want %.1f"):format(what, a, b)) end

local function start() leading = nil ns = world.boot({ files = files, frames = frames, portrait = true, char = { quickSeed = 1, quick = { n = 0, slotless = 1 }, wheelSets = { v = 1, migrated = 1 } } }) world.tick(1) end
-- As the game does it: its own place, shown, and the event.
local function loots(h)
	LootFrame:Hide() world.tick(0.3)
	LootFrame:SetHeight(h) stock(LootFrame) LootFrame:Show() ns.Fire("LOOT_OPENED")
	world.tick(1)
	return world.rect(LootFrame)
end

start()
for _, m in ipairs(ns.HUD_MOVABLE) do
	local frame, id = _G[m.frame], m.id
	if frame and id ~= "blz:loot" then
		local l, t, r, b = ns.Rect(id)
		edit("MoveTo", id, 420, 150)
		l, t, r, b = ns.Rect(id)
		assert(l, id)
		local was = { l, t, r, b }
		-- The XP bar is as wide as the screen.
		near(l, id == "blz:xp" and 0 or 420, id .. " moved, x") near(t, 150, id .. " moved, y")
		if id ~= "blz:xp" then
			frame:Hide() world.tick(0.3) stock(frame) frame:Show() ns.Fire("EDIT_MODE_LAYOUTS_UPDATED") world.tick(1)
			for i, v in ipairs({ ns.Rect(id) }) do near(v, was[i], id .. " after the game placed it again, edge " .. i) end
		end
		edit("Reset", id)
	end
end

-- The loot window: docked or not, a short and a long list, beside another window, in Portrait mode too.
for _, docked in ipairs({ true, false }) do
	local function say(text) return (docked and "docked: " or "not docked: ") .. text end
	start() ns.Set("dockLeft", docked) world.tick(1)
	local W, H = ns.Screen()
	local dl, dt = loots(150)
	LootFrame:Hide() world.tick(0.3)
	local el, et = ns.Rect("blz:loot") near(el, dl, say("Edit Mode's box is where it opens, x")) near(et, dt, say("y"))
	-- Right of the stick. In the middle of the screen too, where a place goes by the middle: a list that is longer still begins where the box did.
	for _, y in ipairs({ H * 0.3, 60 }) do
		edit("MoveTo", "blz:loot", W * 0.45, y)
		for _, h in ipairs({ 92, 150, 210 }) do
			local l, t = loots(h)
			near(l, W * 0.45, say(h .. ", x")) near(t, y, say(h .. ", y"))
			world.tick(3) near(world.rect(LootFrame), W * 0.45, say("it stays"))
		end
	end
	leading = CharacterFrame CharacterFrame:Show() near(loots(150), W * 0.45, say("beside a window")) leading = nil CharacterFrame:Hide()
	-- A corner of the screen: kept by the edge it is nearest, whatever the list's height.
	ns.SetPlace("blz:loot", { point = "TOPRIGHT", x = 20, y = 30 }) local _, t, r = loots(290) near(r, W - ns.Dp(20), say("by the right edge")) near(t, ns.Dp(30), say("its top"))
	-- Off the screen, or under the app's stick: as near as it can be.
	ns.SetPlace("blz:loot", { point = "TOPLEFT", x = 2000, y = 2000 }) local l, t2, r2, b2 = loots(290) assert(l >= 0 and t2 >= 0 and math.abs(r2 - W) < 1 and math.abs(b2 - H) < 1, say("on the screen"))
	local stick = _G.ForeverywhereTouchKeySTICK or CreateFrame("Frame", "ForeverywhereTouchKeySTICK", UIParent) stick:Show()
	local rect = ns.Rect ns.Rect = function(id) if id == "key:STICK" then return 0, H * 0.58, W * 0.38, H end return rect(id) end
	ns.SetPlace("blz:loot", { point = "BOTTOMLEFT", x = 100, y = 40 })
	for _, h in ipairs({ 92, 290 }) do
		local x, y, x2, y2 = loots(h)
		assert(x >= 0 and y >= 0 and x2 <= W + 0.1 and y2 <= H + 0.1 and (x >= W * 0.38 or y2 <= H * 0.58), say("off the stick, " .. h))
		assert(math.abs(x - ns.Dp(100)) < 1 or math.abs(y2 - (H - ns.Dp(40))) < 1, say("moved one way only, " .. h))
	end
	ns.Rect = rect
	-- Portrait mode, and back to the default.
	ns.SetPlace("blz:loot", { point = "TOPLEFT", x = 60, y = 90 })
	local upright = ns.Upright
	ns.Upright = function() return true end near(loots(150), ns.Dp(60), say("upright, x")) near(select(2, world.rect(LootFrame)), ns.Dp(90), say("upright, y")) ns.Upright = upright
	edit("Reset", "blz:loot") near(loots(150), dl, say("the default again"))
end

io.write("hudmoves_spec ok\n")
