local _, ns = ...
if not ns.app then return end
-- The turn towards an enemy (Camera.lua) for whoever tries it out: its numbers by hand, and what it does in the Debug Log. Not on any page.
--   /fgo cam                 what it is at
--   /fgo cam back 0.8        one number, at once and kept
--   /fgo cam reset           all as they come
local Camera = ns.Camera
local KEYS = { "lock", "gentle", "pitch", "holdDrag", "in", "out", "drag", "dip", "side", "back", "backGentle", "hold", "soft", "follow" }
-- Least and most. hold: longer than a tap of the app.
local RANGE = { lock = { 0, 1 }, gentle = { 0, 1 }, pitch = { 0, 1 }, holdDrag = { 0, 1 }, ["in"] = { 0.1, 3 }, out = { 0.1, 3 }, drag = { 0.05, 1 }, dip = { 0.05, 2 }, side = { 0.1, 3 },
	back = { 0, 5 }, backGentle = { 0, 5 }, hold = { 0.05, 0.5 }, soft = { 0, 3 } }
local FOLLOW = { keep = true, off = true, on = true }

local function numbers()
	local out = {}
	for _, key in ipairs(KEYS) do out[#out + 1] = key .. " " .. tostring(Camera.Tune(key) or "own") end
	return table.concat(out, ", ")
end

local function set(name, text)
	for _, key in ipairs(KEYS) do
		if key:lower() == name then
			local range, value = RANGE[key], tonumber(text)
			if range and not (value and value >= range[1] and value <= range[2]) then return ("%s: %s to %s"):format(key, range[1], range[2]) end
			if not range and not FOLLOW[text] then return key .. ": keep, off or on" end

			ns.db.cameraTune = ns.db.cameraTune or {}
			ns.db.cameraTune[key] = range and value or text
			return
		end
	end
	return "cam [" .. table.concat(KEYS, "|") .. "] <value>, or cam reset"
end

-- rest: in small letters, from /fgo (Options.lua).
function Camera.Command(rest)
	local name, text = rest:match("^(%S*)%s*(.-)$")
	local wrong
	if name == "reset" then ns.db.cameraTune = nil elseif name ~= "" then wrong = set(name, text) end
	if name ~= "" and not wrong then
		Camera.Sync()
		if ns.debugOn then ns.Debug("cam", "tuning: " .. numbers()) end
	end
	ns.Print(wrong or "cam: " .. numbers())
end

-- The Debug Log ----------------------------------------------------------------------------------------------------------
-- A line at the start, at each change, each second while it has an enemy, and at the end of one. No names. Nothing here runs without the log.

local FOCUS = "test_cameraTargetFocusEnemyEnable"
local SHOWN = { FOCUS, "test_cameraTargetFocusEnemyStrengthYaw", "test_cameraTargetFocusEnemyStrengthPitch", "cameraSmoothStyle", "CameraFollowOnStick", "GamepadCameraFollowOnStick", "CameraFollowTargetCombat",
	"GamePadTurnWithCamera", "GamePadFaceMovementMaxAngle", "GamePadFaceMovementMaxAngleCombat", "cameraYawMoveSpeed", "SoftTargetForce" }
local now, key, span, ticker, padOn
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

-- The time with the turn on, up to now.
local function count()
	local time = GetTime()
	if span.on then span.held = span.held + time - span.since end
	span.since, span.on = time, now and now.on and not now.why
end

local function finish()
	if not span then return end

	count()
	local seconds = GetTime() - span.at
	if seconds >= 1 then say(("enemy over: %.0f s, turn on %.0f%%, behind the camera %d of %d looks, drags %d"):format(seconds, span.held / seconds * 100, span.behind, span.looks, span.drags)) end
	span = nil
end

local function second()
	if not (ns.debugOn and now and now.on) then
		if ticker then ticker:Cancel() end
		ticker, span, key, started = nil, ns.debugOn and span or nil, ns.debugOn and key or nil, ns.debugOn and started
		return
	end
	local back = behind()
	span.looks, span.behind = span.looks + 1, span.behind + (back == "true" and 1 or 0)
	say(("%s %s, turn %s, behind %s, plate %s, moving %s, auto-run %s, button %s, facing %s, zoom %s, gamepad %s"):format(now.who, now.how, now.why or "on", back, plate(), ask(IsPlayerMoving), tostring(Camera.autorun or false),
		ask(IsMouseButtonDown), ask(GetPlayerFacing), ask(GetCameraZoom), tostring(padOn or false)))
end

-- From Camera.lua, after every look at the settings. turn: nil while no row wants it.
function Camera.Note(turn)
	if not turn and not now then return end

	local was = now
	now = turn
	if turn and not started then
		started = true
		local list = {}
		for _, name in ipairs(SHOWN) do list[#list + 1] = name .. "=" .. tostring(GetCVar(name)) end
		say(("target %s, soft target %s, drag %s, side %s %s%%, tuning: %s"):format(ns.Get("cameraFocus"), ns.Get("cameraSoft"), ns.Get("cameraDrag"), ns.Get("cameraSide"), ns.Get("cameraDistance"), numbers()))
		say(table.concat(list, " ") .. " secure=" .. tostring(select(6, C_CVar.GetCVarInfo(FOCUS))))
	end
	local on = turn and turn.on
	local why = not turn and "setting" or not on and (turn.how and "its row is off" or ask(UnitIsDeadOrGhost, "target") == "true" and "dead" or "no enemy") or turn.why or "on"
	local id = ("%s %s %s"):format(on and turn.who or "-", on and turn.how or "-", why)
	if id ~= key then
		key = id
		say(("turn %s: %s, %s, moving %s, fight %s"):format(on and not turn.why and "on" or "off", why, on and turn.who .. " " .. turn.how or "nobody", ask(IsPlayerMoving), tostring(InCombatLockdown())))
	end
	if not on then return finish() end

	span = span or { at = GetTime(), since = GetTime(), held = 0, looks = 0, behind = 0, drags = 0 }
	if turn.drag and not (was and was.drag) then span.drags = span.drags + 1 end
	count()
	ticker = ticker or C_Timer.NewTicker(1, second)
end

-- Another enemy, after Camera.lua has looked at it.
local function other(soft)
	if not (ns.debugOn and span and now and now.on) or soft and now.who ~= "soft" then return end

	finish()
	Camera.Note(now)
end
ns.Listen("PLAYER_TARGET_CHANGED", function() other(false) end)
ns.Listen("PLAYER_SOFT_ENEMY_CHANGED", function() other(true) end)
ns.Listen("GAME_PAD_ACTIVE_CHANGED", function(on) padOn = on end)
