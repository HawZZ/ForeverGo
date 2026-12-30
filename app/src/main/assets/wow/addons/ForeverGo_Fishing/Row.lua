local ns = ForeverGoUI
if not (ns and ns.app and ns.app.fishing) then return end
-- The small fishing buttons, one row that is there while a pole is on: Fish (Fish.lua, only while the main button does not fish), the switch
-- (Gear.lua), the lure (Lure.lua), the food (Food.lua, only when there was some as the pole went on) and throw again (Again.lua).
-- In landscape it is an Edit Mode element like the others. Until the player moves it, it stands where nothing else is, and that place is
-- worked out anew with each UI load, never saved. Upright it is over the stick, in line with the stances and custom buttons, which start
-- right of it (ForeverGo_Touch/Portrait.lua rows). In a fight it stays as it is.
-- WIDEST: dp from the row to the spell's name, which hangs under the cast bar. MOST: how many buttons the free place is for.
local FISHING, WIDEST, GAP, MOST = 7620, 32, 4, 5
local FISH, FOOD, LAST = 0, 3, 4
local Slot = ns.Slot

local root = CreateFrame("Frame", "ForeverGoFishingRow", ns.Secure, "SecureHandlerStateTemplate")
root:SetSize(1, 1)
-- Under every window of the game.
root:SetFrameStrata("LOW")
root:Hide()
local Row = { root = root, buttons = {} }
ns.FishRow = Row

-- As large as the custom buttons beside them upright.
local function size() return math.min(ns.Buttons.QuickGrid().slot, WIDEST) end
local function lengthOf(n) return n * (size() + GAP) - GAP end
-- The food has its place without any too, so the row is as long as it ever gets.
local function count() return ns.MainFishes() and LAST or LAST + 1 end
-- dp the row takes from the others' upright, with the space to them. Without a pole too, so that equipping one moves nothing.
function ns.RowTaken() return lengthOf(count()) + 2 * GAP end

-- As in Spellbook.lua: the client reports one of these locales.
local STRINGS = {
	enUS = { pole = "Fishing pole", noPole = "No fishing pole", full = "Bags are full", noWeapons = "No weapons to switch to", noLure = "No lures", counts = "%d caught · %d got away",
		noFood = "No fishing food", lureOff = "Lure is off", title = "Fishing", quiet = "Quieter music, clearer splash", quietNote = "Only while fishing", thisTime = "This time",
		casts = "Casts", caught = "Caught", away = "Got away", time = "Time", minutes = "%d min", nothing = "Nothing caught yet" },
	deDE = { pole = "Angel", noPole = "Keine Angel", full = "Taschen sind voll", noWeapons = "Keine Waffen zum Wechseln", noLure = "Keine Köder", counts = "%d gefangen · %d entwischt",
		noFood = "Kein Angelessen", lureOff = "Köder ist ab", title = "Angeln", quiet = "Leisere Musik, klareres Platschen", quietNote = "Nur beim Angeln", thisTime = "Dieses Mal",
		casts = "Würfe", caught = "Gefangen", away = "Entwischt", time = "Zeit", minutes = "%d Min.", nothing = "Noch nichts gefangen" },
	frFR = { pole = "Canne à pêche", noPole = "Pas de canne à pêche", full = "Les sacs sont pleins", noWeapons = "Aucune arme à reprendre", noLure = "Pas d'appât", counts = "%d pris · %d échappés",
		noFood = "Pas de plat de pêche", lureOff = "L'appât n'agit plus", title = "Pêche", quiet = "Musique plus basse, plouf plus net", quietNote = "Seulement pendant la pêche", thisTime = "Cette fois",
		casts = "Lancers", caught = "Pris", away = "Échappés", time = "Durée", minutes = "%d min", nothing = "Rien de pris" },
	esES = { pole = "Caña de pescar", noPole = "No hay caña de pescar", full = "Las bolsas están llenas", noWeapons = "No hay armas que recuperar", noLure = "No hay cebos", counts = "%d capturados · %d escapados",
		noFood = "No hay comida de pesca", lureOff = "El cebo se acabó", title = "Pesca", quiet = "Música más baja, chapoteo más claro", quietNote = "Solo mientras pescas", thisTime = "Esta vez",
		casts = "Lanzamientos", caught = "Capturados", away = "Escapados", time = "Tiempo", minutes = "%d min", nothing = "Nada capturado aún" },
	itIT = { pole = "Canna da pesca", noPole = "Nessuna canna da pesca", full = "Le borse sono piene", noWeapons = "Nessuna arma da riprendere", noLure = "Nessuna esca", counts = "%d presi · %d scappati",
		noFood = "Nessun cibo da pesca", lureOff = "L'esca è finita", title = "Pesca", quiet = "Musica più bassa, tonfo più chiaro", quietNote = "Solo mentre peschi", thisTime = "Questa volta",
		casts = "Lanci", caught = "Presi", away = "Scappati", time = "Tempo", minutes = "%d min", nothing = "Ancora niente" },
	ptBR = { pole = "Vara de pesca", noPole = "Sem vara de pesca", full = "As bolsas estão cheias", noWeapons = "Nenhuma arma para trocar", noLure = "Sem iscas", counts = "%d pescados · %d escaparam",
		noFood = "Sem comida de pesca", lureOff = "A isca acabou", title = "Pesca", quiet = "Música mais baixa, respingo mais claro", quietNote = "Só enquanto pesca", thisTime = "Desta vez",
		casts = "Arremessos", caught = "Pescados", away = "Escaparam", time = "Tempo", minutes = "%d min", nothing = "Nada pescado ainda" },
	ruRU = { pole = "Удочка", noPole = "Нет удочки", full = "Сумки заполнены", noWeapons = "Нет оружия для смены", noLure = "Нет наживки", counts = "поймано %d · сорвалось %d",
		noFood = "Нет еды для рыбалки", lureOff = "Наживка кончилась", title = "Рыбная ловля", quiet = "Музыка тише, всплеск яснее", quietNote = "Только во время рыбалки", thisTime = "В этот раз",
		casts = "Забросы", caught = "Поймано", away = "Сорвалось", time = "Время", minutes = "%d мин", nothing = "Пока ничего" },
	koKR = { pole = "낚싯대", noPole = "낚싯대가 없습니다", full = "가방이 가득 찼습니다", noWeapons = "바꿀 무기가 없습니다", noLure = "미끼가 없습니다", counts = "잡음 %d · 놓침 %d",
		noFood = "낚시 음식이 없습니다", lureOff = "미끼 효과가 끝났습니다", title = "낚시", quiet = "음악은 작게, 물소리는 또렷하게", quietNote = "낚시하는 동안만", thisTime = "이번",
		casts = "던진 횟수", caught = "잡음", away = "놓침", time = "시간", minutes = "%d분", nothing = "아직 잡은 것이 없습니다" },
	zhCN = { pole = "鱼竿", noPole = "没有鱼竿", full = "背包已满", noWeapons = "没有可换回的武器", noLure = "没有鱼饵", counts = "钓到 %d · 逃脱 %d",
		noFood = "没有钓鱼食物", lureOff = "鱼饵已失效", title = "钓鱼", quiet = "音乐更轻，水花声更清楚", quietNote = "仅在钓鱼时", thisTime = "本次",
		casts = "抛竿", caught = "钓到", away = "逃脱", time = "时间", minutes = "%d 分钟", nothing = "还没有钓到" },
	zhTW = { pole = "魚竿", noPole = "沒有魚竿", full = "背包已滿", noWeapons = "沒有可換回的武器", noLure = "沒有魚餌", counts = "釣到 %d · 逃脫 %d",
		noFood = "沒有釣魚食物", lureOff = "魚餌已失效", title = "釣魚", quiet = "音樂更輕，水花聲更清楚", quietNote = "僅在釣魚時", thisTime = "本次",
		casts = "拋竿", caught = "釣到", away = "逃脫", time = "時間", minutes = "%d 分鐘", nothing = "還沒有釣到" },
}
local ALIASES = { enGB = "enUS", esMX = "esES" }
local code = GetLocale and GetLocale() or "enUS"
Row.STRINGS, Row.T = STRINGS, STRINGS[ALIASES[code] or code] or STRINGS.enUS

-- Fishing lines are private: only in the saved copy of the log. Items by their number.
function Row.Log(text) if ns.debugOn then ns.Debug("fishing", text, "I", true) end end
function Row.Refuse(text, why)
	Row.Log("refused: " .. why)
	UIErrorsFrame:AddMessage(text, 1, 0.1, 0.1)
end
-- A short notice on the same line, in the game's yellow.
function Row.Notice(text)
	Row.Log("notice: " .. text)
	UIErrorsFrame:AddMessage(text, 1, 0.82, 0)
end

-- By name, which casts the highest rank the player has; nil without the profession.
function Row.Spell() return GetProfessions and select(4, GetProfessions()) and C_Spell.GetSpellName(FISHING) or nil end

-- Button i of the row, acting once, on the release.
function Row.Button(name, i)
	local button = CreateFrame("Button", name, root, "SecureActionButtonTemplate")
	button.icon = Slot.Skin(button).icon
	ns.Slotless.Release(button)
	Row.buttons[i] = button

	return button
end

local editing, entered = false, false

local function present(i)
	if i == FISH then return not ns.MainFishes() end
	return i ~= FOOD or Row.food or editing
end

local function apply(place)
	local d, pitch, long = ns.Dp(size()), ns.Dp(size() + GAP), ns.Dp(lengthOf(count()))
	local vertical, at = place.vertical, 0
	root:SetSize(vertical and d or long, vertical and long or d)
	for i = FISH, LAST do
		local button, there = Row.buttons[i], present(i)
		if i == FISH or i == FOOD then button:SetShown(there) end
		if there then
			Slot.Shape(button, place.square)
			button:SetSize(d, d)
			Slot.Size(button, d)
			button:ClearAllPoints()
			button:SetPoint("TOPLEFT", root, "TOPLEFT", vertical and 0 or at * pitch, vertical and -at * pitch or 0)
			at = at + 1
		end
	end
	ns.Buttons.put(root, place)
	local shown = (ns.Fishing() or editing) and ns.Session() and place.visible ~= false
	RegisterStateDriver(root, "visibility", shown and "[petbattle][vehicleui][overridebar] hide; show" or "hide")
end

local default = { point = "BOTTOM", x = 0, y = 60, scale = 1, visible = true }
ns.Element({
	id = "fishing", name = Row.T.title, frame = root, shape = true, minScale = 0.6, maxScale = 1.4,
	default = default, apply = apply, option = { place = "vertical", label = "Vertical layout" },
	upright = function() return { point = "BOTTOMLEFT", x = ns.UPRIGHT_DP.latch, y = ns.UPRIGHT_DP.row, scale = 1 } end,
	inside = function()
		local out = {}
		for i = FISH, LAST do if present(i) then out[#out + 1] = Row.buttons[i] end end
		return out
	end,
})

-- Beside the wheel at the bottom, or the nearest place that covers nothing. Once for each size of the screen.
local foundFor
local function findPlace()
	local W, H = ns.Screen()
	local now = W .. " " .. H .. " " .. size()
	if now == foundFor or not entered or ns.Upright() or not ns.ScreenSettled() or ns.char.layout.fishing or not (ns.Fishing() or editing) then return end

	foundFor = now
	local w, h = ns.Dp(lengthOf(MOST)), ns.Dp(size())
	local l, t = ns.EditMode.Free(root, ns.WheelLeft() - w - ns.Dp(2 * GAP), H - ns.Grid().B - h, w, h)
	-- By its left end: a wheel and a grid have another number of buttons.
	default.point, default.x, default.y = "BOTTOMLEFT", ns.Unit(l), ns.Unit(H - t - h)
end

local function sync()
	if ns.char then findPlace() end
	ns.Fire("FWT_LAYOUT", "fishing")
end
function Row.Sync() ns.AfterCombat("fishing:row", sync) end
ns.Listen("PLAYER_ENTERING_WORLD", function() entered = true end)
for _, event in ipairs({ "FWT_POLE", "FWT_SCREEN", "FWT_ENABLED", "FWT_QUICK", "FWT_GRID", "PLAYER_ENTERING_WORLD" }) do ns.Listen(event, Row.Sync) end
ns.Listen("FWT_LAYOUT", function(id) if id == "wheel" then Row.Sync() end end)
ns.Listen("FWT_SETTING", function(key) if key == "wheel" then Row.Sync() end end)
ns.Listen("FWT_EDIT", function(on)
	editing = not not on
	Row.Sync()
end)
