-- Run from the repo root: lua app/src/test/lua/camerafocus_spec.lua
-- When the turn towards an enemy (ForeverGo/Camera.lua) is on and when it rests, in a simulated run (camera_sim.lua) at 20 and 35 frames a
-- second, and that nothing of ours moves the view within one frame. This proves our switching, not the client: how fast its focus turns is a guess, so each runs with a slow and a quick one.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
local Sim = dofile("app/src/test/lua/camera_sim.lua")
for _, name in ipairs({ "Quests", "Upright", "Hub", "HubSettings" }) do table.insert(world.FILES, name) end

local SIDE, TILT, TALK, TALK_YAW = "test_cameraOverShoulder", "test_cameraDynamicPitch", "test_cameraTargetFocusInteractEnable", "test_cameraTargetFocusInteractStrengthYaw"
local FOCUS, YAW, PITCH = "test_cameraTargetFocusEnemyEnable", "test_cameraTargetFocusEnemyStrengthYaw", "test_cameraTargetFocusEnemyStrengthPitch"
local STICK, PAD_STICK = "CameraFollowOnStick", "GamepadCameraFollowOnStick"
local OWN = { [FOCUS] = "0", [YAW] = "0.5", [PITCH] = "0.4", [STICK] = "0", [PAD_STICK] = "1", cameraYawMoveSpeed = "180", [TALK_YAW] = "1", test_cameraTargetFocusInteractStrengthPitch = "0.75" }
local TURN = { [FOCUS] = true, [YAW] = true, [PITCH] = true, [STICK] = true, [PAD_STICK] = true }

-- The client ------------------------------------------------------------------------------------------------------------
local clock = Sim.clock(world)
local temp, writes, secure, wrote = {}, 0, false, false
-- The game's window about experimental settings: whether it would hear of a change.
local game = { heard = true }
function game:UnregisterEvent() self.heard = false end
function game:RegisterEvent() self.heard = true end
function GetFramesRegisteredForEvent() if game.heard then return game end end
GetCurrentKeyBoardFocus = function() end
Enum = { InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 } }
GetCVar = function(name) return temp[name] or OWN[name] or name:find("amera") and "0" or name == "SoftTargetForce" and "0" or "1" end
local function put(name, value)
	assert(not (secure and world.combat and name == FOCUS), "blocked in a fight")
	temp[name] = value
	if name:find("^test_") then wrote = true assert(not game.heard, "the window hears of " .. name) end
	if TURN[name] then writes = writes + 1 end
end
C_CVar = { GetCVar = GetCVar, SetTempCVar = function(name, value) put(name, tostring(value)) end, RemoveTempCVar = function(name) put(name, nil) end, GetCVarInfo = function(name) return GetCVar(name), "0", false, false, false, secure and name == FOCUS, false end }
local under, loose, moving = nil, false, false
GetMouseFoci = function() return { under or WorldFrame } end
IsTargetLoose = function() return loose end
IsPlayerMoving = function() return moving end
local mounted, yards, indoors = false, 15, false
IsMounted, GetCameraZoom, IsIndoors = function() return mounted end, function() return yards end, function() return indoors end

-- Every frame of every test: no step wider than this, and no switch thrown while its strength would show.
local function num(name) return tonumber(GetCVar(name)) end
local before
-- What section 11 did so far, for a message.
local steps = {}
local function look() return { yaw = num(YAW), side = num(SIDE), talk = num(TALK_YAW), focus = num(FOCUS), speaks = num(TALK), tilt = num(TILT) } end
local function tick(dt)
	local was, told = before, wrote
	wrote = false
	clock.tick(dt)
	-- The client may tell of a change a frame later.
	assert(not told or not game.heard, "the window hears of the frame before")
	local now = look()
	before = now
	if not was then return end

	local function near(a, b, most, what) assert(math.abs(a - b) <= most + 0.0011, ("%s: %.3f to %.3f in a frame, %s"):format(what, a, b, table.concat(steps, " "):sub(-80))) end
	if was.focus == 1 and now.focus == 1 then near(was.yaw, now.yaw, 0.15, "the turn") end
	if was.speaks == 1 and now.speaks == 1 then near(was.talk, now.talk, 0.15, "the turn to an NPC") end
	if was.focus == 0 and now.focus == 1 then assert(now.yaw <= 0.15, "on at " .. now.yaw) end
	if was.focus == 1 and now.focus == 0 then assert(was.yaw <= 0.15, "off at " .. was.yaw) end
	if was.speaks == 0 and now.speaks == 1 then assert(now.talk <= 0.15, "talk on at " .. now.talk) end
	if was.speaks == 1 and now.speaks == 0 then assert(was.talk <= 0.15, "talk off at " .. was.talk) end
	near(was.side, now.side, 0.25, "the offset")
	assert(not (now.focus == 1 and now.speaks == 1), "two turns at once")
	if was.tilt ~= now.tilt then assert(#clock.movers() == 0, ("a tilt in the middle: %s to %s, %s"):format(was.tilt, now.tilt, table.concat(steps, " "):sub(-80))) end
end

local ns, sim
local function on() return GetCVar(FOCUS) == "1" end
local function start(fps, guess, rows)
	temp, under, loose, moving, secure, world.down, world.addons = {}, nil, false, false, false, false, nil
	mounted, yards, indoors, before, wrote, game.heard = false, 15, false, nil, false, true
	clock.reset() clock.loading = true
	ForeverGoDB, ForeverGoCharDB, world.units.target, world.units.softenemy, world.units.npc = nil, nil, nil, nil, nil
	ns = world.boot({ portrait = true, core = { "Line", "Debug", "Control", "Camera", "CameraZoom", "CameraLog", "Options", "Beacon" }, setup = function(n) n.WindowStrata = function() end end })
	clock.loading = false
	for key, value in pairs({ cameraSide = "right", cameraFocus = "lock" }) do ns.Set(key, rows and rows[key] or value) end
	for _, key in ipairs({ "cameraSoft", "cameraDrag", "cameraTilt" }) do if rows and rows[key] then ns.Set(key, rows[key]) end end
	sim = Sim.new({ fps = fps, focus = guess, cvar = GetCVar, update = tick, fire = function(event, ...)
		if event == "GLOBAL_MOUSE_DOWN" then world.down = true elseif event == "GLOBAL_MOUSE_UP" then world.down = false end
		if event == "PLAYER_STARTED_MOVING" then moving = true elseif event == "PLAYER_STOPPED_MOVING" then moving = false end
		ns.Fire(event, ...)
	end })
	sim.run(3)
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
	pick(near(0, 60)) sim.run(2) writes = 0
	sim.stick(0, 1)
	assert(share(10, on) >= 0.99 and writes == 0, "a run" .. at)

	-- 2. Round the enemy, with the stick to the side. At 5 yards the slow guess loses it: 0.7 is too weak for that one.
	for _, far in ipairs(guess == 1 and { 10 } or { 5, 10 }) do for _, side in ipairs({ -1, 1 }) do
		start(fps, guess)
		pick(near(0, far)) sim.run(2) writes = 0
		sim.stick(side, 0)
		assert(share(10, function() return sim.visible() end) >= 0.95 and writes == 0, far .. " yards, a circle" .. at)
	end end

	-- 3. A drag in the run: the turn gives way to the hand, rests a moment after it and comes back.
	for how, rest in pairs({ lock = 0.8, gentle = 1.5 }) do
		start(fps, guess, { cameraFocus = how })
		local strength = how == "lock" and 0.7 or 0.35
		pick(near(0, 60)) sim.stick(0, 1) sim.run(2) assert(num(YAW) == strength)
		sim.drag(60)
		assert(until_(function() return not on() end, 1) <= 0.1 + 0.25 + 2 * frame, how .. ": off" .. at)
		sim.run(0.9) assert(not on() and ns.Camera.Dragging())
		sim.drag()
		local back = until_(on, 3)
		assert(back >= rest - 0.011 and back <= rest + frame, how .. ": back after " .. back .. at)
		local full = until_(function() return num(YAW) == strength end, 3)
		assert(full >= 0.75 - frame and full <= 0.75 + 2 * frame, how .. ": all of it after " .. full .. at)
		sim.run(1) assert(on() and #clock.movers() == 0)
	end

	-- 3b. "Hold on": a drag only weakens it, and it is back as the finger lifts.
	for how, strength in pairs({ lock = 0.7, gentle = 0.35 }) do
		start(fps, guess, { cameraFocus = how, cameraDrag = "hold" })
		pick(near(0, 60)) sim.stick(0, 1) sim.run(2)
		sim.drag(60) assert(share(0.5, on) == 1 and num(YAW) == 0.35, how .. ": weaker" .. at)
		assert(share(1, on) == 1 and ns.Camera.Dragging())
		sim.drag() assert(until_(function() return num(YAW) == strength end, 1) <= 0.15 + frame, how .. ": back" .. at)
		-- Everything else rests it as before.
		sim.drag(60) sim.run(0.5) sim.autorun(true) ns.Camera.AutoRun(true) sim.run(0.5) assert(not on(), "auto-run" .. at)
		sim.drag() sim.run(0.5) assert(not on()) ns.Camera.AutoRun(false) sim.autorun(false) sim.run(1) assert(num(YAW) == strength)
	end
	start(fps, guess, { cameraFocus = "off", cameraSoft = "lock", cameraDrag = "hold" })
	sim.drag(60) sim.run(0.5)
	world.units.softenemy = near(0, 60) ns.Fire("PLAYER_SOFT_ENEMY_CHANGED")
	assert(share(0.4, on) == 0, "a soft one waits") sim.run(1.5) assert(num(YAW) == 0.35, "picked in a drag") sim.drag() sim.run(0.3) assert(num(YAW) == 0.7)

	-- 4. Taps: 40 ms each, twenty in five seconds. Also one that picks the enemy.
	start(fps, guess)
	pick(near(0, 60)) sim.stick(0, 1) sim.run(2) writes = 0
	local tapped = 0
	assert(share(5, function()
		local time = (sim.now + 1e-6) % 0.25
		if sim.button and time >= 0.04 then sim.drag() elseif not sim.button and time < 0.04 then sim.drag(0) tapped = tapped + 1 end
		return on()
	end) == 1 and writes == 0 and tapped >= 19, "taps" .. at)
	sim.drag() sim.run(2) writes = 0
	ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") pick(near(5, 60)) assert(on(), "the tap that picks another enemy" .. at)
	sim.step() ns.Fire("GLOBAL_MOUSE_UP", "LeftButton") assert(share(2, on) == 1 and num(YAW) == 0.7, "and after it" .. at)

	-- 5. A tap by a second finger during a drag: up for 40 ms and down again.
	start(fps, guess)
	pick(near(0, 60)) sim.stick(0, 1) sim.run(1)
	sim.drag(60) sim.run(0.5) writes = 0
	sim.drag() sim.run(0.04) assert(not on()) sim.drag(60)
	assert(share(2, on) == 0 and writes == 0, "a second finger" .. at)
	sim.drag() sim.run(2) assert(num(YAW) == 0.7)

	-- 6. The event for the button that goes up is lost.
	start(fps, guess)
	pick(near(0, 60)) sim.stick(0, 1) sim.run(1)
	ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") world.down = true sim.run(1.3) assert(not on(), "down")
	world.down = false assert(until_(on, 3) <= 0.4 + 0.8 + 2 * frame, "a lost button" .. at)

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
	assert(after >= 0.5 - 0.011 and after <= 0.5 + frame, "one stays" .. at) sim.run(1) assert(num(YAW) == 0.35)
	pick(near(5, 60)) sim.run(1.5) assert(on() and num(YAW) == 0.7, "a real one" .. at)
	world.units.softenemy, world.units.target.dead = nil, true ns.Fire("UNIT_FLAGS", "target") sim.run(0.5) assert(not on(), "dead" .. at)
	-- The client's own way to make a soft enemy the target.
	OWN.SoftTargetForce, loose = "1", true pick(near(0, 60)) assert(not on(), "a loose one rests" .. at)
	until_(on, 1) sim.run(1) assert(num(YAW) == 0.35, "and goes by its own row") OWN.SoftTargetForce, loose = nil, false

	-- 8. Auto-run: nobody steers, so nothing may. The app's two keys, and a character that stops.
	for _, ending in ipairs({ "key", "stop" }) do
		start(fps, guess)
		pick(near(10, 30)) sim.run(0.2) assert(on())
		sim.autorun(true) ns.Camera.AutoRun(true) sim.run(0.45) assert(not on(), "off" .. at)
		sim.combat = true
		local heading = sim.facing
		sim.run(10) assert(not on() and sim.facing == heading, "straight" .. at)
		if ending == "key" then ns.Camera.AutoRun(false) else sim.autorun(false) sim.run(0.1) end
		assert(on(), "on again: " .. ending .. at)
	end
	start(fps, guess)
	moving = true ns.Fire("PLAYER_ENTERING_WORLD") pick(near(0, 30)) sim.run(1) assert(not on(), "a load during a run may be an auto-run")
	ns.Fire("PLAYER_STOPPED_MOVING") sim.run(0.1) assert(on())

	-- 9. Buttons of ours and of the game: a tap, a hold and a swipe on one are no drag.
	start(fps, guess)
	pick(near(0, 60)) sim.stick(0, 1) sim.run(2) writes = 0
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
	assert(n == #log + 1 and rested > 3 and rested <= DRAGGED + 6 * 0.8 + 12 / fps, ("the log: rested %.1f s%s"):format(rested, at))

	-- 11. Each thing that moves the view, and each in the middle of the one before: tick above looks at every frame.
	local function speak(yes) ns.Camera.talking = yes ns.Camera.Sync() end
	local THINGS = {
		pick = function() pick(near(0, 30)) end, switch = function() pick(near(9, 30)) end, drop = function() pick(nil) end,
		kill = function() if world.units.target then world.units.target.dead = true ns.Fire("UNIT_FLAGS", "target") end end,
		drag = function() sim.drag(60) end, release = function() sim.drag() end, swap = function() ns.Camera.Swap() end,
		mount = function() mounted = not mounted ns.Fire("PLAYER_MOUNT_DISPLAY_CHANGED") end, talk = function() speak(true) end, silence = function() speak(false) end,
		door = function() indoors = not indoors ns.Fire("ZONE_CHANGED_INDOORS") end, auto = function() ns.Camera.AutoRun(not ns.Camera.autorun) end,
		pinch = function() yards = yards > 5 and 1 or 15 end, wide = function() ns.Set("cameraDistance", ns.Get("cameraDistance") == 250 and 50 or 250) end,
		tilt = function() ns.Set("cameraTilt", ns.Get("cameraTilt") == "off" and "strong" or "off") end, mode = function() ns.Set("cameraDrag", ns.Get("cameraDrag") == "hold" and "letgo" or "hold") end,
		side = function() ns.Set("cameraSide", ns.Get("cameraSide") == "off" and "left" or "off") end, pad = function() ns.SetSession(ns.SessionKind() ~= "touch", ns.SessionKind() == "touch" and "pad" or "touch") end,
	}
	local names = {}
	for name in pairs(THINGS) do names[#names + 1] = name end
	table.sort(names)
	start(fps, guess, { cameraSide = "left", cameraTilt = "strong" })
	local seed = fps * 10 + guess
	steps = {}
	local function random(n) seed = (seed * 1103515245 + 12345) % 2147483648 return math.floor(seed / 65536) % n + 1 end
	for _ = 1, 200 do
		local name = names[random(#names)]
		steps[#steps + 1] = name
		THINGS[name]()
		sim.run(random(12) / 10)
	end
	-- Each by itself, to its end, and nothing runs at rest.
	start(fps, guess, { cameraSide = "left", cameraTilt = "strong" })
	for _, name in ipairs({ "pick", "switch", "drag", "release", "swap", "mount", "mount", "door", "door", "talk", "silence", "pinch", "pinch", "wide", "kill" }) do
		THINGS[name]() sim.run(4)
		assert(#clock.movers() == 0 and game.heard, name .. ": at rest" .. at)
	end
	-- Both turns wanted: the one goes before the other comes.
	pick(near(0, 30)) sim.run(2) speak(true) sim.run(2) assert(not on() and num(TALK) == 1 and num(TALK_YAW) == 1, "talking" .. at)
	speak(false) sim.run(2) assert(on() and temp[TALK] == nil and temp[TALK_YAW] == nil, "after it" .. at)
	-- A very long frame is one step, not a jump.
	pick(nil) sim.run(2) pick(near(0, 30)) tick(0.05) tick(3) assert(num(YAW) < 0.15, "a hitch" .. at)
end end

-- 12. Nothing of ours is held, and no timer is left, where the turn has no business.
local function quiet(what, looks)
	sim.run(3)
	for name in pairs(TURN) do assert(temp[name] == nil, what .. ": " .. name) end
	assert(clock.left() == (looks or 0) and #clock.movers() == 0, what .. ": a timer")
end
local function drag() ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") world.down = true sim.run(1) ns.Fire("GLOBAL_MOUSE_UP", "LeftButton") world.down = false end
start(20, 1, { cameraFocus = "off" }) pick(near(0, 20)) sim.stick(0, 1) drag() quiet("both rows off", 1)
start(20, 1, { cameraSide = "off", cameraSoft = "lock" }) pick(near(0, 20)) sim.stick(0, 1) drag() quiet("the camera off") assert(writes == 0)
start(20, 1) pick(near(0, 20)) drag() ns.SetSession(false, "pad") quiet("a controller", 1) drag() quiet("a controller, a drag", 1)
start(20, 1) pick(near(0, 20)) drag() world.addons = { DynamicCam = true } ns.Fire("ADDON_LOADED", "DynamicCam") before = nil quiet("another camera addon") drag() quiet("and a drag")
start(20, 1) pick(near(0, 20)) ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") sim.run(0.5) ns.Fire("ADDONS_UNLOADING", false) before = nil ns.Fire("PLAYER_TARGET_CHANGED") quiet("a logout during a drag")

-- In the middle of an ease as well, and the window of the game hears again.
start(20, 1, { cameraSide = "left" }) pick(near(0, 20)) sim.run(0.3) ns.Camera.Swap() sim.run(0.2) assert(#clock.movers() == 1)
ns.Fire("ADDONS_UNLOADING", false) assert(next(temp) == nil and #clock.movers() == 0) before = nil quiet("a logout in an ease") assert(game.heard)

-- 13. A client that calls the switch secure: it stays on in a fight, and nothing is blocked.
start(20, 1) pick(near(0, 20)) secure = true world.fight(true) ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") world.down = true sim.run(1) assert(on() and num(YAW) == 0, "on, without any strength") ns.Fire("GLOBAL_MOUSE_UP", "LeftButton") world.down = false sim.run(2) assert(num(YAW) == 0.7) world.fight(false)

-- 14. /fgo cam: a number at once and kept, nothing outside its range, and back.
start(20, 1) pick(near(0, 20))
local function cam(text) world.prints = {} SlashCmdList.FTUI("cam" .. (text and " " .. text or "")) return tostring(world.prints[#world.prints]) end
assert(cam():find("lock 0.7, gentle 0.35, pitch 0, holdDrag 0.35, in 0.75, out 0.35, drag 0.15, dip 0.25, side 0.35, back 0.8, backGentle 1.5, hold 0.1, soft 0.5, follow keep", 1, true), cam())
sim.run(1) cam("lock 0.8") sim.run(1) assert(num(YAW) == 0.8 and ForeverGoDB.cameraTune.lock == 0.8, "at once, and kept")
for _, wrong in ipairs({ "lock 2", "lock -1", "lock", "lock x", "lock nan", "lock inf", "back 6", "hold 0.01", "hold 1", "soft 4", "follow maybe", "swing 1", "auto 1", "holdDrag 2", "in 0", "side 9", "drag 0" }) do cam(wrong) end
assert(ForeverGoDB.cameraTune.lock == 0.8 and next(ForeverGoDB.cameraTune, next(ForeverGoDB.cameraTune)) == nil, "refused")
cam("pitch 0.3") assert(GetCVar(PITCH) == "0.3")
cam("backGentle 2") assert(ForeverGoDB.cameraTune.backGentle == 2, "capitals")
ns.Set("cameraFocus", "gentle") cam("gentle 0.9") sim.run(2) assert(num(YAW) == 0.9) ns.Set("cameraFocus", "lock")
cam("follow off") assert(GetCVar(STICK) == "0" and GetCVar(PAD_STICK) == "0" and on(), "follow off") sim.run(1)
cam("follow on") sim.run(1) assert(GetCVar(STICK) == "1" and GetCVar(PAD_STICK) == "1" and not on(), "follow on: in place of the lock")
ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") world.down = true sim.run(0.5) assert(GetCVar(STICK) == "0" and not on(), "and rests like it") ns.Fire("GLOBAL_MOUSE_UP", "LeftButton") world.down = false sim.run(1) assert(GetCVar(STICK) == "1")
pick(nil) assert(temp[STICK] == nil and temp[PAD_STICK] == nil, "only with an enemy") pick(near(0, 20))
cam("reset") sim.run(1) assert(ForeverGoDB.cameraTune == nil and num(YAW) == 0.7 and on() and temp[STICK] == nil, "reset")

-- 15. The Debug Log: each change with its reason, a line a second, the sum at the end, never a name. Without it nothing runs.
local said = {}
start(35, 3) pick(near(0, 20)) sim.run(2) assert(clock.left() == 1, "no log, no timer but the look at the zoom")
local debug = ns.Debug
ns.Debug = function(part, text, ...) if part == "cam" then said[#said + 1] = text end return debug(part, text, ...) end
UnitName = function() return "Hogger" end
ns.SetDebug(true)
local function count(what) local n = 0 for _, line in ipairs(said) do if line:find(what, 1, true) then n = n + 1 end end return n end
assert(count("target lock, soft target off, drag letgo") == 1 and count("secure=false") == 1 and count("turn on: on, real lock") == 1, table.concat(said, "\n"))
said = {} sim.run(5) assert(#said >= 4 and #said <= 6 and count("real lock, turn on") == #said, "one a second: " .. table.concat(said, "\n"))
drag() sim.run(1) assert(count("turn off: drag") == 1 and count("turn off: back") == 1 and count("turn on: on") == 1, table.concat(said, "\n"))
ns.Camera.AutoRun(true) ns.Camera.AutoRun(false) assert(count("turn off: autorun") == 1)
world.units.target.dead = true ns.Fire("UNIT_FLAGS", "target") assert(count("turn off: dead") == 1 and count("enemy over") == 1 and count("drags 1") == 1, table.concat(said, "\n"))
pick(near(0, 20)) sim.run(3) said = {} pick(near(5, 20)) assert(count("enemy over") == 1, "the next one is counted alone")
ns.Set("cameraFocus", "off") assert(count("turn off: setting") == 1, table.concat(said, "\n"))
ns.Set("cameraFocus", "lock") ns.SetDebug(false) said = {} sim.run(3) assert(#said == 0 and clock.left() == 1, "the log off: nothing runs")
-- An ease is two lines, its start and its end, and none for its frames. In "Hold on" a drag switches nothing off.
start(35, 3, { cameraDrag = "hold" }) pick(near(0, 20)) sim.run(2)
local parts = {}
local log = ns.Debug
ns.Debug = function(part, text, ...) if part == "cam" then said[#said + 1] = text end parts[#parts + 1] = part .. " " .. text return log(part, text, ...) end
ns.SetDebug(true) assert(count("drag hold") == 1, table.concat(said, "\n"))
local set = C_CVar.SetTempCVar
C_CVar.SetTempCVar = function(name, value) set(name, value) ns.Fire("CVAR_UPDATE", name, value) end
said, parts = {}, {} drag() sim.run(1)
assert(count("turn 0.70 to 0.35") == 1 and count("turn at 0.35") == 1 and count("turn 0.35 to 0.70") == 1 and count("turn at 0.70") == 1 and count("turn off") == 0, table.concat(said, "\n"))
for _, line in ipairs(parts) do assert(not line:find("test_camera", 1, true), "a line for a frame: " .. line) end
ns.Set("cameraTilt", "light") sim.run(1)
local heard = false
for _, line in ipairs(parts) do heard = heard or line:find("DynamicPitch", 1, true) ~= nil end
assert(heard, "the other settings are still in the log")
for _, line in ipairs(ForeverGoDB.debug and ForeverGoDB.debug.log or {}) do assert(not tostring(line):find("Hogger"), "a name") end

io.write("camerafocus_spec ok\n")
