local _, ns = ...
if not ns.app then return end
-- The client's own action camera: the character to one side, a tilt, a turn towards the target or a lock on it. Off at first, and while it is off no camera
-- setting is read or written. In the core, as it stays on with a controller too; its switches are on the hub's Camera page (HubSettings.lua).
--
-- All of it is temporary values (C_CVar.SetTempCVar), which the client never saves: the player's own are back as soon as ours are taken away,
-- and after a crash or without this addon they were never gone. Never a plain SetCVar: one the client does not take this way stays as it is.
--
-- The client's gamepad code (Blizzard_Gamepad/Core.lua) has temporary values of its own for CENTRED and CALM and the layer holds one value
-- for each: it takes ours away at every change of the style, so they are set again after it, and its own are put back when ours go.
local SIDE, TILT, FOCUS = "test_cameraOverShoulder", "test_cameraDynamicPitch", "test_cameraTargetFocusEnemyEnable"
-- How hard the client turns towards it, 0 to 1. 1 is the lock; the player's own values are the gentle turn.
local YAW, PITCH = "test_cameraTargetFocusEnemyStrengthYaw", "test_cameraTargetFocusEnemyStrengthPitch"
-- Either of them at 1 cancels the offset.
local CENTRED, CALM = "CameraKeepCharacterCentered", "CameraReduceUnexpectedMovement"
local ORDER, GAMEPAD = { CENTRED, CALM, SIDE, TILT, YAW, PITCH, FOCUS }, { [CENTRED] = "1", [CALM] = "0" }
-- To the side at 100%, in the setting's own unit. Above 0 the camera goes right, which puts the character left.
local OFFSET, OTHER = 1.2, "DynamicCam"

local STRINGS = {
	enUS = { camera = "Camera", action = "Action camera", off = "Off", left = "Left", right = "Right", distance = "Distance to the side", tilt = "Tilt while looking ahead", focus = "Turn to target", gentle = "Gently", lock = "Lock on", ignore = "Ignore soft targets", other = "DynamicCam controls the camera" },
	deDE = { camera = "Kamera", action = "Action-Kamera", off = "Aus", left = "Links", right = "Rechts", distance = "Abstand zur Seite", tilt = "Beim Blick nach vorn neigen", focus = "Zum Ziel drehen", gentle = "Sanft", lock = "Fixieren", ignore = "Weiche Ziele ignorieren", other = "DynamicCam steuert die Kamera" },
	frFR = { camera = "Caméra", action = "Caméra d'action", off = "Non", left = "Gauche", right = "Droite", distance = "Décalage latéral", tilt = "Incliner en regardant devant", focus = "Vers la cible", gentle = "Doucement", lock = "Verrouiller", ignore = "Ignorer les cibles souples", other = "DynamicCam contrôle la caméra" },
	itIT = { camera = "Telecamera", action = "Telecamera d'azione", off = "No", left = "Sinistra", right = "Destra", distance = "Distanza laterale", tilt = "Inclina guardando avanti", focus = "Verso il bersaglio", gentle = "Piano", lock = "Aggancia", ignore = "Ignora i bersagli automatici", other = "DynamicCam controlla la telecamera" },
	esES = { camera = "Cámara", action = "Cámara de acción", off = "No", left = "Izquierda", right = "Derecha", distance = "Distancia lateral", tilt = "Inclinar al mirar al frente", focus = "Hacia el objetivo", gentle = "Suave", lock = "Fijar", ignore = "Ignorar objetivos automáticos", other = "DynamicCam controla la cámara" },
	ptBR = { camera = "Câmera", action = "Câmera de ação", off = "Não", left = "Esquerda", right = "Direita", distance = "Distância lateral", tilt = "Inclinar ao olhar à frente", focus = "Virar para o alvo", gentle = "Suave", lock = "Travar", ignore = "Ignorar alvos automáticos", other = "O DynamicCam controla a câmera" },
	ruRU = { camera = "Камера", action = "Экшен-камера", off = "Выкл.", left = "Слева", right = "Справа", distance = "Смещение вбок", tilt = "Наклон при взгляде вперёд", focus = "Поворот к цели", gentle = "Плавно", lock = "Захват", ignore = "Без автоматических целей", other = "Камерой управляет DynamicCam" },
	koKR = { camera = "카메라", action = "액션 카메라", off = "끄기", left = "왼쪽", right = "오른쪽", distance = "옆으로 거리", tilt = "앞을 볼 때 기울이기", focus = "대상 쪽으로 회전", gentle = "부드럽게", lock = "고정", ignore = "자동 대상 무시", other = "DynamicCam이 카메라를 제어합니다" },
	zhCN = { camera = "镜头", action = "动作镜头", off = "关闭", left = "左侧", right = "右侧", distance = "侧向距离", tilt = "向前看时倾斜", focus = "转向目标", gentle = "轻柔", lock = "锁定", ignore = "忽略软目标", other = "镜头由 DynamicCam 控制" },
	zhTW = { camera = "鏡頭", action = "動作鏡頭", off = "關閉", left = "左側", right = "右側", distance = "側向距離", tilt = "向前看時傾斜", focus = "轉向目標", gentle = "輕柔", lock = "鎖定", ignore = "忽略軟目標", other = "鏡頭由 DynamicCam 控制" },
}
local ALIASES = { enGB = "enUS", esMX = "esES" }
local code = GetLocale and GetLocale() or "enUS"
local Camera = { STRINGS = STRINGS, T = STRINGS[ALIASES[code] or code] or STRINGS.enUS }
ns.Camera = Camera

-- The note beside the group's title while another addon has the camera.
function Camera.Other() return C_AddOns ~= nil and C_AddOns.IsAddOnLoaded(OTHER) and Camera.T.other or nil end

-- held: the settings that have a value of ours. looking, turning: a drag with the left button, with the right one.
local held, ready, looking, turning = {}, false, false, false

-- The client's window about experimental settings comes with EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED. Its Disable, which Escape and some other
-- windows press too, resets every test_ setting. The frames that listen do not hear the event for a moment around a write of ours, and
-- hear it again after: another addon's change still brings the window. No Blizzard table or window is touched.
local EVENT, QUIET = "EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED", 0.5
local deaf, writes = nil, 0
local function quiet()
	if not GetFramesRegisteredForEvent then return end

	deaf, writes = deaf or { GetFramesRegisteredForEvent(EVENT) }, writes + 1
	for _, frame in ipairs(deaf) do pcall(frame.UnregisterEvent, frame, EVENT) end
	local mine = writes
	C_Timer.After(QUIET, function()
		if mine ~= writes then return end

		for _, frame in ipairs(deaf) do pcall(frame.RegisterEvent, frame, EVENT) end
		deaf = nil
	end)
end

local function has(name, value)
	local now = GetCVar(name)
	return now == value or tonumber(now) ~= nil and math.abs(tonumber(now) - tonumber(value)) < 0.001
end

local function write(fn, name, value)
	if name:find("^test_") then quiet() end
	if ns.debugOn then ns.DebugCVar(name) end
	pcall(fn, name, value)
end

local function hold(name, value)
	if GetCVar(name) == nil or has(name, value) then return end

	held[name] = true
	write(C_CVar.SetTempCVar, name, value)
end

local function gamepad() return tostring(GetCVar("InputDeviceInterfaceStyle")) == tostring(Enum.InputDeviceInterfaceType.Gamepad) end

local function release(name)
	held[name] = nil
	if GAMEPAD[name] and gamepad() then write(C_CVar.SetTempCVar, name, GAMEPAD[name]) else write(C_CVar.RemoveTempCVar, name) end
end

-- /ftui off, and the app's two masters.
local function wanted()
	return ready and ns.Get("cameraSide") ~= "off" and ns.Get("touch") and ns.Get("addonUi") and (ns.Session() or ns.SessionKind() ~= "touch") and not Camera.Other()
end

-- An enemy, alive, that is the player's target. A soft one is a unit of its own (softenemy) and no target, except with the client's
-- SoftTargetForce: then it is made the target too, a loose one.
local function real()
	return UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDeadOrGhost("target") and not (GetCVar("SoftTargetForce") == "1" and IsTargetLoose())
end

-- What each setting has to be; one that is missing is the player's. On an upright screen the character would stand at its edge.
local function plan()
	if not wanted() then return {} end

	local w, h = GetPhysicalScreenSize()
	local offset = h > w and 0 or OFFSET * ns.Get("cameraDistance") / 100 * (ns.Get("cameraSide") == "left" and 1 or -1)
	local want = { [CENTRED] = "0", [CALM] = "0", [SIDE] = ("%.2f"):format(offset) }
	if ns.Get("cameraTilt") then want[TILT] = "1" end
	-- Not with a controller: no event tells that its stick turns the camera, and the two would pull against each other.
	local focus = ns.Get("cameraFocus")
	if focus == "off" or ns.SessionKind() == "pad" then return want end

	local mine = real()
	want[FOCUS] = (looking or turning or not mine and ns.Get("cameraRealOnly")) and "0" or "1"
	-- A soft target is never locked on, at most turned to gently.
	if focus == "lock" and mine then want[YAW], want[PITCH] = "1", "1" end
	return want
end

-- The client takes these in a fight, unless it calls one secure: that one waits.
local function waits(name) return InCombatLockdown() and select(6, C_CVar.GetCVarInfo(name)) == true end

local function sync()
	local want = plan()
	for _, name in ipairs(ORDER) do
		if want[name] or held[name] then
			if waits(name) then ns.AfterCombat("camera", sync) elseif want[name] then hold(name, want[name]) else release(name) end
		end
	end
end

-- After whatever else listens to the same event, the client's gamepad code among it.
local function soon() C_Timer.After(0, sync) end

-- Everything has its value by now, and every other addon that loads at the start is there.
ns.Listen("PLAYER_ENTERING_WORLD", function()
	ready, looking, turning = true, false, false
	sync()
end)
for _, event in ipairs({ "VARIABLES_LOADED", "INPUT_DEVICE_INTERFACE_TRANSITION" }) do ns.Listen(event, soon) end
for _, event in ipairs({ "FWT_ENABLED", "FWT_SCREEN" }) do ns.Listen(event, sync) end
ns.Listen("FWT_SETTING", function(key) if key:find("^camera") then sync() end end)
ns.Listen("ADDON_LOADED", function(name) if name == OTHER then sync() end end)
for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_TARGET_DIED" }) do ns.Listen(event, sync) end
-- Dead, alive again, or an enemy now.
for _, event in ipairs({ "UNIT_FLAGS", "UNIT_FACTION" }) do ns.Listen(event, function(unit) if unit == "target" then sync() end end) end
-- The thumb's camera drag is one of the two buttons for the client, over heal mode's arch too (GestureReducer.kt).
ns.Listen("PLAYER_STARTED_LOOKING", function() looking = true sync() end)
ns.Listen("PLAYER_STOPPED_LOOKING", function() looking = false sync() end)
ns.Listen("PLAYER_STARTED_TURNING", function() turning = true sync() end)
ns.Listen("PLAYER_STOPPED_TURNING", function() turning = false sync() end)
-- A /reload keeps the temporary values, and the next load may be without this addon.
ns.Listen("ADDONS_UNLOADING", function() for _, name in ipairs(ORDER) do if held[name] then release(name) end end end)
