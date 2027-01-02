-- Run from the repo root: lua app/src/test/lua/camerasim_spec.lua
-- The simulated camera itself (camera_sim.lua): a camera spec is worth as much as this is right.
dofile("app/src/test/lua/guard.lua")
local Sim = dofile("app/src/test/lua/camera_sim.lua")
local function near(a, b, by, what) assert(a and math.abs(a - b) <= by, ("%s: %s, not %s"):format(what, tostring(a), b)) end

for _, fps in ipairs({ 20, 35 }) do
	local cvars, log = {}, {}
	local function new()
		log = {}
		local sim = Sim.new({ fps = fps, cvar = function(name) return cvars[name] end, fire = function(event, on) log[#log + 1] = event .. (on == nil and "" or " " .. tostring(on)) end })
		sim.install()
		return sim
	end

	-- 1. A run goes where the camera looks, at 7 yards a second; the stick to the side runs to the side.
	local sim = new()
	sim.stick(0, 1)
	sim.run(2)
	near(sim.y, 14, 0.01, "forward") near(sim.x, 0, 0.01, "straight")
	sim.stick(1, 0)
	sim.run(1)
	near(sim.x, 7, 0.01, "to the side") near(sim.facing, 90, 0.01, "faces where it runs") near(sim.yaw, 0, 0.01, "the camera stays")

	-- 2. In a fight it strafes instead, and the camera takes it along.
	sim.combat = true
	sim.run(0.5)
	near(sim.facing, 0, 0.01, "strafes")
	sim.stick(0, 0)
	sim.drag(90)
	sim.run(1)
	near(sim.facing, sim.yaw, 0.01, "turns with the camera")

	-- 3. Where the enemy is: in front, right, left, behind.
	sim = new()
	sim.enemy = { x = 0, y = 10 }
	near(sim.at(), 0, 0.001, "in front")
	sim.enemy.x = 10
	assert(sim.at() > 0 and sim.visible() and sim.off() > 0, "right")
	sim.enemy.x = -10
	assert(sim.at() < 0 and sim.off() < 0, "left")
	sim.enemy.x, sim.enemy.y = 0, -30
	assert(sim.at() == nil and not sim.visible(), "behind")

	-- 4. MoveView: a share of 180 degrees a second, left looks right, both add up, and it turns until it is stopped.
	sim = new()
	MoveViewLeftStart(0.5)
	sim.run(1)
	near(sim.yaw, 90, 0.01, "half speed")
	MoveViewRightStart(0.5)
	sim.run(1)
	near(sim.yaw, 90, 0.01, "one against the other")
	MoveViewLeftStop()
	sim.stick(0, 1)
	sim.run(1)
	near(sim.yaw, 0, 0.01, "a run does not stop it")
	MoveViewRightStop()
	sim.run(1)
	near(sim.yaw, 0, 0.01, "stopped")

	-- 5. What the phone's log shows: the stick alone is a look, a drag meanwhile is none, and it outlasts the stick.
	sim = new()
	sim.stick(0, 1)
	sim.run(1)
	sim.drag(90) sim.run(0.2) sim.drag()
	sim.stick(0, 0)
	sim.run(1)
	assert(table.concat(log, ",") == "PLAYER_STARTED_LOOKING,GAME_PAD_ACTIVE_CHANGED true,PLAYER_STARTED_MOVING,GLOBAL_MOUSE_DOWN LeftButton,GLOBAL_MOUSE_UP LeftButton,PLAYER_STOPPED_MOVING", table.concat(log, ","))
	sim = new()
	sim.drag(90) sim.run(0.2) sim.drag()
	assert(table.concat(log, ",") == "GLOBAL_MOUSE_DOWN LeftButton,PLAYER_STARTED_LOOKING,GLOBAL_MOUSE_UP LeftButton,PLAYER_STOPPED_LOOKING", table.concat(log, ","))

	-- 6. Without help a run past the enemy, and a circle round it, lose it.
	for _, stick in ipairs({ { 0, 1 }, { 1, 0 } }) do
		sim = new()
		sim.enemy = { x = 3, y = 8 }
		sim.stick(stick[1], stick[2])
		sim.run(6)
		assert(not sim.visible(), "lost")
	end

	-- 7. Held by a turn that knows the way, the stick to the side is a circle: the distance stays and the enemy is in front.
	sim = new()
	sim.enemy = { x = 0, y = 10 }
	sim.stick(1, 0)
	sim.run(8, function(s) s.yaw = s.yaw + s.off() near(s.distance(), 10, 3, "the circle") assert(s.visible(), "in view") end)

	-- 8. A plate is there or not, and never tells where it is.
	sim = new()
	sim.enemy = { x = 0, y = 10 }
	assert(C_NamePlate.GetNamePlateForUnit("target") and not pcall(C_NamePlate.GetNamePlateForUnit("target").GetCenter))
	sim.enemy.y = 60
	assert(not C_NamePlate.GetNamePlateForUnit("target"), "too far")
	sim.enemy.y, sim.plates = 10, false
	assert(not C_NamePlate.GetNamePlateForUnit("target"), "switched off")
end
print("camerasim_spec ok")
