-- Run from the repo root: lua app/src/test/lua/camerafocus_spec.lua
-- When the turn towards an enemy (ForeverGo/Camera.lua) is on and when it rests, in a simulated run (camera_sim.lua) at 20 and 35 frames a
-- second, and that nothing of ours moves the view within one frame. This proves our switching, not the client: how fast its focus turns is a guess, so each runs with a slow and a quick one.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
local Sim = dofile("app/src/test/lua/camera_sim.lua")
for _, name in ipairs({ "Quests", "Upright", "Hub", "HubSettings" }) do table.insert(world.FILES, name) end

local SIDE, TILT, TALK, TALK_YAW = "test_cameraOverShoulder", "test_cameraDynamicPitch", "test_cameraTargetFocusInteractEnable", "test_cameraTargetFocusInteractStrengthYaw"
local FOCUS, YAW, PITCH = "test_cameraTargetFocusEnemyEnable", "test_cameraTargetFocusEnemyStrengthYaw", "test_cameraTargetFocusEnemyStrengthPitch"
local PAD = "test_cameraDynamicPitchBaseFovPad"
local STICK, PAD_STICK = "CameraFollowOnStick", "GamepadCameraFollowOnStick"
local OWN = { [FOCUS] = "0", [YAW] = "0.5", [PITCH] = "0.4", [STICK] = "0", [PAD_STICK] = "1", cameraYawMoveSpeed = "180", [TALK_YAW] = "1", test_cameraTargetFocusInteractStrengthPitch = "0.75", [PAD] = "0.4" }
local TURN = { [FOCUS] = true, [YAW] = true, [PITCH] = true, [STICK] = true, [PAD_STICK] = true }

-- The client ------------------------------------------------------------------------------------------------------------
local clock = Sim.clock(world)
local temp, writes, secure, wrote = {}, 0, false, false
-- Auto-run, the saddle and what gives everything back may end a turn at once.
local cut = false
-- The turn was ended at once in this frame: the next rise begins at 0, unless it gets back what it had in the last one (before).
local ended, before = false, nil
-- What put() found wrong, for the next frame to say: an error in a listener is swallowed.
local bad
-- The game's window about experimental settings: whether it would hear of a change.
local game = { heard = true }
function game:UnregisterEvent() self.heard = false end
function game:RegisterEvent() self.heard = true end
function GetFramesRegisteredForEvent() if game.heard then return game end end
GetCurrentKeyBoardFocus = function() end
UnitGUID = function(unit) return world.units[unit] end
TargetUnit = function() error("never") end
Enum = { InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 }, SpellBookSpellBank = { Player = 0 }, SpellBookItemType = { Spell = 1 } }
GetCVar = function(name) return temp[name] or OWN[name] or name:find("amera") and "0" or name == "SoftTargetForce" and "0" or "1" end
local function put(name, value)
	if secure and world.combat and name == FOCUS then bad = "blocked in a fight" end
	local was = GetCVar(name)
	temp[name] = value
	if name == TILT and GetCVar(name) ~= was and not cut and math.abs(GetCVar(PAD) - 0.25) > 0.0051 then bad = "the tilt switched at " .. GetCVar(PAD) end
	-- A switch for a turn is thrown at no strength.
	local pull = name == FOCUS and YAW or name == TALK and TALK_YAW
	if pull and GetCVar(name) ~= was and not cut and tonumber(GetCVar(pull)) > 0.01 then bad = name .. " " .. GetCVar(name) .. " at " .. GetCVar(pull) end
	-- Given back the other way round, or the player's own strength would pull for a moment.
	if name == YAW and value == nil and GetCVar(FOCUS) == "1" then bad = "the strength given back before the switch" end
	if name:find("^test_") then wrote = true if game.heard then bad = "the window hears of " .. name end end
	if TURN[name] then writes = writes + 1 end
	if name == YAW and (tonumber(value) == 0 or before and tonumber(value) == before.yaw) then ended = tonumber(value) == 0 end
end
C_CVar = { GetCVar = GetCVar, SetTempCVar = function(name, value) put(name, tostring(value)) end, RemoveTempCVar = function(name) put(name, nil) end, GetCVarInfo = function(name) return GetCVar(name), "0", false, false, false, secure and name == FOCUS, false end }
local under, loose, moving = nil, false, false
GetMouseFoci = function() return { under or WorldFrame } end
IsTargetLoose = function() return loose end
IsPlayerMoving = function() return moving end
local mounted, yards, indoors = false, 15, false
IsMounted, GetCameraZoom, IsIndoors = function() return mounted end, function() return yards end, function() return indoors end

-- The player's book: a passive one, one for friends, a shot, and a melee ability, the only one that is asked about.
local MELEE, reach, asked = 1752, nil, 0
local BOOK = { { spellID = 1, itemType = 1, isPassive = true }, { spellID = 2, itemType = 1 }, { spellID = 3, itemType = 1 }, { spellID = MELEE, itemType = 1 } }
C_SpellBook = { GetNumSpellBookSkillLines = function() return 1 end, GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #BOOK } end, GetSpellBookItemInfo = function(i) return BOOK[i] end }
C_Spell.IsSpellHarmful = function(id) return id ~= 2 end
C_Spell.IsAutoRepeatSpell = function(id) return id == 5 end
C_Spell.GetSpellInfo = function(id) return { maxRange = (id == MELEE or id == 2) and 5 or 30, castTime = id == 4 and 5000 or 0 } end

-- Every frame of every test: no step wider than this, and no tilt switched away from its mild place.
local function num(name) return tonumber(GetCVar(name)) end
-- What section 11 did so far, for a message.
local steps = {}
local function look() return { yaw = num(YAW), side = num(SIDE), talk = num(TALK_YAW), focus = num(FOCUS), speaks = num(TALK), tilt = num(TILT), pad = num(PAD) } end
local function tick(dt)
	local was, told, from = before, wrote, ended and 0
	ended = false
	assert(not bad, bad)
	wrote = false
	clock.tick(dt)
	-- The client may tell of a change a frame later.
	assert(not told or not game.heard, "the window hears of the frame before")
	local now = look()
	before = now
	if not was or cut then return end

	local function near(a, b, most, what) assert(math.abs(a - b) <= most + 0.0101, ("%s: %.3f to %.3f in a frame, %s"):format(what, a, b, table.concat(steps, " "):sub(-80))) end
	if was.focus == 1 and now.focus == 1 then near(from or was.yaw, now.yaw, 0.08, "the turn") end
	if was.speaks == 1 and now.speaks == 1 then near(was.talk, now.talk, 0.08, "the turn to an NPC") end
	near(was.side, now.side, 0.25, "the offset")
	assert(not (now.focus == 1 and now.speaks == 1), "two turns at once")
	near(was.pad, now.pad, was.tilt == 1 and now.tilt == 1 and 0.08 or 1, "the tilt")
end

local ns, sim
-- Each start hooks anew: a hook on the one before would keep its whole world.
local hooked, hook = {}, hooksecurefunc
hooksecurefunc = function(t, ...)
	if type(t) == "string" and hooked[t] == nil then hooked[t] = _G[t] or false end
	return hook(t, ...)
end
local function on() return GetCVar(FOCUS) == "1" end
local function start(fps, guess, rows)
	for name, fn in pairs(hooked) do _G[name] = fn or nil end
	hooked = {}
	temp, under, loose, moving, secure, world.down, world.addons = {}, nil, false, false, false, false, nil
	mounted, yards, indoors, before, wrote, game.heard, cut, reach = false, 15, false, nil, false, true, false, nil
	clock.reset() clock.loading = true
	-- While it loads every timer runs at once, the one that lets the window hear again too.
	bad = nil
	ForeverGoDB, ForeverGoCharDB, world.units.target, world.units.softenemy, world.units.npc = nil, nil, nil, nil, nil
	ns = world.boot({ portrait = true, core = { "Line", "Debug", "Control", "Camera", "CameraZoom", "CameraLog", "Options", "Beacon" }, setup = function(n) n.WindowStrata = function() end end })
	clock.loading = false
	for key, value in pairs({ cameraSide = "right", cameraFocus = "lock" }) do ns.Set(key, rows and rows[key] or value) end
	for _, key in ipairs({ "cameraCast", "cameraSoft", "cameraDrag", "cameraTilt" }) do if rows and rows[key] then ns.Set(key, rows[key]) end end
	sim = Sim.new({ fps = fps, focus = guess, cvar = GetCVar, update = tick, fire = function(event, ...)
		if event == "GLOBAL_MOUSE_DOWN" then world.down = true elseif event == "GLOBAL_MOUSE_UP" then world.down = false end
		if event == "PLAYER_STARTED_MOVING" then moving = true elseif event == "PLAYER_STOPPED_MOVING" then moving = false end
		ns.Fire(event, ...)
	end })
	C_Spell.IsSpellInRange = function(id, unit)
		assert(id == MELEE, "asks about " .. id) asked = asked + 1
		if reach ~= nil then return reach end
		return sim.distance(world.units[unit]) <= 5
	end
	sim.run(3)
	writes = 0
end
-- The interface goes with it: the window of the game hears again at once.
local function unload() cut = true ns.Fire("ADDONS_UNLOADING", false) cut = false assert(game.heard) wrote = false end
-- give: by the client itself. A pick is a tap on the world, here in no time at all. press: on anything else.
local function give(unit) world.units.target, sim.enemy = unit, unit ns.Fire("PLAYER_TARGET_CHANGED") end
local function tap() ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") ns.Fire("GLOBAL_MOUSE_UP", "LeftButton") end
local function press() under = {} tap() under = nil end
local function pick(unit) tap() give(unit) end
local function near(x, y) return { enemy = true, x = x, y = y } end
-- Every targeting command of Blizzard's bindings, slash commands, secure buttons and menus, with a unit where it takes one: our target buttons
-- are macros of these, a party frame, a heal circle and the target frame's menu a TargetUnit.
local COMMANDS = {
	TargetUnit = "party1", AssistUnit = "party1", TargetNearest = false, TargetNearestEnemy = false, TargetNearestEnemyPlayer = true, TargetNearestFriend = false, TargetNearestFriendPlayer = false,
	TargetNearestPartyMember = false, TargetNearestRaidMember = false, TargetLastTarget = false, TargetLastEnemy = false, TargetLastFriend = false, TargetDirectionEnemy = 90, TargetDirectionFriend = 90,
}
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
	pick(near(0, 200)) sim.run(2) writes = 0
	sim.stick(0, 1)
	assert(share(10, on) >= 0.99 and writes == 0, "a run" .. at)

	-- 2. Round the enemy, with the stick to the side. Close up the pull is weak on purpose and may lose it, so only from farther away.
	for _, side in ipairs({ -1, 1 }) do
		start(fps, guess)
		pick(near(0, 10)) sim.run(2) writes = 0
		sim.stick(side, 0)
		local seen = share(10, function() return sim.visible() end)
		assert(writes == 0 and (guess == 1 or seen >= 0.95), ("a circle: seen %.2f"):format(seen) .. at)
	end

	-- 3. A drag in the run: the turn gives way to the hand, rests a moment after it and comes back.
	local PULL, WEAK = { lock = 0.6, gentle = 0.35 }, { lock = 0.3, gentle = 0.2 }
	for how, rest in pairs({ lock = 0.8, gentle = 1.5 }) do
		start(fps, guess, { cameraFocus = how })
		pick(near(0, 200)) sim.stick(0, 1) sim.run(2) assert(num(YAW) == PULL[how])
		sim.drag(60)
		-- 0.2 s is asked for; with 0.08 a frame it is eight of them for the strongest.
		assert(until_(function() return num(YAW) <= 0.05 end, 1) <= 0.1 + math.max(0.2, 8 / fps) + frame, how .. ": gone" .. at)
		sim.run(0.9) assert(not on() and ns.Camera.Dragging())
		sim.drag()
		local back = until_(on, 3)
		assert(back >= rest - 0.011 and back <= rest + frame, how .. ": back after " .. back .. at)
		local most = until_(function() return num(YAW) >= PULL[how] * 0.95 end, 3)
		assert(most >= 0.5 and most <= 0.9, how .. ": most of it after " .. most .. at)
		sim.run(1) assert(num(YAW) == PULL[how] and #clock.movers() == 0)
	end

	-- 3b. "Nudge": a drag changes nothing at all here, and what the app is told is only whether it has to hold one back.
	for how in pairs(PULL) do
		start(fps, guess, { cameraFocus = how, cameraDrag = "nudge" })
		assert(not ns.Camera.Nudging(), "nobody there")
		pick(near(0, 200)) sim.stick(0, 1) sim.run(2) writes = 0
		sim.drag(60) assert(share(2, on) == 1 and writes == 0 and num(YAW) == PULL[how] and ns.Camera.Dragging() and ns.Camera.Nudging(), "a nudge" .. at)
		sim.drag() assert(share(2, on) == 1 and writes == 0, "after it" .. at)
		-- Everything else rests it as before.
		cut = true sim.drag(60) sim.autorun(true) ns.Camera.AutoRun(true) assert(not on() and not ns.Camera.Nudging(), "auto-run" .. at)
		sim.run(0.5) sim.drag() assert(not on()) ns.Camera.AutoRun(false) sim.autorun(false) cut = false sim.run(2) assert(num(YAW) == PULL[how])
	end

	-- 3c. Within reach of a melee hit it is weaker: asked twice a second, and two answers count, not one.
	for how in pairs(PULL) do
		start(fps, guess, { cameraFocus = how })
		reach = false pick(near(0, 30)) sim.run(2) assert(num(YAW) == PULL[how])
		asked = 0 sim.run(5) assert(asked >= 9 and asked <= 11, "asked " .. asked) writes = 0
		for _ = 1, 6 do reach = not reach sim.run(0.5) end
		assert(writes == 0, "back and forth" .. at)
		reach = true assert(until_(function() return num(YAW) < PULL[how] end, 2) >= 0.5) sim.run(1) assert(num(YAW) == WEAK[how], how .. " near" .. at)
		reach = false sim.run(2.5) assert(num(YAW) == PULL[how], "far again")
		-- No answer, an answer the client keeps to itself, and no melee ability at all.
		C_Spell.IsSpellInRange = function() return nil end sim.run(2.5) assert(num(YAW) == WEAK[how], "no answer")
		reach = false C_Spell.IsSpellInRange = function() return false end sim.run(2.5) assert(num(YAW) == PULL[how])
		issecretvalue = function(value) return value == false end sim.run(2.5) issecretvalue = nil assert(num(YAW) == WEAK[how], "a secret")
		local book = BOOK BOOK = {} ns.Fire("SPELLS_CHANGED") pick(near(0, 30)) sim.run(2.5) assert(num(YAW) == WEAK[how], "no ability") BOOK = book ns.Fire("SPELLS_CHANGED")
		pick(nil) sim.run(4) asked = 0 sim.run(2) assert(asked == 0, "nobody there, nothing asked")
	end

	-- 3d. Another enemy: no dip. The last one dies: it fades, and the switch stays a while longer for the client's own ease.
	start(fps, guess)
	pick(near(0, 200)) sim.run(2) writes = 0 pick(near(20, 200)) assert(share(2, on) == 1 and writes == 0, "a switch" .. at)
	world.units.target.dead = true ns.Fire("UNIT_FLAGS", "target")
	local gone = until_(function() return num(YAW) == 0 end, 3) assert(gone >= 0.7 and gone <= 1.6, "fades in " .. gone .. at)
	local off = until_(function() return not on() end, 3) assert(off >= 1.5 - 0.011 and off <= 2.5, "off after " .. off .. at)
	pick(near(0, 200)) sim.run(2) pick(nil) sim.run(1.8) assert(on() and num(YAW) == 0) pick(near(0, 200)) assert(share(3, on) == 1 and num(YAW) == 0.6, "the next one in time" .. at)
	pick(nil) sim.run(5) assert(not on(), "and that one too")
	-- One within reach is taken for that at once.
	pick(near(0, 200)) sim.run(2) pick(near(0, 3)) sim.run(0.3) assert(num(YAW) < 0.55, "a near one next" .. at)
	-- Another goal on the way: the speed stays, so the view never stops for it.
	start(fps, guess) ns.Set("cameraSide", "left") sim.run(0.25)
	local one = num(SIDE) sim.step() local two = num(SIDE) ns.Set("cameraDistance", 125) sim.step()
	assert(two > one and num(SIDE) - two >= (two - one) * 0.8, "it stops on the way" .. at)

	-- 4. Taps: 40 ms each, twenty in five seconds. Also one that picks the enemy.
	start(fps, guess)
	pick(near(0, 200)) sim.stick(0, 1) sim.run(2) writes = 0
	local tapped = 0
	assert(share(5, function()
		local time = (sim.now + 1e-6) % 0.25
		if sim.button and time >= 0.04 then sim.drag() elseif not sim.button and time < 0.04 then sim.drag(0) tapped = tapped + 1 end
		return on()
	end) == 1 and writes == 0 and tapped >= 19, "taps" .. at)
	sim.drag() sim.run(2) writes = 0
	ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") sim.step() ns.Fire("GLOBAL_MOUSE_UP", "LeftButton") give(near(5, 200)) assert(on(), "the tap that picks another enemy" .. at)
	assert(share(2, on) == 1 and num(YAW) == 0.6, "and after it" .. at)

	-- 5. A tap by a second finger during a drag: up for 40 ms and down again.
	start(fps, guess)
	pick(near(0, 200)) sim.stick(0, 1) sim.run(1)
	sim.drag(60) sim.run(1) writes = 0
	sim.drag() sim.run(0.04) assert(not on()) sim.drag(60)
	assert(share(2, on) == 0 and writes == 0, "a second finger" .. at)
	sim.drag() sim.run(2.5) assert(num(YAW) == 0.6)

	-- 6. The event for the button that goes up is lost.
	start(fps, guess)
	pick(near(0, 200)) sim.stick(0, 1) sim.run(1)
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
	soft(near(0, 200))
	local after = until_(on, 2)
	assert(after >= 0.5 - 0.011 and after <= 0.5 + frame, "one stays" .. at) sim.run(2) assert(num(YAW) == 0.35)
	pick(near(5, 200)) sim.run(1.5) assert(on() and num(YAW) == 0.6, "a real one" .. at)
	world.units.softenemy, world.units.target.dead = nil, true ns.Fire("UNIT_FLAGS", "target") sim.run(4) assert(not on(), "dead" .. at)
	-- The client's own way to make a soft enemy the target.
	OWN.SoftTargetForce, loose = "1", true pick(near(0, 200)) assert(not on(), "a loose one rests" .. at)
	until_(on, 1) sim.run(2) assert(num(YAW) == 0.35, "and goes by its own row") OWN.SoftTargetForce, loose = nil, false

	-- 7b. The soft enemy the player attacks. Its own row, with the soft one off: nothing before the act, and no target is ever set.
	local function act(how) press() if how == "attack" then ns.Fire("PLAYER_ENTER_COMBAT") else ns.Fire("UNIT_SPELLCAST_SENT", "player", "", "cast-1", how or 3) end end
	local function offer(unit) world.units.softenemy, sim.enemy = unit, unit ns.Fire("PLAYER_SOFT_ENEMY_CHANGED") end
	local function fights(rows)
		start(fps, guess, rows or { cameraFocus = "off", cameraCast = "lock" })
		offer(near(0, 200)) sim.run(1)
	end
	for _, how in ipairs({ "attack", 3 }) do
		fights() assert(not on() and writes == 0, "only offered")
		world.fight(true) act(how) sim.run(2) assert(num(YAW) == 0.6, "it turns" .. at)
		sim.run(8) assert(num(YAW) == 0.6, "for the whole fight") world.fight(false)
	end
	-- Not by these: a spell for a friend, somebody else's, one the client keeps to itself, without a soft enemy, with a target.
	fights() act(2) ns.Fire("UNIT_SPELLCAST_SENT", "pet", "", "cast-1", 3) sim.run(1) assert(not on())
	issecretvalue = function(value) return value == 3 end act(3) issecretvalue = nil sim.run(1) assert(not on(), "a secret spell")
	offer(nil) act(3) act("attack") offer(near(0, 200)) sim.run(0.3) assert(not on()) sim.run(1) assert(not on(), "nobody offered")
	pick(near(5, 200)) act(3) act("attack") pick(nil) sim.run(1) assert(not on(), "a picked target")
	pick({ x = 0, y = 9 }) act("attack") pick(nil) sim.run(1) assert(not on(), "a picked friend")
	pick({ enemy = true, dead = true, x = 0, y = 9 }) act(3) sim.run(2) assert(num(YAW) == 0.6, "a dead target is none")
	-- Each end: dead, no longer offered, another one offered, a target picked, out of the fight.
	local function begins(rows) fights(rows) world.fight(true) act(3) sim.run(2) assert(num(YAW) == ((rows or {}).cameraCast == "gentle" and 0.35 or 0.6)) end
	local function ends(what, within) assert(until_(function() return num(YAW) < 0.5 end, within + 0.6) >= within - 0.02, what .. at) sim.run(5) assert(not on(), what .. ", over" .. at) end
	begins() world.units.softenemy.dead = true ns.Fire("UNIT_FLAGS", "softenemy") ends("dead", 0)
	begins() offer(nil) sim.run(0.4) assert(num(YAW) == 0.6, "nobody for a moment") ends("nobody", 0.1)
	begins() local mine = world.units.softenemy offer(nil) sim.run(0.3) offer(mine) sim.run(3) assert(num(YAW) == 0.6, "the same one again" .. at)
	offer(near(9, 200)) sim.run(0.3) offer(mine) sim.run(3) assert(num(YAW) == 0.6, "another one in between" .. at)
	offer(near(9, 200)) sim.run(0.3) assert(num(YAW) < 0.6, "it rests meanwhile") sim.run(4) assert(not on(), "another one")
	act("attack") sim.run(2) assert(num(YAW) == 0.6, "which is attacked")
	offer(near(0, 200)) act(3) assert(until_(function() return num(YAW) == 0.6 end, 3), "the next one at once") sim.run(3) assert(num(YAW) == 0.6)
	begins() world.fight(false) sim.run(2.9) assert(num(YAW) == 0.6, "a moment after the fight") ends("the fight is over", 0.1)
	begins() world.fight(false) sim.run(2) world.fight(true) sim.run(4) assert(num(YAW) == 0.6, "the next fight") world.fight(false)
	begins() ns.Fire("PLAYER_ENTERING_WORLD") before, bad = nil, nil sim.run(1) assert(not on(), "a loading screen") world.fight(false)
	begins() ns.Set("cameraFocus", "gentle") pick(near(5, 200)) sim.run(2) assert(num(YAW) == 0.35, "a target goes by its own row") pick(nil) sim.run(5) assert(not on(), "and the other is forgotten") world.fight(false)
	begins() ns.Set("cameraCast", "off") sim.run(3) assert(not on(), "its row switched off") world.fight(false)
	begins({ cameraFocus = "off", cameraSoft = "gentle", cameraCast = "lock" }) ns.Set("cameraCast", "off") sim.run(3) assert(num(YAW) == 0.35, "then it is a soft one") world.fight(false)
	-- No fight came of it; a long cast is waited for.
	fights() act(3) sim.run(2.9) assert(num(YAW) == 0.6) sim.run(5) assert(not on(), "no fight")
	fights() act(4) sim.run(7) assert(num(YAW) == 0.6, "still casting") world.fight(true) sim.run(4) assert(num(YAW) == 0.6) world.fight(false)
	-- The client does not say who it is: another offer is another enemy.
	local guid = UnitGUID UnitGUID = function() return "secret" end issecretvalue = function(value) return value == "secret" end
	begins() mine = world.units.softenemy ns.Fire("UNIT_FLAGS", "softenemy") sim.run(1) assert(num(YAW) == 0.6) offer(nil) offer(mine) sim.run(5) assert(not on(), "a secret enemy" .. at)
	act(3) sim.run(2) assert(num(YAW) == 0.6) issecretvalue, UnitGUID = nil, guid world.fight(false)
	-- From the soft row's strength up without a stop, and with its own row off it is a soft one as before.
	begins({ cameraFocus = "off", cameraSoft = "gentle", cameraCast = "lock" }) world.fight(false)
	fights({ cameraFocus = "off", cameraSoft = "gentle", cameraCast = "lock" }) sim.run(1) assert(num(YAW) == 0.35) act("attack")
	local low = 1 sim.run(1.5, function() low = math.min(low, num(YAW)) end) assert(low >= 0.35 and num(YAW) == 0.6, "up from there" .. at)
	sim.run(5) assert(num(YAW) == 0.35, "and back to it")
	fights({ cameraFocus = "off", cameraSoft = "gentle" }) sim.run(1) world.fight(true) writes = 0 act(3) sim.run(2) assert(num(YAW) == 0.35 and writes == 0, "its row off") world.fight(false)
	-- Everything else as for a target: near, a nudge, a drag, auto-run.
	begins({ cameraFocus = "off", cameraCast = "lock", cameraDrag = "nudge" }) writes = 0 sim.drag(60) sim.run(1) assert(writes == 0 and ns.Camera.Nudging(), "a nudge") sim.drag()
	reach = true sim.run(2) assert(num(YAW) == 0.3, "near") reach = nil world.fight(false)
	begins({ cameraFocus = "off", cameraCast = "gentle" }) sim.drag(60) sim.run(1) assert(not on(), "a drag") sim.drag() sim.run(3) assert(num(YAW) == 0.35)
	cut = true ns.Camera.AutoRun(true) assert(not on(), "auto-run") ns.Camera.AutoRun(false) cut, before = false, nil world.fight(false)
	-- The client's own way to make a soft enemy the target.
	start(fps, guess, { cameraFocus = "off", cameraCast = "lock" }) OWN.SoftTargetForce, loose = "1", true pick(near(0, 200)) sim.run(1) assert(not on()) world.fight(true) act(3) sim.run(2) assert(num(YAW) == 0.6, "a loose one") sim.enemy.dead = true ns.Fire("PLAYER_TARGET_DIED") sim.run(4) assert(not on()) world.fight(false)
	OWN.SoftTargetForce, loose = nil, false

	-- 7c. After a kill the client has the next enemy for its target at once, and its pull goes there. With the soft row off the view stays where
	-- it is, until the player acts on that one. Dev 291 let it swing over for more than a second. force: the client's loose targets.
	local function kills(force, how, rows)
		start(fps, guess, rows or { cameraFocus = "lock", cameraCast = "lock" })
		OWN.SoftTargetForce, loose = force and "1" or "0", force
		local a = near(0, 20)
		if how == "pick" then loose = false pick(a) else world.units.softenemy = a give(force and a or nil) sim.enemy = a ns.Fire("PLAYER_SOFT_ENEMY_CHANGED") sim.run(1) press() act(how) end
		world.fight(true) sim.run(3) assert(num(YAW) == 0.6, "the first one" .. at)
		return a
	end
	local function next_(a, force, told, given)
		-- The press that kills is for the one that dies. Only its death tells them apart.
		if told then press() sim.run(0.1) end
		a.dead = true if told then ns.Fire("UNIT_FLAGS", "target") ns.Fire("UNIT_FLAGS", "softenemy") ns.Fire("PLAYER_TARGET_DIED") end
		local b = near(20, 0)
		world.units.softenemy, loose = b, force and not given give((force or given) and b or nil) sim.enemy = b ns.Fire("PLAYER_SOFT_ENEMY_CHANGED")
		return b
	end
	local function still(seconds, what) local yaw = sim.yaw sim.run(seconds) assert(math.abs(sim.yaw - yaw) < 1, ("%s: the view swings %.0f degrees to the next one%s"):format(what, math.abs(sim.yaw - yaw), at)) assert(not on(), what) end
	for _, force in ipairs({ true, false }) do for _, how in ipairs({ "attack", 3, "pick" }) do for _, told in ipairs({ true, false }) do for _, given in ipairs({ false, true }) do
		local what = ("%s, %s, death %s, next %s"):format(force and "forced" or "soft", tostring(how), tostring(told), given and "given" or "offered")
		local a = kills(force, how) next_(a, force, told, given)
		still(6, what)
		act(3) sim.run(5) assert(on() and num(YAW) == 0.6 and math.abs(sim.off()) < 30, what .. ": then it is attacked" .. at) world.fight(false)
	end end end end
	-- The auto-attack goes on by itself: no act. A press on that enemy is one.
	for _, event in ipairs({ "PLAYER_ENTER_COMBAT", "START_AUTOREPEAT_SPELL" }) do
		local a = kills(true, "attack") press() sim.run(0.1) ns.Fire("PLAYER_LEAVE_COMBAT") next_(a, true, true) sim.run(0.2) ns.Fire(event) act(5) still(3, event)
		next_(world.units.target, true, true) sim.run(0.5) press() ns.Fire(event) sim.run(2) assert(on() and num(YAW) == 0.6, event .. ", pressed" .. at) world.fight(false)
	end
	-- The next one picked by hand goes by its row. So does one of the game's that is attacked, with no row for that.
	kills(true, 3).dead = true ns.Fire("PLAYER_TARGET_DIED") sim.run(0.1) loose = false pick(near(20, 0)) sim.run(2) assert(num(YAW) == 0.6, "picked" .. at) give(world.units.target) sim.run(1) assert(num(YAW) == 0.6, "the same one again") world.fight(false)
	local only = { cameraFocus = "lock", cameraCast = "off" }
	next_(kills(true, "pick", only), true, true, true) still(3, "one row") act(3) sim.run(2) assert(num(YAW) == 0.6, "attacked" .. at) world.fight(false)
	next_(kills(true, "pick", only), true, true) act(3) still(3, "a loose one without a row") world.fight(false)
	-- With the soft row on it goes there, as it always did.
	next_(kills(true, 3, { cameraFocus = "off", cameraCast = "lock", cameraSoft = "gentle" }), true, true) sim.run(3) assert(num(YAW) == 0.35, "the soft row" .. at) world.fight(false)
	OWN.SoftTargetForce, loose = nil, false

	-- How fast the client turns is nothing to these two.
	if guess == 3 then
	-- 7d. What picks a target and what does not, each from an enemy the turn is at. The soft and the cast row are off, so nothing but a pick turns.
	-- The client tells of a new target within the command that changes it, so before a hook on it: the strength may not even dip there.
	local kept = {}
	for name in pairs(COMMANDS) do kept[name] = _G[name] end
	local function from(given)
		local a, b = near(0, 200), near(30, 200)
		start(fps, guess)
		-- late: the event comes a frame after the command.
		local late
		for name in pairs(COMMANDS) do _G[name] = function() if not late then give(b) end end end
		ForeverGoUI = ns assert(loadfile("app/src/main/assets/wow/addons/ForeverGo_Touch/Feel.lua"))("ForeverGo_Touch", {})
		if given then give(b) sim.run(1) assert(not on(), "the game's own" .. at) else pick(a) sim.run(3) assert(num(YAW) == 0.6) end
		return b, function(on_) late = on_ end
	end
	local function picks(what, seconds)
		local low = 1 sim.run(seconds or 2, function() low = math.min(low, num(YAW)) end)
		assert(on() and num(YAW) == 0.6, what .. " is a pick" .. at)
		return low
	end
	local function none(what) sim.run(2) assert(not on(), what .. " is no pick" .. at) end
	for name, unit in pairs(COMMANDS) do
		from() _G[name](unit) assert(picks(name) == 0.6, name .. ": without a dip" .. at)
	end
	from(true) TargetUnit("party1") picks("a command, the game had it already")
	local b, late = from() late(true) TargetNearestEnemy() sim.step() give(b) picks("a command, its event a frame late")
	_, late = from(true) late(true) TargetNearestEnemy() picks("a command that ends at the same enemy: no event")
	from() TargetUnit("softenemy") none("the client's own spell aim")
	issecretvalue = function(value) return value == "softenemy" end from() TargetUnit("softenemy") picks("a name the client keeps to itself") issecretvalue = nil
	-- The key that was held goes up: a pick only if the target changed with it.
	TargetPriorityHighlightEnd = function() end from(true) TargetPriorityHighlightEnd() none("a held key without a change")
	TargetPriorityHighlightEnd = function() give(near(30, 200)) end from() TargetPriorityHighlightEnd() picks("a held key") TargetPriorityHighlightEnd = nil

	-- A tap as the app makes it: 40 ms, on the frame after. The target in the same frame, on either side of the word of the button, or one later.
	local function down(button) ns.Fire("GLOBAL_MOUSE_DOWN", button) world.down = true end
	local function up(button) world.down = false ns.Fire("GLOBAL_MOUSE_UP", button) end
	for _, button in ipairs({ "LeftButton", "RightButton" }) do
		local b = from() down(button) sim.run(0.04) up(button) give(b) assert(picks("a tap") == 0.6)
		b = from() down(button) sim.run(0.04) give(b) up(button) assert(picks("a tap, told after it") == 0.6, "without a dip" .. at)
		b = from() down(button) sim.run(0.04) up(button) sim.step() give(b) picks("a tap, a frame late")
		b = from() down(button) sim.run(0.04) up(button) sim.run(3 / fps) give(b) none("the game, three frames after a tap")
		b = from(true) world.units.mouseover = b down(button) sim.run(0.04) up(button) picks("a tap on the enemy the game had given")
		from(true) world.units.mouseover = near(9, 9) down(button) sim.run(0.04) up(button) none("a tap on another one that is no target") world.units.mouseover = nil
		from(true) down(button) sim.run(0.04) up(button) none("a tap on the ground")
	end
	local plate = { GetParent = function() return WorldFrame end }
	C_NamePlate = { GetNamePlates = function() return { {}, plate } end }
	b = from() under = { GetParent = function() return plate end } down("LeftButton") sim.run(0.04) up("LeftButton") give(b) picks("a nameplate")
	b = from() under = { GetParent = function() end } down("LeftButton") sim.run(0.04) up("LeftButton") give(b) none("a window")
	b = from() under = { GetParent = function() error("forbidden") end } down("LeftButton") sim.run(0.04) up("LeftButton") give(b) none("a frame that says nothing")
	C_NamePlate = nil

	-- An ability button, or anything else of the interface: the game changes the target in the very same moment, or before the button is up. A
	-- window that closes with the press leaves the world below it.
	b = from() under = {} down("LeftButton") give(b) sim.step() up("LeftButton") none("a press on a button")
	b = from() under = {} down("LeftButton") sim.run(0.04) up("LeftButton") give(b) none("a button that goes up")
	b = from() under = {} down("LeftButton") sim.run(0.04) under = nil up("LeftButton") give(b) none("a window that closes")
	b = from() under = {} down("LeftButton") sim.run(0.04) up("LeftButton") ns.Fire("UNIT_SPELLCAST_SENT", "player", "", "cast-1", 2) give(b) none("a spell")
	b = from() down("MiddleButton") up("MiddleButton") give(b) none("another mouse button")
	b = from() sim.stick(0, 1) sim.run(1) give(b) none("the stick") sim.stick(0, 0)
	b = from() down("LeftButton") give(b) none("a finger that goes down") up("LeftButton")
	for _, button in ipairs({ "LeftButton", "RightButton" }) do
		b = from() down(button) sim.run(1) up(button) give(b) none("the end of a camera drag")
		b = from() down(button) sim.run(1) give(b) sim.run(0.3) up(button) none("a camera drag")
	end
	b = from() under = {} down("LeftButton") up("LeftButton") under, loose, OWN.SoftTargetForce = nil, true, "1" give(b) none("a loose target after a press")
	tap() give(b) none("a loose target after a tap") loose = false ns.Fire("UNIT_FLAGS", "target") none("and when it is no longer loose") OWN.SoftTargetForce = nil
	for name in pairs(COMMANDS) do _G[name] = kept[name] end

	-- 7e. A kill as the owner's phone recorded it (Dev 291, at 402155189), in ms after the killing spell was done. The spell's button is tapped on
	-- and on: the third tap after the death starts the spell at the next enemy, and a run ends it. Dev 291 and 292 turned there.
	local function recorded(events)
		start(fps, guess, { cameraFocus = "lock", cameraCast = "lock" })
		local a, c, from_ = near(0, 20), near(20, 0), nil
		offer(a) sim.run(1) press() ns.Fire("UNIT_SPELLCAST_SENT", "player", "", "first", 3) world.fight(true) sim.run(3) assert(num(YAW) == 0.6, "the first one" .. at)
		sim.run(1) from_ = sim.now + 0.3
		local function at_(ms, fn) sim.run(math.max(0, from_ + ms / 1000 - sim.now)) if fn then fn() end end
		local function sent(id) return function() ns.Fire("UNIT_SPELLCAST_SENT", "player", "", id, 3) end end
		at_(-285, press) at_(0, sent("queued")) at_(57, press)
		at_(115, function() a.dead = true ns.Fire("UNIT_FLAGS", "softenemy") end)
		at_(200, function() offer(c) end) at_(229, press) at_(372, press) at_(429, sent("next")) at_(515, press)
		if events then events(at_, sent, c) end
	end
	recorded() still(6, "the record") world.fight(false)
	recorded(function(at_) at_(700, function() ns.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "queued", 3) end) end) still(3, "a spell for the dead one") world.fight(false)
	recorded(function(at_) at_(700, function() ns.Fire("UNIT_SPELLCAST_SUCCEEDED", "pet", "next", 3) end) end) still(3, "somebody else's") world.fight(false)
	recorded(function(at_) at_(700, function() offer(near(-20, 0)) end) at_(1900, function() ns.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "next", 3) end) end) still(3, "a spell for the one before") world.fight(false)
	-- Tapped on until the spell is done, that enemy is attacked. So it is at once after a pause.
	recorded(function(at_) at_(1900, function() assert(not on(), "before it is done" .. at) ns.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "next", 3) end) end) sim.run(2) assert(num(YAW) == 0.6, "done" .. at) world.fight(false)
	recorded(function(at_, sent) at_(1100, press) at_(1110, sent("new")) end) assert(on(), "a new press after a pause" .. at) sim.run(2) assert(num(YAW) == 0.6) world.fight(false)
	-- The client keeps the spell's own number to itself.
	recorded(function(at_) issecretvalue = function(value) return value == "next" end at_(1900, function() ns.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "next", 3) end) issecretvalue = nil end) still(3, "a secret one") world.fight(false)
	end

	-- 8. Auto-run: nobody steers, so nothing may. The app's two keys, and a character that stops.
	for _, ending in ipairs({ "key", "stop" }) do
		start(fps, guess)
		pick(near(10, 30)) sim.run(0.5) assert(on() and num(YAW) > 0.05)
		-- In the same frame as the word of it, which comes before the key. Between the stick and the run the character stands.
		cut = true sim.stick(0, 1) sim.run(0.2) sim.stick(0, 0) ns.Camera.AutoRun(true) assert(not on() and num(YAW) == 0, "off" .. at)
		sim.run(0.1) cut = false sim.autorun(true) sim.run(0.2) assert(ns.Camera.autorun and not on(), "it stood for a moment")
		sim.combat = true sim.step()
		local heading = sim.facing
		sim.run(10) assert(not on() and sim.facing == heading, "straight" .. at)
		if ending == "key" then ns.Camera.AutoRun(false) else sim.autorun(false) sim.run(0.1) end
		sim.run(0.1) assert(on(), "on again: " .. ending .. at)
	end
	start(fps, guess)
	pick(near(0, 30)) sim.run(2) cut = true ns.Camera.AutoRun(true) sim.run(0.9) assert(not on()) cut = false sim.run(0.3) assert(on() and not ns.Camera.autorun, "a run that never began")
	-- In the saddle as well.
	sim.run(1) cut = true mounted = true ns.Fire("PLAYER_MOUNT_DISPLAY_CHANGED") assert(not on() and num(YAW) == 0) sim.run(1) cut = false mounted = false ns.Fire("PLAYER_MOUNT_DISPLAY_CHANGED") sim.run(1.5) assert(num(YAW) == 0.6)
	cut = true UnitOnTaxi = function() return true end ns.Fire("PLAYER_MOUNT_DISPLAY_CHANGED") assert(not on(), "a taxi") UnitOnTaxi = function() return false end cut = false
	start(fps, guess)
	moving = true cut = true ns.Fire("PLAYER_ENTERING_WORLD") cut, before = false, nil pick(near(0, 30)) sim.run(1) assert(not on(), "a load during a run may be an auto-run")
	ns.Fire("PLAYER_STOPPED_MOVING") sim.run(0.1) assert(on())

	-- 9. Buttons of ours and of the game: a tap, a hold and a swipe on one are no drag.
	start(fps, guess)
	pick(near(0, 200)) sim.stick(0, 1) sim.run(2) writes = 0
	under = { GetName = function() return "ForeverGoTouchWheel1" end }
	for _, seconds in ipairs({ 0.04, 0.6, 2 }) do
		sim.drag(0) assert(share(seconds, on) == 1, "on a button") sim.drag() assert(share(1, on) == 1, "after it")
	end
	assert(writes == 0, "a button" .. at)
	under = nil

	-- 10. The owner's own minute: the client's look, which lasts as long as the gamepad is in use, and the buttons. Times from the Debug
	-- Log of Dev 285, in ms. There the turn was off for every moment of it.
	start(fps, guess)
	pick(near(0, 200)) sim.run(1)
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
		offer = function() world.units.softenemy = near(3, 30) ns.Fire("PLAYER_SOFT_ENEMY_CHANGED") end, act = function() press() ns.Fire("UNIT_SPELLCAST_SENT", "player", "", "cast-1", 3) end, free = function() world.units.softenemy = nil ns.Fire("PLAYER_SOFT_ENEMY_CHANGED") end,
		drag = function() sim.drag(60) end, release = function() sim.drag() end, swap = function() ns.Camera.Swap() end,
		mount = function() mounted = not mounted ns.Fire("PLAYER_MOUNT_DISPLAY_CHANGED") end, talk = function() speak(true) end, silence = function() speak(false) end,
		door = function() indoors = not indoors ns.Fire("ZONE_CHANGED_INDOORS") end, auto = function() ns.Camera.AutoRun(not ns.Camera.autorun) end,
		pinch = function() yards = yards > 5 and 1 or 15 end, reach = function() reach = not reach end, wide = function() ns.Set("cameraDistance", ns.Get("cameraDistance") == 250 and 50 or 250) end,
		tilt = function() ns.Set("cameraTilt", ns.Get("cameraTilt") == "off" and "strong" or "off") end, mode = function() ns.Set("cameraDrag", ns.Get("cameraDrag") == "nudge" and "letgo" or "nudge") end,
		side = function() ns.Set("cameraSide", ns.Get("cameraSide") == "off" and "left" or "off") end, pad = function() ns.SetSession(ns.SessionKind() ~= "touch", ns.SessionKind() == "touch" and "pad" or "touch") end,
	}
	local names = {}
	for name in pairs(THINGS) do names[#names + 1] = name end
	table.sort(names)
	start(fps, guess, { cameraSide = "left", cameraTilt = "strong", cameraCast = "gentle" })
	local seed = fps * 10 + guess
	steps = {}
	local function random(n) seed = (seed * 1103515245 + 12345) % 2147483648 return math.floor(seed / 65536) % n + 1 end
	for _ = 1, 200 do
		local name = names[random(#names)]
		steps[#steps + 1] = name
		-- These three may end the turn at once.
		cut = name == "mount" or name == "auto" or name == "pad"
		THINGS[name]()
		sim.step() cut = false
		sim.run(random(12) / 10)
	end
	cut = false
	-- Each by itself, to its end, and nothing runs at rest.
	start(fps, guess, { cameraSide = "left", cameraTilt = "strong" })
	for _, name in ipairs({ "pick", "switch", "drag", "release", "swap", "mount", "mount", "door", "door", "talk", "silence", "reach", "reach", "pinch", "pinch", "wide", "kill" }) do
		cut = name == "mount" THINGS[name]() sim.step() cut = false sim.run(4)
		assert(#clock.movers() == 0 and game.heard, name .. ": at rest" .. at)
	end
	-- A slow pinch through the yards where the offset and the tilt fade.
	for way = -1, 1, 2 do for _ = 1, 40 do yards = math.max(2, math.min(10, (way < 0 and yards > 10 and 10 or yards) + way * 0.2)) sim.run(0.1) end end
	sim.run(3) assert(num(SIDE) ~= 0 and num(PAD) == 0.7 and #clock.movers() == 0, "a pinch" .. at)
	-- Both turns wanted: the one goes before the other comes.
	pick(near(0, 30)) sim.run(2) speak(true) sim.run(3) assert(not on() and num(TALK) == 1 and num(TALK_YAW) == 1, "talking" .. at)
	speak(false) sim.run(3) assert(on() and temp[TALK] == nil and temp[TALK_YAW] == nil, "after it" .. at)
	-- A very long frame is one step, not a jump.
	pick(nil) sim.run(5) pick(near(0, 30)) tick(0.05) tick(3) assert(num(YAW) < 0.1, "a hitch" .. at)
end end

-- 12. Nothing of ours is held, and no timer is left, where the turn has no business.
local function quiet(what, looks)
	sim.run(5)
	for name in pairs(TURN) do assert(temp[name] == nil, what .. ": " .. name) end
	assert(clock.left() == (looks or 0) and #clock.movers() == 0, what .. ": a timer")
end
local function drag() ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") world.down = true sim.run(1) ns.Fire("GLOBAL_MOUSE_UP", "LeftButton") world.down = false end
start(20, 1, { cameraFocus = "off" }) pick(near(0, 20)) sim.stick(0, 1) drag() quiet("both rows off", 1)
start(20, 1, { cameraSide = "off", cameraSoft = "lock" }) pick(near(0, 20)) sim.stick(0, 1) drag() quiet("the camera off") assert(writes == 0)
start(20, 1) pick(near(0, 20)) sim.run(1) ns.Set("cameraSide", "off") quiet("switched off")
start(20, 1) pick(near(0, 20)) drag() sim.run(3) assert(on()) cut = true ns.SetSession(false, "pad") assert(temp[FOCUS] == nil, "at once") sim.step() cut = false quiet("a controller", 1) drag() quiet("a controller, a drag", 1)
start(20, 1) pick(near(0, 20)) drag() world.addons = { DynamicCam = true } cut = true ns.Fire("ADDON_LOADED", "DynamicCam") cut, before = false, nil quiet("another camera addon") drag() quiet("and a drag")
start(20, 1) pick(near(0, 20)) ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") sim.run(0.5) unload() before = nil ns.Fire("PLAYER_TARGET_CHANGED") quiet("a logout during a drag")

-- In the middle of an ease as well, and the window of the game hears again.
start(20, 1, { cameraSide = "left" }) pick(near(0, 20)) sim.run(0.3) ns.Camera.Swap() sim.run(0.2) assert(#clock.movers() == 1)
unload() assert(next(temp) == nil and #clock.movers() == 0) before = nil quiet("a logout in an ease") assert(game.heard)

-- 13. A client that calls the switch secure: it stays on in a fight, and nothing is blocked.
start(20, 1) pick(near(0, 20)) secure = true world.fight(true) ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") world.down = true sim.run(1.5) assert(on() and num(YAW) == 0, "on, without any strength") ns.Fire("GLOBAL_MOUSE_UP", "LeftButton") world.down = false sim.run(2.5) assert(num(YAW) == 0.6) world.fight(false)

-- 14. The chat commands of Dev 288 to 290 are gone, and a number that was kept changes nothing.
start(20, 1) pick(near(0, 20)) sim.run(2)
world.prints = {} SlashCmdList.FTUI("cam lock 0.2") SlashCmdList.FTUI("cam try strength") sim.run(2)
assert(num(YAW) == 0.6 and ForeverGoDB.cameraTune == nil and not table.concat(world.prints, " "):find("|cam", 1, true), "no command")
do
	local db = ForeverGoDB db.cameraTune = { lock = 0.2, v = 290 }
	unload() clock.reset() clock.loading, before = true, nil
	ns = world.boot({ db = db, core = { "Line", "Debug", "Control", "Camera", "CameraZoom", "CameraLog", "Options", "Beacon" }, setup = function(n) n.WindowStrata = function() end end })
	clock.loading, bad = false, nil
	assert(ForeverGoDB.cameraTune == nil, "cleared")
	pick(near(0, 20)) sim.run(3) assert(num(YAW) == 0.6)
end

-- 15. The Debug Log: each change with its reason, five samples a second, the sum at the end, never a name. Without it nothing runs.
local said = {}
start(35, 3) pick(near(0, 20)) sim.run(2) assert(clock.left() == 2, "no log, no timer but the looks at the zoom and the range")
local debug = ns.Debug
ns.Debug = function(part, text, ...) if part == "cam" then said[#said + 1] = text end return debug(part, text, ...) end
UnitName = function() return "Hogger" end
ns.SetDebug(true)
local function count(what) local n = 0 for _, line in ipairs(said) do if line:find(what, 1, true) then n = n + 1 end end return n end
assert(count("target lock, cast target off, soft target off, drag letgo") == 1 and count("secure=false") == 1 and count("turn on: on, real lock") == 1, table.concat(said, "\n"))
said = {} sim.run(5) assert(#said >= 24 and #said <= 26 and count("r") == #said and count("real 0.60 0.60 f") == #said, "five a second: " .. table.concat(said, "\n"))
drag() sim.run(1) assert(count("turn off: drag") == 1 and count("turn off: back") == 1 and count("turn on: on") == 1, table.concat(said, "\n"))
cut = true ns.Camera.AutoRun(true) ns.Camera.AutoRun(false) cut, before = false, nil assert(count("turn off: autorun") == 1)
world.units.target.dead = true ns.Fire("UNIT_FLAGS", "target") assert(count("turn off: dead") == 1 and count("enemy over") == 2 and count("drags 1") == 1, table.concat(said, "\n"))
sim.run(0.1) pick(near(0, 20)) sim.run(3) said = {} pick(near(5, 20)) assert(count("enemy over") == 2, "the next one is counted alone")
ns.Set("cameraFocus", "off") assert(count("turn off: setting") == 1, table.concat(said, "\n"))
ns.Set("cameraFocus", "lock") ns.SetDebug(false) said = {} sim.run(3) assert(#said == 0 and clock.left() == 2, "the log off: nothing runs")
-- An ease is one line at its end, and none for its frames; a drag is one. Mark problem is a marker.
start(35, 3, { cameraTilt = "light" }) pick(near(0, 20)) sim.run(2)
local log = ns.Debug
ns.Debug = function(part, text, ...) if part == "cam" then said[#said + 1] = text end return log(part, text, ...) end
ns.SetDebug(true)
-- What Debug.lua is told of each write: silent, or one for a line (debug_spec.lua).
local loud, silent, tell = {}, 0, ns.DebugCVar
ns.DebugCVar = function(name, quietly) if quietly then silent = silent + 1 else loud[name] = (loud[name] or 0) + 1 end return tell(name, quietly) end
GetPlayerFacing = function() return math.rad(90 * GetTime() % 360) end
said = {} drag() sim.run(3)
assert(count("turn (real) 0.60 to 0.00, drag: reached at 0.00") == 1 and count("turn (real) 0.00 to 0.60, again: reached at 0.60") == 1 and count("largest step 0.08") == 1 and count("drag over (real): 0.9 s, turn at 0.00") == 1, table.concat(said, "\n"))
ns.Set("cameraFocus", "gentle") sim.run(0.3) ns.Set("cameraFocus", "lock") sim.run(3) assert(count("interrupted") == 0 and count("range: reached") == 1, "the same reason is one ease")
assert(silent > 20 and not loud[YAW] and loud[FOCUS] == 2, "no line for a frame, one for the switch")
said = {} sim.run(10) assert(count("real 0.60 0.60 f") == 50 and count(" 15.0 -1.20 0.40 29 on") == 50, table.concat(said, "\n"))
said = {} ns.Fire("FWT_MARK") assert(#said == 1 and said[1] == "problem marked", "only a marker")
-- The character turns 90 degrees a second.
pick(nil) sim.run(10) assert(count("- 0.") == 15, "3 s after it, and no more: " .. count("- 0.")) local wasAt = GetTime()
local stamps = {} local kept = ns.Debug ns.Debug = function(part, text, level, private, at) if at then stamps[#stamps + 1] = at assert(private and level == "D") end return kept(part, text, level, private, at) end
pick(near(0, 20)) sim.run(0.5) assert(#stamps >= 17 and stamps[1] < GetTime() - 3 and stamps[1] > wasAt - 3.3, "and 3 s before the next, with their own time")
pick(nil) assert(count("most in a second 90") == 1 and count("near 0%") == 1, table.concat(said, "\n"))
-- The kind of enemy in each line, and why it is another.
start(35, 3, { cameraFocus = "off", cameraCast = "lock", cameraSoft = "gentle" })
ns.Debug = function(part, text) if part == "cam" then said[#said + 1] = text end end
ns.SetDebug(true) said = {}
world.units.softenemy, sim.enemy = near(0, 20), near(0, 20) ns.Fire("PLAYER_SOFT_ENEMY_CHANGED") sim.run(3)
ns.Fire("PLAYER_ENTER_COMBAT") sim.run(2)
assert(count("cast target: attack") == 1 and count("enemy over (soft)") == 2 and count("turn on: on, cast lock") == 1 and count("turn (cast) 0.35 to 0.60") == 1, table.concat(said, "\n"))
sim.run(3) assert(count("cast target over: out of the fight") == 1 and count("enemy over (cast)") == 2, table.concat(said, "\n"))
press() ns.Fire("UNIT_SPELLCAST_SENT", "player", "", "cast-1", 3) assert(count("cast target: spell") == 1)
world.units.softenemy.dead = true ns.Fire("UNIT_FLAGS", "softenemy") assert(count("cast target over: dead") == 1, table.concat(said, "\n"))
-- Each enemy it goes to has a line with the rule that says so, and what the game did by itself has one too.
assert(count("engaged (soft): soft row, offered for 0.0 s, target none") == 1 and count("engaged (cast): acted, attack 0.0 s ago, offered for 3.0 s, target none") == 1, table.concat(said, "\n"))
start(35, 3) ns.Debug = function(part, text) if part == "cam" then said[#said + 1] = text end end ns.SetDebug(true) said = {}
pick(near(0, 20)) sim.run(1) assert(count("engaged (real): picked by a tap") == 1 and count("target not loose") == 1, table.concat(said, "\n"))
ns.Fire("PLAYER_TARGET_DIED") give(near(9, 20)) sim.run(1) assert(count("the game picked a target, last press 1.0 s ago: only offered") == 1 and count("engaged") == 1, table.concat(said, "\n"))
ns.Fire("PLAYER_ENTER_COMBAT") assert(count("the attack went on by itself: no act") == 1 and count("engaged") == 1, table.concat(said, "\n"))
ns.Set("cameraCast", "lock") press() ns.Fire("UNIT_SPELLCAST_SENT", "player", "", "cast-1", 3) assert(count("engaged (cast): acted, spell 0.0 s ago, offered for 1.0 s, target not loose, by the game") == 1, table.concat(said, "\n"))
for _, line in ipairs(ForeverGoDB.debug and ForeverGoDB.debug.log or {}) do assert(not tostring(line):find("Hogger"), "a name") end

io.write("camerafocus_spec ok\n")
