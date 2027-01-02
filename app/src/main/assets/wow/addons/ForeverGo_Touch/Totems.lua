local ns = ForeverGoUI
if not (ns and ns.app) or select(2, UnitClass("player")) ~= "SHAMAN" then return end
local translate = ns.L or function(text) return text end
-- The shaman's totem bar: one slot for each element the player has a totem of, wired like the stance row (Buttons.lua) and in the
-- row over it. The totems are those of the game's own bar (its action slots, which the game keeps), so a tap is the same one action
-- as there. The game's Call of the Elements is on the left and Totemic Recall on the right once the player knows them: one spell each.
-- A hold on an element, or a tap on an empty one, shows its totems; a tap there puts that one in the slot (the game's "multispell" action).
-- Out of combat only: in a fight nothing here is written, and a hold shows the tooltip. Blizzard's bar is parked by Hud.lua.
local Slot, S = ns.Slot, ns.Slotless
-- dp. SLOT: as the stances'. PICK, PAD: a totem to choose and the space around. COLUMNS: of those.
local SLOT, PICK, PAD, COLUMNS = 30, 36, 6, 4
local CALL, RECALL, BAR_SIZE = 66842, 36936, 12
local ORDER = _G.SHAMAN_TOTEM_PRIORITIES or { 2, 1, 3, 4 }
-- The game's picture of an empty slot, by element (MultiCastActionBarFrame.lua): left and top in a 128 x 256 file, 30 wide.
local EMPTY_FILE, EMPTY = [[Interface\Buttons\UI-TotemBar]], { { 67, 100 }, { 66, 3 }, { 39, 209 }, { 66, 36 } }

local Totems = {}
ns.Totems = Totems

local root = CreateFrame("Frame", "ForeverywhereTouchTotems", ns.Secure, "SecureHandlerStateTemplate")
root:SetSize(1, 1)
Totems.root = root

local editing = false

local function spells(element)
	if not GetMultiCastTotemSpells then return {} end

	return { GetMultiCastTotemSpells(element) }
end
local function knows(spell) return C_SpellBook.IsSpellInSpellBook(spell, Enum.SpellBookSpellBank.Player, false) end
local function slotOf(element) return (C_ActionBar.GetMultiCastBarIndex() - 1) * BAR_SIZE + element end

local function emptyArt(icon, element)
	local x, y = unpack(EMPTY[element])
	icon:SetTexture(EMPTY_FILE)
	icon:SetTexCoord(x / 128, (x + 30) / 128, y / 256, (y + 30) / 256)
end

-- Choosing a totem ----------------------------------------------------------------------------------------------------------------
local fightless = CreateFrame("Frame", nil, ns.Secure, "SecureHandlerStateTemplate")
RegisterStateDriver(fightless, "visibility", "[combat] hide; show")
local picker = CreateFrame("Frame", "ForeverywhereTouchTotemPicker", fightless, "SecureFrameTemplate")
picker:SetFrameStrata("HIGH")
picker:EnableMouse(true)
picker:Hide()
local back = picker:CreateTexture(nil, "BACKGROUND")
back:SetAllPoints()
back:SetColorTexture(0.03, 0.03, 0.04, 0.9)
local picks = {}
Totems.picker, Totems.picks = picker, picks

local function closePicker() if not InCombatLockdown() then picker:Hide() end end

local function newPick(i)
	local button = CreateFrame("Button", "ForeverywhereTouchTotemPick" .. i, picker, "SecureActionButtonTemplate")
	button.icon = Slot.Skin(button).icon
	S.Release(button)
	button:SetAttribute("type", "multispell")
	S.HoldTip(button, function(self)
		local spell = self:GetAttribute("spell")
		if spell == 0 then return false end

		GameTooltip:SetSpellByID(spell)
	end)
	button:HookScript("PostClick", closePicker)
	picks[i] = button

	return button
end

-- Over the element's button, or under it near the top of the screen. The first one empties the slot.
local function openPicker(button)
	local element, list = button.element, spells(button.element)
	table.insert(list, 1, 0)
	local d, pad = ns.Dp(PICK), ns.Dp(PAD)
	for i, spell in ipairs(list) do
		local pick = picks[i] or newPick(i)
		pick:SetAttribute("action", slotOf(element))
		pick:SetAttribute("spell", spell)
		if spell == 0 then
			emptyArt(pick.icon, element)
		else
			pick.icon:SetTexture(C_Spell.GetSpellTexture(spell))
			pick.icon:SetTexCoord(0, 1, 0, 1)
		end
		pick:SetSize(d, d)
		Slot.Size(pick, d)
		pick:ClearAllPoints()
		pick:SetPoint("TOPLEFT", pad + (i - 1) % COLUMNS * (d + pad), -pad - math.floor((i - 1) / COLUMNS) * (d + pad))
		pick:Show()
	end
	for i = #list + 1, #picks do picks[i]:Hide() end

	local w, h = math.min(#list, COLUMNS) * (d + pad) + pad, math.ceil(#list / COLUMNS) * (d + pad) + pad
	local k = button:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local W, H = ns.Screen()
	local over = H - button:GetTop() * k - pad - h
	local l, t = ns.EditMode.Clamp((button:GetLeft() + button:GetRight()) / 2 * k - w / 2, over >= 0 and over or H - button:GetBottom() * k + pad, w, h, W, H)
	picker:SetSize(w, h)
	picker:ClearAllPoints()
	picker:SetPoint("TOPLEFT", UIParent, "TOPLEFT", l, -t)
	picker:Show()
end

local function choose(button)
	if InCombatLockdown() or editing or not button.element then return end

	if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
	openPicker(button)
end

ns.Listen("GLOBAL_MOUSE_DOWN", function() if picker:IsShown() and not picker:IsMouseOver() then closePicker() end end)
ns.Listen("PLAYER_REGEN_DISABLED", closePicker)
ns.Listen("FWT_SCREEN", function() ns.AfterCombat("totems:picker", closePicker) end)
ns.Listen("FWT_SHEET", function(open) if open then ns.AfterCombat("totems:picker", closePicker) end end)

-- The bar ---------------------------------------------------------------------------------------------------------------------------
local buttons = {}
Totems.buttons = buttons

-- A drop on one changes nothing: only the game's own choice does.
local function newButton(name, element, spell)
	local button = S.Make("ForeverywhereTouchTotem" .. name, root, function() end)
	button.element, button.spell = element, spell
	if element then
		button.fgAfter = function(self)
			if S.Bare(self.fgEntry) then emptyArt(self.icon, element) else self.icon:SetTexCoord(0, 1, 0, 1) end
		end
		button:HookScript("OnMouseDown", function(self, mouse) if mouse == "RightButton" then choose(self) end end)
		button:HookScript("PostClick", function(self) if S.Bare(self.fgEntry) then choose(self) end end)
	end
	button:Hide()
	buttons[#buttons + 1] = button
end
newButton("Call", nil, CALL)
for i, element in ipairs(ORDER) do newButton(i, element) end
newButton("Recall", nil, RECALL)

-- The buttons with something to do, left to right; none without a totem.
local function present()
	local out, any = {}, false
	for _, button in ipairs(buttons) do
		local element, spell = button.element, button.spell
		local has = element and #spells(element) > 0
		any = any or has
		if has or spell and knows(spell) then out[#out + 1] = button end
	end

	return any and out or {}
end

-- How many show, also for the upright rows (Portrait.lua); the Action bars switch turns it off with the wheel or the grid.
function Totems.Count()
	local saved = ns.char and ns.char.layout.totems
	if not ns.On("wheel") or saved and saved.visible == false then return 0 end

	return #present()
end

local function lengthOf(n) return n * ns.Dp(SLOT) + math.max(0, n - 1) * (ns.Upright() and ns.Dp(ns.UPRIGHT_DP.gap) or ns.Grid().gap) end

local function apply(place)
	local list, d, vertical, at = present(), ns.Dp(SLOT), place.vertical, {}
	local n = #list
	for i, button in ipairs(list) do at[button] = i end
	local long, pitch = math.max(1, lengthOf(n)), lengthOf(2) - d
	root:SetSize(vertical and d or long, vertical and long or d)
	for _, button in ipairs(buttons) do
		local i = at[button]
		if i then
			if not button.fgEntry then S.Set(button, button.element and { kind = "action", id = slotOf(button.element) } or { kind = "spell", id = button.spell }) end
			Slot.Shape(button, place.square)
			button:SetSize(d, d)
			Slot.Size(button, d)
			button:ClearAllPoints()
			button:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", vertical and 0 or -(n - i) * pitch, vertical and (n - i) * pitch or 0)
		end
		button:SetShown(i ~= nil)
	end
	ns.Buttons.put(root, place, "BOTTOMRIGHT")
	local shown = ns.On("wheel") and place.visible ~= false and (n > 0 or editing)
	RegisterStateDriver(root, "visibility", shown and "[petbattle][vehicleui][overridebar] hide; show" or "hide")
end

-- Clear of the cast bar, whose end the stance row's place lies over.
local default = ns.Buttons.stanceDefault()
default.y = default.y + SLOT + 8

ns.Link.Add("totems")
ns.Element({
	id = "totems", name = translate("Totems"), frame = root, shape = true, minScale = 0.6, maxScale = 1.4, link = "wheel", linkPoint = "BOTTOMRIGHT",
	default = default, apply = apply, option = { place = "vertical", label = translate("Vertical layout") },
	inside = function()
		local out = {}
		for _, button in ipairs(buttons) do if button:IsShown() then out[#out + 1] = button end end
		return out
	end,
	barred = function() return #present() > 0 and ns.Place("totems").visible ~= false end,
})

-- Its first place ---------------------------------------------------------------------------------------------------------------------
-- Once, when a shaman first has a totem: the default place, or the nearest one that covers nothing. It is saved like a place the player gave
-- it, so nothing moves the bar later. The room is for all six buttons, for the elements still to come.
local function firstPlace()
	if not ns.char or ns.char.layout.totems or Totems.Count() == 0 or ns.Upright() or not ns.ScreenSettled() or ns.EditMode.IsOpen() then return end

	local w, h = lengthOf(#buttons), ns.Dp(SLOT)
	local l, t = ns.Buttons.placeRect(ns.Place("totems"), w, h, "BOTTOMRIGHT")
	l, t = ns.EditMode.Free(root, l, t, w, h)
	ns.EditMode.MoveTo("totems", l + w - root:GetWidth(), t)
end

local function sync()
	ns.Fire("FWT_LAYOUT", "totems")
	ns.AfterCombat("totems:place", firstPlace)
end
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "UPDATE_MULTI_CAST_ACTIONBAR", "FWT_SCREEN" }) do ns.Listen(event, sync) end
ns.Listen("FWT_SETTING", function(key) if key == "wheel" then sync() end end)
ns.Listen("FWT_ENABLED", sync)
ns.Listen("FWT_EDIT", function(on)
	editing = not not on
	closePicker()
	sync()
end)
