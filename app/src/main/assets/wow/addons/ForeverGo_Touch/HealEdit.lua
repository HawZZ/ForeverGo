local ns = ForeverGoUI
if not (ns and ns.app and ns.Heal and ns.Heal.View and ns.GridEdit) then return end
-- Hold a filled spell button and let go, or tap it while the spellbook is open: a row beside it with Heal mode, Lock and Delete, and with
-- Heal mode on its choices. Out of a fight only. While the finger is down there is only the hold's tooltip, so hold, then drag moves the
-- button as if this file was not there.
local Heal, Slot, look, T = ns.Heal, ns.Slot, ns.EditBar.look, ns.Heal.T
local Wheel, Grid, Bar = ns.Wheel, ns.Grid, ns.Grid.Bar
local Edit = {}
ns.HealEdit = Edit

-- The agreed drawing's px; the frames are built in them and scaled.
local ROW_W, ROW_H, KEY_W, KEY_H, PANEL_W, PANEL_H, SIDE, GAP, MARGIN = 452, 76, 140, 58, 592, 322, 56, 12, 8
local GOLD, BACK, RIM, KEY, KEY_RIM, KEY_ON = { 1, 0.82, 0 }, { 0.043, 0.035, 0.024 }, { 0.54, 0.42, 0.27 }, { 0.08, 0.07, 0.05 }, { 0.43, 0.34, 0.21 }, { 0.29, 0.23, 0.06 }
local INK, SOFT, OFF, RED = { 0.96, 0.92, 0.82 }, { 0.73, 0.67, 0.55 }, { 0.42, 0.39, 0.35 }, { 1, 0.54, 0.46 }
local SHADE = 0.42

local ui, edited

-- The button -------------------------------------------------------------------------------------------------------------------------------

-- What is on it: one of our own, never a vehicle's.
local function entryOf(button)
	if button.fgQuick then return ns.Buttons.QuickEntry(button.fgQuick) end

	local bar = ns.SpellBar()
	return bar.Own() and bar.buttons[button.fwtIndex] == button and bar.Entry(bar.Ap(), button.fwtIndex) or nil
end

local function put(button, entry)
	local quick = button.fgQuick
	if not quick then
		local bar = ns.SpellBar()
		return bar.SetEntry(bar.Ap(), button.fwtIndex, entry)
	end
	if Grid.On() then return ns.GridEdit.Edit(function() ns.Buttons.SetQuick(quick, entry) end) end

	ns.Buttons.SetQuick(quick, entry)
end

local function usable(button)
	return not InCombatLockdown() and not ns.EditMode.IsOpen() and not (ns.EditModeOpen and ns.EditModeOpen()) and entryOf(button) ~= nil
end

-- Lock: on, and whether it can be changed. A quick button has no pages to keep a spell on.
local function lockOf(button)
	local i = button.fwtIndex
	if not i then return true, false end
	if Grid.On() then return Bar.Home(i) ~= nil, Grid.Turns() and true or Bar.Home(i) ~= nil end

	return Wheel.Home(i) ~= nil, Wheel.GEO.pages > 1 or (GetNumShapeshiftForms and GetNumShapeshiftForms() or 0) > 0 or Wheel.Home(i) ~= nil
end

-- Frames -----------------------------------------------------------------------------------------------------------------------------------

local function box(parent, w, h, rim, back, thick, name, template)
	local f = CreateFrame("Button", name, parent, template)
	f:SetSize(w, h)
	f.rim, f.back = look.fill(f, "BACKGROUND", rim), look.fill(f, "BORDER", back, 1, thick)
	return f
end

local function words(parent, size, color, value)
	local t = look.text(parent, "", "GameFontHighlight")
	t:SetFont((t:GetFont()), size, "")
	t:SetTextColor(color[1], color[2], color[3])
	t:SetWordWrap(false)
	t:SetText(value or "")
	return t
end

-- on: lit. can: false for greyed out.
local function paintKey(key, on, can)
	local rim, back, ink = on and GOLD or KEY_RIM, on and KEY_ON or KEY, can == false and OFF or on and GOLD or key.ink or INK
	key.rim:SetColorTexture(rim[1], rim[2], rim[3], can == false and 0.5 or 1)
	key.back:SetColorTexture(back[1], back[2], back[3], 1)
	key.label:SetTextColor(ink[1], ink[2], ink[3])
	if key.icon then key.icon:SetAlpha(can == false and 0.4 or 1) end
	key.on = on
	key:SetEnabled(can ~= false)
end

local function newKey(parent, w, h, size, value, onClick)
	local key = box(parent, w, h, KEY_RIM, KEY, 2)
	key.label = words(key, size, INK, value)
	key.label:SetWidth(w - 8)
	key.label:SetPoint("CENTER")
	if not onClick then
		key:EnableMouse(false)
		return key
	end

	key:SetScript("OnClick", function()
		if ns.HapticTap then ns.HapticTap() end
		onClick()
	end)
	return key
end

local function icon(key, atlas, file, size)
	local holder = CreateFrame("Frame", nil, key)
	holder:SetSize(size, size)
	holder:SetPoint("CENTER", key, "TOP", 0, -19)
	key.icon = holder
	key.label:ClearAllPoints()
	key.label:SetPoint("CENTER", key, "TOP", 0, -44)
	if not atlas then return holder end

	local t = holder:CreateTexture(nil, "ARTWORK")
	t:SetAllPoints(holder)
	if Slot.Atlas(atlas) then t:SetAtlas(atlas) else t:SetTexture(file) end
	t:SetDesaturated(true)
	return holder, t
end

local function bin(key)
	local _, t = icon(key, "common-icon-delete", [[Interface\Buttons\UI-GroupLoot-Pass-Up]], 26)
	t:SetVertexColor(RED[1], RED[2], RED[3])
	key.ink = RED
end

-- One key of the toolbar on its own, as a secure button: the box takes the tap, the key is only its picture (BuffRemove.lua).
function Edit.Lone(name, value)
	local f = box(UIParent, KEY_W + 20, ROW_H, RIM, BACK, 3, name, "SecureActionButtonTemplate")
	local key = newKey(f, KEY_W, KEY_H, 17, value)
	key:SetPoint("CENTER")
	bin(key)
	paintKey(key, false)
	return f
end

-- Changes the heal choices of the button, as a new entry.
local function change(edits)
	local entry, heal = entryOf(edited), {}
	for k, v in pairs(entry.heal) do heal[k] = v end
	for k, v in pairs(edits) do heal[k] = v or nil end
	put(edited, Heal.With(entry, heal))
end

-- The three rows: a field of entry.heal, and its values (false: not stored) with their words.
local CHOICES = {
	{ "place", T.where, { { false, T.default }, { "spell", T.spell }, { "right", T.right }, { "left", T.left } } },
	{ "stay", T.after, { { false, T.close }, { true, T.stay } } },
	{ "again", T.again, { { false, T.cancel }, { true, T.me } } },
}

local function build()
	if ui then return end

	local root = CreateFrame("Frame", "ForeverywhereTouchHealEdit", UIParent)
	root:SetFrameStrata("DIALOG")
	root:SetAllPoints(UIParent)
	root:Hide()
	local shade = root:CreateTexture(nil, "BACKGROUND")
	shade:SetAllPoints(root)
	shade:SetColorTexture(0, 0, 0, SHADE)
	-- The button itself is under the shade: its picture stands on it in the light.
	local face = CreateFrame("Frame", nil, root)
	local slot = Slot.Skin(face)
	-- After the skin: its mouse scripts turn the mouse on, and the picture would take the finger from the button under it.
	face:EnableMouse(false)
	ui = { root = root, shade = shade, face = face, slot = slot, badge = Heal.View.Badge(face), rows = {} }

	local row = box(root, ROW_W, ROW_H, RIM, BACK, 3)
	local keys = {
		newKey(row, KEY_W, KEY_H, 17, T.heal, Edit.Heal),
		newKey(row, KEY_W, KEY_H, 17, T.lock, Edit.Lock),
		newKey(row, KEY_W, KEY_H, 17, T.delete, Edit.Delete),
	}
	for i, key in ipairs(keys) do key:SetPoint("LEFT", row, "LEFT", 10 + (i - 1) * (KEY_W + 6), 0) end
	local holder = icon(keys[1], nil, nil, 26)
	Heal.View.Badge(holder):SetAllPoints(holder)
	icon(keys[2], "QuestSharing-Padlock", [[Interface\PetBattles\PetBattle-LockIcon]], 26)
	bin(keys[3])
	ui.row, ui.heal, ui.lock, ui.delete = row, keys[1], keys[2], keys[3]

	local panel = box(root, PANEL_W, PANEL_H, RIM, BACK, 3)
	ui.panel = panel
	words(panel, 25, GOLD, T.heal):SetPoint("TOPLEFT", 24, -18)
	ui.name = words(panel, 19, SOFT)
	ui.name:SetPoint("TOPRIGHT", -24, -22)
	for i, choice in ipairs(CHOICES) do
		local field, label, values = unpack(choice)
		local y, w = 58 + (i - 1) * 86, (PANEL_W - 48 - (#values - 1) * 6) / #values
		words(panel, 18, SOFT, label):SetPoint("TOPLEFT", 24, -y)
		ui.rows[field] = {}
		for n, value in ipairs(values) do
			local key = newKey(panel, w, 46, 20, value[2], function() change({ [field] = value[1] }) end)
			key:SetPoint("TOPLEFT", 24 + (n - 1) * (w + 6), -y - 24)
			key.value = value[1]
			ui.rows[field][n] = key
		end
	end
	-- Between the keys: nothing, and it stays open.
	for _, f in ipairs({ row, panel }) do f:SetFrameLevel(root:GetFrameLevel() + 5) end
end

-- left and top of the row and the panel in px, y from the top, for a button with its centre at x, y on a screen of w by h. The row goes to the
-- left of the button, else to the right, else over or under it; the panel over the row, else under it.
function Edit.Place(x, y, w, h)
	local right = x - SIDE
	local l, t = right - ROW_W, y - ROW_H / 2
	if l < MARGIN and x + SIDE + ROW_W <= w - MARGIN then
		l, right = x + SIDE, nil
	elseif l < MARGIN then
		t = y - SIDE - ROW_H
		if t < MARGIN then t = y + SIDE end
	end
	l, t = ns.EditMode.Clamp(l, t, ROW_W, ROW_H, w, h)
	local pl = right and l + ROW_W - PANEL_W or l
	local pt = t - GAP - PANEL_H
	if pt < MARGIN then pt = t + ROW_H + GAP end
	if pt + PANEL_H > h then pt = h - PANEL_H end
	pl, pt = ns.EditMode.Clamp(pl, pt, PANEL_W, PANEL_H, w, h)
	return l, t, pl, pt
end

local function paint()
	local entry = edited and entryOf(edited)
	if not entry or edited:IsVisible() == false then return Edit.Close() end

	local u, slot = Heal.Px(), rawget(edited, "fwtSlot")
	local W, H = ns.Screen()
	local k = edited:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local cx, cy = edited:GetCenter()
	local x, y = cx * k / u, (H - cy * k) / u
	-- On a screen narrower than the panel it is all a little smaller.
	local fit = math.min(1, W / u / (PANEL_W + 2 * MARGIN), H / u / (PANEL_H + ROW_H + GAP + 2 * MARGIN))
	u, x, y = u * fit, x / fit, y / fit
	local l, t, pl, pt = Edit.Place(x, y, W / u, H / u)
	for f, at in pairs({ [ui.row] = { l, t }, [ui.panel] = { pl, pt } }) do
		f:SetScale(u)
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", ui.root, "TOPLEFT", at[1], -at[2])
	end
	local d = slot.d * k
	ui.face:SetSize(d, d)
	ui.face:ClearAllPoints()
	ui.face:SetPoint("CENTER", ui.root, "BOTTOMLEFT", cx * k, cy * k)
	Slot.Shape(ui.face, slot.square)
	Slot.Size(ui.face, d)
	Slot.Selected(ui.face, true)
	Slot.Empty(ui.face, false)
	ui.slot.icon:SetTexture(ns.Slotless.Icon(entry))
	local heal = entry.heal
	Heal.View.SizeBadge(ui.badge, ui.slot)
	ui.badge:SetShown(heal ~= nil)
	-- The spellbook stays in the light: its spells are for this button.
	ui.shade:SetShown(not ns.Book.IsOpen())

	paintKey(ui.heal, heal ~= nil, Heal.Can(entry) or heal ~= nil)
	paintKey(ui.lock, lockOf(edited))
	paintKey(ui.delete, false)
	ui.panel:SetShown(heal ~= nil)
	if heal then
		local kind, id, name = entry.kind, entry.id, entry.name
		ui.name:SetText(name or kind == "item" and GetItemInfo(id) or kind == "macro" and id or "")
		for field, keys in pairs(ui.rows) do
			for _, key in ipairs(keys) do paintKey(key, (heal[field] or false) == key.value) end
		end
	end
	if ns.SetOverlay then ns.SetOverlay("edit", ui.row, heal and ui.panel or nil) end
end

function Edit.Heal()
	local entry = entryOf(edited)
	put(edited, Heal.With(entry, not entry.heal and Heal.New() or nil))
end

function Edit.Lock()
	local i = edited.fwtIndex
	if Grid.On() then ns.GridEdit.Sticky("s" .. i) else Wheel.Lock(i) end
	if edited then paint() end
end

-- A button the player added goes with its spell, as in Edit Mode. A wheel place stays, empty.
function Edit.Delete()
	local button = edited
	local quick, i = button.fgQuick, button.fwtIndex
	Edit.Close()
	if Grid.On() then return ns.GridEdit.Delete(quick and "q" .. quick or "s" .. i) end
	if not (quick and ns.RemoveQuick(quick)) then put(button, nil) end
end

function Edit.Open(button)
	if not usable(button) then return end

	build()
	edited = button
	ui.root:Show()
	paint()
end

function Edit.Close()
	if not edited then return end

	edited = nil
	ui.root:Hide()
	if ns.SetOverlay then ns.SetOverlay("edit") end
end

function Edit.Button() return edited end
function Edit.Frames() return ui end

-- From Slotless.Make, with the spellbook open: a wheel or grid button the tap chose, and a quick button, whose tap then casts nothing.
function Edit.Chosen(button) if ns.Book.IsOpen() and ns.Book.Chosen(button) then Edit.Open(button) end end
function Edit.Tap(button)
	if not ns.Book.IsOpen() or not usable(button) then return false end

	Edit.Open(button)
	return true
end

-- The app (GestureReducer.kt) turns a still finger into a right click. Then either it moves on: a left press at the same point and a drag. Or
-- it lifts: the cursor goes to the corner of the screen and the button sees only that it left.
local held
local function holds(button)
	button:HookScript("OnMouseDown", function(self, mouse) held = mouse == "RightButton" and self or nil end)
	button:HookScript("OnLeave", function(self)
		local still = held == self and not self:IsMouseOver()
		held = nil
		if still and self:IsVisible() then Edit.Open(self) end
	end)
end
for _, list in ipairs({ Wheel.buttons, Bar.buttons, ns.Buttons.quick }) do for _, button in ipairs(list) do holds(button) end end

-- Any press beside it closes it, a new hold too: nothing is in the way of its drag.
ns.Listen("GLOBAL_MOUSE_DOWN", function(mouse)
	if mouse == "LeftButton" then held = nil end
	if not edited or ui.row:IsMouseOver() or ui.panel:IsShown() and ui.panel:IsMouseOver() then return end

	Edit.Close()
end)
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "FWT_SCREEN", "FWT_EDIT", "FWT_PAGE", "FWT_ENABLED", "FWT_LIFT", "PLAYER_LEAVING_WORLD" }) do ns.Listen(event, function() Edit.Close() end) end
ns.Listen("FWT_SHEET", function(open) if open then Edit.Close() end end)
local function again() if edited then paint() end end
for _, event in ipairs({ "FWT_WHEEL", "FWT_QUICK", "FWT_GRID", "FWT_SPELLBOOK" }) do ns.Listen(event, again) end
