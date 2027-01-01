local ns = ForeverGoUI
if not (ns and ns.app and ns.Wheel and ns.Grid and ns.Grid.Bar) then return end
-- Heal mode: a tap on a button whose entry has heal = { place, stay, again } opens an arch of friends, a tap on one casts the button's
-- spell on them. place: "spell", "right" or "left", nil for the setting. stay: the arch stays open after a cast. again: a second tap on the
-- spell casts it on the player, else it closes the arch. What it looks like: HealView.lua. Its toolbar: HealEdit.lua.
-- Ported from ForeverController Tweaks' Healer mode rings (ForeverControllerTweaks_Rings/Rings.lua, MIT, same author).
-- Everything from the first tap on runs in restricted code, so a fight changes nothing: the wrap on the button opens the arch in place of
-- the cast, each place is a secure button with a unit that never changes while a spell waits, and the game itself says who the unit is now.
-- The player's target is never touched. Nothing here picks a friend, sorts them or casts by itself.
-- Places 1 to 5: the player and the own group. 6: the target. 7 to 21: the rest of a raid, page 2 the twenty after them.
local Heal = {}
ns.Heal = Heal

local PLACES, RAID_PLACES, OTHERS = 6, 21, 35
local LETTERS = { spell = "S", right = "R", left = "L" }
-- The agreed drawing is 738 px high on a phone 384 dp high.
local PX = 384 / 738

-- Words, in the client's languages, as in Spellbook.lua.
local STRINGS = {
	enUS = { heal = "Heal mode", size = "Size", lock = "Lock", delete = "Delete", remove = "Remove", where = "Where friends show", default = "Default", spell = "Spell", right = "Right", left = "Left", after = "After a cast", close = "Close", stay = "Stay open",
		again = "Tap the spell again", cancel = "Cancel", me = "Cast on me", every = "For every button set to Default", around = "Around the spell", rightThumb = "Right thumb", leftThumb = "Left thumb", new = "New heal buttons", starts = "What a button starts with" },
	deDE = { heal = "Heilmodus", size = "Größe", lock = "Sperren", delete = "Löschen", remove = "Entfernen", where = "Wo Freunde erscheinen", default = "Standard", spell = "Zauber", right = "Rechts", left = "Links", after = "Nach einem Zauber", close = "Schließen", stay = "Offen lassen",
		again = "Zauber erneut antippen", cancel = "Abbrechen", me = "Auf mich wirken", every = "Für alle Tasten auf Standard", around = "Um den Zauber", rightThumb = "Rechter Daumen", leftThumb = "Linker Daumen", new = "Neue Heiltasten", starts = "Womit eine Taste beginnt" },
	frFR = { heal = "Mode soins", size = "Taille", lock = "Verrouiller", delete = "Supprimer", remove = "Retirer", where = "Où les amis s'affichent", default = "Défaut", spell = "Sort", right = "Droite", left = "Gauche", after = "Après un sort", close = "Fermer", stay = "Rester ouvert",
		again = "Toucher encore le sort", cancel = "Annuler", me = "Lancer sur moi", every = "Pour chaque bouton sur Défaut", around = "Autour du sort", rightThumb = "Pouce droit", leftThumb = "Pouce gauche", new = "Nouveaux boutons de soin", starts = "Réglage de départ d'un bouton" },
	esES = { heal = "Modo sanar", size = "Tamaño", lock = "Bloquear", delete = "Borrar", remove = "Quitar", where = "Dónde salen los amigos", default = "General", spell = "Hechizo", right = "Derecha", left = "Izquierda", after = "Tras lanzar", close = "Cerrar", stay = "Seguir abierto",
		again = "Tocar otra vez el hechizo", cancel = "Cancelar", me = "Lanzar sobre mí", every = "Para cada botón en General", around = "Alrededor del hechizo", rightThumb = "Pulgar derecho", leftThumb = "Pulgar izquierdo", new = "Botones de sanar nuevos", starts = "Con qué empieza un botón" },
	itIT = { heal = "Modalità cura", size = "Dimensioni", lock = "Blocca", delete = "Elimina", remove = "Rimuovi", where = "Dove appaiono gli amici", default = "Standard", spell = "Magia", right = "Destra", left = "Sinistra", after = "Dopo un lancio", close = "Chiudi", stay = "Resta aperto",
		again = "Tocca ancora la magia", cancel = "Annulla", me = "Lancia su di me", every = "Per ogni pulsante su Standard", around = "Intorno alla magia", rightThumb = "Pollice destro", leftThumb = "Pollice sinistro", new = "Nuovi pulsanti di cura", starts = "Come parte un pulsante" },
	ptBR = { heal = "Modo de cura", size = "Tamanho", lock = "Travar", delete = "Excluir", remove = "Remover", where = "Onde os amigos aparecem", default = "Padrão", spell = "Feitiço", right = "Direita", left = "Esquerda", after = "Após lançar", close = "Fechar", stay = "Manter aberto",
		again = "Tocar de novo no feitiço", cancel = "Cancelar", me = "Lançar em mim", every = "Para cada botão em Padrão", around = "Em volta do feitiço", rightThumb = "Polegar direito", leftThumb = "Polegar esquerdo", new = "Novos botões de cura", starts = "Como um botão começa" },
	ruRU = { heal = "Лечение", size = "Размер", lock = "Закрепить", delete = "Удалить", remove = "Снять", where = "Где показать друзей", default = "Обычно", spell = "Заклинание", right = "Справа", left = "Слева", after = "После заклинания", close = "Закрыть", stay = "Не закрывать",
		again = "Второе касание заклинания", cancel = "Отмена", me = "На себя", every = "Для всех кнопок с «Обычно»", around = "Вокруг заклинания", rightThumb = "Правый палец", leftThumb = "Левый палец", new = "Новые кнопки лечения", starts = "С чем начинает кнопка" },
	koKR = { heal = "치유 모드", size = "크기", lock = "고정", delete = "삭제", remove = "제거", where = "아군 표시 위치", default = "기본", spell = "주문", right = "오른쪽", left = "왼쪽", after = "시전 후", close = "닫기", stay = "열어 두기",
		again = "주문을 다시 누르면", cancel = "취소", me = "나에게 시전", every = "기본으로 설정된 모든 버튼", around = "주문 주위", rightThumb = "오른손 엄지", leftThumb = "왼손 엄지", new = "새 치유 버튼", starts = "버튼의 처음 설정" },
	zhCN = { heal = "治疗模式", size = "大小", lock = "锁定", delete = "删除", remove = "移除", where = "队友显示位置", default = "默认", spell = "法术", right = "右侧", left = "左侧", after = "施法后", close = "关闭", stay = "保持打开",
		again = "再次点击法术", cancel = "取消", me = "对自己施放", every = "用于所有设为默认的按钮", around = "法术周围", rightThumb = "右手拇指", leftThumb = "左手拇指", new = "新治疗按钮", starts = "按钮的初始设置" },
	zhTW = { heal = "治療模式", size = "大小", lock = "鎖定", delete = "刪除", remove = "移除", where = "隊友顯示位置", default = "預設", spell = "法術", right = "右側", left = "左側", after = "施法後", close = "關閉", stay = "保持開啟",
		again = "再次點擊法術", cancel = "取消", me = "對自己施放", every = "用於所有設為預設的按鈕", around = "法術周圍", rightThumb = "右手拇指", leftThumb = "左手拇指", new = "新治療按鈕", starts = "按鈕的初始設定" },
}
local ALIASES = { enGB = "enUS", esMX = "esES" }
function Heal.Strings(locale)
	local code = locale or (GetLocale and GetLocale()) or "enUS"
	return STRINGS[ALIASES[code] or code] or STRINGS.enUS
end
Heal.STRINGS, Heal.T = STRINGS, Heal.Strings()

-- Entries --------------------------------------------------------------------------------------------------------------------------

-- The one spell a macro casts, by name, or nil. Any other command in it would not run from a friend's place, so that macro has none.
local function slash(cmd)
	if cmd == "/cast" or cmd == "/use" or cmd == "/spell" then return true end
	for _, name in ipairs({ "SLASH_CAST", "SLASH_USE" }) do
		for i = 1, 4 do if _G[name .. i] and cmd == _G[name .. i]:lower() then return true end end
	end
end
function Heal.MacroSpell(body)
	local spell
	for line in (body or ""):gmatch("[^\r\n]+") do
		local cmd, rest = line:match("^%s*(%S+)%s*(.-)%s*$")
		if cmd and cmd:sub(1, 1) ~= "#" then
			if spell or not slash(cmd:lower()) then return nil end
			spell = rest:gsub("%b[]", ""):gsub("^%s*!?", "")
			if spell == "" or spell:find("[;%[%]]") or tonumber(spell) then return nil end
		end
	end
	return spell
end

local function macroSpell(entry)
	local now = ns.Slotless.Macro(entry)
	return now and GetMacroInfo and Heal.MacroSpell((select(3, GetMacroInfo(now)))) or nil
end

-- Whether a button with this entry can be a heal button.
function Heal.Can(entry)
	if not entry then return false end

	local kind, id = entry.kind, entry.id
	if kind == "spell" then return not (C_MountJournal and C_MountJournal.GetMountFromSpell and C_MountJournal.GetMountFromSpell(id)) end
	if kind == "macro" then
		local spell = macroSpell(entry)
		return spell ~= nil and ns.Slotless.SpellNamed(spell) ~= nil
	end
	return kind == "item" or kind == "worn"
end

-- What a button carries for it (attribute "fgheal"): place (D: as the setting), stay, again, and a macro's spell.
function Heal.Code(entry)
	local heal = entry.heal
	if not heal then return nil end

	local spell = entry.kind == "macro" and macroSpell(entry) or ""
	if entry.kind == "macro" and spell == "" then return nil end
	return (LETTERS[heal.place] or "D") .. (heal.stay and 1 or 0) .. (heal.again and 1 or 0) .. spell
end

-- A copy of the entry with Heal mode as given, nil for off. Entries are shared with the undo, so none is ever changed.
function Heal.With(entry, heal)
	local out = {}
	for k, v in pairs(entry) do out[k] = v end
	out.heal = heal
	return out
end

function Heal.New() return { stay = ns.Get("healStay") or nil, again = ns.Get("healAgain") or nil } end

-- Where the friends go ----------------------------------------------------------------------------------------------------------------
-- In the drawing's px from the bottom left, angles counter-clockwise from the right. Restricted code runs these texts, and so does the
-- preview, so neither can differ from the other. No table and no function is allowed in them.

-- way: S around the spell at bx, by, R or L for a thumb. size: 1 is the drawing's first size, the setting's 100 % is 0.8 (Heal.Size). Gives the
-- centre, the scale, the radius, the first and last angle and a face's radius. The leather is 10 * size wider than the faces on both sides.
-- For a thumb the centre and the inner edge of the leather stay, clear of the buttons, and the arc gets shorter or longer around its middle.
-- Only what would leave the screen at a big size moves the centre in, and then the scale goes down.
-- Around the spell everything follows the size. The arch opens to the middle of the screen and turns from there only until every face and
-- name and both pieces of leather are on it. Near a corner it is wider and shorter. top keeps it under the game's top row.
-- 21 faces do not fit around a spell, so a raid gets the arch of the thumb on that side.
Heal.SOLVE = [[
local way, raid, bx, by, W, H, cutL, cutR, size = ...
if raid == 1 and way == "S" then way = bx > W / 2 and "R" or "L" end
if way ~= "S" then
	local cut = way == "R" and cutR or cutL
	local r, R, wide, high, rows = 45, 330, 520, 560, 0
	if raid == 1 then r, R, wide, high, rows = 33, 310, 700, 704, 210 end
	local inner = R - r - 10
	local now = inner + (r + 10) * size
	local half = 52.5 * size * R / now
	local out = now * math.cos(math.rad(137.5 - half)) + r * size + 8
	local up = math.max(138, (r + 10) * size + 12 - now * math.sin(math.rad(137.5 + half)))
	local edge = inner + (2 * r + 20 + rows) * size
	local k = math.min(1, (W - cut) / math.max(wide, out + 25 + edge), H / math.max(high, up + edge + 3))
	local side = math.max(120 * k, cut + 82 * k, cut + out * k, (out + 10 * size - 5) * k)
	local mid = way == "R" and 137.5 or 42.5
	if way == "L" then half = -half end
	return way, way == "R" and W - side or side, up * k, k, now, mid - half, mid + half, r * size
end
local grow = math.max(1, size)
local k = math.min(1, (W - cutL - cutR) / (540 * grow), H / (84 + 556 * grow))
bx, by, W, H, cutL, cutR = bx / k, by / k, W / k, H / k, cutL / k, cutR / k
local top, low, beside = 49 + 46 * size, 17 + 43 * size, 4 + 48 * size
local dx, dy = W / 2 - bx, H / 2 - by
local far = math.sqrt(dx * dx + dy * dy)
local aim = far < 1 and 90 or math.floor(math.deg(math.acos(dx / far)) * (dy < 0 and -1 or 1) + 0.5)
local near = math.min(bx, W - bx) < 200 * size and math.min(by, H - by) < 200 * size
local R, span, mid, first, turned
for try = 1, 2 do
	if (try == 1) == near then R, span = 255 * size, 122 else R, span = 215 * size, 148 end
	for turn = 0, 360 do
		local a = (aim + (turn % 2 == 0 and 1 or -1) * math.ceil(turn / 2)) % 360
		turned = a > 135 and a < 315 and span or -span
		first = a - turned / 2
		local fits = true
		for i = 0, 10 do
			local t = math.rad(first + turned * i / 10)
			local x, y = bx + R * math.cos(t), by + R * math.sin(t)
			if x < beside + cutL or x > W - beside - cutR or y > H - top or y < low then
				fits = false
				break
			end
		end
		if fits then
			mid = a
			break
		end
	end
	if mid then break end
end
if not mid then
	mid, R, span = aim % 360, 215 * size, 148
	turned = mid > 135 and mid < 315 and span or -span
	first = mid - turned / 2
	local l, r, b, t = W, 0, H, 0
	for i = 0, 10 do
		local a = math.rad(first + turned * i / 10)
		local x, y = bx + R * math.cos(a), by + R * math.sin(a)
		l, r, b, t = math.min(l, x), math.max(r, x), math.min(b, y), math.max(t, y)
	end
	bx = bx + math.max(0, cutL + beside - l) - math.max(0, r - (W - cutR - beside))
	by = by + math.max(0, low - b) - math.max(0, t - (H - top))
end
return way, bx * k, by * k, k, R, first, first + turned, 38 * size
]]

-- The centre of place i on a solved arch, and its angle. Six even places, the target's the last. A raid's outer rows are a step of 105 * size
-- apart and never longer than at size 1: they have the room between their faces.
Heal.SPOT = [[
local i, raid, way, x, y, k, R, from, to, r = ...
local part = (i - 1) / 5
if raid == 1 and i > 6 then
	local size, mid, was = r / 33, 136.5, 415
	part, R = (i - 7) / 6, R + 105 * size
	if i > 13 then part, R, mid, was = (i - 14) / 7, R + 105 * size, 135.5, 520 end
	local half = 51.5 * math.min(1, size * was / R)
	from, to = mid - half, mid + half
	if way == "L" then from, to = 180 - from, 180 - to end
end
local a = math.rad(from + (to - from) * part)
return x + k * R * math.cos(a), y + k * R * math.sin(a), a
]]

local compile = loadstring or load
local function plain(body) return compile("return function(self, ...)\n" .. body .. "\nend")() end
local solve, spot = plain(Heal.SOLVE), plain(Heal.SPOT)
function Heal.Solve(...) return solve(nil, ...) end
function Heal.Spot(...) return spot(nil, ...) end

-- The setting's 100 % is a fifth smaller than the drawing the numbers are from.
function Heal.Size() return 0.8 * math.max(80, math.min(150, tonumber(ns.Get("healSize")) or 100)) / 100 end

-- UIParent units in one px of the drawing, and the screen in those px: width, height, cutout left and right.
function Heal.Px() return ns.Dp(PX) end
function Heal.Room()
	local u, w, h = Heal.Px(), ns.Screen()
	local cut = ns.Cutout() / u
	return w / u, h / u, cut, cut
end

-- Restricted code --------------------------------------------------------------------------------------------------------------------

-- On a spell button (self), the arch is owner. Anything but a left click on a heal button passes as it always did.
Heal.OPEN = [[
if button ~= "LeftButton" then return end
local code, kind = self:GetAttribute("fgheal"), self:GetAttribute("type")
local u = owner:GetAttribute("u")
if not code or not kind or not u or tonumber(owner:GetAttribute("state-keep")) ~= 1 then return end
local l, b, w, h = self:GetRect()
if not l then return end

local s = self:GetEffectiveScale() / owner:GetEffectiveScale() / u
local way, raid = strsub(code, 1, 1), PlayerInGroup() == "raid" and 1 or 0
if way == "D" then way = owner:GetAttribute("place") or "S" end
local spell, item = self:GetAttribute("spell"), self:GetAttribute("item")
if kind == "macro" then kind, spell = "spell", strsub(code, 4) end
owner:SetAttribute("kind", kind)
owner:SetAttribute("spell", spell)
owner:SetAttribute("item", item)
owner:SetAttribute("harm", (kind == "spell" and spell and IsSpellHarmful(spell) or kind == "item" and item and IsHarmfulItem(item)) and 1 or 0)
owner:SetAttribute("stay", tonumber(strsub(code, 2, 2)))
owner:SetAttribute("again", tonumber(strsub(code, 3, 3)))
owner:SetAttribute("raid", raid)
owner:SetAttribute("page", 1)
owner:SetAttribute("last", nil)
owner:SetAttribute("from", self:GetName())
owner:RunAttribute("_lay", way, (l + w / 2) * s, (b + h / 2) * s, w * s)
owner:RunAttribute("_fill")
owner:Show()
return false
]]

local LAY = [[
local way, bx, by, d = ...
local u, raid, size = self:GetAttribute("u"), self:GetAttribute("raid"), self:GetAttribute("size")
local x, y, k, R, from, to, r
way, x, y, k, R, from, to, r = self:RunAttribute("_solve", way, raid, bx, by, self:GetWidth() / u, self:GetHeight() / u, self:GetAttribute("cutL"), self:GetAttribute("cutR"), size)
self:SetAttribute("way", way)
self:SetAttribute("x", x)
self:SetAttribute("y", y)
self:SetAttribute("k", k)
self:SetAttribute("radius", R)
self:SetAttribute("first", from)
self:SetAttribute("end", to)
self:SetAttribute("r", r)
self:SetAttribute("bx", bx)
self:SetAttribute("by", by)
self:SetAttribute("d", d)
for i = 1, 21 do
	local face = self:GetFrameRef("u" .. i)
	if i <= 6 or raid == 1 then
		local fx, fy = self:RunAttribute("_spot", i, raid, way, x, y, k, R, from, to, r)
		face:SetWidth(2 * r * k * u)
		face:SetHeight(2 * r * k * u)
		face:ClearAllPoints()
		face:SetPoint("CENTER", "$parent", "BOTTOMLEFT", fx * u, fy * u)
		face:Show()
	else
		face:Hide()
	end
end
local again = self:GetFrameRef("again")
again:SetWidth(d * u)
again:SetHeight(d * u)
again:ClearAllPoints()
again:SetPoint("CENTER", "$parent", "BOTTOMLEFT", bx * u, by * u)
local pager, a = self:GetFrameRef("pager"), math.rad(way == "R" and 137 or 43)
local px, py = x + 190 * k * math.cos(a), y + 190 * k * math.sin(a)
if abs(px - bx) < 45 + 45 * size and abs(py - by) < 45 + 45 * size then
	a = math.rad(way == "R" and 100 or 80)
	px, py = x + 190 * k * math.cos(a), y + 190 * k * math.sin(a)
end
pager:SetWidth(84 * size * k * u)
pager:SetHeight(58 * size * k * u)
pager:ClearAllPoints()
pager:SetPoint("CENTER", "$parent", "BOTTOMLEFT", px * u, py * u)
]]

-- The spell and the unit of every place, for the page that shows. others: how many of the raid page 2 can hold.
local FILL = [[
local page, raid = self:GetAttribute("page"), self:GetAttribute("raid")
local kind, spell, item = self:GetAttribute("kind"), self:GetAttribute("spell"), self:GetAttribute("item")
local more = false
for i = 1, 21 do
	local face, unit = self:GetFrameRef("u" .. i), i == 6 and "target" or i == 1 and "player" or i < 6 and "party" .. (i - 1) or nil
	if raid == 1 then
		local second = self:GetAttribute("p2-" .. i)
		if second and UnitExists(second) then more = true end
		if i ~= 6 and page == 2 then unit = second elseif i > 6 then unit = self:GetAttribute("p1-" .. i) end
	end
	face:SetAttribute("unit", unit)
	face:SetAttribute("type", unit and kind or nil)
	face:SetAttribute("spell", spell)
	face:SetAttribute("item", item)
end
local again = self:GetFrameRef("again")
again:SetAttribute("type", kind)
again:SetAttribute("spell", spell)
again:SetAttribute("item", item)
local pager = self:GetFrameRef("pager")
if more or page == 2 then pager:Show() else pager:Hide() end
self:SetAttribute("drawn", (self:GetAttribute("drawn") or 0) + 1)
]]

-- A place nobody can be helped at is tapped in vain. An enemy target takes a harmful spell.
local FACE_PRE = [[
local unit = self:GetAttribute("unit")
if button ~= "LeftButton" or not unit or not UnitExists(unit) then return false end
if not PlayerCanAssist(unit) and not (owner:GetAttribute("harm") == 1 and PlayerCanAttack(unit)) then return false end
owner:SetAttribute("last", self:GetAttribute("place"))
return nil, "cast"
]]
local AGAIN_PRE = [[
if button ~= "LeftButton" then return false end
if owner:GetAttribute("again") ~= 1 then
	owner:Hide()
	return false
end
return nil, "cast"
]]
local DONE = [[if owner:GetAttribute("stay") ~= 1 then owner:Hide() end]]
local PAGE = [[
local arch = self:GetFrameRef("arch")
arch:SetAttribute("page", arch:GetAttribute("page") == 2 and 1 or 2)
arch:SetAttribute("last", nil)
arch:RunAttribute("_fill")
]]

-- Frames, made at load ------------------------------------------------------------------------------------------------------------------

local arch = CreateFrame("Frame", "ForeverywhereTouchHeal", ns.Secure, "SecureHandlerStateTemplate")
arch:SetAllPoints(UIParent)
arch:SetFrameStrata("HIGH")
arch:Hide()
Heal.arch, Heal.faces = arch, {}

-- A camera drag goes through the arch: while it is open the app turns the camera with the right button (GestureReducer.kt), and that one
-- belongs to the world here, so the client begins and ends the turn itself. Never MouselookStart for it: stopped while the finger still
-- held the left button, it left the client without its pointer, and no tap reached anything. A left drag does nothing, and is no tap.
local function turns(button)
	if ns.seeThrough then ns.seeThrough[button] = true end
	button:RegisterForDrag("LeftButton")
	ns.AfterCombat("heal:through:" .. button:GetName(), function() button:SetPassThroughButtons("RightButton") end)
end

-- Anywhere else on the screen: closes, and does nothing but that.
local outside = CreateFrame("Button", "ForeverywhereTouchHealOutside", arch, "SecureHandlerClickTemplate")
outside:SetAllPoints(arch)
outside:SetFrameLevel(arch:GetFrameLevel() + 1)
outside:RegisterForClicks("LeftButtonUp")
outside:SetAttribute("_onclick", [[self:GetFrameRef("arch"):Hide()]])
SecureHandlerSetFrameRef(outside, "arch", arch)
turns(outside)

local function newFace(name, level)
	local button = CreateFrame("Button", "ForeverywhereTouchHeal" .. name, arch, "SecureActionButtonTemplate")
	button:SetFrameLevel(arch:GetFrameLevel() + level)
	ns.Slotless.Release(button)
	turns(button)
	return button
end

local again = newFace("Spell", 5)
again:SetAttribute("unit", "player")
SecureHandlerSetFrameRef(arch, "again", again)
SecureHandlerWrapScript(again, "OnClick", arch, AGAIN_PRE, DONE)
for i = 1, RAID_PLACES do
	local face = newFace(i, 10)
	face:SetAttribute("place", i)
	SecureHandlerSetFrameRef(arch, "u" .. i, face)
	SecureHandlerWrapScript(face, "OnClick", arch, FACE_PRE, DONE)
	Heal.faces[i] = face
end

local pager = CreateFrame("Button", "ForeverywhereTouchHealPage", arch, "SecureHandlerClickTemplate")
pager:SetFrameLevel(arch:GetFrameLevel() + 30)
pager:RegisterForClicks("LeftButtonUp")
pager:SetAttribute("_onclick", PAGE)
SecureHandlerSetFrameRef(pager, "arch", arch)
SecureHandlerSetFrameRef(arch, "pager", pager)
turns(pager)
Heal.outside, Heal.again, Heal.pager = outside, again, pager

arch:SetAttribute("_solve", Heal.SOLVE)
arch:SetAttribute("_spot", Heal.SPOT)
arch:SetAttribute("_lay", LAY)
arch:SetAttribute("_fill", FILL)
-- Dead, in a vehicle or a pet battle the buttons are not the player's spells. Another kind of group has other places.
-- The client stores what a state driver gives as a number where it can (SecureStateDriver.lua).
arch:SetAttribute("_onstate-keep", [[if tonumber(newstate) ~= 1 then self:Hide() end]])
arch:SetAttribute("_onstate-kind", [[self:Hide()]])
RegisterStateDriver(arch, "keep", "[@player,dead][petbattle][vehicleui][overridebar][possessbar] 0; 1")
RegisterStateDriver(arch, "kind", "[group:raid] raid; [group:party] party; solo")
-- The touch controls step aside for a controller: the arch is gone when they come back.
SecureHandlerWrapScript(arch, "OnHide", arch, [[self:Hide()]])

local function wrap(button) SecureHandlerWrapScript(button, "OnClick", arch, Heal.OPEN) end
for _, button in ipairs(ns.Wheel.buttons) do wrap(button) end
for _, button in ipairs(ns.Grid.Bar.buttons) do wrap(button) end
for _, button in ipairs(ns.Buttons.quick) do wrap(button) end

function Heal.IsOpen() return arch:IsVisible() end
function Heal.Close() ns.AfterCombat("heal:close", function() arch:Hide() end) end

-- Out of combat, ahead of the tap ---------------------------------------------------------------------------------------------------------

local function syncRoom()
	local _, _, cutL, cutR = Heal.Room()
	arch:SetAttribute("u", Heal.Px())
	arch:SetAttribute("size", Heal.Size())
	arch:SetAttribute("cutL", cutL)
	arch:SetAttribute("cutR", cutR)
	arch:SetAttribute("place", LETTERS[ns.Get("healPlace")] or "S")
end

-- The raid's other groups in order, five places each, the own group left out: it has the game's party units. A number nobody has yet
-- fills every hole, so who joins in a fight shows up there. ponytail: who changes groups in a fight keeps the place until it ends.
function Heal.Others()
	local groups, taken, free, out = {}, {}, {}, {}
	local mine
	for i = 1, GetNumGroupMembers() do if UnitIsUnit("raid" .. i, "player") then mine = select(3, GetRaidRosterInfo(i)) end end
	for i = 1, GetNumGroupMembers() do
		local group = select(3, GetRaidRosterInfo(i))
		if group then
			taken[i] = true
			if group ~= mine then
				groups[group] = groups[group] or {}
				table.insert(groups[group], i)
			end
		end
	end
	for i = 1, 40 do if not taken[i] then free[#free + 1] = i end end
	for group = 1, 8 do
		for n = 1, groups[group] and 5 or 0 do out[#out + 1] = groups[group][n] or table.remove(free, 1) end
	end
	while #out < OTHERS and #free > 0 do out[#out + 1] = table.remove(free, 1) end
	return out
end

local function syncRaid()
	local others = IsInRaid() and Heal.Others() or {}
	local n = 0
	local function put(page, place)
		n = n + 1
		arch:SetAttribute(("p%d-%d"):format(page, place), others[n] and "raid" .. others[n] or nil)
	end
	for place = PLACES + 1, RAID_PLACES do put(1, place) end
	for place = 1, RAID_PLACES do if place ~= PLACES then put(2, place) end end
	if arch:IsShown() and arch:GetAttribute("raid") == 1 then arch:Execute([[self:RunAttribute("_fill")]]) end
end

local function room() ns.AfterCombat("heal:room", syncRoom) end
local function raid() ns.AfterCombat("heal:raid", syncRaid) end
ns.Listen("FWT_READY", room)
ns.Listen("FWT_SETTING", function(key) if key == "healPlace" or key == "healSize" then room() end end)
ns.Listen("GROUP_ROSTER_UPDATE", raid)
ns.Listen("FWT_SCREEN", function() Heal.Close() room() end)
ns.Listen("PLAYER_ENTERING_WORLD", function() Heal.Close() room() raid() end)
for _, event in ipairs({ "FWT_EDIT", "FWT_ENABLED", "FWT_TURN", "FWT_SPELLBOOK", "FWT_GRID" }) do ns.Listen(event, Heal.Close) end
ns.Listen("FWT_SHEET", function(open) if open then Heal.Close() end end)
