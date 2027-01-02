-- Run from the repo root: lua app/src/test/lua/zoomkeeps_spec.lua
-- What a zoom by hand must leave alone: the buff and debuff rows and the rest of the HUD while the camera moves, and the zoom itself at a login,
-- a /reload and a new zone. The client here sends CVAR_UPDATE for every value the action camera writes, as the real one does.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
for _, name in ipairs({ "Quests", "Upright", "Hub", "HubSettings" }) do table.insert(world.FILES, name) end
local clock = dofile("app/src/test/lua/camera_sim.lua").clock(world)
GetCurrentKeyBoardFocus = function() end
Enum = { InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 } }

local cvars, writes, zooms, yards = {}, 0, {}, 8
local ns
function GetCVar(name) return cvars[name] or (name:find("^test_") and "0" or "1") end
function SetCVar(name, value) assert(not name:lower():find("camera"), "the player's own camera value written: " .. name) cvars[name] = tostring(value) end
local function put(name, value)
	cvars[name], writes = value and tostring(value), writes + 1
	if ns then ns.Fire("CVAR_UPDATE", name, value) end
end
C_CVar = { GetCVar = GetCVar, SetTempCVar = put, RemoveTempCVar = put, GetCVarInfo = function(name) return GetCVar(name), "0", false, false, false, false, false end }
function GetCameraZoom() return yards end
function CameraZoomIn(by) zooms[#zooms + 1] = "in " .. by end
function CameraZoomOut(by) zooms[#zooms + 1] = "out " .. by end

-- A row that grows right, as in the owner's layout: the icons stand closer than the box's cells, so their real right edge is known only once the
-- game has laid them out.
local REAL = 0.857
local function auraFrame(name, icons)
	local f = CreateFrame("Frame", name, UIParent)
	-- A frame of the game's has the plain methods beside Edit Mode's own (ns.Raw).
	for _, method in ipairs({ "SetPoint", "ClearAllPoints", "SetScale" }) do f[method .. "Base"] = f[method] end
	function f:GetNumPoints() return self:GetPoint(1) and 1 or 0 end
	f:SetSize(378, 92)
	f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
	f.auraFrames, f.AuraContainer = {}, { addIconsToRight = true, iconStride = 14, iconScale = 0.5, iconPadding = 5 }
	local function spot() return f.points[1] end
	for i = 1, icons do
		f.auraFrames[i] = { buttonInfo = {}, IsShown = function() return true end, GetEffectiveScale = function() return 1 end, GetRight = function()
			local box = ns.HudRects()[name == "BuffFrame" and "buff" or "debuff"]
			return spot()[4] * f:GetScale() + i * box.w / box.limit * REAL
		end }
	end
	return f
end

local db
local function boot(reload)
	if reload then ns.Fire("ADDONS_UNLOADING", false) end
	ns = nil
	clock.reset() clock.loading = true
	ns = world.boot({ db = db, portrait = true, core = { "Line", "Control", "Camera", "CameraZoom", "Options", "Beacon" }, frames = function() auraFrame("BuffFrame", 7) auraFrame("DebuffFrame", 2) end, setup = function(n) n.WindowStrata = function() end end })
	clock.loading = false
	db = ForeverGoDB
end
local function look(seconds, each)
	local since = 0
	clock.run(seconds, 20, function()
		since = since + 0.05
		if since >= 0.249 then since = 0 ns.HudTick() end
		if each then each() end
	end)
end
local function edges()
	local out = {}
	for _, frame in ipairs({ BuffFrame, DebuffFrame }) do out[#out + 1] = ("%s %.2f %.2f"):format(frame.name, frame.points[1][4], frame.auraFrames[#frame.auraFrames]:GetRight()) end
	return table.concat(out, ", ")
end

-- 1. The camera zooms out and in again: the rows stay, at their box's right edge.
boot()
ns.Set("cameraSide", "left") ns.Set("cameraDistance", 150)
look(4)
local still, moves, before = edges(), {}, writes
local rects = ns.HudRects()
for frame, box in pairs({ [BuffFrame] = rects.buff, [DebuffFrame] = rects.debuff }) do assert(box.growRight and math.abs(frame.auraFrames[#frame.auraFrames]:GetRight() - box.r) < 0.5, frame.name .. ": not at its box's edge to begin with") end
local way = -1
look(6, function()
	yards = yards + way
	if yards <= 1 or yards >= 24 then way = -way end
	if edges() ~= still then moves[#moves + 1] = edges() end
end)
assert(writes > before + 20, "the camera wrote nothing: " .. writes - before)
assert(#moves == 0, ("the rows moved in %d of 120 frames of a zoom: %s, not %s"):format(#moves, tostring(moves[1]), still))

-- 2. Whatever else places the HUD again leaves them too, as long as the icons are the same.
for _, event in ipairs({ "FWT_SCREEN", "FWT_CHAT", "PLAYER_SPECIALIZATION_CHANGED" }) do
	ns.Fire(event)
	assert(edges() == still, event .. ": " .. edges() .. ", not " .. still)
end
-- One fewer: another place, flush again after the next look.
table.remove(BuffFrame.auraFrames)
look(1)
assert(math.abs(BuffFrame.auraFrames[6]:GetRight() - ns.HudRects().buff.r) < 0.5, "six icons: " .. edges())

-- 3. The wheel still hears of the one setting it goes by.
local laid = 0
ns.Listen("FWT_LAYOUT", function(id) if id == "key:JUMP" then laid = laid + 1 end end)
ns.Fire("CVAR_UPDATE", "cameraZoomSpeed", "20") assert(laid == 0, "any setting lays the wheel out")
ns.Fire("CVAR_UPDATE", "lockActionBars", "0") assert(laid > 0, "lockActionBars")
world.check()

-- 4. The zoom is the client's to keep: no login, /reload or new zone zooms, with the action camera on and off.
for _, side in ipairs({ "left", "off" }) do
	ns.Set("cameraSide", side)
	for _, distance in ipairs({ 1, 8, 24, 39 }) do
		yards, zooms = distance, {}
		boot(true) look(6)
		boot() look(6)
		ns.Fire("PLAYER_ENTERING_WORLD", false, false) look(6)
		assert(#zooms == 0, ("action camera %s, %d yards: zoomed %s"):format(side, distance, tostring(zooms[1])))
	end
end
print("zoomkeeps_spec: ok")
