local _, ns = ...
if not ns.app then return end
-- The client's own action camera: the character to one side, a tilt, a turn towards the target. Off at first, and while it is off no camera
-- setting is read or written. In the core, as it stays on with a controller too; its switches are on the hub's Camera page (HubSettings.lua).
--
-- All of it is temporary values (C_CVar.SetTempCVar), which the client never saves: the player's own are back as soon as ours are taken away,
-- and after a crash or without this addon they were never gone. Never a plain SetCVar: one the client does not take this way stays as it is.
--
-- The client's gamepad code (Blizzard_Gamepad/Core.lua) has temporary values of its own for CENTRED and CALM and the layer holds one value
-- for each: it takes ours away at every change of the style, so they are set again after it, and its own are put back when ours go.
--
-- Nothing of ours moves the view within one frame: what moves it is eased (Easing, below), and a switch is only thrown while its strength is 0.
local SIDE, TILT, FOCUS = "test_cameraOverShoulder", "test_cameraDynamicPitch", "test_cameraTargetFocusEnemyEnable"
-- How hard the client turns towards it, 0 to 1.
local YAW, PITCH = "test_cameraTargetFocusEnemyStrengthYaw", "test_cameraTargetFocusEnemyStrengthPitch"
-- How low the tilt puts the character, 0 to 1; the game's own is about 0.4. MILD: where the switch for it is thrown.
local PAD, MILD, TILTS = "test_cameraDynamicPitchBaseFovPad", 0.25, { light = 0.4, strong = 0.7 }
-- The turn towards whoever the player talks to.
local TALK, TALK_YAW, TALK_PITCH = "test_cameraTargetFocusInteractEnable", "test_cameraTargetFocusInteractStrengthYaw", "test_cameraTargetFocusInteractStrengthPitch"
-- The farthest zoom, in steps of 15 yards. The game's own slider ends at 2; 39 yards is where its camera stops on other clients.
local FAR, FARTHEST = "cameraDistanceMaxZoomFactor", 2.6
-- The view follows the character's head. RANGE: fades out from a third of this distance in yards; the game's own 5 shows nothing at a usual zoom.
local HEAD, STANDING, MOVING, RANGE = "test_cameraHeadMovementStrength", "test_cameraHeadMovementStandingStrength", "test_cameraHeadMovementMovingStrength", "test_cameraHeadMovementRangeScale"
local NOD = { light = { [HEAD] = "1", [STANDING] = "0.3", [MOVING] = "0.3", [RANGE] = "60" }, strong = { [HEAD] = "1", [STANDING] = "0.8", [MOVING] = "0.8", [RANGE] = "60" } }
-- The client's own camera that swings in behind the character, with a mouse and with a controller.
local STICK, PAD_STICK = "CameraFollowOnStick", "GamepadCameraFollowOnStick"
-- Either of them at 1 cancels the offset and the head's movement.
local CENTRED, CALM = "CameraKeepCharacterCentered", "CameraReduceUnexpectedMovement"
-- Written in this order, and given back in the other one: a switch after its strength, and off before it.
local ORDER, GAMEPAD = { CENTRED, CALM, SIDE, PAD, TILT, STICK, PAD_STICK, PITCH, YAW, FOCUS, TALK_YAW, TALK_PITCH, TALK, FAR, HEAD, STANDING, MOVING, RANGE }, { [CENTRED] = "1", [CALM] = "0" }
-- To the side at 100%, in the setting's own unit. Above 0 the camera goes right, which puts the character left.
local OFFSET = 1.2
-- Addons that write the same settings whenever they are loaded.
local OTHERS = { DynamicCam = true, ControllerForever = true }

local STRINGS = {
	enUS = { camera = "Camera", action = "Action camera", off = "Off", left = "Left", right = "Right", distance = "Distance to the side", focus = "Turn to target", gentle = "Gently", lock = "Strong", cast = "Turn when I attack", soft = "Turn to soft target", drag = "When I drag", letgo = "Let go", nudge = "Nudge",
		setup = "Quick setup", calm = "Calm", act = "Action", cinema = "Cinematic", tilt = "Tilt", light = "Light", strong = "Strong", indoors = "Calmer indoors", zoom = "Zoom", further = "Zoom out farther", furtherNote = "Can cost frames", situation = "Zoom by situation",
		fight = "In fights", mount = "Mounted", dungeon = "In dungeons", near = "Near", middle = "Middle", far = "Far", talk = "Close-up when talking", head = "Head movement", headNote = "Can cause motion sickness", strength = "Strength", swap = "Swap camera side", other = "%s controls the camera" },
	deDE = { camera = "Kamera", action = "Action-Kamera", off = "Aus", left = "Links", right = "Rechts", distance = "Abstand zur Seite", focus = "Zum Ziel drehen", gentle = "Sanft", lock = "Stark", cast = "Beim Angriff", soft = "Zum weichen Ziel", drag = "Beim Ziehen", letgo = "Loslassen", nudge = "Leicht",
		setup = "Schnellwahl", calm = "Ruhig", act = "Action", cinema = "Filmisch", tilt = "Neigung", light = "Leicht", strong = "Stark", indoors = "Ruhiger in Gebäuden", zoom = "Zoom", further = "Weiter herauszoomen", furtherNote = "Kann Bilder pro Sekunde kosten", situation = "Zoom je nach Lage",
		fight = "Im Kampf", mount = "Auf dem Reittier", dungeon = "In Dungeons", near = "Nah", middle = "Mittel", far = "Weit", talk = "Nahaufnahme beim Reden", head = "Kopfbewegung", headNote = "Kann Übelkeit auslösen", strength = "Stärke", swap = "Kameraseite wechseln", other = "%s steuert die Kamera" },
	frFR = { camera = "Caméra", action = "Caméra d'action", off = "Non", left = "Gauche", right = "Droite", distance = "Décalage latéral", focus = "Vers la cible", gentle = "Doucement", lock = "Fortement", cast = "Quand j'attaque", soft = "Vers cible souple", drag = "Si je glisse", letgo = "Relâcher", nudge = "Un peu",
		setup = "Réglage rapide", calm = "Calme", act = "Action", cinema = "Cinéma", tilt = "Inclinaison", light = "Légère", strong = "Forte", indoors = "Plus calme en intérieur", zoom = "Zoom", further = "Dézoomer plus loin", furtherNote = "Peut coûter des images par seconde", situation = "Zoom selon la situation",
		fight = "En combat", mount = "Sur une monture", dungeon = "En donjon", near = "Près", middle = "Moyen", far = "Loin", talk = "Gros plan en parlant", head = "Mouvement de tête", headNote = "Peut donner la nausée", strength = "Force", swap = "Changer la caméra de côté", other = "%s contrôle la caméra" },
	itIT = { camera = "Telecamera", action = "Telecamera d'azione", off = "No", left = "Sinistra", right = "Destra", distance = "Distanza laterale", focus = "Verso il bersaglio", gentle = "Piano", lock = "Forte", cast = "Quando attacco", soft = "Bersaglio autom.", drag = "Quando trascino", letgo = "Lascia", nudge = "Un po'",
		setup = "Scelta rapida", calm = "Calma", act = "Azione", cinema = "Cinema", tilt = "Inclinazione", light = "Leggera", strong = "Forte", indoors = "Più calma al chiuso", zoom = "Zoom", further = "Allontana di più", furtherNote = "Può ridurre i fotogrammi", situation = "Zoom secondo la situazione",
		fight = "In combattimento", mount = "Su una cavalcatura", dungeon = "Nelle spedizioni", near = "Vicino", middle = "Medio", far = "Lontano", talk = "Primo piano nei dialoghi", head = "Movimento della testa", headNote = "Può dare nausea", strength = "Intensità", swap = "Cambia lato della telecamera", other = "%s controlla la telecamera" },
	esES = { camera = "Cámara", action = "Cámara de acción", off = "No", left = "Izquierda", right = "Derecha", distance = "Distancia lateral", focus = "Hacia el objetivo", gentle = "Suave", lock = "Fuerte", cast = "Girar al atacar", soft = "Objetivo autom.", drag = "Al arrastrar", letgo = "Soltar", nudge = "Un poco",
		setup = "Ajuste rápido", calm = "Calma", act = "Acción", cinema = "Cine", tilt = "Inclinación", light = "Leve", strong = "Fuerte", indoors = "Más calma en interiores", zoom = "Zoom", further = "Alejar más", furtherNote = "Puede costar fotogramas", situation = "Zoom según la situación",
		fight = "En combate", mount = "En montura", dungeon = "En mazmorras", near = "Cerca", middle = "Medio", far = "Lejos", talk = "Primer plano al hablar", head = "Movimiento de cabeza", headNote = "Puede marear", strength = "Intensidad", swap = "Cambiar cámara de lado", other = "%s controla la cámara" },
	ptBR = { camera = "Câmera", action = "Câmera de ação", off = "Não", left = "Esquerda", right = "Direita", distance = "Distância lateral", focus = "Virar para o alvo", gentle = "Suave", lock = "Forte", cast = "Virar ao atacar", soft = "Alvo automático", drag = "Ao arrastar", letgo = "Soltar", nudge = "Um pouco",
		setup = "Ajuste rápido", calm = "Calma", act = "Ação", cinema = "Cinema", tilt = "Inclinação", light = "Leve", strong = "Forte", indoors = "Mais calma em interiores", zoom = "Zoom", further = "Afastar mais", furtherNote = "Pode custar quadros", situation = "Zoom por situação",
		fight = "Em combate", mount = "Na montaria", dungeon = "Em masmorras", near = "Perto", middle = "Médio", far = "Longe", talk = "Close ao conversar", head = "Movimento da cabeça", headNote = "Pode causar enjoo", strength = "Intensidade", swap = "Trocar o lado da câmera", other = "%s controla a câmera" },
	ruRU = { camera = "Камера", action = "Экшен-камера", off = "Выкл.", left = "Слева", right = "Справа", distance = "Смещение вбок", focus = "Поворот к цели", gentle = "Плавно", lock = "Сильно", cast = "Поворот в атаке", soft = "К автоцели", drag = "При сдвиге", letgo = "Отпускать", nudge = "Немного",
		setup = "Быстрый выбор", calm = "Спокойно", act = "Экшен", cinema = "Кино", tilt = "Наклон", light = "Слабо", strong = "Сильно", indoors = "Спокойнее в помещении", zoom = "Масштаб", further = "Отдалять дальше", furtherNote = "Может снизить частоту кадров", situation = "Масштаб по ситуации",
		fight = "В бою", mount = "Верхом", dungeon = "В подземельях", near = "Близко", middle = "Средне", far = "Далеко", talk = "Крупный план в разговоре", head = "Движение головы", headNote = "Может укачивать", strength = "Сила", swap = "Сменить сторону камеры", other = "Камерой управляет %s" },
	koKR = { camera = "카메라", action = "액션 카메라", off = "끄기", left = "왼쪽", right = "오른쪽", distance = "옆으로 거리", focus = "대상 쪽으로 회전", gentle = "부드럽게", lock = "강하게", cast = "공격할 때 회전", soft = "자동 대상으로 회전", drag = "드래그할 때", letgo = "놓기", nudge = "조금",
		setup = "빠른 설정", calm = "차분하게", act = "액션", cinema = "영화", tilt = "기울기", light = "약하게", strong = "강하게", indoors = "실내에서 차분하게", zoom = "확대/축소", further = "더 멀리 보기", furtherNote = "프레임이 떨어질 수 있음", situation = "상황별 거리",
		fight = "전투 중", mount = "탈것 탑승 중", dungeon = "던전 안", near = "가까이", middle = "중간", far = "멀리", talk = "대화할 때 가까이", head = "머리 움직임", headNote = "멀미가 날 수 있음", strength = "세기", swap = "카메라 방향 바꾸기", other = "카메라 제어: %s" },
	zhCN = { camera = "镜头", action = "动作镜头", off = "关闭", left = "左侧", right = "右侧", distance = "侧向距离", focus = "转向目标", gentle = "轻柔", lock = "强烈", cast = "攻击时转向", soft = "转向软目标", drag = "拖动时", letgo = "松开", nudge = "微调",
		setup = "快速设置", calm = "平稳", act = "动作", cinema = "电影", tilt = "倾斜", light = "轻微", strong = "强烈", indoors = "室内更平稳", zoom = "缩放", further = "拉得更远", furtherNote = "可能降低帧数", situation = "按情况缩放",
		fight = "战斗中", mount = "骑乘时", dungeon = "地下城中", near = "近", middle = "中", far = "远", talk = "对话时拉近", head = "头部晃动", headNote = "可能引起眩晕", strength = "强度", swap = "切换镜头左右", other = "镜头由 %s 控制" },
	zhTW = { camera = "鏡頭", action = "動作鏡頭", off = "關閉", left = "左側", right = "右側", distance = "側向距離", focus = "轉向目標", gentle = "輕柔", lock = "強烈", cast = "攻擊時轉向", soft = "轉向軟目標", drag = "拖曳時", letgo = "放開", nudge = "微調",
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

-- held: the settings that have a value of ours.
-- own: what they were before it.
local held, own, ready = {}, {}, false
-- When the turn towards an enemy rests. dragging: a finger turns the camera. releasedAt, softAt: the end of the last drag, the last change of
-- the soft enemy.
local dragging, releasedAt, softAt = false, -math.huge, -math.huge

-- lock, gentle: how hard the turn pulls, 0 to 1, and with Near within reach of a melee hit, where the client's pull follows each step of the
-- enemy. Then seconds. How long it takes to get there: in, for an enemy picked; range, as it comes closer or the setting changes; death; talk;
-- drag, as a finger takes over, and again, after it; side, the offset; tilt. How long it waits: hold, before a button that is down is a drag
-- (the app's tap is 0.04); back and backGentle, after a drag; soft, for which a soft enemy has to stay the same, or be another one before the
-- one the player attacks is given up; castKeep, after the fight before that one is; linger, before the switch goes off after a death.
local TUNE = { lock = 0.6, lockNear = 0.3, gentle = 0.35, gentleNear = 0.2, ["in"] = 1, range = 0.6, death = 1.2, linger = 1.5, talk = 0.3, drag = 0.2, again = 0.8, side = 0.5, tilt = 0.8,
	hold = 0.1, back = 0.8, backGentle = 1.5, soft = 0.5, castKeep = 3 }

-- The client's window about experimental settings comes with EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED. Its Disable, which Escape and some other
-- windows press too, resets every test_ setting. The frames that listen do not hear the event for a moment around a write of ours, and
-- hear it again after: another addon's change still brings the window. No Blizzard table or window is touched.
local EVENT, QUIET = "EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED", 0.5
-- Shown only while something eases. It has no parent: the game's interface can be hidden meanwhile.
local mover = CreateFrame("Frame")
mover:Hide()
local deaf, writes = nil, 0
local function hear()
	for _, frame in ipairs(deaf or {}) do pcall(frame.RegisterEvent, frame, EVENT) end
	deaf = nil
end
-- Once for a whole ease: none hears it while the mover is shown, and the end of the ease comes here again.
local function quiet()
	if not GetFramesRegisteredForEvent then return end

	deaf, writes = deaf or { GetFramesRegisteredForEvent(EVENT) }, writes + 1
	for _, frame in ipairs(deaf) do pcall(frame.UnregisterEvent, frame, EVENT) end
	local mine = writes
	C_Timer.After(QUIET, function() if mine == writes and not mover:IsShown() then hear() end end)
end

-- Written at each step of an ease: the Debug Log has one line for all of it instead.
local EASED = { [SIDE] = true, [PAD] = true, [YAW] = true, [TALK_YAW] = true, [TALK_PITCH] = true }
-- How often anything was written, for the log.
Camera.writes = 0

local function has(name, value)
	local now = GetCVar(name)
	return now == value or tonumber(now) ~= nil and math.abs(tonumber(now) - tonumber(value)) < 0.001
end

local function write(fn, name, value)
	local easing = mover:IsShown()
	if name:find("^test_") and not easing then quiet() end
	if ns.debugOn then ns.DebugCVar(name, easing and EASED[name]) end
	Camera.writes = Camera.writes + 1
	pcall(fn, name, value)
end

local function hold(name, value)
	if GetCVar(name) == nil or has(name, value) then return end

	if not held[name] then held[name], own[name] = true, GetCVar(name) end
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

-- Easing -----------------------------------------------------------------------------------------------------------------
-- Critically damped springs: at is the value on the screen, v its speed, which a new goal keeps. w: how fast. most: the farthest in one frame,
-- also where the time asked for is too short for it. turn: how hard the view turns to the enemy; talk: to whoever the player talks to, as a
-- share of the client's own strength; offset: to the side, in the setting's unit; pad: how low the tilt puts the character.
local function spring(name, most) return { name = name, most = most, at = 0, v = 0, goal = 0, w = 6, moving = false } end
local turn, talk, offset, pad = spring("turn", 0.08), spring("talk", 0.08), spring("offset", 0.25), spring("tilt", 0.08)
local EASES = { turn, talk, offset, pad }
-- A long frame counts as this much: the view waits for it instead of catching up.
local LONGEST = 0.05
-- Whether the offset and the tilt have a value of ours.
local sided, tilted = false, false

-- For the log: the last kind of enemy.
local kind = "nobody"

local function text(value) return ("%.2f"):format(value) end

-- One line for an ease, as it ends.
local function told(ease, how)
	if not (ns.debugOn and ease.since) then return end

	ns.Debug("cam", ("%s (%s) %.2f to %.2f, %s: %s at %.2f, %.1f s, largest step %.2f"):format(ease.name, kind, ease.from, ease.goal, ease.why, how, ease.at, GetTime() - ease.since, ease.step), "I", InCombatLockdown())
end

local function put(ease, value)
	if ease.moving then told(ease, "cut") end
	ease.at, ease.goal, ease.v, ease.moving, ease.since = value, value, 0, false, nil
end

-- why: for the log. The zoom changes its mind with every look: that stays one ease.
local function send(ease, goal, seconds, why)
	local w = 6 / math.max(seconds, LONGEST)
	if ease.goal == goal then
		ease.w = math.max(ease.w, w)
		return
	end
	if not ease.moving or ease.why ~= why then
		if ease.moving then told(ease, "interrupted") end
		ease.from, ease.since, ease.step, ease.why = ease.at, GetTime(), 0, why
	end
	ease.goal, ease.w, ease.moving = goal, w, true
	if mover:IsShown() then return end

	quiet()
	mover:Show()
end

-- True as it arrives.
local function move(ease, dt)
	if not ease.moving then return end

	local x, e, was = ease.at - ease.goal, math.exp(-ease.w * dt), ease.at
	local t = (ease.v + ease.w * x) * dt
	local at, v = ease.goal + (x + t) * e, (ease.v - ease.w * t) * e
	if math.abs(at - was) > ease.most then
		at = was + (at > was and ease.most or -ease.most)
		v = (at - was) / dt
	end
	-- A slower spring would carry the speed of a faster one past the goal.
	if x * (at - ease.goal) < 0 then at, v = ease.goal, 0 end
	ease.at, ease.v, ease.step = at, v, math.max(ease.step, math.abs(at - was))
	if math.abs(at - ease.goal) >= 0.005 or math.abs(v) >= 0.01 then return end

	ease.at, ease.v, ease.moving = ease.goal, 0, false
	told(ease, "reached")
	return true
end

-- An enemy the player picked comes first, then one the client only offers (a soft one) but the player attacks, then any soft one. A soft one is
-- a unit of its own (softenemy) and no target, except with the client's SoftTargetForce: then it is made the target too, a loose one.
-- byHand: the player picked it, with a tap on the world or a targeting command (Camera.Pick). The client also gives targets by itself (an
-- attacker, the next one after a kill): those are only offered too, as the loose ones are.
-- changedAt: when the target changed.
local byHand, pressedAt, changedAt = true, -math.huge, -math.huge
local function loose() return not byHand or GetCVar("SoftTargetForce") == "1" and IsTargetLoose() end
local function enemy(unit) return UnitExists(unit) and UnitCanAttack("player", unit) and not UnitIsDeadOrGhost(unit) end
local function offered() return loose() and enemy("target") and "target" or enemy("softenemy") and "softenemy" or nil end
-- cast: the offered enemy the player attacks; gone: since when another one or none is offered instead.
local cast
local function aim()
	if enemy("target") and not loose() then return "real", ns.Get("cameraFocus") end
	-- With its row off it is a soft one like any other.
	if cast and ns.Get("cameraCast") ~= "off" then return "cast", ns.Get("cameraCast") end
	if offered() then return "soft", ns.Get("cameraSoft") end
end

-- Whether any of the three rows is in use.
function Camera.Turns() return ns.Get("cameraFocus") ~= "off" or ns.Get("cameraCast") ~= "off" or ns.Get("cameraSoft") ~= "off" end

-- In touch only: with a controller no event tells that its stick turns the camera, and the two would pull against each other.
local function turns()
	return ns.SessionKind() == "touch" and ns.Get("cameraSide") ~= "off" and Camera.Turns()
end

-- A timer may come a moment before its time.
local EARLY = 0.01
-- Calmer indoors. Only after a while: in a doorway the client changes its mind with every step. since: nil outside.
local INSIDE, since = 1, nil
function Camera.indoors() return since ~= nil and GetTime() + EARLY >= since + INSIDE end

-- Nothing may bend a run nobody steers, and in the saddle it is no fight: these end the turn at once, not in an ease.
local function riding() return IsMounted() or UnitOnTaxi("player") end

-- Why the turn rests now, if it does. A run is no reason: the stick goes by the camera, so a turn during it makes the run a circle.
local function resting(who, how)
	local now = GetTime() + EARLY
	if Camera.talking then return "talk" end
	if Camera.autorun then return "autorun" end
	if riding() then return "mounted" end
	-- With Nudge a drag changes nothing here: the app limits it (GestureReducer.kt).
	local letsGo = ns.Get("cameraDrag") ~= "nudge"
	if dragging and letsGo then return "drag" end
	if letsGo and now < releasedAt + (how == "lock" and TUNE.back or TUNE.backGentle) then return "back" end
	-- The pull would go to whoever is offered in the meantime.
	if who == "cast" and cast.gone and offered() then return "soft" end
	if who == "soft" and now < softAt + TUNE.soft then return "soft" end
end

-- What the turn does now, for CameraLog.lua too. on: there is an enemy, and its row wants it. why: it rests.
local function look()
	local who, how = aim()
	local on = who ~= nil and how ~= "off"
	return { who = who, how = how, on = on, drag = on and dragging, why = on and resting(who, how) or nil }
end

-- How far the camera is, in yards; nil when the client does not say.
function Camera.Distance()
	local ok, yards = pcall(function() return GetCameraZoom() + 0 end)
	return ok and yards or nil
end

-- How much of something there is at this zoom: none up to from, all of it over yards farther out.
local function share(from, over) return math.max(0, math.min(1, ((Camera.Distance() or math.huge) - from) / over)) end

-- The offset where there is room for one. Close up the character would leave the picture. Not on an upright screen, where it would stand at the
-- edge; not in the saddle, as it grows with the model; on the left not under the window of whoever talks.
local function aside()
	local side = ns.Get("cameraSide")
	local w, h = GetPhysicalScreenSize()
	if h > w or Camera.indoors() or Camera.talking and side == "left" or riding() then return 0 end

	return OFFSET * ns.Get("cameraDistance") / 100 * (side == "left" and 1 or -1) * share(2, 3)
end

-- The tilt: close up it would look at the floor, and indoors a strong one at the ceiling.
local function low()
	local most = TILTS[ns.Get("cameraTilt")] or MILD
	if Camera.indoors() then most = math.min(most, TILTS.light) end
	return MILD + (most - MILD) * share(5, 5)
end

-- The player's own offset, as far as the client shows it.
local function mine(name) return tonumber(held[name] and own[name] or GetCVar(name)) or 0 end
local function home()
	if gamepad() or mine(CENTRED) == 1 or mine(CALM) == 1 then return 0 end

	return mine(SIDE)
end

-- A switch is thrown there: with a tilt of the player's own, at that one.
local function level() return mine(TILT) == 1 and mine(PAD) or MILD end

local function every(ticker, on, seconds, fn)
	if on then return ticker or C_Timer.NewTicker(seconds, fn) end
	if ticker then ticker:Cancel() end
end

-- No event tells of a zoom by hand, and the core hooks nothing: a slow look.
local LOOK = 0.2
local looker, seen
local function zoomed()
	local yards = Camera.Distance()
	if yards == seen then return end

	seen = yards
	Camera.Sync()
end

-- Within reach of a melee hit: the range of an ability of the player's own, the only distance an addon may ask for in a fight. (For
-- CheckInteractDistance the client blocks addons there.) Without an answer it counts as near.
local RANGE_LOOK, REACH = 0.5, 8
local hit, ranger, close, other
local function melee()
	local book, spells = C_SpellBook, C_Spell
	for line = 1, book.GetNumSpellBookSkillLines() do
		local skill = book.GetSpellBookSkillLineInfo(line)
		for i = skill.itemIndexOffset + 1, skill.itemIndexOffset + skill.numSpellBookItems do
			local item = book.GetSpellBookItemInfo(i, Enum.SpellBookSpellBank.Player)
			if item and item.spellID and not item.isPassive and not item.isOffSpec and item.itemType == Enum.SpellBookItemType.Spell and spells.IsSpellHarmful(item.spellID) then
				local info = spells.GetSpellInfo(item.spellID)
				if info and info.maxRange > 0 and info.maxRange <= REACH then return item.spellID end
			end
		end
	end
	return false
end
ns.Listen("SPELLS_CHANGED", function() hit = nil end)

local function isNear()
	local ok, answer = pcall(function()
		if hit == nil then hit = melee() end
		if not hit then return nil end

		return C_Spell.IsSpellInRange(hit, aim() ~= "real" and offered() or "target")
	end)
	if not ok or issecretvalue and issecretvalue(answer) then return true end
	return answer ~= false and answer ~= 0
end

-- One other answer can be a step back and forth: two of them count.
local function ranged()
	local near = isNear()
	if near == close then other = nil return end
	if other ~= near then other = near return end

	close, other = near, nil
	Camera.Sync()
end

-- Whether there is an enemy the turn goes to now. linger: how long the switch for it stays on without one.
local engaged, linger = false, -math.huge
local function away() linger = -math.huge put(turn, 0) end
-- The turn as it was before a new target ended it, for a pick that is told of in the same frame, after the target (Camera.Pick). Until the next
-- frame its switch stays on, without any strength.
local before, beforeAt
local function cut()
	before, beforeAt = {}, GetTime()
	for key, value in pairs(turn) do before[key] = value end
	away()
	linger = beforeAt + 2 * EARLY
	C_Timer.After(2 * EARLY, Camera.Sync)
end
local function giveTurnBack() if beforeAt == GetTime() then for key, value in pairs(before) do turn[key] = value end end end

local function strength(how) return TUNE[close and how .. "Near" or how] end

-- What each setting has to be; one that is missing is the player's. Sends the eases on their way first: what moves the view is written as it
-- is at this moment, and goes on from the mover.
local function plan()
	local allowed, want = Camera.Allowed(), {}
	local side, head = allowed and ns.Get("cameraSide") or "off", allowed and NOD[ns.Get("cameraHead")]
	for name, value in pairs(head or {}) do want[name] = value end
	-- Only ever farther: a player whose own value is higher keeps it.
	if allowed and ns.Get("cameraFar") and (held[FAR] or (tonumber(GetCVar(FAR)) or FARTHEST) < FARTHEST) then want[FAR] = tostring(FARTHEST) end

	looker = every(looker, side ~= "off", LOOK, zoomed)
	-- The offset and the tilt begin and end at the player's own.
	if side ~= "off" and not sided then sided = true put(offset, home()) end
	if sided then
		send(offset, side ~= "off" and aside() or home(), TUNE.side, "offset")
		sided = side ~= "off" or offset.moving
	end
	local tilt = side ~= "off" and ns.Get("cameraTilt") ~= "off"
	if tilt and not tilted then tilted = true put(pad, level()) end
	if tilted then
		send(pad, tilt and low() or level(), TUNE.tilt, "tilt")
		tilted = tilt or pad.moving
	end
	if sided then want[SIDE] = text(offset.at) end
	if head or sided then want[CENTRED], want[CALM] = "0", "0" end
	if tilted then want[PAD], want[TILT] = text(pad.at), "1" end

	-- The turn to the enemy and the one to whoever talks: one has gone before the other comes.
	local now = allowed and turns() and look() or nil
	local why = now and now.why
	kind = now and now.on and now.who or kind
	local was = engaged
	engaged = not not (now and now.on and not why)
	if engaged and not was then close, other = isNear(), nil end
	ranger = every(ranger, engaged, RANGE_LOOK, ranged)
	-- The client pulls to whoever is its target now. Is that one nobody asked for, an ease to nothing would still swing the view over to it.
	local stray = now and (now.how == "off" or now.who == "cast" and cast.gone and offered())
	if Camera.autorun or riding() or not now and ns.SessionKind() ~= "touch" then away()
	elseif stray and turn.at > 0 and changedAt == GetTime() then cut()
	elseif stray then if beforeAt ~= GetTime() then away() end
	elseif engaged and talk.at == 0 then
		local how = turn.goal > 0 and "range" or turn.rested and "again" or "in"
		send(turn, strength(now.how), TUNE[how], how)
		turn.rested, linger = false, -math.huge
	else
		turn.rested = why == "drag" or why == "back"
		local how = Camera.talking and "talk" or why == "drag" and "drag" or now and not now.on and "death" or "range"
		if how ~= "death" then linger = -math.huge end
		send(turn, 0, TUNE[how], how)
	end
	local over = not turn.moving and turn.at == 0 and GetTime() + EARLY >= linger
	local speaks = allowed and Camera.talking and not Camera.autorun and over
	if Camera.autorun then put(talk, 0) else send(talk, speaks and 1 or 0, TUNE[speaks and "in" or "talk"], "talk") end

	if talk.at > 0 or talk.moving then
		want[TALK] = "1"
		for name, usual in pairs({ [TALK_YAW] = 1, [TALK_PITCH] = 0.75 }) do want[name] = text((tonumber(held[name] and own[name] or GetCVar(name)) or usual) * talk.at) end
	end
	-- Up and down is the tilt's.
	if now or not over then want[PITCH], want[YAW], want[FOCUS] = "0", text(turn.at), over and "0" or "1" end
	-- The client's own follower would pull against it.
	if now and now.on or not over then want[STICK], want[PAD_STICK] = "0", "0" end
	return want, now
end

-- The client takes these in a fight, unless it calls one secure: that one waits.
local function waits(name) return InCombatLockdown() and select(6, C_CVar.GetCVarInfo(name)) == true end

-- All at once: another addon has the camera now, or nobody is there to ease it any more.
local function drop()
	for _, ease in ipairs(EASES) do put(ease, 0) end
	sided, tilted, engaged, linger = false, false, false, -math.huge
	looker, ranger = every(looker, false), every(ranger, false)
	if mover:IsShown() then
		mover:Hide()
		quiet()
	end
	for i = #ORDER, 1, -1 do if held[ORDER[i]] then release(ORDER[i]) end end
end

local function sync()
	if not ready or Camera.Other() then return drop() end

	local want, now = plan()
	local function set(name)
		if waits(name) then ns.AfterCombat("camera", sync) elseif want[name] then hold(name, want[name]) else release(name) end
	end
	for i = #ORDER, 1, -1 do if held[ORDER[i]] and not want[ORDER[i]] then set(ORDER[i]) end end
	for _, name in ipairs(ORDER) do if want[name] then set(name) end end
	if ns.debugOn and Camera.Note then Camera.Note(now) end
end

-- For the app (Beacon.lua): it holds a drag back to a nudge. Only that, never why.
function Camera.Nudging() return engaged and ns.Get("cameraDrag") == "nudge" end

-- For the log.
function Camera.State() return { at = turn.at, goal = turn.goal, near = close, offset = offset.at, tilt = tilted and pad.at or nil } end

Camera.Sync = sync

local function frame(dt)
	if dt <= 0 then return end

	local arrived, moving = false, false
	for _, ease in ipairs(EASES) do arrived = move(ease, math.min(dt, LONGEST)) or arrived end
	-- Without an enemy the switch outlives the strength: the client may be at an ease of its own.
	if turn.why == "death" and arrived and turn.at == 0 and not turn.moving and GetCVar(FOCUS) == "1" and linger < 0 then
		linger = GetTime() + TUNE.linger
		C_Timer.After(TUNE.linger, sync)
	end
	-- The next step of whatever waited for it; else only the values that move.
	if arrived then sync()
	else
		if offset.moving and not waits(SIDE) then hold(SIDE, text(offset.at)) end
		if pad.moving and not waits(PAD) then hold(PAD, text(pad.at)) end
		if turn.moving and not waits(YAW) then hold(YAW, text(turn.at)) end
		if talk.moving then for name, usual in pairs({ [TALK_YAW] = 1, [TALK_PITCH] = 0.75 }) do hold(name, text((tonumber(own[name]) or usual) * talk.at)) end end
	end
	for _, ease in ipairs(EASES) do moving = moving or ease.moving end
	if moving then return end

	mover:Hide()
	quiet()
end
mover:SetScript("OnUpdate", function(_, dt)
	local ok, problem = pcall(frame, dt)
	if ok then return end

	-- Nothing of ours may go on by itself after that.
	drop()
	error(problem, 0)
end)

function Camera.Dragging() return dragging end

-- Asked at whatever may come with a door.
local function door()
	if not IsIndoors() then
		if since then since = nil sync() end
		return
	end
	if since then return end

	since = GetTime()
	C_Timer.After(INSIDE, function() if since and ready then if IsIndoors() then sync() else door() end end end)
end
-- Without the wait, where nobody walks through a door.
local function place() since = ns.Get("cameraSide") ~= "off" and ns.Get("cameraIndoors") and IsIndoors() and (since or -math.huge) or nil end

-- After whatever else listens to the same event, the client's gamepad code among it.
local function soon() C_Timer.After(0, sync) end

-- Everything has its value by now, and every other addon that loads at the start is there.
ns.Listen("PLAYER_ENTERING_WORLD", function()
	ready, dragging, releasedAt, softAt, since, cast = true, false, -math.huge, -math.huge, nil, nil
	-- The signal for it is from before this load.
	Camera.autorun = IsPlayerMoving and IsPlayerMoving() or false
	place()
	-- Behind the loading screen: the offset and the tilt are there when it goes, the turn comes after it.
	drop()
	if Camera.Allowed() and ns.Get("cameraSide") ~= "off" then
		sided, tilted = true, ns.Get("cameraTilt") ~= "off"
		put(offset, aside())
		put(pad, low())
	end
	sync()
end)
for _, event in ipairs({ "VARIABLES_LOADED", "INPUT_DEVICE_INTERFACE_TRANSITION" }) do ns.Listen(event, soon) end
for _, event in ipairs({ "FWT_ENABLED", "FWT_SCREEN" }) do ns.Listen(event, sync) end
ns.Listen("FWT_SETTING", function(key)
	if not key:find("^camera") then return end

	place()
	sync()
end)
-- No event is only for this: the last one comes as mounts become usable, which is at the door.
for _, event in ipairs({ "ZONE_CHANGED_INDOORS", "ZONE_CHANGED", "ZONE_CHANGED_NEW_AREA", "NEW_WMO_CHUNK", "MINIMAP_UPDATE_ZOOM", "SPELL_UPDATE_USABLE" }) do
	ns.Listen(event, function() if ready and ns.Get("cameraSide") ~= "off" and ns.Get("cameraIndoors") then door() end end)
end
ns.Listen("PLAYER_MOUNT_DISPLAY_CHANGED", sync)
ns.Listen("ADDON_LOADED", function(name) if OTHERS[name] then sync() end end)

-- The soft enemy the player attacks -----------------------------------------------------------------------------------------
-- Only watched: the player's target and the client's offers stay as they are. What tells of an attack is what Blizzard's own gamepad code goes
-- by (Blizzard_GamepadTargeting/TargetLogic.lua, OnAbilityUsed), and the auto-attack.

-- Only to know the same enemy again, and never written down. The client may keep it to itself: then any change is another enemy.
local function identity(unit)
	local ok, id = pcall(UnitGUID, unit)
	if ok and not (issecretvalue and issecretvalue(id)) then return id end
end

-- CARRY: how long after an attack the client may take it on to the next enemy by itself. offeredAt: when the enemy offered now came.
-- pick: how the player picks a target in this very moment. pickedHow: how the one there now was picked.
-- RUN: presses no farther apart than this are one run. A player taps a spell on through a kill, and the next of those taps casts at whoever is
-- offered then. Recorded on a phone: mostly 0.17 s apart, 0.37 s at most around a kill; and a frame at 20 a second, as presses come with frames.
local CARRY, RUN = 1.5, 0.42
local handed, offeredAt, offeredId, foughtAt, pick, pickedHow = nil, -math.huge, nil, -math.huge, nil, nil
-- Whether the target is one the player picked. The same one again stays what it was.
local function pickedBy()
	if not UnitExists("target") then byHand, handed = true, nil return end

	local id, forced = identity("target"), GetCVar("SoftTargetForce") == "1" and IsTargetLoose()
	changedAt = GetTime()
	byHand = not forced and (pick ~= nil or id ~= nil and id == handed)
	handed = byHand and id or nil
	if byHand then pick, pickedHow = nil, pick or pickedHow end
	if not ns.debugOn or byHand or forced or not enemy("target") then return end

	-- The word of a pick can come just after the target.
	local mine, ago = changedAt, GetTime() - pressedAt
	C_Timer.After(0, function()
		if not byHand and mine == changedAt then ns.Debug("cam", ("the game picked a target, last press %.1f s ago: only offered"):format(ago), "I", InCombatLockdown()) end
	end)
end

-- meant: the presses that go on now began after this enemy was offered (a key of a keyboard is heard by nobody). waiting: spells started at it
-- by older presses.
local meant, waiting = false, {}
local function offer()
	local unit = offered()
	local id = unit and identity(unit)
	if unit and id and id == offeredId then return end

	offeredAt, offeredId, meant, waiting = GetTime(), id, false, {}
end

-- For the log: what makes the turn go to this enemy.
function Camera.Rule(who)
	local time = GetTime()
	local target = not UnitExists("target") and "none" or IsTargetLoose() and "loose" or byHand and "not loose" or "not loose, by the game"
	if who == "real" then return ("picked by %s, target %s"):format(pickedHow or "the player", target) end

	local rule = who == "cast" and ("acted, %s %.1f s ago"):format(cast.why, time - cast.at) or "soft row"
	return ("%s, offered for %.1f s, target %s"):format(rule, time - offeredAt, target)
end

local function picked() return UnitExists("target") and not loose() and not UnitIsDeadOrGhost("target") end

local function giveUp(why)
	if not cast then return end

	cast = nil
	if ns.debugOn then ns.Debug("cam", "cast target over: " .. why, "I", InCombatLockdown()) end
	sync()
end

local function rested() if cast and not InCombatLockdown() and GetTime() + EARLY >= cast.keep then giveUp("out of the fight") end end
local function keep(seconds)
	cast.keep = GetTime() + seconds
	C_Timer.After(seconds, rested)
end

local function attacks(why, seconds)
	local unit = offered()
	if not (ready and unit and turns()) or picked() then return end
	if ns.Get("cameraCast") == "off" then
		-- A target of the game's that the player attacks is the player's.
		if unit == "target" and not byHand and not IsTargetLoose() then
			byHand, handed, pickedHow = true, identity(unit), "an attack"
			sync()
		end
		return
	end

	if cast and cast.gone then giveUp("another one") end
	if not cast then cast = { id = identity(unit), unit = unit, fresh = true } end
	cast.why, cast.at = why, GetTime()
	if cast.fresh then
		cast.fresh = nil
		if ns.debugOn then ns.Debug("cam", "cast target: " .. why, "I", InCombatLockdown()) end
		if engaged then close, other = isNear(), nil end
	end
	-- A fight that never begins ends it too.
	keep(TUNE.castKeep + (seconds or 0))
	sync()
end
-- An attack that goes on by itself begins again at the next enemy, without the player.
local function begins()
	if GetTime() <= foughtAt + CARRY and not meant then
		if ns.debugOn and offered() then ns.Debug("cam", "the attack went on by itself: no act", "I", InCombatLockdown()) end
		return
	end
	attacks("attack")
end
local function fought() foughtAt = GetTime() end
ns.Listen("PLAYER_ENTER_COMBAT", begins)
ns.Listen("START_AUTOREPEAT_SPELL", begins)
ns.Listen("PLAYER_LEAVE_COMBAT", fought)
ns.Listen("STOP_AUTOREPEAT_SPELL", fought)
-- A spell from presses that began before this enemy was offered counts only once it is done: the taps may be left over
-- from the one before, and then the player walks away from it.
ns.Listen("UNIT_SPELLCAST_SENT", function(unit, _, guid, spell)
	if unit ~= "player" or not offered() then return end

	-- Of a spell the client keeps to itself nothing is known.
	local ok, harmful, seconds = pcall(function()
		-- A shot that repeats goes on by itself too: begins() hears of it.
		if issecretvalue and issecretvalue(spell) or C_Spell.IsAutoRepeatSpell(spell) then return false end
		return C_Spell.IsSpellHarmful(spell), ((C_Spell.GetSpellInfo(spell) or {}).castTime or 0) / 1000
	end)
	if not ok or issecretvalue and issecretvalue(harmful) or not harmful then return end
	if meant then return attacks("spell", seconds) end

	if not (issecretvalue and issecretvalue(guid)) then waiting[guid] = true end
	if ns.debugOn then ns.Debug("cam", "a spell from presses older than this enemy: counts when it is done", "I", InCombatLockdown()) end
end)
ns.Listen("UNIT_SPELLCAST_SUCCEEDED", function(unit, guid)
	if unit == "player" and not (issecretvalue and issecretvalue(guid)) and waiting[guid] then attacks("spell done") end
end)
ns.Listen("PLAYER_REGEN_ENABLED", function() if cast then keep(TUNE.castKeep) end end)

-- Whether it is still offered. For a moment the client may offer another one, or none.
local function offers()
	if not cast then return end
	if picked() then return giveUp("target picked") end

	local unit = offered()
	local id = unit and identity(unit)
	if id and id == cast.id then cast.gone = nil return end
	if cast.gone then return end

	local mine = { at = GetTime() }
	cast.gone = mine
	C_Timer.After(TUNE.soft, function() if cast and cast.gone == mine then giveUp("no longer offered") end end)
end

-- No event comes with its death when the client offers the next one at once: then offers() ends it.
local function died(unit)
	if not UnitExists(unit) or enemy(unit) then return end

	if UnitIsDeadOrGhost(unit) then fought() end
	if not cast or cast.gone then return end
	if cast.id and identity(unit) == cast.id or not cast.id and unit == cast.unit then giveUp("dead") end
end

-- A soft enemy changes by itself while the character runs past several: the turn waits until one stays.
local function changed()
	offer()
	offers()
	if not turns() or ns.Get("cameraSoft") == "off" then return sync() end

	softAt = GetTime()
	if engaged and aim() ~= "real" then close, other = isNear(), nil end
	sync()
	C_Timer.After(TUNE.soft, sync)
end
ns.Listen("PLAYER_SOFT_ENEMY_CHANGED", changed)
local function retarget()
	pickedBy()
	-- The client eases from one to the next by itself. Another one can be at another range.
	if engaged then close, other = isNear(), nil end
	if loose() then return changed() end

	if picked() then giveUp("target picked") end
	sync()
end
ns.Listen("PLAYER_TARGET_CHANGED", retarget)

-- The player picks a target now. how: for the log. certain: what is the target after it is the player's, also when it was it before.
-- The client changes the target and sends PLAYER_TARGET_CHANGED within the click or the command itself (a SynchronousEvent in its own
-- documentation), so they share a frame, and only which of the two is heard first is open. One more frame is for an event that is late after
-- all. Counted in frames, as a time would be too long at one frame rate and too short at another: at 20 a second it is at most 0.1 s.
local picks = 0
function Camera.Pick(how, certain)
	pick, picks = how, picks + 1
	local mine = picks
	if not byHand and UnitExists("target") and (certain or changedAt == GetTime()) then
		giveTurnBack()
		retarget()
	end
	-- The second one waits for a later frame for certain: the time does not go on within one.
	C_Timer.After(0, function() C_Timer.After(0.001, function() if mine == picks then pick = nil end end) end)
end
ns.Listen("PLAYER_TARGET_DIED", function()
	fought()
	died("target")
	sync()
end)
-- Dead, alive again, or an enemy now.
for _, event in ipairs({ "UNIT_FLAGS", "UNIT_FACTION" }) do ns.Listen(event, function(unit)
	if unit ~= "target" and unit ~= "softenemy" then return end

	died(unit)
	sync()
end) end

-- A finger that turns the camera is a mouse button that stays down on the world (GestureReducer.kt). Not PLAYER_STARTED_LOOKING and TURNING:
-- the client sends one of those for the stick as well, and it lasts longer than the run.
local ZOOMS = { "cameraFight", "cameraMount", "cameraDungeon" }
local CHECK = 0.4
local pressed, presses, drags = nil, 0, 0

-- Whether anything asks for it: the turn, or the zoom by situation (CameraZoom.lua).
local function asked()
	if not Camera.Allowed() then return false end
	if turns() or ns.Get("cameraTalk") then return true end

	for _, key in ipairs(ZOOMS) do if ns.Get(key) ~= "off" then return true end end
	return false
end

local function letGo()
	pressed, presses = nil, presses + 1
	if not dragging then return end

	dragging, releasedAt = false, GetTime()
	sync()
	-- Both, as the next enemy's row can be another one.
	for _, key in ipairs({ "back", "backGentle" }) do C_Timer.After(TUNE[key], sync) end
	ns.Fire("FWT_CAMERA_FREE")
end

-- The event of a button that goes up can be lost, in another window for one.
local function check(mine)
	if not dragging or mine ~= drags then return end
	if not (pressed and IsMouseButtonDown(pressed)) then return letGo() end

	C_Timer.After(CHECK, function() check(mine) end)
end

-- A nameplate is a frame, but a tap on one is a tap on its enemy.
local function onPlate()
	local ok, is = pcall(function()
		local plates, frame = {}, GetMouseFoci()[1]
		for _, plate in ipairs(C_NamePlate.GetNamePlates()) do plates[plate] = true end
		while frame and not plates[frame] do frame = frame:GetParent() end
		return frame ~= nil
	end)
	return ok and is
end

-- tap: a button that went down on the world or on a nameplate, until it is a drag. The app's own clicks last 40 ms (TouchSpec.CLICK_MS).
local tap
ns.Listen("GLOBAL_MOUSE_DOWN", function(button)
	if GetTime() > pressedAt + RUN then meant = true end
	pressedAt, tap = GetTime(), nil
	if button ~= "LeftButton" and button ~= "RightButton" then return end

	local over = ns.OverUI()
	if not over or onPlate() then
		local mine = { button = button }
		tap = mine
		C_Timer.After(TUNE.hold, function() if tap == mine then tap = nil end end)
	end
	if over or not asked() then return end

	pressed, presses = button, presses + 1
	local mine = presses
	if dragging then return end

	C_Timer.After(TUNE.hold, function()
		if mine ~= presses then return end

		dragging, drags = true, drags + 1
		sync()
		local this = drags
		C_Timer.After(CHECK, function() check(this) end)
	end)
end)
ns.Listen("GLOBAL_MOUSE_UP", function(button)
	if button == pressed then letGo() end
	if not tap or tap.button ~= button then return end

	tap = nil
	-- The enemy the game had given is tapped: no event comes, as the target stays the same.
	local id = UnitExists("mouseover") and identity("mouseover")
	Camera.Pick("a tap", id and id == identity("target"))
end)

-- The app says so before its auto-run key goes down and after the one that ends it (MoveStickView.kt). The client tells nobody, only that the
-- character stands again; which it also does for a moment between the stick and the run.
local START = 1
local ranAt = -math.huge
local function stands() if Camera.autorun and not (IsPlayerMoving and IsPlayerMoving()) then Camera.AutoRun(false) end end
function Camera.AutoRun(on)
	if Camera.autorun == on then return end

	Camera.autorun = on
	sync()
	if not on then return end

	ranAt = GetTime()
	C_Timer.After(START, stands)
end
ns.Listen("PLAYER_STOPPED_MOVING", function() if Camera.autorun and GetTime() + EARLY >= ranAt + START then Camera.AutoRun(false) end end)

-- A /reload keeps the temporary values, and the next load may be without this addon.
ns.Listen("ADDONS_UNLOADING", function()
	ready = false
	drop()
	hear()
end)

-- Quick setup: a tap fills in every row of the page, and the side stays the player's. Farther and zooming by itself cost frames or surprise:
-- off in all three.
local PRESETS = {
	calm = { cameraDistance = 50, cameraTilt = "off", cameraFocus = "off", cameraCast = "off", cameraHead = "off", cameraTalk = false },
	act = { cameraDistance = 100, cameraTilt = "light", cameraFocus = "lock", cameraCast = "lock", cameraHead = "off", cameraTalk = false },
	cinema = { cameraDistance = 150, cameraTilt = "strong", cameraFocus = "gentle", cameraCast = "gentle", cameraHead = "light", cameraTalk = true },
}
for _, rows in pairs(PRESETS) do
	rows.cameraSoft, rows.cameraDrag, rows.cameraIndoors, rows.cameraFar, rows.cameraFight, rows.cameraMount, rows.cameraDungeon = "off", "letgo", true, false, "off", "off", "off"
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
