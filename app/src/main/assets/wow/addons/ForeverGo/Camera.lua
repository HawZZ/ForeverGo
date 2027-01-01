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
-- How low the tilt puts the character, 0 to 1; the game's own is about 0.4.
local PAD, PAD_STRONG = "test_cameraDynamicPitchBaseFovPad", "0.7"
-- The turn towards whoever the player talks to.
local TALK = "test_cameraTargetFocusInteractEnable"
-- The farthest zoom, in steps of 15 yards. The game's own slider ends at 2; 39 yards is where its camera stops on other clients.
local FAR, FARTHEST = "cameraDistanceMaxZoomFactor", 2.6
-- The view follows the character's head. RANGE: fades out from a third of this distance in yards; the game's own 5 shows nothing at a usual zoom.
local HEAD, STANDING, MOVING, RANGE = "test_cameraHeadMovementStrength", "test_cameraHeadMovementStandingStrength", "test_cameraHeadMovementMovingStrength", "test_cameraHeadMovementRangeScale"
local NOD = { light = { [HEAD] = "1", [STANDING] = "0.3", [MOVING] = "0.3", [RANGE] = "60" }, strong = { [HEAD] = "1", [STANDING] = "0.8", [MOVING] = "0.8", [RANGE] = "60" } }
-- Either of them at 1 cancels the offset and the head's movement.
local CENTRED, CALM = "CameraKeepCharacterCentered", "CameraReduceUnexpectedMovement"
local ORDER, GAMEPAD = { CENTRED, CALM, SIDE, TILT, PAD, YAW, PITCH, FOCUS, TALK, FAR, HEAD, STANDING, MOVING, RANGE }, { [CENTRED] = "1", [CALM] = "0" }
-- To the side at 100%, in the setting's own unit. Above 0 the camera goes right, which puts the character left.
local OFFSET = 1.2
-- Addons that write the same settings whenever they are loaded.
local OTHERS = { DynamicCam = true, ControllerForever = true }

local STRINGS = {
	enUS = { camera = "Camera", action = "Action camera", off = "Off", left = "Left", right = "Right", distance = "Distance to the side", focus = "Turn to target", gentle = "Gently", lock = "Lock on", ignore = "Ignore soft targets",
		setup = "Quick setup", calm = "Calm", act = "Action", cinema = "Cinematic", tilt = "Tilt", light = "Light", strong = "Strong", indoors = "Calmer indoors", zoom = "Zoom", further = "Zoom out farther", furtherNote = "Can cost frames", situation = "Zoom by situation",
		fight = "In fights", mount = "Mounted", dungeon = "In dungeons", near = "Near", middle = "Middle", far = "Far", talk = "Close-up when talking", head = "Head movement", headNote = "Can cause motion sickness", strength = "Strength", swap = "Swap camera side", other = "%s controls the camera" },
	deDE = { camera = "Kamera", action = "Action-Kamera", off = "Aus", left = "Links", right = "Rechts", distance = "Abstand zur Seite", focus = "Zum Ziel drehen", gentle = "Sanft", lock = "Fixieren", ignore = "Weiche Ziele ignorieren",
		setup = "Schnellwahl", calm = "Ruhig", act = "Action", cinema = "Filmisch", tilt = "Neigung", light = "Leicht", strong = "Stark", indoors = "Ruhiger in Gebäuden", zoom = "Zoom", further = "Weiter herauszoomen", furtherNote = "Kann Bilder pro Sekunde kosten", situation = "Zoom je nach Lage",
		fight = "Im Kampf", mount = "Auf dem Reittier", dungeon = "In Dungeons", near = "Nah", middle = "Mittel", far = "Weit", talk = "Nahaufnahme beim Reden", head = "Kopfbewegung", headNote = "Kann Übelkeit auslösen", strength = "Stärke", swap = "Kameraseite wechseln", other = "%s steuert die Kamera" },
	frFR = { camera = "Caméra", action = "Caméra d'action", off = "Non", left = "Gauche", right = "Droite", distance = "Décalage latéral", focus = "Vers la cible", gentle = "Doucement", lock = "Verrouiller", ignore = "Ignorer les cibles souples",
		setup = "Réglage rapide", calm = "Calme", act = "Action", cinema = "Cinéma", tilt = "Inclinaison", light = "Légère", strong = "Forte", indoors = "Plus calme en intérieur", zoom = "Zoom", further = "Dézoomer plus loin", furtherNote = "Peut coûter des images par seconde", situation = "Zoom selon la situation",
		fight = "En combat", mount = "Sur une monture", dungeon = "En donjon", near = "Près", middle = "Moyen", far = "Loin", talk = "Gros plan en parlant", head = "Mouvement de tête", headNote = "Peut donner la nausée", strength = "Force", swap = "Changer la caméra de côté", other = "%s contrôle la caméra" },
	itIT = { camera = "Telecamera", action = "Telecamera d'azione", off = "No", left = "Sinistra", right = "Destra", distance = "Distanza laterale", focus = "Verso il bersaglio", gentle = "Piano", lock = "Aggancia", ignore = "Ignora i bersagli automatici",
		setup = "Scelta rapida", calm = "Calma", act = "Azione", cinema = "Cinema", tilt = "Inclinazione", light = "Leggera", strong = "Forte", indoors = "Più calma al chiuso", zoom = "Zoom", further = "Allontana di più", furtherNote = "Può ridurre i fotogrammi", situation = "Zoom secondo la situazione",
		fight = "In combattimento", mount = "Su una cavalcatura", dungeon = "Nelle spedizioni", near = "Vicino", middle = "Medio", far = "Lontano", talk = "Primo piano nei dialoghi", head = "Movimento della testa", headNote = "Può dare nausea", strength = "Intensità", swap = "Cambia lato della telecamera", other = "%s controlla la telecamera" },
	esES = { camera = "Cámara", action = "Cámara de acción", off = "No", left = "Izquierda", right = "Derecha", distance = "Distancia lateral", focus = "Hacia el objetivo", gentle = "Suave", lock = "Fijar", ignore = "Ignorar objetivos automáticos",
		setup = "Ajuste rápido", calm = "Calma", act = "Acción", cinema = "Cine", tilt = "Inclinación", light = "Leve", strong = "Fuerte", indoors = "Más calma en interiores", zoom = "Zoom", further = "Alejar más", furtherNote = "Puede costar fotogramas", situation = "Zoom según la situación",
		fight = "En combate", mount = "En montura", dungeon = "En mazmorras", near = "Cerca", middle = "Medio", far = "Lejos", talk = "Primer plano al hablar", head = "Movimiento de cabeza", headNote = "Puede marear", strength = "Intensidad", swap = "Cambiar cámara de lado", other = "%s controla la cámara" },
	ptBR = { camera = "Câmera", action = "Câmera de ação", off = "Não", left = "Esquerda", right = "Direita", distance = "Distância lateral", focus = "Virar para o alvo", gentle = "Suave", lock = "Travar", ignore = "Ignorar alvos automáticos",
		setup = "Ajuste rápido", calm = "Calma", act = "Ação", cinema = "Cinema", tilt = "Inclinação", light = "Leve", strong = "Forte", indoors = "Mais calma em interiores", zoom = "Zoom", further = "Afastar mais", furtherNote = "Pode custar quadros", situation = "Zoom por situação",
		fight = "Em combate", mount = "Na montaria", dungeon = "Em masmorras", near = "Perto", middle = "Médio", far = "Longe", talk = "Close ao conversar", head = "Movimento da cabeça", headNote = "Pode causar enjoo", strength = "Intensidade", swap = "Trocar o lado da câmera", other = "%s controla a câmera" },
	ruRU = { camera = "Камера", action = "Экшен-камера", off = "Выкл.", left = "Слева", right = "Справа", distance = "Смещение вбок", focus = "Поворот к цели", gentle = "Плавно", lock = "Захват", ignore = "Без автоматических целей",
		setup = "Быстрый выбор", calm = "Спокойно", act = "Экшен", cinema = "Кино", tilt = "Наклон", light = "Слабо", strong = "Сильно", indoors = "Спокойнее в помещении", zoom = "Масштаб", further = "Отдалять дальше", furtherNote = "Может снизить частоту кадров", situation = "Масштаб по ситуации",
		fight = "В бою", mount = "Верхом", dungeon = "В подземельях", near = "Близко", middle = "Средне", far = "Далеко", talk = "Крупный план в разговоре", head = "Движение головы", headNote = "Может укачивать", strength = "Сила", swap = "Сменить сторону камеры", other = "Камерой управляет %s" },
	koKR = { camera = "카메라", action = "액션 카메라", off = "끄기", left = "왼쪽", right = "오른쪽", distance = "옆으로 거리", focus = "대상 쪽으로 회전", gentle = "부드럽게", lock = "고정", ignore = "자동 대상 무시",
		setup = "빠른 설정", calm = "차분하게", act = "액션", cinema = "영화", tilt = "기울기", light = "약하게", strong = "강하게", indoors = "실내에서 차분하게", zoom = "확대/축소", further = "더 멀리 보기", furtherNote = "프레임이 떨어질 수 있음", situation = "상황별 거리",
		fight = "전투 중", mount = "탈것 탑승 중", dungeon = "던전 안", near = "가까이", middle = "중간", far = "멀리", talk = "대화할 때 가까이", head = "머리 움직임", headNote = "멀미가 날 수 있음", strength = "세기", swap = "카메라 방향 바꾸기", other = "카메라 제어: %s" },
	zhCN = { camera = "镜头", action = "动作镜头", off = "关闭", left = "左侧", right = "右侧", distance = "侧向距离", focus = "转向目标", gentle = "轻柔", lock = "锁定", ignore = "忽略软目标",
		setup = "快速设置", calm = "平稳", act = "动作", cinema = "电影", tilt = "倾斜", light = "轻微", strong = "强烈", indoors = "室内更平稳", zoom = "缩放", further = "拉得更远", furtherNote = "可能降低帧数", situation = "按情况缩放",
		fight = "战斗中", mount = "骑乘时", dungeon = "地下城中", near = "近", middle = "中", far = "远", talk = "对话时拉近", head = "头部晃动", headNote = "可能引起眩晕", strength = "强度", swap = "切换镜头左右", other = "镜头由 %s 控制" },
	zhTW = { camera = "鏡頭", action = "動作鏡頭", off = "關閉", left = "左側", right = "右側", distance = "側向距離", focus = "轉向目標", gentle = "輕柔", lock = "鎖定", ignore = "忽略軟目標",
		setup = "快速設定", calm = "平穩", act = "動作", cinema = "電影", tilt = "傾斜", light = "輕微", strong = "強烈", indoors = "室內更平穩", zoom = "縮放", further = "拉得更遠", furtherNote = "可能降低幀數", situation = "依情況縮放",
		fight = "戰鬥中", mount = "騎乘時", dungeon = "地城中", near = "近", middle = "中", far = "遠", talk = "對話時拉近", head = "頭部晃動", headNote = "可能引起暈眩", strength = "強度", swap = "切換鏡頭左右", other = "鏡頭由 %s 控制" },
}
local ALIASES = { enGB = "enUS", esMX = "esES" }
local code = GetLocale and GetLocale() or "enUS"
local Camera = { STRINGS = STRINGS, T = STRINGS[ALIASES[code] or code] or STRINGS.enUS }
ns.Camera = Camera

-- The note beside the group's title while another addon has the camera.
function Camera.Other()
	for name in pairs(OTHERS) do if C_AddOns and C_AddOns.IsAddOnLoaded(name) then return Camera.T.other:format(name) end end
end

-- share: how much of the offset is there, in STEPS. None of it indoors, where it would bump into the walls.
local STEPS, STEP_SECONDS = 10, 0.05
local share, easing = STEPS, false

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
function Camera.Allowed()
	return ready and ns.Get("touch") and ns.Get("addonUi") and (ns.Session() or ns.SessionKind() ~= "touch") and not Camera.Other()
end

-- An enemy, alive, that is the player's target. A soft one is a unit of its own (softenemy) and no target, except with the client's
-- SoftTargetForce: then it is made the target too, a loose one.
local function real()
	return UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDeadOrGhost("target") and not (GetCVar("SoftTargetForce") == "1" and IsTargetLoose())
end

-- What each setting has to be; one that is missing is the player's. On an upright screen the character would stand at its edge.
local function plan()
	if not Camera.Allowed() then return {} end

	local want, side, head, tilt = {}, ns.Get("cameraSide"), NOD[ns.Get("cameraHead")], ns.Get("cameraTilt")
	for name, value in pairs(head or {}) do want[name] = value end
	-- Only ever farther: a player whose own value is higher keeps it.
	if ns.Get("cameraFar") and (held[FAR] or (tonumber(GetCVar(FAR)) or FARTHEST) < FARTHEST) then want[FAR] = tostring(FARTHEST) end
	if Camera.talking then want[TALK] = "1" end
	if head or side ~= "off" then want[CENTRED], want[CALM] = "0", "0" end
	if side == "off" then return want end

	local w, h = GetPhysicalScreenSize()
	-- On the left the character would stand under the window of whoever talks.
	local middle = h > w or share == 0 or Camera.talking and side == "left"
	want[SIDE] = ("%.2f"):format(middle and 0 or OFFSET * ns.Get("cameraDistance") / 100 * share / STEPS * (side == "left" and 1 or -1))
	if tilt ~= "off" then want[TILT] = "1" end
	if tilt == "strong" then want[PAD] = PAD_STRONG end
	-- Not with a controller: no event tells that its stick turns the camera, and the two would pull against each other.
	local focus = ns.Get("cameraFocus")
	if focus == "off" or ns.SessionKind() == "pad" then return want end

	local mine = real()
	want[FOCUS] = (looking or turning or Camera.talking or not mine and ns.Get("cameraRealOnly")) and "0" or "1"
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

Camera.Sync = sync

function Camera.Dragging() return looking or turning end

local function roomy() return ns.Get("cameraIndoors") and IsIndoors() and 0 or STEPS end

-- To the middle on the way in and back on the way out, in half a second. Turning round at the door turns it round.
local function ease()
	easing = false
	local to = roomy()
	if share == to then return end

	share = share + (to > share and 1 or -1)
	sync()
	easing = share ~= to
	if easing then C_Timer.After(STEP_SECONDS, ease) end
end

-- After whatever else listens to the same event, the client's gamepad code among it.
local function soon() C_Timer.After(0, sync) end

-- Everything has its value by now, and every other addon that loads at the start is there.
ns.Listen("PLAYER_ENTERING_WORLD", function()
	ready, looking, turning, share = true, false, false, roomy()
	sync()
end)
for _, event in ipairs({ "VARIABLES_LOADED", "INPUT_DEVICE_INTERFACE_TRANSITION" }) do ns.Listen(event, soon) end
for _, event in ipairs({ "FWT_ENABLED", "FWT_SCREEN" }) do ns.Listen(event, sync) end
ns.Listen("FWT_SETTING", function(key)
	if not key:find("^camera") then return end

	share = roomy()
	sync()
end)
-- No event is only for this: the last one comes as mounts become usable, which is at the door.
for _, event in ipairs({ "ZONE_CHANGED_INDOORS", "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "NEW_WMO_CHUNK", "MINIMAP_UPDATE_ZOOM", "SPELL_UPDATE_USABLE" }) do
	ns.Listen(event, function() if ready and not easing and ns.Get("cameraSide") ~= "off" then ease() end end)
end
ns.Listen("ADDON_LOADED", function(name) if OTHERS[name] then sync() end end)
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

-- Quick setup: a tap fills in every row of the page, and the side stays the player's. Farther and zooming by itself cost frames or surprise:
-- off in all three.
local PRESETS = {
	calm = { cameraDistance = 50, cameraTilt = "off", cameraFocus = "off", cameraHead = "off", cameraTalk = false },
	act = { cameraDistance = 100, cameraTilt = "light", cameraFocus = "gentle", cameraHead = "off", cameraTalk = false },
	cinema = { cameraDistance = 150, cameraTilt = "strong", cameraFocus = "off", cameraHead = "light", cameraTalk = true },
}
for _, rows in pairs(PRESETS) do
	rows.cameraRealOnly, rows.cameraIndoors, rows.cameraFar, rows.cameraFight, rows.cameraMount, rows.cameraDungeon = true, true, false, "off", "off", "off"
end

-- The one the rows are at now, if any.
function Camera.Preset()
	if ns.Get("cameraSide") == "off" then return end

	for id, rows in pairs(PRESETS) do
		local same = true
		for key, value in pairs(rows) do same = same and ns.Get(key) == value end
		if same then return id end
	end
end

function Camera.Use(id)
	for key, value in pairs(PRESETS[id]) do ns.Set(key, value) end
	if ns.Get("cameraSide") == "off" then ns.Set("cameraSide", "right") end
end

function Camera.Swap()
	local side = ns.Get("cameraSide")
	if side == "off" then return ns.Print(("%s: %s"):format(Camera.T.action, Camera.T.off)) end

	ns.Set("cameraSide", side == "left" and "right" or "left")
end
