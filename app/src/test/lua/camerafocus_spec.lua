-- Run from the repo root: lua app/src/test/lua/camerafocus_spec.lua
-- When the turn towards an enemy (ForeverGo/Camera.lua) is on and when it rests, in a simulated run (camera_sim.lua) at 20 and 35 frames a
-- second. This proves our switching, not the client: how fast its focus turns is a guess, so each runs with a slow and a quick one.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
local Sim = dofile("app/src/test/lua/camera_sim.lua")
for _, name in ipairs({ "Quests", "Upright", "Hub", "HubSettings" }) do table.insert(world.FILES, name) end

local FOCUS, YAW, PITCH = "test_cameraTargetFocusEnemyEnable", "test_cameraTargetFocusEnemyStrengthYaw", "test_cameraTargetFocusEnemyStrengthPitch"
local STICK, PAD_STICK = "CameraFollowOnStick", "GamepadCameraFollowOnStick"
local OWN = { [FOCUS] = "0", [YAW] = "0.5", [PITCH] = "0.4", [STICK] = "0", [PAD_STICK] = "1", cameraYawMoveSpeed = "180" }
local TURN = { [FOCUS] = true, [YAW] = true, [PITCH] = true, [STICK] = true, [PAD_STICK] = true }

-- The client ------------------------------------------------------------------------------------------------------------
local temp, writes, due, secure = {}, 0, {}, false
GetCurrentKeyBoardFocus = function() end
Enum = { InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 } }
GetCVar = function(name) return temp[name] or OWN[name] or name:find("amera") and "0" or name == "SoftTargetForce" and "0" or "1" end
local function put(name, value)
	assert(not (secure and world.combat and name == FOCUS), "blocked in a fight")
	temp[name] = value
	if TURN[name] then writes = writes + 1 end
end
C_CVar = { GetCVar = GetCVar, SetTempCVar = function(name, value) put(name, tostring(value)) end, RemoveTempCVar = function(name) put(name, nil) end, GetCVarInfo = function(name) return GetCVar(name), "0", false, false, false, secure and name == FOCUS, false end }
local under, loose, moving, loading = nil, false, false, false
GetMouseFoci = function() return { under or WorldFrame } end
IsTargetLoose = function() return loose end
IsPlayerMoving = function() return moving end
C_Timer.After = function(seconds, fn)
	if loading then return fn() end

	due[#due + 1] = { world.now + seconds, fn }
end
C_Timer.NewTicker = function(seconds, fn)
	local on = true
	local function again() if on then fn() C_Timer.After(seconds, again) end end
	C_Timer.After(seconds, again)
	return { Cancel = function() on = false end }
end
-- Timers run at the edge of a frame, in their order.
local function tick(dt)
	world.now = world.now + dt
	while true do
		local first
		for i, entry in ipairs(due) do if entry[1] <= world.now and (not first or entry[1] < due[first][1]) then first = i end end
		if not first then return end

		table.remove(due, first)[2]()
	end
end

local ns, sim
local function on() return GetCVar(FOCUS) == "1" end
local function start(fps, guess, rows)
	temp, due, loading, under, loose, moving, secure, world.down, world.addons = {}, {}, true, nil, false, false, false, false, nil
	ForeverGoDB, ForeverGoCharDB, world.units.target, world.units.softenemy = nil, nil, nil, nil
	ns = world.boot({ portrait = true, core = { "Line", "Debug", "Control", "Camera", "CameraZoom", "CameraLog", "Options", "Beacon" }, setup = function(n) n.WindowStrata = function() end end })
	loading = false
	for key, value in pairs({ cameraSide = "right", cameraFocus = "lock" }) do ns.Set(key, rows and rows[key] or value) end
	ns.Set("cameraSoft", rows and rows.cameraSoft or "off")
	sim = Sim.new({ fps = fps, focus = guess, cvar = GetCVar, update = tick, fire = function(event, ...)
		if event == "GLOBAL_MOUSE_DOWN" then world.down = true elseif event == "GLOBAL_MOUSE_UP" then world.down = false end
		if event == "PLAYER_STARTED_MOVING" then moving = true elseif event == "PLAYER_STOPPED_MOVING" then moving = false end
		ns.Fire(event, ...)
	end })
	sim.run(1)
	writes = 0
end
local function pick(unit) world.units.target, sim.enemy = unit, unit ns.Fire("PLAYER_TARGET_CHANGED") end
local function near(x, y) return { enemy = true, x = x, y = y } end
-- Until it holds, in seconds; to the next frame edge.
local function until_(check, most)
	local from = sim.now
	while not check() do
		sim.step()
		assert(sim.now - from <= most, "never")
	end
	return sim.now - from
end
local function share(seconds, check)
	local yes, all = 0, 0
	sim.run(seconds, function() all, yes = all + 1, yes + (check() and 1 or 0) end)
	return yes / all
end

for _, fps in ipairs({ 20, 35 }) do for _, guess in ipairs({ 1, 3 }) do
	local frame, at = 1 / fps + 0.011, (" (%d FPS, %d)"):format(fps, guess)

	-- 1. A run with the stick, which the client calls a look: the turn is on all the way and nothing is written.
	start(fps, guess)
	pick(near(0, 60)) sim.run(1) writes = 0
	sim.stick(0, 1)
	assert(share(10, on) >= 0.99 and writes == 0, "a run" .. at)

	-- 2. Round the enemy, with the stick to the side.
	for _, yards in ipairs({ 5, 10 }) do for _, side in ipairs({ -1, 1 }) do
		start(fps, guess)
		pick(near(0, yards)) sim.run(1) writes = 0
		sim.stick(side, 0)
		assert(share(10, function() return sim.visible() end) >= 0.95 and writes == 0, yards .. " yards, a circle" .. at)
	end end

	-- 3. A drag in the run: the hand at once, the turn a moment after it. Two writes.
	for how, rest in pairs({ lock = 0.6, gentle = 1.5 }) do
		start(fps, guess, { cameraFocus = how })
		pick(near(0, 60)) sim.stick(0, 1) sim.run(1) writes = 0
		sim.drag(60)
		assert(until_(function() return not on() end, 1) <= 0.15 + 0.011, how .. ": off" .. at)
		sim.run(0.9) assert(not on() and ns.Camera.Dragging())
		sim.drag()
		local back = until_(on, 3)
		assert(back >= rest - 0.011 and back <= rest + frame, how .. ": back after " .. back .. at)
		sim.run(3) assert(on() and writes == 2, how .. ": " .. writes .. " writes" .. at)
	end

	-- 4. Taps: 40 ms each, twenty in five seconds. Also one that picks the enemy.
	start(fps, guess)
	pick(near(0, 60)) sim.stick(0, 1) sim.run(1) writes = 0
	local tapped = 0
	assert(share(5, function()
		local time = (sim.now + 1e-6) % 0.25
		if sim.button and time >= 0.04 then sim.drag() elseif not sim.button and time < 0.04 then sim.drag(0) tapped = tapped + 1 end
		return on()
	end) == 1 and writes == 0 and tapped >= 19, "taps" .. at)
	sim.drag() sim.run(1) writes = 0
	ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") pick(near(5, 60)) assert(on(), "the tap that picks an enemy" .. at)
	sim.step() ns.Fire("GLOBAL_MOUSE_UP", "LeftButton") assert(share(2, on) == 1 and writes == 0, "and after it" .. at)

	-- 5. A tap by a second finger during a drag: up for 40 ms and down again.
	start(fps, guess)
	pick(near(0, 60)) sim.stick(0, 1) sim.run(1)
	sim.drag(60) sim.run(0.5) writes = 0
	sim.drag() sim.run(0.04) assert(not on()) sim.drag(60)
	assert(share(2, on) == 0 and writes == 0, "a second finger" .. at)
	sim.drag() sim.run(2) assert(on() and writes == 1)

	-- 6. The event for the button that goes up is lost.
	start(fps, guess)
	pick(near(0, 60)) sim.stick(0, 1) sim.run(1)
	ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") world.down = true sim.run(1.3) assert(not on(), "down")
	world.down = false assert(until_(on, 3) <= 1.2, "a lost button" .. at)

	-- 7. Soft enemies: none while they change, one that stays after half a second. A picked one comes before, at once.
	start(fps, guess, { cameraFocus = "lock", cameraSoft = "gentle" })
	local function soft(unit) world.units.softenemy, sim.enemy = unit, unit ns.Fire("PLAYER_SOFT_ENEMY_CHANGED") end
	sim.stick(0, 1)
	local nextAt = 0
	assert(share(5, function()
		if sim.now >= nextAt then nextAt = sim.now + 0.3 - 1 / fps / 2 soft(near(0, 40)) end
		return on()
	end) == 0, "they change" .. at)
	soft(near(0, 60))
	local after = until_(on, 2)
	assert(after >= 0.5 - 0.011 and after <= 0.5 + frame and GetCVar(YAW) == "0.5", "one stays" .. at)
	pick(near(5, 60)) assert(on() and GetCVar(YAW) == "1", "a real one" .. at)
	world.units.softenemy, world.units.target.dead = nil, true ns.Fire("UNIT_FLAGS", "target") assert(not on(), "dead" .. at)
	-- The client's own way to make a soft enemy the target.
	OWN.SoftTargetForce, loose = "1", true pick(near(0, 60)) assert(not on(), "a loose one rests" .. at)
	until_(on, 1) assert(GetCVar(YAW) == "0.5", "and goes by its own row") OWN.SoftTargetForce, loose = nil, false

	-- 8. Auto-run: nobody steers, so nothing may. The app's two keys, and a character that stops.
	for _, ending in ipairs({ "key", "stop" }) do
		start(fps, guess)
		pick(near(10, 30)) sim.run(0.2) assert(on())
		sim.autorun(true) ns.Camera.AutoRun(true) assert(not on(), "off" .. at)
		sim.combat = true
		local heading = sim.facing
		sim.run(10) assert(not on() and sim.facing == heading, "straight" .. at)
		if ending == "key" then ns.Camera.AutoRun(false) else sim.autorun(false) sim.run(0.1) end
		assert(on(), "on again: " .. ending .. at)
	end
	start(fps, guess)
	moving = true ns.Fire("PLAYER_ENTERING_WORLD") pick(near(0, 30)) assert(not on(), "a load during a run may be an auto-run")
	ns.Fire("PLAYER_STOPPED_MOVING") assert(on())

	-- 9. Buttons of ours and of the game: a tap, a hold and a swipe on one are no drag. Right is never theirs: the app turns the camera with it.
	start(fps, guess)
	pick(near(0, 60)) sim.stick(0, 1) sim.run(1) writes = 0
	under = { GetName = function() return "ForeverGoTouchWheel1" end }
	for _, seconds in ipairs({ 0.04, 0.6, 2 }) do
		sim.drag(0) assert(share(seconds, on) == 1, "on a button") sim.drag() assert(share(1, on) == 1, "after it")
	end
	assert(writes == 0, "a button" .. at)
	under = nil

	-- 10. The owner's own minute: the client's look, which lasts as long as the gamepad is in use, and the buttons. Times from the Debug
	-- Log of Dev 285, in ms. There the turn was off for every moment of it.
	start(fps, guess)
	pick(near(0, 60)) sim.run(1)
	local from, log = sim.now, {
		{ 0, "pad", true }, { 1028, "down", "LeftButton" }, { 1200, "up", "LeftButton" }, { 1828, "down", "RightButton" }, { 2257, "up", "RightButton" }, { 3657, "down", "RightButton" }, { 3657, "pad", false }, { 4371, "up", "RightButton" },
		{ 4628, "down", "RightButton" }, { 4914, "up", "RightButton" }, { 5085, "pad", true }, { 7285, "down", "LeftButton", true }, { 7314, "up", "LeftButton" }, { 9857, "down", "LeftButton" }, { 10457, "up", "LeftButton" },
		{ 12228, "down", "LeftButton", true }, { 12285, "up", "LeftButton" }, { 13743, "pad", false }, { 30148, "down", "LeftButton" }, { 30148, "up", "LeftButton" }, { 53043, "pad", true }, { 55585, "down", "LeftButton" }, { 56357, "up", "LeftButton" },
	}
	local DRAGGED = 0.172 + 0.429 + 0.714 + 0.286 + 0.6 + 0.772
	local n, held, all = 1, 0, 0
	sim.run(60, function()
		while log[n] and log[n][1] / 1000 <= sim.now - from do
			local _, what, arg, ui = (table.unpack or unpack)(log[n])
			n = n + 1
			under = ui and {} or nil
			if what == "pad" then ns.Fire(arg and "PLAYER_STARTED_LOOKING" or "PLAYER_STOPPED_LOOKING") ns.Fire("GAME_PAD_ACTIVE_CHANGED", arg)
			else world.down = what == "down" ns.Fire("GLOBAL_MOUSE_" .. what:upper(), arg) end
		end
		all, held = all + 1, held + (on() and 1 or 0)
	end)
	local rested = (1 - held / all) * 60
	assert(n == #log + 1 and rested > 3 and rested <= DRAGGED + 6 * 0.6 + 12 / fps, ("the log: rested %.1f s%s"):format(rested, at))
end end

-- 11. Nothing of ours is held, and no timer is left, where the turn has no business.
local function quiet(what)
	sim.run(3)
	for name in pairs(TURN) do assert(temp[name] == nil, what .. ": " .. name) end
	assert(#due == 0, what .. ": a timer")
end
local function drag() ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") world.down = true sim.run(1) ns.Fire("GLOBAL_MOUSE_UP", "LeftButton") world.down = false end
start(20, 1, { cameraFocus = "off" }) pick(near(0, 20)) sim.stick(0, 1) drag() quiet("both rows off")
start(20, 1, { cameraSide = "off", cameraSoft = "lock" }) pick(near(0, 20)) sim.stick(0, 1) drag() quiet("the camera off") assert(writes == 0)
start(20, 1) pick(near(0, 20)) drag() ns.SetSession(false, "pad") quiet("a controller") drag() quiet("a controller, a drag")
start(20, 1) pick(near(0, 20)) drag() world.addons = { DynamicCam = true } ns.Fire("ADDON_LOADED", "DynamicCam") quiet("another camera addon") drag() quiet("and a drag")
start(20, 1) pick(near(0, 20)) ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") sim.run(0.5) ns.Fire("ADDONS_UNLOADING", false) ns.Fire("PLAYER_TARGET_CHANGED") quiet("a logout during a drag")

-- 12. A client that calls the switch secure: it stays on in a fight, and nothing is blocked.
start(20, 1) pick(near(0, 20)) secure = true world.fight(true) drag() assert(on()) world.fight(false)

-- 13. /fgo cam: a number at once and kept, nothing outside its range, and back.
start(20, 1) pick(near(0, 20))
local function cam(text) world.prints = {} SlashCmdList.FTUI("cam" .. (text and " " .. text or "")) return tostring(world.prints[#world.prints]) end
assert(cam():find("lock 1, gentle own, pitch 0, back 0.6, backGentle 1.5, hold 0.1, soft 0.5, follow keep", 1, true), cam())
cam("lock 0.8") assert(GetCVar(YAW) == "0.8" and ForeverGoDB.cameraTune.lock == 0.8, "at once, and kept")
for _, wrong in ipairs({ "lock 2", "lock -1", "lock", "lock x", "lock nan", "lock inf", "back 6", "hold 0.01", "hold 1", "soft 4", "follow maybe", "swing 1", "auto 1" }) do cam(wrong) end
assert(ForeverGoDB.cameraTune.lock == 0.8 and next(ForeverGoDB.cameraTune, next(ForeverGoDB.cameraTune)) == nil, "refused")
cam("pitch 0.3") assert(GetCVar(PITCH) == "0.3")
cam("backGentle 2") assert(ForeverGoDB.cameraTune.backGentle == 2, "capitals")
ns.Set("cameraFocus", "gentle") cam("gentle 0.9") assert(GetCVar(YAW) == "0.9") ns.Set("cameraFocus", "lock")
cam("follow off") assert(GetCVar(STICK) == "0" and GetCVar(PAD_STICK) == "0" and on(), "follow off")
cam("follow on") assert(GetCVar(STICK) == "1" and GetCVar(PAD_STICK) == "1" and not on(), "follow on: in place of the lock")
ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") world.down = true sim.run(0.5) assert(GetCVar(STICK) == "0" and not on(), "and rests like it") ns.Fire("GLOBAL_MOUSE_UP", "LeftButton") world.down = false sim.run(1) assert(GetCVar(STICK) == "1")
pick(nil) assert(temp[STICK] == nil and temp[PAD_STICK] == nil, "only with an enemy") pick(near(0, 20))
cam("reset") assert(ForeverGoDB.cameraTune == nil and GetCVar(YAW) == "1" and on() and temp[STICK] == nil, "reset")

-- 14. The Debug Log: each change with its reason, a line a second, the sum at the end, never a name. Without it nothing runs.
local said = {}
start(35, 3) pick(near(0, 20)) sim.run(2) assert(#due == 0, "no log, no timer")
local debug = ns.Debug
ns.Debug = function(part, text, ...) if part == "cam" then said[#said + 1] = text end return debug(part, text, ...) end
UnitName = function() return "Hogger" end
ns.SetDebug(true)
local function count(what) local n = 0 for _, line in ipairs(said) do if line:find(what, 1, true) then n = n + 1 end end return n end
assert(count("target lock, soft target off") == 1 and count("secure=false") == 1 and count("turn on: on, real lock") == 1, table.concat(said, "\n"))
said = {} sim.run(5) assert(#said >= 4 and #said <= 6 and count("real lock, turn on") == #said, "one a second: " .. table.concat(said, "\n"))
drag() sim.run(1) assert(count("turn off: drag") == 1 and count("turn off: back") == 1 and count("turn on: on") == 1, table.concat(said, "\n"))
ns.Camera.AutoRun(true) ns.Camera.AutoRun(false) assert(count("turn off: autorun") == 1)
world.units.target.dead = true ns.Fire("UNIT_FLAGS", "target") assert(count("turn off: dead") == 1 and count("enemy over") == 1 and count("drags 1") == 1, table.concat(said, "\n"))
pick(near(0, 20)) sim.run(3) said = {} pick(near(5, 20)) assert(count("enemy over") == 1, "the next one is counted alone")
ns.Set("cameraFocus", "off") assert(count("turn off: setting") == 1, table.concat(said, "\n"))
ns.Set("cameraFocus", "lock") ns.SetDebug(false) said = {} sim.run(3) assert(#said == 0 and #due == 0, "the log off: nothing runs")
for _, line in ipairs(ForeverGoDB.debug and ForeverGoDB.debug.log or {}) do assert(not tostring(line):find("Hogger"), "a name") end

io.write("camerafocus_spec ok\n")
