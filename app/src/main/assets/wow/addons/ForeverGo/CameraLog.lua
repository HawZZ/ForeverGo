local _, ns = ...
if not ns.app then return end
-- The turn towards an enemy (Camera.lua) for whoever tries it out: its numbers by hand, and what it does in the Debug Log. Not on any page.
--   /fgo cam                 what it is at
--   /fgo cam back 0.8        one number, at once and kept
--   /fgo cam reset           all as they come
--   /fgo cam try strength    a minute of something else, nothing kept: TRIES
local Camera = ns.Camera
local KEYS = { "lock", "lockNear", "gentle", "gentleNear", "pitch", "in", "range", "death", "linger", "talk", "drag", "again", "dip", "side", "tilt", "hold", "back", "backGentle", "soft", "follow" }
-- Least and most. hold: longer than a tap of the app.
local PULL, EASE = { 0, 0.6 }, { 0.05, 3 }
local RANGE = { lock = PULL, lockNear = PULL, gentle = PULL, gentleNear = PULL, pitch = { 0, 1 }, ["in"] = EASE, range = EASE, death = EASE, talk = EASE, drag = EASE, again = EASE, side = EASE, tilt = EASE,
	dip = { 0, 2 }, linger = { 0, 5 }, back = { 0, 5 }, backGentle = { 0, 5 }, hold = { 0.05, 0.5 }, soft = { 0, 3 } }
local FOLLOW = { keep = true, off = true, on = true }

local function numbers()
	local out = {}
	for _, key in ipairs(KEYS) do out[#out + 1] = key .. " " .. tostring(Camera.Tune(key)) end
	return table.concat(out, ", ")
end

local function set(name, text)
	for _, key in ipairs(KEYS) do
		if key:lower() == name then
			local range, value = RANGE[key], tonumber(text)
			if range and not (value and value >= range[1] and value <= range[2]) then return ("%s: %s to %s"):format(key, range[1], range[2]) end
			if not range and not FOLLOW[text] then return key .. ": keep, off or on" end

			ns.db.cameraTune = ns.db.cameraTune or { v = 290 }
			ns.db.cameraTune[key] = range and value or text
			return
		end
	end
	return "cam [" .. table.concat(KEYS, "|") .. "] <value>, cam reset or cam try"
end

-- Each step: for how many seconds, what is different (Camera.trial), and what the chat says.
local TRIES = {
	strength = {
		{ 20, { strength = 1 }, "turn at 1, near and far" }, { 20, { strength = 0.6 }, "turn at 0.6" }, { 20, { strength = 0.3 }, "turn at 0.3" },
	},
	follow = { { 60, { follow = "on" }, "no turn, the game's own follow camera" } },
	pivot = { { 30, { cutoff = "0" }, "tilt pivot 0" }, { 30, { cutoff = "30" }, "tilt pivot 30" } },
}
local CUTOFF = "test_cameraDynamicPitchSmartPivotCutoffDist"
local function show(text)
	ns.Print("cam try: " .. text)
	if ns.debugOn then ns.Debug("cam", "try: " .. text) end
end

-- It is over as soon as anything else has taken Camera.trial away: a controller, another camera addon, a load.
local function try(steps, n)
	local step = steps[n]
	Camera.trial = step and step[2]
	Camera.Sync()
	if not step then return show("over") end

	show(step[3])
	C_Timer.After(step[1], function() if Camera.trial == step[2] then try(steps, n + 1) end end)
end

local function start(name)
	if name == "stop" then return Camera.trial and try({}, 1) end
	if not TRIES[name] then return "cam try strength, follow, pivot or stop" end
	if not Camera.CanTry() then return "cam try: needs the action camera on, in touch mode" end
	if name == "strength" and ns.Get("cameraFocus") == "off" and ns.Get("cameraSoft") == "off" then return "cam try: " .. Camera.T.focus .. " is off" end
	if name == "pivot" and GetCVar(CUTOFF) == nil then return "cam try: this game has no such setting" end

	try(TRIES[name], 1)
end

-- rest: in small letters, from /fgo (Options.lua).
function Camera.Command(rest)
	local name, text = rest:match("^(%S*)%s*(.-)$")
	if name == "try" then
		local no = start(text)
		if no then ns.Print(no) end
		return
	end

	local wrong
	if name == "reset" then ns.db.cameraTune = nil elseif name ~= "" then wrong = set(name, text) end
	if name ~= "" and not wrong then
		Camera.Sync()
		if ns.debugOn then ns.Debug("cam", "tuning: " .. numbers()) end
	end
	ns.Print(wrong or "cam: " .. numbers())
end

-- The Debug Log ----------------------------------------------------------------------------------------------------------
-- A line at the start, at each change, each second while it has an enemy, for each drag, and at the end of an enemy. What Camera.lua eases
-- writes its own. And the last seconds in full at Mark problem. No names. Nothing here runs without the log.

local FOCUS = "test_cameraTargetFocusEnemyEnable"
local SHOWN = { FOCUS, "test_cameraTargetFocusEnemyStrengthYaw", "test_cameraTargetFocusEnemyStrengthPitch", "test_cameraDynamicPitchBaseFovPad", CUTOFF, "cameraSmoothStyle", "cameraYawSmoothSpeed", "cameraTargetSmoothSpeed", "TargetAutoLock", "CameraFollowOnStick", "GamepadCameraFollowOnStick", "CameraFollowTargetCombat",
	"GamePadTurnWithCamera", "GamePadFaceMovementMaxAngle", "GamePadFaceMovementMaxAngleCombat", "cameraYawMoveSpeed", "SoftTargetForce" }
local now, key, span, ticker, padOn, held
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

-- Five looks a second while there is an enemy, the last ten seconds of them.
local EACH, KEPT = 0.2, 50
local ring, at, slowest = {}, 0, 0
local watcher = CreateFrame("Frame")
watcher:Hide()

-- facing: how far the character has turned, all of it and the most in any one second.
local function look(time)
	local state, facing = Camera.State(), number(GetPlayerFacing)
	facing = facing and math.deg(facing)
	local turned = facing and span.facing and math.abs((facing - span.facing + 180) % 360 - 180) or 0
	span.facing, span.turned = facing or span.facing, span.turned + turned
	span.recent[#span.recent + 1] = turned
	if #span.recent > 1 / EACH then table.remove(span.recent, 1) end
	local sum = 0
	for _, one in ipairs(span.recent) do sum = sum + one end
	span.fastest, span.slowest = math.max(span.fastest, sum), math.max(span.slowest, slowest)
	span.samples, span.strength, span.near = span.samples + 1, span.strength + state.at, span.near + (state.near and 1 or 0)
	at = at % KEPT + 1
	ring[at] = { time, ("turn %.2f to %.2f %s, %s, moving %s, button %s, auto-run %s, facing %s, zoom %s, offset %.2f, tilt %s, frame %.0f ms"):format(state.at, state.goal, now.why or "on", state.near and "near" or "far", ask(IsPlayerMoving), ask(IsMouseButtonDown),
		tostring(Camera.autorun or false), facing and ("%.0f"):format(facing) or "?", ask(GetCameraZoom), state.offset, state.tilt and ("%.2f"):format(state.tilt) or "off", slowest * 1000) }
	slowest = 0
end

local elapsed = 0
watcher:SetScript("OnUpdate", function(_, dt)
	if not (ns.debugOn and span) then return watcher:Hide() end

	elapsed, slowest = elapsed + dt, math.max(slowest, dt)
	if elapsed < EACH then return end

	elapsed = 0
	look(GetTime())
end)

ns.Listen("FWT_MARK", function()
	local time = GetTime()
	for n = 1, KEPT do
		local one = ring[(at + n - 1) % KEPT + 1]
		if one then say(("%.1f s before: %s"):format(time - one[1], one[2])) end
	end
	ring, at = {}, 0
end)

local function finish()
	if not span then return end

	count()
	local seconds = GetTime() - span.at
	local n = math.max(1, span.samples)
	if seconds >= 1 then
		say(("enemy over: %.0f s, turn on %.0f%%, behind the camera %d of %d looks, drags %d"):format(seconds, span.held / seconds * 100, span.behind, span.looks, span.drags))
		say(("enemy over: strength %.2f on average, near %.0f%%, facing turned %.0f degrees, most in a second %.0f, switched %d times, %d writes, longest frame %.0f ms"):format(span.strength / n, span.near / n * 100, span.turned, span.fastest, span.switches, Camera.writes - span.writes, span.slowest * 1000))
	end
	span = nil
	watcher:Hide()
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
	if turn and turn.drag and not held then held = GetTime()
	elseif held and not Camera.Dragging() then
		say(("drag over: %.1f s, turn at %.2f"):format(GetTime() - held, Camera.State().at))
		held = nil
	end
	if not on then return finish() end

	span = span or { at = GetTime(), since = GetTime(), held = 0, looks = 0, behind = 0, drags = 0, samples = 0, strength = 0, near = 0, turned = 0, fastest = 0, slowest = 0, switches = 0, writes = Camera.writes, recent = {} }
	watcher:Show()
	if span.switch ~= GetCVar(FOCUS) then span.switch, span.switches = GetCVar(FOCUS), span.switches + (span.switch and 1 or 0) end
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
