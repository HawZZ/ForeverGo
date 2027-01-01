-- Run from the repo root: lua app/src/test/lua/camerazoom_spec.lua
-- The zoom by situation (ForeverGo/CameraZoom.lua) on a client whose camera glides and stops at both ends.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
for _, name in ipairs({ "Quests", "Upright", "Hub", "HubSettings" }) do table.insert(world.FILES, name) end
local SIDE, TALK, FOCUS = "test_cameraOverShoulder", "test_cameraTargetFocusInteractEnable", "test_cameraTargetFocusEnemyEnable"

-- The client ------------------------------------------------------------------------------------------------------------
local at, calls, factor, temp, mounted, taxi, place, due = 15, 0, "1.9", {}, false, false, "none", {}
GetCameraZoom = function() return at end
local function glide(by)
	calls = calls + 1
	at = math.max(0, math.min(tonumber(factor) * 15, at + by))
end
CameraZoomIn, CameraZoomOut = function(by) glide(-by) end, glide
IsMounted, UnitOnTaxi = function() return mounted end, function() return taxi end
IsInInstance = function() return place ~= "none", place end
GetCurrentKeyBoardFocus = function() end
IsTargetLoose = function() return false end
Enum = { InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 } }
GetCVar = function(name) return name == "cameraDistanceMaxZoomFactor" and factor or temp[name] or name:find("amera") and "0" or "1" end
C_CVar = { GetCVar = GetCVar, SetTempCVar = function(name, value) temp[name] = value end, RemoveTempCVar = function(name) temp[name] = nil end, GetCVarInfo = function() end }
-- At once while the addon loads, as in the other specs.
local loading = false
C_Timer.After = function(seconds, fn)
	if loading then return fn() end

	due[#due + 1] = { world.now + seconds, fn }
end
-- Time passes and the timers run in their order.
local function wait(seconds)
	local stop = world.now + seconds
	while true do
		local first
		for i, entry in ipairs(due) do if entry[1] <= stop and (not first or entry[1] < due[first][1]) then first = i end end
		if not first then break end

		local entry = table.remove(due, first)
		world.now = math.max(world.now, entry[1])
		entry[2]()
	end
	world.now = stop
	world.check()
end
local ns
local function boot(keep, pixels)
	if not keep then ForeverGoDB, ForeverGoCharDB, at, mounted, taxi, place, factor = nil, nil, 15, false, false, "none", "1.9" end
	temp, due, calls, loading = {}, {}, 0, true
	world.units.npc = nil
	ns = world.boot({ db = ForeverGoDB, char = ForeverGoCharDB, portrait = true, pixels = pixels, core = { "Line", "Control", "Camera", "CameraZoom", "Options", "Beacon" }, setup = function(n) n.WindowStrata = function() end end })
	loading = false
	wait(5)
end
local function is(yards, what) assert(math.abs(at - yards) < 0.01, ("%s: %.1f yards, not %.1f"):format(what, at, yards)) end
local function fight(on) world.fight(on) end
local function mount(on) mounted = on ns.Fire("PLAYER_MOUNT_DISPLAY_CHANGED") end
local function enter(kind) place = kind ns.Fire("PLAYER_ENTERING_WORLD") end

-- 1. Off, as it comes: no zoom, whatever happens.
boot()
fight(true) wait(2) fight(false) wait(9) mount(true) wait(2) mount(false) enter("party") wait(3) enter("none") wait(3)
ns.Fire("GOSSIP_SHOW") wait(1) ns.Fire("GOSSIP_CLOSED") wait(2)
assert(calls == 0 and ns.char.cameraZoom == nil and next(temp) == nil, "off")

-- 2. A fight: one zoom in, one back after it, and none for a short break between two enemies.
boot()
ns.Set("cameraFight", "near")
fight(true) is(8, "near") assert(calls == 1)
wait(6) fight(false) wait(2) is(8, "a moment after it")
fight(true) wait(6) is(8, "the next enemy") assert(calls == 1, "no flapping")
fight(false) wait(6) is(15, "back") assert(calls == 2 and ns.char.cameraZoom == nil, "and nothing left over")
-- The three distances; never farther than the game's own limit.
for id, yards in pairs({ near = 8, middle = 16, far = 28 }) do
	ns.Set("cameraFight", id)
	at = 12 fight(true) is(yards, id) fight(false) wait(6) is(12, id .. ", back")
end
ns.Set("cameraFight", "far") factor = "1" fight(true) is(15, "as far as it goes") fight(false) wait(6) factor = "1.9" is(12, "back from there")
-- Changed on the page during it.
fight(true) wait(2) ns.Set("cameraFight", "near") is(8, "the new one at once") wait(2)
ns.Set("cameraFight", "off") is(12, "off: back") fight(false) wait(6) is(12, "and it stays")

-- 3. The player's own zoom wins until the situation is over, and nothing goes back after it.
boot()
ns.Set("cameraFight", "near")
fight(true) wait(3) at = 20
fight(false) wait(6) is(20, "the player's")
fight(true) is(8, "the next fight") wait(3) fight(false) wait(6) is(20, "back to it")
-- In a dungeon: the pinch in the fight holds for the dungeon too, and the next fight is its own.
ns.Set("cameraDungeon", "far")
enter("party") wait(3) is(28, "a dungeon")
fight(true) is(8, "a fight in it") wait(3) at = 11
fight(false) wait(6) is(11, "not back to the dungeon's")
fight(true) is(8, "the next fight") wait(3) fight(false) wait(6) is(11, "back to the player's")
enter("none") wait(3) is(11, "out of the dungeon")
enter("party") wait(3) is(28, "in again") enter("none") wait(3) is(11, "and out")

-- 4. Fights before mounts before dungeons, and one way back for all of them. No zoom before the last one has arrived.
boot()
ns.Set("cameraFight", "near") ns.Set("cameraMount", "far") ns.Set("cameraDungeon", "middle")
enter("raid") wait(3) is(16, "a raid") mount(true) is(28, "mounted") wait(2)
fight(true) is(8, "a fight") mount(false) wait(3) fight(false) wait(6) is(16, "the raid again") enter("none") wait(3) is(15, "where it all began")
mount(true) is(28, "mounted") mount(false) is(28, "still gliding") wait(2) is(15, "then back")
taxi = true mount(true) wait(2) is(15, "not on a flight path") taxi = false
enter("pvp") wait(3) mount(false) wait(2) is(15, "a battleground is no dungeon")

-- 5. Never under the finger: it waits for the end of the drag.
boot()
ns.Set("cameraFight", "near")
local function press(button) world.down = true ns.Fire("GLOBAL_MOUSE_DOWN", button) end
local function lift(button) world.down = false ns.Fire("GLOBAL_MOUSE_UP", button) end
press("LeftButton") wait(0.2) fight(true) wait(3) is(15, "dragging") lift("LeftButton") is(8, "after it")
press("RightButton") wait(0.2) fight(false) wait(6) is(8, "dragging") lift("RightButton") is(15, "after it")
-- What the client sends for the stick is no drag: it zooms during a run.
wait(2) ns.Fire("PLAYER_STARTED_LOOKING") fight(true) is(8, "running") ns.Fire("PLAYER_STOPPED_LOOKING") fight(false) wait(6) is(15, "and back")
press("LeftButton") wait(0.04) lift("LeftButton") press("LeftButton") wait(0.04) lift("LeftButton") wait(0.05) fight(true) is(8, "taps are none") fight(false) wait(6)

-- 6. The client keeps the distance over a logout: the way back is kept as well.
boot()
ns.Set("cameraMount", "far")
mount(true) wait(2) is(28, "mounted")
boot(true) is(28, "still mounted after the login") assert(calls == 0) mount(false) is(15, "back")
mount(true) wait(2) mounted = false boot(true) is(15, "off the mount by the login")
ns.SetSessionOff(true) mount(true) wait(2) is(15, "/ftui off") ns.SetSessionOff(false) is(28, "/ftui on")
mounted = false world.addons = { DynamicCam = true } boot(true) mount(true) wait(2) assert(calls == 0, "never beside DynamicCam") world.addons = nil

-- 7. Talking: close, the view towards them, and back after it. Once for all pages of a conversation.
local function window(right)
	QuestFrame = { IsShown = function() return true end, GetRight = function() return right * UIParent:GetWidth() end, GetEffectiveScale = function() return UIParent:GetEffectiveScale() end }
end
boot()
ns.Set("cameraTalk", true) ns.Set("cameraSide", "left") ns.Set("cameraFocus", "gentle") ns.Set("cameraSoft", "gentle")
window(0.4)
world.units.target = { enemy = true } ns.Fire("PLAYER_TARGET_CHANGED")
ns.Fire("QUEST_DETAIL") wait(1) is(15, "nobody there: a shared quest")
world.units.npc = {}
ns.Fire("GOSSIP_SHOW") is(15, "the window finds its place") wait(1)
is(6, "close") assert(temp[TALK] == "1" and temp[FOCUS] == "0" and tonumber(temp[SIDE]) == 0, "towards them, and the character out from under the window")
ns.Fire("GOSSIP_CLOSED") ns.Fire("QUEST_DETAIL") wait(2) is(6, "the next page") assert(calls == 1)
ns.Fire("QUEST_FINISHED") wait(2) is(15, "after it") assert(temp[TALK] == nil and temp[FOCUS] == "1" and temp[SIDE] == "1.20", "all as before")
ns.Set("cameraSide", "right") ns.Fire("MERCHANT_SHOW") wait(1) assert(temp[SIDE] == "-1.20", "on the right it is clear of the window") is(6, "a merchant")
ns.Fire("PLAYER_REGEN_DISABLED") wait(2) is(15, "attacked") assert(temp[TALK] == nil)
ns.Fire("PLAYER_REGEN_ENABLED") wait(5)
window(0.5) ns.Fire("QUEST_DETAIL") wait(1) is(15, "not when the window would cover the character") window(0.4)
ns.Fire("QUEST_DETAIL") wait(1) is(6, "close") ns.Set("cameraTalk", false) wait(2) is(15, "switched off during it")
ns.Set("cameraTalk", true) ns.Fire("QUEST_FINISHED") wait(2)
boot(true, { 1440, 3120 }) world.units.npc = {} assert(ns.Upright()) ns.Fire("QUEST_DETAIL") wait(2) is(15, "Portrait mode: never") ns.Fire("QUEST_FINISHED")
ns.Set("cameraFight", "far") fight(true) is(28, "but the other ones") fight(false) wait(6) is(15, "and back")

io.write("camerazoom_spec ok\n")
