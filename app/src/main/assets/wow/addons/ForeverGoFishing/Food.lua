local _, ns = ...
-- One tap eats one cooked fish that raises Fishing. With the bonus on, while eating, without such food or in a fight the tap does nothing.
-- The button is there only when the player had some as the pole went on, so the row never changes while fishing.
local Row, T = ns.Row, ns.T
-- By the client's tables all of them give the same bonus (BONUS), after ten seconds of eating. The simplest food first.
local FOODS, BONUS, ICON = { 6316, 5476, 4593, 4594, 13930, 8957 }, 1249521, 133906

local button

local function pick()
	for _, id in ipairs(FOODS) do if C_Item.GetItemCount(id) > 0 and C_Item.IsUsableItem(id) then return id end end
	return nil
end

local function aura(spell) return spell and C_UnitAuras.GetPlayerAuraBySpellID(spell) or nil end
local function eating()
	for _, id in ipairs(FOODS) do if aura((select(2, C_Item.GetItemSpell(id)))) then return true end end
	return false
end

local picked, busy
local function refresh()
	if not (button and ns.Fishing() and Row.food) then return end

	local bonus = aura(BONUS)
	picked, busy = pick(), bonus ~= nil or eating()
	local ready = picked and not busy
	button:SetAttribute("type", ready and "item" or nil)
	button:SetAttribute("item", ready and "item:" .. picked or nil)
	button.icon:SetTexture(picked and C_Item.GetItemIconByID(picked) or ICON)
	button.icon:SetDesaturated(not (picked or busy))
	local lasts = bonus and bonus.duration or 0
	Row.SetCooldown(button.cooldown, bonus and bonus.expirationTime - lasts or 0, lasts)
end

local secure = CreateFrame("Frame", nil, nil, "SecureHandlerBaseTemplate")
Row.make[3] = function(parent)
	button = Row.Button("ForeverGoFishingFood", parent)
	button.icon:SetTexture(ICON)
	button:HookScript("PreClick", function()
		if InCombatLockdown() then return end

		refresh()
		if not (busy or picked) then Row.Refuse(T.noFood) end
	end)
	SecureHandlerWrapScript(button, "OnClick", secure, "if PlayerInCombat() then return false end")
	return button
end

ns.Listen("POLE", function()
	Row.food = pick() ~= nil
	Row.Sync()
end)

local function later() ns.AfterCombat("food", refresh) end
for _, event in ipairs({ "POLE", "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED" }) do ns.Listen(event, later) end
ns.Listen("UNIT_AURA", function(unit) if unit == "player" and ns.Fishing() then later() end end)
