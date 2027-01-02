local ns = ForeverGoUI
if not (ns and ns.app and ns.HealEdit) then return end
-- Hold one of the player's own buffs: a Remove button beside its tooltip. Only a tap on it removes the buff, never the hold or the lift.
-- What the game allows (Blizzard's BuffFrame.lua, SecureTemplates.lua): a buff goes by its place in the list (CancelUnitBuff), through a
-- secure button's "cancelaura". A weapon enchant goes by a click on Blizzard's own icon, as a right click on a PC: "cancelaura" has a way for
-- it, but that reads a table this client does not have (CANCELABLE_ITEMS). In a fight a secure button can't be given another buff, nor be
-- shown or hidden, and the buffs are secret: there is no button then.
local Edit, Secret = ns.HealEdit, ns.Slot.Secret
local Remove = {}
ns.BuffRemove = Remove

-- The toolbar's key is 39.5 dp high. STAY: seconds after the finger has left the buff. GAP and MARGIN in dp.
local GROW, STAY, GAP, MARGIN = 1.15, 8, 6, 4
-- A weapon enchant has no number of its own in Blizzard's list: the hand, and when it ends, to this many seconds.
local SAME_END = 1

local button
-- { shield, icon, id } for a buff, { shield, icon, hand, ends } for a weapon enchant; icon: where the finger was. windows: those that were
-- open already.
local held, windows, left

-- Where the held buff is in the game's list now, or nil when it is gone.
local function indexNow()
	for i = 1, 255 do
		local aura = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
		if not aura or Secret(aura) or Secret(aura.auraInstanceID) then return end
		if aura.auraInstanceID == held.id then return i end
	end
end

-- Blizzard's icon of the held weapon enchant now.
local function iconNow()
	for _, icon in ipairs(held.shield.aura.auraFrames or {}) do
		local info = icon.buttonInfo
		if icon.hasValidInfo and icon.auraType == "TempEnchant" and info.ID == held.hand and math.abs(info.expirationTime - held.ends) < SAME_END then return icon end
	end
end

local function there() return (held.id and indexNow or iconNow)() end

-- What the hold was on, if it is one that can be removed.
local function removable(shield, icon)
	local info = icon.buttonInfo or {}
	local id, ends, hand = info.auraInstanceID, info.expirationTime, info.ID
	if Secret(id, ends, hand) then return end
	if icon.auraType == "TempEnchant" then return hand and ends and ends > GetTime() and { icon = icon, shield = shield, hand = hand, ends = ends } or nil end
	if icon.auraType ~= "Buff" or not id or C_UnitAuras.IsAuraFilteredOutByInstanceID("player", id, "HELPFUL|CANCELABLE") then return end

	return { id = id, icon = icon, shield = shield }
end

-- left, top, right, bottom on the screen in UIParent units, from the top left.
local function rectOf(frame)
	local l, b, w, h = frame:GetRect()
	if not l or Secret(l, b, w, h) then return end

	local k, _, H = frame:GetEffectiveScale() / UIParent:GetEffectiveScale(), ns.Screen()
	return { l * k, H - (b + h) * k, (l + w) * k, H - b * k }
end

local function overlap(l, t, w, h, r)
	return math.max(0, math.min(l + w, r[3]) - math.max(l, r[1])) * math.max(0, math.min(t + h, r[4]) - math.max(t, r[2]))
end

-- left and top for a button of w by h: left of the tooltip, else under it, right of it or over it. On the screen always, and of those the
-- place that covers least of `others` (the tooltip, the held buff and the minimap with its buttons).
function Remove.Spot(tip, others, w, h)
	local W, H = ns.Screen()
	local gap, side, top = ns.Dp(GAP), ns.Cutout() + ns.Dp(MARGIN), ns.CutoutTop() + ns.Dp(MARGIN)
	local bestL, bestT, least
	for _, at in ipairs({ { tip[1] - gap - w, tip[2] }, { tip[3] - w, tip[4] + gap }, { tip[3] + gap, tip[2] }, { tip[3] - w, tip[2] - gap - h } }) do
		local l, t = math.max(side, math.min(at[1], W - side - w)), math.max(top, math.min(at[2], H - ns.Dp(MARGIN) - h))
		local covers = 0
		for _, r in ipairs(others) do covers = covers + overlap(l, t, w, h, r) end
		if not least or covers < least - 0.5 then bestL, bestT, least = l, t, covers end
	end
	return bestL, bestT
end

-- On UIParent, not on the tooltip: what a secure button hangs on can't be moved in a fight.
local function place()
	local tip = rectOf(GameTooltip)
	if not tip then return end

	local others = { tip }
	for _, frame in ipairs({ held.icon, MinimapCluster }) do others[#others + 1] = rectOf(frame) end
	local scale = ns.Heal.Px() * GROW
	local l, t = Remove.Spot(tip, others, button:GetWidth() * scale, button:GetHeight() * scale)
	if l == button.fgLeft and t == button.fgTop and scale == button.fgScale then return end

	button.fgLeft, button.fgTop, button.fgScale = l, t, scale
	button:SetScale(scale)
	button:ClearAllPoints()
	button:SetPoint("TOPLEFT", UIParent, "TOPLEFT", l / scale, -t / scale)
end

local function newWindow()
	local new = false
	ns.EachCover(function(frame) new = new or not windows[frame] end)
	return new
end

local function look(_, dt)
	left = held.shield:IsMouseOver() and STAY or left - dt
	if left <= 0 or not held.shield:IsVisible() or not GameTooltip:IsShown() or GameTooltip:GetOwner() ~= held.shield or newWindow() or not there() then return Remove.Close() end

	place()
end

-- Right before the click: the buff may be at another place now. Gone: the tap does nothing.
local function aim()
	if InCombatLockdown() then return end

	local now = held and there()
	button:SetAttribute("type", now and (held.id and "cancelaura" or "click") or nil)
	button:SetAttribute("index", held and held.id and now or nil)
	button:SetAttribute("clickbutton", held and not held.id and now or nil)
end

local function build()
	button = Edit.Lone("ForeverywhereTouchBuffRemove", ns.Heal.T.remove)
	button:SetFrameStrata("DIALOG")
	button:Hide()
	ns.Slotless.Release(button)
	button:SetAttribute("filter", "HELPFUL")
	-- On the player a left click counts as the right one, the click that removes on Blizzard's icon.
	button:SetAttribute("unit", "player")
	button:SetAttribute("helpbutton", "RightButton")
	button:SetScript("PreClick", aim)
	button:SetScript("PostClick", function()
		if ns.HapticTap then ns.HapticTap() end
		Remove.Close()
	end)
	button:SetScript("OnUpdate", look)
	local tapped = ns.Slot.tapped
	tapped[#tapped + 1] = button
	Remove.button = button
end

-- From the aura shield (Hud.lua), whose tooltip shows what is under icon.
function Remove.Open(shield, icon)
	if InCombatLockdown() or PlayerFrame.unit ~= "player" or ns.EditMode.IsOpen() or ns.EditModeOpen() or ns.Heal.IsOpen() then return end

	held = removable(shield, icon)
	if not held or not there() then
		held = nil
		return
	end

	windows, left = {}, STAY
	ns.EachCover(function(frame) windows[frame] = true end)
	if not button then build() end
	place()
	button:Show()
	if ns.SetOverlay then ns.SetOverlay("buff", button) end
end

function Remove.Close()
	if not held then return end

	held = nil
	button:Hide()
	if ns.SetOverlay then ns.SetOverlay("buff") end
end

-- The tooltip on this shield is the button's, wherever the cursor is.
function Remove.Keeps(shield) return held ~= nil and held.shield == shield end

-- The hold's own press comes here too, before or after the shield has it: that one opens.
ns.Listen("GLOBAL_MOUSE_DOWN", function(mouse)
	if not held or button:IsMouseOver() or mouse == "RightButton" and held.shield:IsMouseOver() then return end

	Remove.Close()
end)
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_LEAVING_WORLD", "FWT_EDIT", "FWT_TURN", "FWT_SCREEN", "FWT_ENABLED" }) do ns.Listen(event, Remove.Close) end
-- A docked window, and the gear menu.
for _, event in ipairs({ "FWT_SHEET", "FWT_MENU" }) do ns.Listen(event, function(open) if open then Remove.Close() end end) end
ns.Heal.arch:HookScript("OnShow", Remove.Close)
