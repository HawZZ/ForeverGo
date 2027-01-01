-- Run from the repo root: lua app/src/test/lua/camera_spec.lua
-- The action camera (ForeverGo/Camera.lua) on a client that has the player's own settings, a temporary value over each, its gamepad code and
-- its window about experimental settings. And its rows on the hub's Game page.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
for _, name in ipairs({ "Quests", "Upright", "Hub", "HubSettings" }) do table.insert(world.FILES, name) end

local SIDE, TILT, FOCUS = "test_cameraOverShoulder", "test_cameraDynamicPitch", "test_cameraTargetFocusEnemyEnable"
local CENTRED, CALM = "CameraKeepCharacterCentered", "CameraReduceUnexpectedMovement"
local CAMERA = { SIDE, TILT, FOCUS, CENTRED, CALM }
local EVENT = "EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED"

-- The client ------------------------------------------------------------------------------------------------------------
local own, temp, touched, secure, windows = {}, {}, {}, {}, 0
local game = { heard = true }
function game:UnregisterEvent(event) assert(event == EVENT) self.heard = false end
function game:RegisterEvent(event) assert(event == EVENT) self.heard = true end
function GetFramesRegisteredForEvent(event) if event == EVENT and game.heard then return game end end
local function isCamera(name) for _, key in ipairs(CAMERA) do if key == name then return true end end end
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
	if isCamera(name) then return value end
	return value or "1"
end
-- Blizzard_Gamepad/Core.lua, SetupCVarsForInputMode, at a change of the style; after our own listener.
local function restyle(pad)
	local timers = world.timers
	world.timers = {}
	world.ns.Fire("INPUT_DEVICE_INTERFACE_TRANSITION", pad and 1 or 0)
	temp[CENTRED], temp[CALM] = pad and "1" or nil, pad and "0" or nil
	world.later()
	world.timers = timers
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
local db, ns
-- loads: a /reload keeps the temporary values, a new start of the game has none.
local function boot(spec)
	spec = spec or {}
	if not spec.reload then temp = {} end
	ns = world.boot({ db = db, portrait = true, pixels = spec.pixels, core = { "Line", "Control", "Camera", "Options", "Beacon" }, setup = function(n) n.WindowStrata = function() end end })
	db = ForeverGoDB
end
local function fresh(mine)
	own = { [SIDE] = "0", [TILT] = "0", [FOCUS] = "0", [CENTRED] = "1", [CALM] = "0", InputDeviceInterfaceStyle = "0" }
	for name, value in pairs(mine or {}) do own[name] = value end
	db, touched, windows, secure, world.addons, game.heard = nil, {}, 0, {}, nil, true
	boot()
end
local function is(want, what)
	for i, name in ipairs(CAMERA) do
		assert(GetCVar(name) == nil and want[i] == nil or tonumber(GetCVar(name)) == want[i], ("%s: %s is %s, not %s"):format(what, name, tostring(GetCVar(name)), tostring(want[i])))
	end
	world.check()
end
local function noneHeld(what) for _, name in ipairs(CAMERA) do assert(temp[name] == nil, what .. ": " .. name .. " still has a value of ours") end end

-- 1. Off, as it comes: nothing is set, whatever happens.
fresh()
assert(ns.Get("cameraSide") == "off" and ns.Get("cameraDistance") == 100 and ns.Get("cameraTilt") == true and ns.Get("cameraFocus") == false, "the defaults")
ns.Set("cameraDistance", 200) ns.Set("cameraFocus", true)
ns.Fire("PLAYER_STARTED_LOOKING") ns.Fire("PLAYER_STOPPED_LOOKING")
ns.Fire("PLAYER_ENTERING_WORLD") ns.Fire("FWT_SCREEN")
world.fight(true) world.fight(false)
ns.Fire("ADDONS_UNLOADING", false)
assert(#touched == 0, "off touched " .. table.concat(touched, ", "))

-- 2. On and off: at once, and the player's own values are back, also unusual ones.
local mine = { [SIDE] = "0.5", [TILT] = "0", [FOCUS] = "0", [CENTRED] = "0", [CALM] = "1" }
fresh(mine)
ns.Set("cameraSide", "right")
is({ -1.2, 1, 0, 0, 0 }, "right: the camera goes left")
ns.Set("cameraSide", "left")
is({ 1.2, 1, 0, 0, 0 }, "left")
ns.Set("cameraDistance", 150)
is({ 1.8, 1, 0, 0, 0 }, "150%")
ns.Set("cameraTilt", false)
is({ 1.8, 0, 0, 0, 0 }, "no tilt")
ns.Set("cameraFocus", true)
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
is({ 0.5, 0, 0, 0, 1 }, "a crash")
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
touched = {}
boot()
ns.Set("cameraSide", "left") ns.Set("cameraDistance", 200)
ns.Fire("PLAYER_STARTED_TURNING") ns.Fire("PLAYER_STOPPED_TURNING")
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
ns.Set("cameraFocus", true)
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
ns.Set("cameraSide", "right") ns.Set("cameraFocus", true)
is({ -1.2, 1, 1, 0, 0 }, "touch")
ns.SetSession(false, "pad")
is({ -1.2, 1, 0, 0, 0 }, "controller: still to the side, no turn towards the target")
ns.Set("cameraSide", "off")
assert(temp[CENTRED] == "1" and temp[CALM] == "0" and temp[SIDE] == nil and temp[FOCUS] == nil, "the gamepad's own values are back")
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
touched = {}
ns.SetSession(false, "pad")
assert(#touched == 0 and temp[CENTRED] == "1", "off: left alone")

-- 8. The turn towards the target lets go for a drag with either button, and a loading screen in between leaves nothing stuck.
fresh()
ns.Set("cameraSide", "right")
ns.Set("cameraFocus", true)
world.fight(true)
for _, drag in ipairs({ "LOOKING", "TURNING" }) do
	ns.Fire("PLAYER_STARTED_" .. drag)
	is({ -1.2, 1, 0, 0, 0 }, drag)
	ns.Fire("PLAYER_STOPPED_" .. drag)
	is({ -1.2, 1, 1, 0, 0 }, drag .. " ends")
end
ns.Fire("PLAYER_STARTED_LOOKING") ns.Fire("PLAYER_STARTED_TURNING") ns.Fire("PLAYER_STOPPED_LOOKING")
is({ -1.2, 1, 0, 0, 0 }, "one of the two is still down")
ns.Fire("PLAYER_ENTERING_WORLD")
is({ -1.2, 1, 1, 0, 0 }, "a loading screen")
world.fight(false)
ns.Set("cameraFocus", false)
touched = {}
ns.Fire("PLAYER_STARTED_LOOKING") ns.Fire("PLAYER_STOPPED_LOOKING")
assert(#touched == 0, "no turn towards the target: a drag sets nothing")

-- 9. The game's window: not for our changes, still for another addon's.
fresh()
world.timers = {}
ns.Set("cameraSide", "right")
assert(windows == 0 and not game.heard, "held back around our change")
ns.Set("cameraSide", "left")
table.remove(world.timers, 1)()
assert(not game.heard, "until the last one is over")
world.later(3)
world.timers = nil
assert(game.heard, "the game listens again")
C_CVar.SetTempCVar(SIDE, "3")
assert(windows == 1, "another addon's change shows it")
-- A client without this function: the camera works, the window shows.
local frames = GetFramesRegisteredForEvent
GetFramesRegisteredForEvent = nil
ns.Set("cameraSide", "right")
is({ -1.2, 1, 0, 0, 0 }, "without it")
GetFramesRegisteredForEvent = frames

-- 10. The rows: dimmed while it is off, all of them beside DynamicCam, which says why.
local function row(text)
	for i = #world.frames, 1, -1 do
		local f = world.frames[i]
		if rawget(f, "refresh") and f:IsVisible() and f.label and f.label:GetText() == text then return f end
	end
end
local T
local function rows() return row(T.action), row(T.distance), row(T.tilt), row(T.focus) end
fresh()
T = ns.Camera.T
ns.Hub.Open("game")
local action, distance, tilt, focus = rows()
assert(action.y < distance.y and distance.y < tilt.y and tilt.y < focus.y and focus.y < row("Auto loot").y, "at the top, in order")
assert(action.buttons[1].lit and not distance.plus:IsEnabled() and not tilt:IsEnabled() and not focus:IsEnabled(), "off: dimmed")
assert(tilt.check:IsShown() and not focus.check:IsShown() and distance.value:GetText() == "100%")
world.click(action.buttons[3])
is({ -1.2, 1, 0, 0, 0 }, "a tap on Right")
assert(action.buttons[3].lit and distance.plus:IsEnabled() and tilt:IsEnabled() and focus:IsEnabled(), "on: all four")
world.click(distance.plus)
is({ -1.5, 1, 0, 0, 0 }, "one step")
assert(distance.value:GetText() == "125%")
world.click(tilt) world.click(focus)
is({ -1.5, 0, 1, 0, 0 }, "both switches")
world.addons = { DynamicCam = true }
boot()
ns.Hub.Open("game")
action, distance, tilt, focus = rows()
assert(not action.buttons[1]:IsEnabled() and not action.buttons[3]:IsEnabled() and action.desc:GetText() == "", "DynamicCam: off")
local title
for _, f in ipairs(world.frames) do if f.kind == "section" and f:IsVisible() and not title then title = f end end
assert(title.note:GetText() == T.other, "said once, beside the title")
assert(not distance.plus:IsEnabled() and not tilt:IsEnabled() and not focus:IsEnabled() and distance.desc:GetText() == "", "and dimmed")

-- 11. Ten languages, each with every text.
local n = 0
for code, words in pairs(ns.Camera.STRINGS) do
	n = n + 1
	for key in pairs(ns.Camera.STRINGS.enUS) do assert(words[key] and words[key] ~= "", code .. " has no " .. key) end
end
assert(n == 10)

io.write("camera_spec ok\n")
