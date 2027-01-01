-- Run from the repo root: lua app/src/test/lua/camera_spec.lua
-- The action camera (ForeverGo/Camera.lua) on a client that has the player's own settings, a temporary value over each, its gamepad code and
-- its window about experimental settings. And its rows on the hub's Camera page.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
for _, name in ipairs({ "Quests", "Upright", "Hub", "HubSettings" }) do table.insert(world.FILES, name) end

local clock = dofile("app/src/test/lua/camera_sim.lua").clock(world)
local SIDE, TILT, FOCUS = "test_cameraOverShoulder", "test_cameraDynamicPitch", "test_cameraTargetFocusEnemyEnable"
local YAW, PITCH = "test_cameraTargetFocusEnemyStrengthYaw", "test_cameraTargetFocusEnemyStrengthPitch"
local CENTRED, CALM = "CameraKeepCharacterCentered", "CameraReduceUnexpectedMovement"
local CAMERA = { SIDE, TILT, FOCUS, CENTRED, CALM, YAW, PITCH }
-- The rest, by name: what they are while nothing of ours is there.
local PAD, TALK, FAR = "test_cameraDynamicPitchBaseFovPad", "test_cameraTargetFocusInteractEnable", "cameraDistanceMaxZoomFactor"
local HEAD, STANDING, MOVING, RANGE = "test_cameraHeadMovementStrength", "test_cameraHeadMovementStandingStrength", "test_cameraHeadMovementMovingStrength", "test_cameraHeadMovementRangeScale"
local REST = { [PAD] = "0.4", test_cameraDynamicPitchSmartPivotCutoffDist = "10", [TALK] = "0", [FAR] = "1.9", [HEAD] = "0", [STANDING] = "0.3", [MOVING] = "0.5", [RANGE] = "5", CameraFollowOnStick = "0", GamepadCameraFollowOnStick = "1" }
local EVENT = "EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED"

-- The client ------------------------------------------------------------------------------------------------------------
local own, temp, touched, secure, windows = {}, {}, {}, {}, 0
local game = { heard = true }
function game:UnregisterEvent(event) assert(event == EVENT) self.heard = false end
function game:RegisterEvent(event) assert(event == EVENT) self.heard = true end
function GetFramesRegisteredForEvent(event) if event == EVENT and game.heard then return game end end
local function isCamera(name)
	if REST[name] then return true end
	for _, key in ipairs(CAMERA) do if key == name then return true end end
end
local function changed(name)
	if not isCamera(name) then return end
	touched[#touched + 1] = name
	assert(not (world.combat and secure[name]), "blocked in a fight: " .. name)
	if name:find("^test_") and game.heard then windows = windows + 1 end
end
GetCurrentKeyBoardFocus = function() end
Enum = { InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 } }
function GetCVar(name)
	local value = temp[name]
	if value == nil then value = own[name] end
	if isCamera(name) or name == "SoftTargetForce" then return value end
	return value or "1"
end
-- Blizzard_Gamepad/Core.lua, SetupCVarsForInputMode, at a change of the style; after our own listener.
local function restyle(pad)
	world.ns.Fire("INPUT_DEVICE_INTERFACE_TRANSITION", pad and 1 or 0)
	temp[CENTRED], temp[CALM] = pad and "1" or nil, pad and "0" or nil
	clock.tick(0.001)
end
function SetCVar(name, value)
	assert(not isCamera(name), "the player's own value written: " .. name)
	local was = own[name]
	own[name] = tostring(value)
	if name == "InputDeviceInterfaceStyle" and was ~= own[name] then restyle(own[name] == "1") end
end
C_CVar = {
	GetCVar = GetCVar, SetTempCVar = function(name, value) temp[name] = tostring(value) changed(name) end, RemoveTempCVar = function(name) temp[name] = nil changed(name) end,
	GetCVarInfo = function(name) return GetCVar(name), "0", false, false, false, secure[name] == true, false end,
}
local db, ns, picked
-- loads: a /reload keeps the temporary values, a new start of the game has none.
local function boot(spec)
	spec = spec or {}
	if not spec.reload then temp = {} elseif ns then ns.Fire("ADDONS_UNLOADING", false) end
	clock.reset() clock.loading = true
	ns = world.boot({ db = db, portrait = true, pixels = spec.pixels, core = { "Line", "Control", "Camera", "Options", "Beacon" }, setup = function(n) n.WindowStrata = function() end end })
	clock.loading = false
	db = ForeverGoDB
	world.units.target = picked
	ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") ns.Fire("GLOBAL_MOUSE_UP", "LeftButton")
	ns.Fire("PLAYER_TARGET_CHANGED")
end
local function fresh(mine)
	own = { [SIDE] = "0", [TILT] = "0", [FOCUS] = "0", [CENTRED] = "1", [CALM] = "0", [YAW] = "0.5", [PITCH] = "0.4", InputDeviceInterfaceStyle = "0" }
	for name, value in pairs(REST) do own[name] = value end
	for name, value in pairs(mine or {}) do own[name] = value end
	db, touched, windows, secure, world.addons, game.heard = nil, {}, 0, {}, nil, true
	boot()
end
-- Until everything has arrived, the longest wait after a drag included.
local function settle() clock.run(4.5) assert(#clock.movers() == 0, "still moving") end
-- While a row for the turn is in use its strength is ours: 0 at rest, the row's when it is on, and up and down is never the turn's. Else
-- it is the player's own.
local function is(want, what)
	settle()
	local ours = ns.Camera.Allowed() and ns.SessionKind() == "touch" and ns.Get("cameraSide") ~= "off" and ns.Camera.Turns()
	want = { want[1], want[2], want[3], want[4], want[5], want[6] or ours and (want[3] == 1 and 0.2 or 0) or 0.5, want[7] or ours and 0 or 0.4 }
	for i, name in ipairs(CAMERA) do
		assert(GetCVar(name) == nil and want[i] == nil or tonumber(GetCVar(name)) == want[i], ("%s: %s is %s, not %s"):format(what, name, tostring(GetCVar(name)), tostring(want[i])))
	end
	world.check()
end
local function noneHeld(what) settle() for _, name in ipairs(CAMERA) do assert(temp[name] == nil, what .. ": " .. name .. " still has a value of ours") end for name in pairs(REST) do assert(temp[name] == nil, what .. ": " .. name) end end
local function rest(want, what) settle() for name, value in pairs(REST) do assert(tonumber(GetCVar(name)) == tonumber(want[name] or value), what .. ": " .. name .. " is " .. GetCVar(name)) end end

-- The target: a player's tap, or none. A soft enemy is a unit of its own.
local loose = false
function IsTargetLoose() return loose end
local function target(unit)
	picked = unit
	world.units.target = unit
	ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") ns.Fire("GLOBAL_MOUSE_UP", "LeftButton")
	ns.Fire("PLAYER_TARGET_CHANGED")
end
local MOB, FRIEND = { enemy = true }, { enemy = false }
-- A finger on the world for longer than a tap, and up again with the rest after it over.
local function drag(button)
	world.down = true
	ns.Fire("GLOBAL_MOUSE_DOWN", button)
	clock.run(0.3)
end
local function lift(button)
	world.down = false
	ns.Fire("GLOBAL_MOUSE_UP", button)
	settle()
end

-- 1. Off, as it comes: nothing is set, whatever happens.
fresh()
assert(ns.Get("cameraSide") == "off" and ns.Get("cameraDistance") == 100 and ns.Get("cameraTilt") == "light" and ns.Get("cameraIndoors") == true and ns.Get("cameraFar") == false and ns.Get("cameraHead") == "off" and ns.Get("cameraFocus") == "off" and ns.Get("cameraSoft") == "off" and ns.Get("cameraCast") == "off", "the defaults")
ns.Set("cameraDistance", 200) ns.Set("cameraFocus", "lock")
target({ enemy = true }) target(nil)
drag("LeftButton") lift("LeftButton")
ns.Fire("PLAYER_ENTERING_WORLD") ns.Fire("FWT_SCREEN")
world.fight(true) world.fight(false)
ns.Fire("ADDONS_UNLOADING", false)
assert(#touched == 0, "off touched " .. table.concat(touched, ", "))

-- 2. On and off: at once, and the player's own values are back, also unusual ones.
target(MOB)
local mine = { [SIDE] = "0.5", [TILT] = "0", [FOCUS] = "0", [CENTRED] = "0", [CALM] = "1" }
fresh(mine)
ns.Set("cameraSide", "right")
is({ -1.2, 1, 0, 0, 0 }, "right: the camera goes left")
ns.Set("cameraSide", "left")
is({ 1.2, 1, 0, 0, 0 }, "left")
ns.Set("cameraDistance", 150)
is({ 1.8, 1, 0, 0, 0 }, "150%")
ns.Set("cameraTilt", "off")
is({ 1.8, 0, 0, 0, 0 }, "no tilt")
ns.Set("cameraFocus", "gentle")
is({ 1.8, 0, 1, 0, 0 }, "the target")
ns.Set("cameraSide", "off")
is({ 0.5, 0, 0, 0, 1 }, "off again")
noneHeld("off")

-- 3. The game closed, crashed or reloaded while it is on. Without the addon at the next load nothing of ours is there.
ns.Set("cameraSide", "right")
for name, value in pairs(mine) do assert(own[name] == value, "saved as it was: " .. name) end
ns.Fire("ADDONS_UNLOADING", false)
noneHeld("a reload")
boot({ reload = true })
is({ -1.8, 0, 1, 0, 0 }, "on again after it")
temp = {}
is({ 0.5, 0, 0, 0, 1, 0.5, 0.4 }, "a crash")
boot()
is({ -1.8, 0, 1, 0, 0 }, "on again after it")
-- A loading screen, and the app's masters.
ns.Fire("PLAYER_ENTERING_WORLD")
is({ -1.8, 0, 1, 0, 0 }, "a loading screen")
ns.SetSessionOff(true)
is({ 0.5, 0, 0, 1, 0 }, "/ftui off: the gamepad style's own two")
ns.SetSessionOff(false)
is({ -1.8, 0, 1, 0, 0 }, "/ftui on")

-- 4. DynamicCam: never beside it, also when it loads later.
fresh()
ns.Set("cameraSide", "right")
world.addons = { DynamicCam = true }
ns.Fire("ADDON_LOADED", "DynamicCam")
noneHeld("DynamicCam loads")
settle() touched = {}
boot()
ns.Set("cameraSide", "left") ns.Set("cameraDistance", 200)
drag("RightButton") lift("RightButton")
assert(#touched == 0, "nothing is set beside it")

-- 5. Portrait mode: in the middle while the screen is upright, in a fight too.
fresh({ [SIDE] = "0.5" })
ns.Set("cameraSide", "right")
world.fight(true)
world.resize(1440, 3120)
assert(ns.Upright())
is({ 0, 1, 0, 0, 0 }, "upright")
world.resize(3120, 1440)
is({ -1.2, 1, 0, 0, 0 }, "flat again")
world.fight(false)
fresh()
ns.Set("cameraSide", "right")
boot({ pixels = { 1440, 3120 } })
is({ 0, 1, 0, 0, 0 }, "loaded upright")

-- 6. A fight: what the client allows is set in it, what it calls secure after it, and nothing is blocked.
fresh()
ns.Set("cameraFocus", "gentle")
world.fight(true)
secure = { [CENTRED] = true }
ns.Set("cameraSide", "right")
is({ -1.2, 1, 1, 1, 0 }, "in the fight")
world.fight(false)
is({ -1.2, 1, 1, 0, 0 }, "after it")
world.fight(true)
ns.Set("cameraSide", "off")
is({ 0, 0, 0, 0, 0 }, "off in the fight")
world.fight(false)
is({ 0, 0, 0, 1, 0 }, "after it")
noneHeld("after it")

-- 7. Touch and controller: the client's gamepad code takes the layer at each change.
fresh({ [CALM] = "1" })
ns.Set("cameraSide", "right") ns.Set("cameraFocus", "gentle")
is({ -1.2, 1, 1, 0, 0 }, "touch")
ns.SetSession(false, "pad")
is({ -1.2, 1, 0, 0, 0 }, "controller: still to the side, no turn towards the target")
ns.Set("cameraSide", "off")
settle() assert(temp[CENTRED] == "1" and temp[CALM] == "0" and temp[SIDE] == nil and temp[FOCUS] == nil, "the gamepad's own values are back")
ns.Set("cameraSide", "right")
ns.SetSession(true, "touch")
is({ -1.2, 1, 1, 0, 0 }, "touch again")
ns.Set("cameraSide", "off")
is({ 0, 0, 0, 1, 1 }, "off")
noneHeld("off")
-- The style changed by the game or the player, without our mode changing.
fresh()
ns.Set("cameraSide", "right")
SetCVar("InputDeviceInterfaceStyle", "1")
is({ -1.2, 1, 0, 0, 0 }, "gamepad style alone")
SetCVar("InputDeviceInterfaceStyle", "0")
is({ -1.2, 1, 0, 0, 0 }, "and back")
ns.Set("cameraSide", "off")
noneHeld("off")
-- Off with a controller: the gamepad's values are its own business.
settle() touched = {}
ns.SetSession(false, "pad")
assert(#touched == 0 and temp[CENTRED] == "1", "off: left alone")

-- 8. The turn towards the target lets go for a drag with either button, and a loading screen in between leaves nothing stuck.
fresh()
ns.Set("cameraSide", "right")
ns.Set("cameraFocus", "gentle")
world.fight(true)
for _, button in ipairs({ "LeftButton", "RightButton" }) do
	drag(button)
	is({ -1.2, 1, 0, 0, 0 }, button)
	lift(button)
	is({ -1.2, 1, 1, 0, 0 }, button .. " ends")
end
drag("LeftButton")
ns.Fire("PLAYER_ENTERING_WORLD")
is({ -1.2, 1, 1, 0, 0 }, "a loading screen")
lift("LeftButton")
world.fight(false)
ns.Set("cameraFocus", "off")
settle() touched = {}
drag("LeftButton") lift("LeftButton")
assert(#touched == 0, "no turn towards the target: a drag sets nothing")

-- 9. The game's window: not for our changes, also not in the middle of an ease, still for another addon's after it.
fresh()
settle() windows = 0
ns.Set("cameraSide", "right")
clock.run(0.1) assert(#clock.movers() == 1 and not game.heard, "held back around our change")
ns.Set("cameraSide", "left")
for _, side in ipairs({ "right", "left", "right", "left" }) do clock.run(0.25) assert(not game.heard and #clock.movers() == 1, "as long as it moves") ns.Set("cameraSide", side) end
settle()
assert(windows == 0 and game.heard, "the game listens again")
C_CVar.SetTempCVar(SIDE, "3")
assert(windows == 1, "another addon's change shows it")
-- An error in the middle, and a logout: it never stays deaf, and nothing of ours goes on.
ns.Set("cameraSide", "right") clock.run(0.1)
local size = GetPhysicalScreenSize
GetPhysicalScreenSize = function() error("broken") end
assert(not pcall(clock.run, 3), "the error is not hidden")
GetPhysicalScreenSize = size
clock.run(1) assert(game.heard and #clock.movers() == 0 and temp[SIDE] == nil, "after an error")
ns.Set("cameraSide", "left") clock.run(0.1) ns.Fire("ADDONS_UNLOADING", false)
assert(temp[SIDE] == nil and #clock.movers() == 0, "a logout: all at once") clock.run(1) assert(game.heard)
ns.Fire("PLAYER_ENTERING_WORLD")
-- A client without this function: the camera works, the window shows.
local frames = GetFramesRegisteredForEvent
GetFramesRegisteredForEvent = nil
ns.Set("cameraSide", "right")
is({ -1.2, 1, 0, 0, 0 }, "without it")
GetFramesRegisteredForEvent = frames

-- 10. Two rows: the player's own enemy goes by the first, a soft one by the second, and the first comes before.
local OFF, GENTLE, LOCK = { -1.2, 1, 0, 0, 0 }, { -1.2, 1, 1, 0, 0 }, { -1.2, 1, 1, 0, 0, 0.3, 0 }
local function soft(unit, want, what)
	world.units.softenemy = unit
	ns.Fire("PLAYER_SOFT_ENEMY_CHANGED")
	is(want, what)
end
local WANT = { off = OFF, gentle = GENTLE, lock = LOCK }
for real, one in pairs(WANT) do for other, two in pairs(WANT) do
	local name = real .. " and " .. other .. ": "
	fresh()
	target(nil) world.units.softenemy = nil
	ns.Set("cameraSide", "right") ns.Set("cameraFocus", real) ns.Set("cameraSoft", other)
	is(OFF, name .. "nobody")
	soft(MOB, two, name .. "a soft enemy")
	soft(FRIEND, OFF, name .. "a friend") soft({ enemy = true, dead = true }, OFF, name .. "a dead one")
	soft(MOB, two, name .. "a soft enemy again")
	local dying = { enemy = true }
	soft(dying, two, name .. "one more") dying.dead = true ns.Fire("UNIT_FLAGS", "softenemy") is(OFF, name .. "which dies")
	soft(MOB, two, name .. "and the next")
	target(MOB) is(one, name .. "a real one")
	soft({ enemy = true }, one, name .. "another soft one beside it")
	target(FRIEND) is(two, name .. "a friend picked, the soft enemy is still there")
	soft(nil, OFF, name .. "which goes")
	FRIEND.enemy = true ns.Fire("UNIT_FACTION", "target") is(one, name .. "a friend who turns on the player") FRIEND.enemy = false
	target(nil) is(OFF, name .. "dropped")
	-- The client's SoftTargetForce makes the soft one the target, a loose one.
	own.SoftTargetForce, loose = "1", true
	target(MOB) is(two, name .. "forced")
	loose = false target(MOB) is(one, name .. "forced, but the player's own pick")
	own.SoftTargetForce, loose = nil, true
	target(MOB) is(one, name .. "without the force every target counts")
	loose = false
end end
world.units.softenemy = nil

-- 11. Lock on: at full strength for a real enemy, in a fight, until it is gone, dead or dropped. The player's strengths are back after it.
fresh()
target(nil)
ns.Set("cameraSide", "right") ns.Set("cameraFocus", "lock")
is(OFF, "nothing to lock on")
world.fight(true)
target(MOB) is(LOCK, "locked on")
drag("LeftButton") is({ -1.2, 1, 0, 0, 0 }, "a drag") lift("LeftButton") is(LOCK, "after it")
world.units.target = { enemy = true, dead = true }
ns.Fire("UNIT_FLAGS", "nameplate1") is(LOCK, "another unit's news")
ns.Fire("UNIT_FLAGS", "target") is(OFF, "dead")
target(MOB) world.units.target = { enemy = true, dead = true } ns.Fire("PLAYER_TARGET_DIED") is(OFF, "dead, by the other event")
target(MOB) is(LOCK, "the next one")
world.resize(1440, 3120) is({ 0, 1, 1, 0, 0, 0.3 }, "upright too") world.resize(3120, 1440)
target(nil) is(OFF, "dropped")
target(MOB) ns.Set("cameraFocus", "gentle") is(GENTLE, "gently")
ns.Set("cameraFocus", "lock") world.fight(false)
ns.SetSession(false, "pad") is(OFF, "not with a controller")
ns.SetSession(true, "touch") is(LOCK, "touch again")
ns.Fire("ADDONS_UNLOADING", false) noneHeld("a reload")
ns.Camera.Sync() noneHeld("and nothing comes back before the load")
ns.Fire("PLAYER_ENTERING_WORLD") is(LOCK, "on again")
ns.Set("cameraSide", "off") is({ 0, 0, 0, 1, 0 }, "off") noneHeld("off")

-- 12. Dev 285's switch keeps what the player chose.
for was, now in pairs({ [true] = "gentle", [false] = "off" }) do
	fresh()
	ForeverGoDB.settings.values.cameraSide, ForeverGoDB.settings.values.cameraFocus = "left", was
	db = ForeverGoDB
	boot()
	assert(ns.Get("cameraFocus") == now and ns.Get("cameraSide") == "left", "the switch was " .. tostring(was))
end
-- Dev 287's tick for leaving soft targets out is a row of its own.
for _, case in ipairs({ { true, "lock", "off" }, { nil, "lock", "off" }, { false, "lock", "gentle" }, { false, "gentle", "gentle" }, { false, "off", "off" }, { false, nil, "off" } }) do
	fresh()
	local values = ForeverGoDB.settings.values
	values.cameraRealOnly, values.cameraFocus, values.cameraSoft = case[1], case[2], nil
	db = ForeverGoDB
	boot()
	assert(ns.Get("cameraSoft") == case[3] and ns.Get("cameraFocus") == (case[2] or "off") and ForeverGoDB.settings.values.cameraRealOnly == nil, tostring(case[1]) .. " with " .. tostring(case[2]))
	ns.Set("cameraSoft", "lock") boot() assert(ns.Get("cameraSoft") == "lock", "and stays as chosen")
end

-- 13. The rows: dimmed while it is off, all of them beside DynamicCam, which says why.
local function row(text)
	for i = #world.frames, 1, -1 do
		local f = world.frames[i]
		if rawget(f, "refresh") and f:IsVisible() and f.label and f.label:GetText() == text then return f end
	end
end
local T
target(MOB)
local function drags() return row(T.drag) end
local function rows() return row(T.action), row(T.distance), row(T.tilt), row(T.focus), row(T.soft), row(T.cast) end
fresh()
T = ns.Camera.T
ns.Hub.Open("game")
assert(not row(T.action) and row("Auto loot"), "no longer on the Game page")
ns.Hub.Open("camera")
local action, distance, tilt, focus, soft, cast = rows()
assert(focus.y < cast.y and cast.y < soft.y and not cast.buttons[2]:IsEnabled() and cast.buttons[1].lit, "between the two")
assert(action.y < distance.y and distance.y < tilt.y and tilt.y < focus.y and focus.y < soft.y, "in order")
assert(action.buttons[1].lit and not distance.plus:IsEnabled() and not tilt.buttons[2]:IsEnabled() and not focus.buttons[3]:IsEnabled() and not soft.buttons[3]:IsEnabled() and not row(T.indoors):IsEnabled(), "off: dimmed")
assert(not drags().buttons[1]:IsEnabled() and drags().buttons[1].lit and drags().y > soft.y and drags().y < row(T.indoors).y, "what a drag does, below the turns")
assert(tilt.buttons[2].lit and focus.buttons[1].lit and soft.buttons[1].lit and distance.value:GetText() == "100%")
world.click(action.buttons[3])
is({ -1.2, 1, 0, 0, 0 }, "a tap on Right")
assert(action.buttons[3].lit and distance.plus:IsEnabled() and tilt.buttons[2]:IsEnabled() and row(T.indoors):IsEnabled() and focus.buttons[3]:IsEnabled() and soft.buttons[3]:IsEnabled(), "on: all of them")
assert(not drags().buttons[2]:IsEnabled(), "no turn, nothing a drag could do to it")
world.click(distance.plus)
is({ -1.5, 1, 0, 0, 0 }, "one step")
assert(distance.value:GetText() == "125%")
world.click(tilt.buttons[1]) world.click(focus.buttons[2])
is({ -1.5, 0, 1, 0, 0 }, "no tilt, a gentle turn")
world.click(focus.buttons[3])
is({ -1.5, 0, 1, 0, 0, 0.3 }, "Strong")
world.click(soft.buttons[2])
world.click(drags().buttons[2]) assert(ns.Get("cameraDrag") == "nudge" and drags().buttons[2].lit) assert(not drags().buttons[3], "two choices")
world.click(focus.buttons[1]) assert(drags().buttons[2]:IsEnabled(), "the other turn is enough")
world.click(soft.buttons[1]) settle() assert(not drags().buttons[2]:IsEnabled()) world.click(cast.buttons[3]) settle() assert(ns.Get("cameraCast") == "lock" and drags().buttons[2]:IsEnabled(), "or the third") world.click(cast.buttons[1]) world.click(soft.buttons[2]) world.click(focus.buttons[3])
world.click(drags().buttons[1])
assert(ns.Get("cameraSoft") == "gentle")
world.addons = { DynamicCam = true }
boot()
ns.Hub.Open("camera")
action, distance, tilt, focus, soft = rows()
assert(not action.buttons[1]:IsEnabled() and not action.buttons[3]:IsEnabled() and action.desc:GetText() == "", "DynamicCam: off")
local title
for _, f in ipairs(world.frames) do if f.kind == "section" and f:IsVisible() and not title then title = f end end
assert(title.note:GetText() == "DynamicCam controls the camera", "said once, beside the title")
assert(not distance.plus:IsEnabled() and not tilt.buttons[2]:IsEnabled() and not focus.buttons[3]:IsEnabled() and not soft.buttons[3]:IsEnabled() and distance.desc:GetText() == "", "and dimmed")

for _, text in ipairs({ T.setup, T.further, T.talk, T.strength }) do
	local r = row(text)
	assert(not (r.buttons and r.buttons[1] or r):IsEnabled(), "DynamicCam: " .. text)
end
ns.Hub.Open("camerazoom")
assert(not row(T.fight).buttons[2]:IsEnabled(), "DynamicCam: the page below too")
world.addons = { ControllerForever = true }
boot()
assert(ns.Camera.Other() == "ControllerForever controls the camera" and temp[SIDE] == nil, "the other one that writes these")
world.addons = nil

-- 14. Indoors, after a second there: to the middle, and no strong tilt. The turn stays. Out again at once. Nothing is asked while the camera is off.
local indoors, INSIDE = false, { 0, 1, 1, 0, 0, 0.3, 0 }
local function walk(into) indoors = into ns.Fire("ZONE_CHANGED_INDOORS") end
fresh()
target(MOB)
IsIndoors = function() assert(ns.Get("cameraSide") ~= "off", "asked while off") return indoors end
ns.Fire("ZONE_CHANGED_INDOORS")
ns.Set("cameraSide", "right") ns.Set("cameraFocus", "lock")
is(LOCK, "outside") ns.Set("cameraTilt", "strong") rest({ [PAD] = 0.7, GamepadCameraFollowOnStick = 0 }, "a strong tilt, and no second follower")
walk(true) clock.run(0.9) assert(temp[SIDE] == "-1.20" and #clock.movers() == 0, "not yet")
ns.Fire("SPELL_UPDATE_USABLE") clock.run(0.3) assert(#clock.movers() == 1 and temp[TILT] == "1", "on its way")
is(INSIDE, "inside") rest({ GamepadCameraFollowOnStick = 0 }, "a light tilt")
settle() touched = {}
ns.Fire("SPELL_UPDATE_USABLE") clock.run(3)
assert(#touched == 0, "nothing while nothing changes")
walk(false) is(LOCK, "outside")
settle() touched = {}
for _ = 1, 10 do walk(true) clock.run(0.4) walk(false) clock.run(0.2) end
assert(#touched == 0, "a doorway")
-- In for a moment, and no event on the way out.
walk(true) indoors = false clock.run(3) assert(#touched == 0, "asked again after the second")
indoors = true
boot({ reload = true })
assert(tonumber(GetCVar(SIDE)) == 0 and tonumber(GetCVar(PAD)) == 0.4, "loaded inside: at once") target(MOB)
is(INSIDE, "loaded inside")
ns.Set("cameraIndoors", false)
is(LOCK, "the option off")
ns.Set("cameraIndoors", true)
is(INSIDE, "and on")
indoors = false
ns.Fire("NEW_WMO_CHUNK")
is(LOCK, "outside")
IsIndoors = function() return false end
target(nil) ns.Set("cameraFocus", "off") ns.Set("cameraTilt", "light")

-- In the saddle there is no offset, and close up none either; both ease, as the zoom by hand is only looked at now and then.
local mounted, yards = false, 15
IsMounted, GetCameraZoom = function() return mounted end, function() return yards end
mounted = true ns.Fire("PLAYER_MOUNT_DISPLAY_CHANGED") is({ 0, 1, 0, 0, 0 }, "mounted")
mounted = false ns.Fire("PLAYER_MOUNT_DISPLAY_CHANGED") is({ -1.2, 1, 0, 0, 0 }, "and off")
yards = 3.5 is({ -0.6, 1, 0, 0, 0 }, "half way in") yards = 1 is({ 0, 1, 0, 0, 0 }, "close up") yards = 5 is({ -1.2, 1, 0, 0, 0 }, "and out") rest({ [PAD] = 0.25 }, "no tilt there") yards = 7.5 settle() assert(math.abs(GetCVar(PAD) - 0.325) < 0.006, "half of it") ns.Set("cameraTilt", "off") is({ -1.2, 0, 0, 0, 0 }, "no tilt") ns.Set("cameraTilt", "light")
GetCameraZoom = nil

-- 15. Tilt, head movement and the farther zoom; the last two without the action camera too.
ns.Set("cameraTilt", "strong") rest({ [PAD] = 0.7 }, "a strong tilt")
ns.Set("cameraTilt", "light") rest({}, "a light one is the player's own")
fresh()
ns.Set("cameraHead", "light")
is({ 0, 0, 0, 0, 0 }, "no offset with it") rest({ [HEAD] = 1, [STANDING] = 0.3, [MOVING] = 0.3, [RANGE] = 60 }, "light")
ns.Set("cameraHead", "strong") rest({ [HEAD] = 1, [STANDING] = 0.8, [MOVING] = 0.8, [RANGE] = 60 }, "strong")
ns.Set("cameraHead", "off") is({ 0, 0, 0, 1, 0 }, "off") noneHeld("the head")
ns.Set("cameraFar", true) rest({ [FAR] = 2.6 }, "farther")
ns.Set("cameraHead", "light") rest({ [FAR] = 2.6, [HEAD] = 1, [STANDING] = 0.3, [MOVING] = 0.3, [RANGE] = 60 }, "both")
ns.Set("cameraHead", "off") ns.Set("cameraFar", false) noneHeld("farther")
fresh({ [FAR] = "4" })
ns.Set("cameraFar", true)
assert(temp[FAR] == nil and GetCVar(FAR) == "4", "a higher one of the player's stays")

-- 16. Quick setup: fills in the rows, keeps the side, and shows which one the rows are at.
fresh()
assert(ns.Camera.Preset() == nil, "none at first")
ns.Hub.Open("camera")
local setup = row(T.setup)
assert(setup.y < row(T.action).y and not setup.buttons[2].lit)
world.click(setup.buttons[2])
assert(ns.Get("cameraSide") == "right" and ns.Get("cameraTilt") == "light" and ns.Get("cameraFocus") == "lock" and ns.Get("cameraDistance") == 100 and setup.buttons[2].lit, "Action")
ns.Set("cameraSide", "left") ns.Set("cameraFar", true) ns.Set("cameraFight", "far")
assert(ns.Camera.Preset() == nil, "changed by hand")
world.click(setup.buttons[3])
assert(ns.Get("cameraSide") == "left" and ns.Get("cameraHead") == "light" and ns.Get("cameraFocus") == "gentle" and ns.Get("cameraTalk") and ns.Camera.Preset() == "cinema", "Cinematic, still to the left")
for _, id in ipairs({ "calm", "act", "cinema" }) do
	ns.Camera.Use(id)
	assert(ns.Get("cameraCast") == ({ calm = "off", act = "lock", cinema = "gentle" })[id] and ns.Get("cameraSoft") == "off" and ns.Get("cameraDrag") == "letgo", id .. ": soft targets and drags")
	assert(ns.Camera.Preset() == id and not ns.Get("cameraFar") and ns.Get("cameraFight") == "off" and ns.Get("cameraMount") == "off" and ns.Get("cameraDungeon") == "off", id .. ": nothing that costs frames")
end

-- 17. The button that swaps the side, and nothing where there is none.
ns.Camera.Swap() assert(ns.Get("cameraSide") == "right")
ns.Camera.Swap() assert(ns.Get("cameraSide") == "left")
ns.Set("cameraSide", "off") world.prints = {}
ns.Camera.Swap() assert(ns.Get("cameraSide") == "off" and #world.prints == 1, "off: says so")

-- 18. The tilt was a switch up to Dev 286.
for was, now in pairs({ [true] = "light", [false] = "off" }) do
	fresh()
	ForeverGoDB.settings.values.cameraTilt = was
	db = ForeverGoDB
	boot()
	assert(ns.Get("cameraTilt") == now, "the switch was " .. tostring(was))
end

-- A third choice for a drag that is no more counts as the first.
for was, now in pairs({ keep = "letgo", nudge = "nudge", letgo = "letgo" }) do
	fresh()
	ForeverGoDB.settings.values.cameraDrag = was
	db = ForeverGoDB
	boot()
	assert(ns.Get("cameraDrag") == now, was)
end

-- The row for an enemy the player attacks begins once where the one for a target is, and then it is the player's.
for was, now in pairs({ lock = "lock", gentle = "gentle", off = "off", none = "off" }) do
	fresh()
	local settings = ForeverGoDB.settings
	settings.castRow, settings.values.cameraCast, settings.values.cameraFocus = nil, nil, was ~= "none" and was or nil
	db = ForeverGoDB
	boot() assert(ns.Get("cameraCast") == now, was)
	ns.Set("cameraCast", "off") ns.Set("cameraFocus", "lock") boot() assert(ns.Get("cameraCast") == "off", "stays")
end
fresh() ns.Set("cameraFocus", "lock") boot() assert(ns.Get("cameraCast") == "off", "a new player's stays off")

-- 19. Ten languages, each with every text.
local n = 0
for code, words in pairs(ns.Camera.STRINGS) do
	n = n + 1
	for key in pairs(ns.Camera.STRINGS.enUS) do assert(words[key] and words[key] ~= "", code .. " has no " .. key) end
end
assert(n == 10)

io.write("camera_spec ok\n")
