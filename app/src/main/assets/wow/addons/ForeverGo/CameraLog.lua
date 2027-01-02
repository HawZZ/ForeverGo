local _, ns = ...
if not ns.app then return end
-- What the turn towards an enemy (Camera.lua) does, for the Debug Log.
local Camera = ns.Camera

-- The Debug Log ----------------------------------------------------------------------------------------------------------
-- A line at the start, at each change, for each drag, and at the end of an enemy. What Camera.lua eases writes its own. And five samples a second
-- while it has an enemy and around that, for the whole session (Debug.lua keeps them). No names. Nothing here runs without the log.

local FOCUS = "test_cameraTargetFocusEnemyEnable"
local SHOWN = { FOCUS, "test_cameraTargetFocusEnemyStrengthYaw", "test_cameraTargetFocusEnemyStrengthPitch", "test_cameraDynamicPitchBaseFovPad", "test_cameraDynamicPitchSmartPivotCutoffDist", "cameraSmoothStyle", "cameraYawSmoothSpeed", "cameraTargetSmoothSpeed", "TargetAutoLock", "CameraFollowOnStick", "GamepadCameraFollowOnStick", "CameraFollowTargetCombat",
	"GamePadTurnWithCamera", "GamePadFaceMovementMaxAngle", "GamePadFaceMovementMaxAngleCombat", "cameraYawMoveSpeed", "SoftTargetForce" }
local now, key, span, padOn, held
local started = false

local function ask(fn, ...)
	if type(fn) ~= "function" then return "?" end

	local ok, text = pcall(function(...)
		local value = fn(...)
		if issecretvalue and issecretvalue(value) then return "secret" end
		return type(value) == "number" and ("%.1f"):format(value) or tostring(value)
	end, ...)
	return ok and text or "?"
end
local function unit() return now.who == "real" and "target" or UnitExists("softenemy") and "softenemy" or "target" end
local function behind() return ask(C_NamePlateManager and C_NamePlateManager.IsNamePlateUnitBehindCamera, unit()) end
local function plate() return ask(C_NamePlate and function(id) return C_NamePlate.GetNamePlateForUnit(id) ~= nil end, unit()) end
local function say(text) ns.Debug("cam", text, "I", InCombatLockdown()) end

local function number(fn, ...)
	local ok, value = pcall(fn, ...)
	if ok and not (issecretvalue and issecretvalue(value)) and type(value) == "number" then return value end
end

-- The time with the turn on, up to now.
local function count()
	local time = GetTime()
	if span.on then span.held = span.held + time - span.since end
	span.since, span.on = time, now and now.on and not now.why
end

-- From AROUND seconds before an enemy to as long after it: before, they wait in early.
local EACH, AROUND = 0.2, 3
local early, last, slowest, elapsed = {}, 0, 0, 0
local watcher = CreateFrame("Frame")
watcher:Hide()

local function flag(text, letter) return text == "true" and letter or (text == "false" or text == "nil") and "-" or "?" end

-- facing: how far the character has turned, all of it and the most in any one second.
local function add(state, facing, back)
	local turned = facing and span.facing and math.abs((facing - span.facing + 180) % 360 - 180) or 0
	span.facing, span.turned = facing or span.facing, span.turned + turned
	span.recent[#span.recent + 1] = turned
	if #span.recent > 1 / EACH then table.remove(span.recent, 1) end
	local sum = 0
	for _, one in ipairs(span.recent) do sum = sum + one end
	span.fastest, span.slowest = math.max(span.fastest, sum), math.max(span.slowest, slowest)
	span.samples, span.strength, span.near = span.samples + 1, span.strength + state.at, span.near + (state.near and 1 or 0)
	span.behind = span.behind + (back == "true" and 1 or 0)
end

local function look(time)
	local state, facing, back = Camera.State(), number(GetPlayerFacing), behind()
	facing = facing and math.deg(facing)
	if span then add(state, facing, back) end
	local flags = (state.near and "n" or "f") .. flag(ask(IsPlayerMoving), "m") .. flag(ask(IsMouseButtonDown), "b") .. (Camera.autorun and "a" or "-") .. flag(back, "h") .. flag(plate(), "p") .. (padOn and "g" or "-")
	early[#early + 1] = { time, ("%s %.2f %.2f %s %s %s %.2f %s %.0f %s"):format(now.on and now.who or "-", state.at, state.goal, flags, facing and ("%.0f"):format(facing) or "?", ask(GetCameraZoom), state.offset,
		state.tilt and ("%.2f"):format(state.tilt) or "-", slowest * 1000, now.why or now.on and "on" or "-") }
	slowest = 0
	if span or time <= last then
		for _, one in ipairs(early) do ns.Debug("cam", one[2], "D", true, one[1]) end
		early = {}
	elseif #early > AROUND / EACH then table.remove(early, 1) end
end

watcher:SetScript("OnUpdate", function(_, dt)
	if not ns.debugOn then
		span, key, started, early = nil, nil, false, {}
		return watcher:Hide()
	end

	elapsed, slowest = elapsed + dt, math.max(slowest, dt)
	if elapsed < EACH then return end

	elapsed = 0
	look(GetTime())
end)

local function finish()
	if not span then return end

	count()
	local seconds = GetTime() - span.at
	local n = math.max(1, span.samples)
	if seconds >= 1 then
		say(("enemy over (%s): %.0f s, turn on %.0f%%, behind the camera %d of %d looks, drags %d"):format(span.who, seconds, span.held / seconds * 100, span.behind, span.samples, span.drags))
		say(("enemy over (%s): strength %.2f on average, near %.0f%%, facing turned %.0f degrees, most in a second %.0f, switched %d times, %d writes, longest frame %.0f ms"):format(span.who, span.strength / n, span.near / n * 100, span.turned, span.fastest, span.switches, Camera.writes - span.writes, span.slowest * 1000))
	end
	span, last = nil, GetTime() + AROUND
end

-- From Camera.lua, after every look at the settings. turn: nil while no row wants it.
function Camera.Note(turn)
	if not turn and not now then return end

	local was = now
	now = turn
	watcher:SetShown(turn ~= nil)
	if turn and not started then
		started = true
		local list = {}
		for _, name in ipairs(SHOWN) do list[#list + 1] = name .. "=" .. tostring(GetCVar(name)) end
		say(("target %s, cast target %s, soft target %s, drag %s, side %s %s%%"):format(ns.Get("cameraFocus"), ns.Get("cameraCast"), ns.Get("cameraSoft"), ns.Get("cameraDrag"), ns.Get("cameraSide"), ns.Get("cameraDistance")))
		say("samples: kind, turn, its goal, near or far / moving / button / auto-run / behind the camera / plate / gamepad, facing, zoom, offset, tilt, frame ms, why")
		say(table.concat(list, " ") .. " secure=" .. tostring(select(6, C_CVar.GetCVarInfo(FOCUS))))
	end
	local on = turn and turn.on
	local why = not turn and "setting" or not on and (turn.how and "its row is off" or ask(UnitIsDeadOrGhost, "target") == "true" and "dead" or "no enemy") or turn.why or "on"
	local id = ("%s %s %s"):format(on and turn.who or "-", on and turn.how or "-", why)
	if id ~= key then
		key = id
		say(("turn %s: %s, %s, moving %s, fight %s"):format(on and not turn.why and "on" or "off", why, on and turn.who .. " " .. turn.how or "nobody", ask(IsPlayerMoving), tostring(InCombatLockdown())))
	end
	if turn and turn.drag and not held then held = GetTime()
	elseif held and not Camera.Dragging() then
		say(("drag over (%s): %.1f s, turn at %.2f"):format(on and turn.who or "nobody", GetTime() - held, Camera.State().at))
		held = nil
	end
	if not on then return finish() end

	-- The same enemy can become another kind.
	if span and span.who ~= turn.who then finish() end
	if not span then say(("engaged (%s): %s"):format(turn.who, Camera.Rule(turn.who))) end
	span = span or { who = turn.who, at = GetTime(), since = GetTime(), held = 0, behind = 0, drags = 0, samples = 0, strength = 0, near = 0, turned = 0, fastest = 0, slowest = 0, switches = 0, writes = Camera.writes, recent = {} }
	if span.switch ~= GetCVar(FOCUS) then span.switch, span.switches = GetCVar(FOCUS), span.switches + (span.switch and 1 or 0) end
	if turn.drag and not (was and was.drag) then span.drags = span.drags + 1 end
	count()
end

-- Another enemy, after Camera.lua has looked at it.
local function other(soft)
	if not (ns.debugOn and span and now and now.on) or span.at == GetTime() or soft and now.who ~= "soft" then return end

	finish()
	Camera.Note(now)
end
ns.Listen("PLAYER_TARGET_CHANGED", function() other(false) end)
ns.Listen("PLAYER_SOFT_ENEMY_CHANGED", function() other(true) end)
ns.Listen("FWT_MARK", function() if now then say("problem marked") end end)
ns.Listen("GAME_PAD_ACTIVE_CHANGED", function(on) padOn = on end)
