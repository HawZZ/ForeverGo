-- A simulated character, camera and enemy for the camera specs. Not a spec itself.
--   local sim = dofile("app/src/test/lua/camera_sim.lua").new({ fps = 20, cvar = GetCVar, fire = function(event, ...) ns.Fire(event, ...) end })
--   sim.install()                          MoveView*, FlipCameraYaw and C_NamePlate as globals, all working on this sim
--   sim.stick(0, 1)  sim.drag(-90)  sim.autorun(true)  sim.run(2, function(s) ... end)
-- Angles in degrees, clockwise, 0 is north; places in yards. What is measured and what is a guess: see each part.
local Sim = {}

local RUN, BACK, PLATES, YAW_DEFAULT = 7, 4.5, 45, 180
local function dir(yaw) return math.sin(math.rad(yaw)), math.cos(math.rad(yaw)) end
local function wrap(a) return (a + 180) % 360 - 180 end
Sim.wrap = wrap

function Sim.new(spec)
	local cvar = spec.cvar or function() end
	local fire = spec.fire or function() end
	local sim = { fps = spec.fps or 35, now = 0, x = 0, y = 0, yaw = 0, facing = 0, zoom = 15, side = 0, fov = 90, combat = false, plates = true, enemy = nil, moving = false, pad = false, buttons = {}, left = 0, right = 0 }
	local stickX, stickY, dragging, auto, stickAt = 0, 0, 0, false, nil
	local looking = false

	local function look(on, button)
		if looking == on then return end

		looking = on
		fire(("PLAYER_%s_%s"):format(on and "STARTED" or "STOPPED", button == "RightButton" and "TURNING" or "LOOKING"))
	end

	-- Measured on a phone (Debug Log of Dev 285): while the client has the gamepad in use it is in a look of its own. The look starts just
	-- before GAME_PAD_ACTIVE_CHANGED, a drag meanwhile brings no look event, and it goes on after the stick is let go.
	local function setPad(on)
		if sim.pad == on then return end

		if on then look(false) end
		sim.pad = on
		look(on)
		fire("GAME_PAD_ACTIVE_CHANGED", on)
	end

	function sim.stick(x, y)
		stickX, stickY = x, y
		if x ~= 0 or y ~= 0 then setPad(true) else stickAt = sim.now end
	end

	function sim.autorun(on) auto = on end

	-- rate: degrees a second, above 0 looks to the right; nil ends the drag. Auto-run drags with the right button, as the app does.
	function sim.drag(rate)
		local button = sim.button or (auto and "RightButton" or "LeftButton")
		if rate and not sim.button then
			sim.button = button
			fire("GLOBAL_MOUSE_DOWN", button)
			if not sim.pad then look(true, button) end
		elseif not rate and sim.button then
			sim.button = nil
			fire("GLOBAL_MOUSE_UP", button)
			if not sim.pad then look(false, button) end
		end
		dragging = rate or 0
	end

	-- The enemy on the screen: -1 the left edge, 0 the middle, 1 the right edge. nil: behind the camera. No addon can know this number: it
	-- is here for the spec to judge by.
	function sim.at(unit)
		unit = unit or sim.enemy
		if not unit then return end

		local fx, fy = dir(sim.yaw)
		local rx, ry = unit.x - (sim.x - fx * sim.zoom + fy * sim.side), unit.y - (sim.y - fy * sim.zoom - fx * sim.side)
		local depth = rx * fx + ry * fy
		if depth <= 0.1 then return end

		return (rx * fy - ry * fx) / depth / math.tan(math.rad(sim.fov / 2))
	end

	function sim.visible(unit)
		local x = sim.at(unit)
		return x ~= nil and math.abs(x) <= 1
	end

	function sim.distance(unit)
		unit = unit or sim.enemy
		return math.sqrt((unit.x - sim.x) ^ 2 + (unit.y - sim.y) ^ 2)
	end

	-- How far the camera is turned away from the line to the enemy.
	function sim.off(unit)
		unit = unit or sim.enemy
		return wrap(math.deg(math.atan2 and math.atan2(unit.x - sim.x, unit.y - sim.y) or math.atan(unit.x - sim.x, unit.y - sim.y)) - sim.yaw)
	end

	local function walk(dt)
		local x, y, speed = stickX, stickY, RUN
		sim.moving = x ~= 0 or y ~= 0 or auto
		if not sim.moving then return end

		local way
		if x == 0 and y == 0 then way = sim.facing
		else
			-- The stick goes by the camera (GamePadAnalogMovement). Out of a fight the character faces where it runs; in a fight, where the
			-- camera looks, unless the stick is past GamePadFaceMovementMaxAngleCombat.
			local angle = math.deg(math.atan2 and math.atan2(x, y) or math.atan(x, y))
			way = sim.yaw + angle
			local strafes = sim.combat and math.abs(angle) <= 105
			sim.facing = strafes and sim.yaw or way
			if strafes and math.abs(angle) > 90 then speed = BACK end
			speed = speed * math.min(1, math.sqrt(x * x + y * y))
		end
		local dx, dy = dir(way)
		sim.x, sim.y = sim.x + dx * speed * dt, sim.y + dy * speed * dt
	end

	local function turn(dt)
		local was = sim.yaw
		-- MoveView: the speed is a share of cameraYawMoveSpeed, both ways add up, and only Stop or 0 ends one. Left looks to the right.
		local rate = (sim.left - sim.right) * (tonumber(cvar("cameraYawMoveSpeed")) or YAW_DEFAULT)
		sim.yaw = sim.yaw + (rate + dragging) * dt
		-- A GUESS: nobody documents how fast the client's focus turns, nor whether strength 1 holds while the character runs.
		if sim.enemy and cvar("test_cameraTargetFocusEnemyEnable") == "1" then
			local strength = tonumber(cvar("test_cameraTargetFocusEnemyStrengthYaw")) or 0.5
			sim.yaw = sim.yaw + sim.off() * strength * (1 - math.exp(-(spec.focus or 3) * dt))
		end
		sim.turned = wrap(sim.yaw - was) / dt
		-- GamePadTurnWithCamera 3: in a fight the camera takes the character along, standing too.
		if sim.combat and sim.pad or sim.button == "RightButton" then sim.facing = sim.yaw end
	end

	function sim.step()
		local dt = 1 / sim.fps
		sim.now = sim.now + dt
		-- The stick is at rest and the mouse takes over (GamePadOverlapMouseMs, 2 s; when exactly it changes is a guess).
		if sim.pad and stickX == 0 and stickY == 0 and sim.button and sim.now - (stickAt or 0) > 2 then setPad(false) look(true, sim.button) end
		local was = sim.moving
		walk(dt)
		if was ~= sim.moving then fire(sim.moving and "PLAYER_STARTED_MOVING" or "PLAYER_STOPPED_MOVING") end
		turn(dt)
		if sim.enemy and sim.enemy.move then sim.enemy.move(sim.enemy, dt, sim) end
		if spec.update then spec.update(dt) end
	end

	-- each(sim, seconds since the start of this run) after every frame
	function sim.run(seconds, each)
		for i = 1, math.floor(seconds * sim.fps + 0.5) do
			sim.step()
			if each then each(sim, i / sim.fps) end
		end
	end

	function sim.install()
		MoveViewLeftStart = function(speed) sim.left = speed or 1 end
		MoveViewRightStart = function(speed) sim.right = speed or 1 end
		MoveViewLeftStop = function() sim.left = 0 end
		MoveViewRightStop = function() sim.right = 0 end
		FlipCameraYaw = function(angle) sim.yaw = sim.yaw + angle end
		-- A plate is there or not; where it is, the client refuses to say.
		local plate = setmetatable({}, { __index = function(_, key)
			if key == "IsForbidden" then return function() return false end end
			if key == "IsAnchoringRestricted" then return function() return true end end
			if tostring(key):find("^Get") or key == "Intersects" or key == "IsMouseOver" then return function() error("Can't measure restricted regions", 2) end end
		end })
		local function there(unit) return unit == "target" and sim.enemy and sim.plates and sim.distance() <= PLATES and sim.visible() end
		C_NamePlate = { GetNamePlateForUnit = function(unit) if there(unit) then return plate end end }
	end

	return sim
end

-- Real time for a grid_world: C_Timer in the order of its times, and the OnUpdate of Camera.lua's frame.
--   local clock = Sim.clock(world)   clock.loading = true while the addon loads: then every timer runs at once, as in the other specs.
--   clock.tick(dt)  clock.run(seconds, fps, each)  clock.reset()   clock.due: the timers left. clock.movers(): that frame while it is shown.
function Sim.clock(world)
	local clock = { due = {}, loading = false }
	C_Timer.After = function(seconds, fn)
		if clock.loading then return fn() end

		clock.due[#clock.due + 1] = { world.now + seconds, fn }
	end
	C_Timer.NewTicker = function(seconds, fn)
		local on = true
		local function again()
			if not on then return end

			fn()
			clock.due[#clock.due + 1] = { world.now + seconds, again, function() return on end }
		end
		clock.due[#clock.due + 1] = { world.now + seconds, again, function() return on end }
		return { Cancel = function() on = false end }
	end
	local own, of
	local logs = {}
	function clock.reset() clock.due, own = {}, nil end
	-- A ticker that was cancelled is none.
	function clock.left()
		local n = 0
		for _, entry in ipairs(clock.due) do if not entry[3] or entry[3]() then n = n + 1 end end
		return n
	end
	function clock.movers()
		if of ~= #world.frames or not own then
			of, own, logs = #world.frames, {}, {}
			for _, f in ipairs(world.frames) do
				local script = f.scripts and f.scripts.OnUpdate
				local source = script and debug.getinfo(script, "S").source or ""
				if source:find("ForeverGo/Camera.lua", 1, true) then own[#own + 1] = f elseif source:find("ForeverGo/CameraLog.lua", 1, true) then logs[#logs + 1] = f end
			end
		end
		local out = {}
		for _, f in ipairs(own) do if f.scripts.OnUpdate and f:IsShown() then out[#out + 1] = f end end
		return out
	end
	function clock.tick(dt)
		world.now = world.now + dt
		while true do
			local first
			for i, entry in ipairs(clock.due) do if entry[1] <= world.now and (not first or entry[1] < clock.due[first][1]) then first = i end end
			if not first then break end

			table.remove(clock.due, first)[2]()
		end
		for _, f in ipairs(clock.movers()) do f.scripts.OnUpdate(f, dt) end
		for _, f in ipairs(logs) do if f:IsShown() then f.scripts.OnUpdate(f, dt) end end
	end
	function clock.run(seconds, fps, each)
		fps = fps or 20
		for _ = 1, math.floor(seconds * fps + 0.5) do
			clock.tick(1 / fps)
			if each then each() end
		end
	end

	return clock
end

return Sim
