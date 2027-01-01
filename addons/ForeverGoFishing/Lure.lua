local _, ns = ...
-- One tap puts the strongest lure the character can use on the pole: the secure button uses the item and names the main hand as its target.
-- With a lure on, without one, without the pole or in a fight the tap does nothing. The time left is the game's own cooldown display.
local Row, T = ns.Row, ns.T
local MAIN, HEAD, HAT, ICON = 16, 1, 259846, 134335

-- Strongest first, by the client's tables: +100, +75, +75, +60, +50, +50. The hat puts on +25 and is not used up, so before the others with +25.
local LURES = { 6533, 7307, 6532, 291005, 6530, 6811, HAT, 6529, 268880 }
-- How long one lasts in seconds, by its enchant: +100 and +60 half as long as the rest.
local LASTS, SHORT = 600, { [266] = 300, [8773] = 300 }

local button

local function enchant() return C_PaperDollInfo.GetTemporaryEnchantmentInfo(MAIN) end

-- The hat only from the head: a secure button would put on one from the bags.
local function pick()
	for _, id in ipairs(LURES) do
		local there = id == HAT and GetInventoryItemID("player", HEAD) == HAT or id ~= HAT and C_Item.GetItemCount(id) > 0
		if there and C_Item.IsUsableItem(id) then return id end
	end

	return nil
end

-- The main button's first tap is the lure's while one is missing and there is one (Main.lua), by the player's switch in our window (ns.db.lure, on at
-- first). due: the macro for that tap, which like the button here uses the item and then names the main hand.
-- applied: one was put on and the game has not told of it yet. A tap then casts, and can't use up a second one.
local due, icon, applied = nil, ICON, false
function ns.LureDue() return due, icon end

local picked, on, ends
local function refresh()
	if not (button and ns.Fishing()) then return end

	local info, pole = enchant(), ns.PoleOn()
	picked, on = pick(), pole and info ~= nil
	local ready = picked and pole and not on
	button:SetAttribute("type", ready and "item" or nil)
	button:SetAttribute("item", ready and (picked == HAT and tostring(HEAD) or "item:" .. picked) or nil)
	button.icon:SetTexture(picked and C_Item.GetItemIconByID(picked) or ICON)
	button.icon:SetDesaturated(not (on or ready))
	local left = on and info.hasExpirationTime and info.remainingTimeMs / 1000 or 0
	local lasts = on and math.max(SHORT[info.enchantID] or LASTS, left) or 0
	if left > 0 then ends = GetTime() + left end
	Row.SetCooldown(button.cooldown, GetTime() + left - lasts, left > 0 and lasts or 0)

	local now = ready and not applied and ns.LureFirst() and ("/use %s\n/use %d"):format(picked == HAT and HEAD or "item:" .. picked, MAIN) or nil
	if now == due then return end

	due, icon = now, picked and C_Item.GetItemIconByID(picked) or ICON
	ns.Fire("LURE")
end
function ns.LureFirst(want)
	if want == nil then return ns.db.lure ~= false end

	ns.db.lure = want
	ns.AfterCombat("lure", refresh)
end

local secure = CreateFrame("Frame", nil, nil, "SecureHandlerBaseTemplate")
Row.make[2] = function(parent)
	button = Row.Button("ForeverGoFishingLure", parent)
	button:SetAttribute("target-slot", MAIN)
	button:HookScript("PreClick", function()
		if InCombatLockdown() then return end

		refresh()
		if on then return end
		if not ns.PoleOn() then return Row.Refuse(T.noPole) end
		if not picked then Row.Refuse(T.noLure) end
	end)
	SecureHandlerWrapScript(button, "OnClick", secure, "if PlayerInCombat() then return false end")
	return button
end

-- Once when the time of the lure is over. A pole taken off with its lure on is no end of it, and says nothing.
ns.Listen("WEAPON_ENCHANT_CHANGED", function()
	if not ends or enchant() then return end

	if ns.Fishing() and ns.PoleOn() and GetTime() >= ends - 5 then Row.Notice(T.lureOff) end
	ends = nil
end)

-- A lure takes seconds to put on. Until then a tap on Fish does nothing (Main.lua), so it can't break it off.
local putting = false
local function hold(now)
	if putting == now or InCombatLockdown() then return end

	putting = now
	ns.Fire("PUTTING", now)
end
local function isLure(spell)
	for _, id in ipairs(LURES) do if select(2, C_Item.GetItemSpell(id)) == spell then return true end end
	return false
end
ns.Listen("UNIT_SPELLCAST_START", function(unit, _, spell)
	if unit == "player" and ns.Fishing() and not InCombatLockdown() and isLure(spell) then hold(true) end
end)
ns.Listen("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
	if unit ~= "player" or not ns.Fishing() or InCombatLockdown() or enchant() or not isLure(spell) then return end

	applied = true
	ns.AfterCombat("lure", refresh)
end)
for _, event in ipairs({ "WEAPON_ENCHANT_CHANGED", "POLE" }) do ns.Listen(event, function() applied = false end) end
local function free() hold(false) end
ns.Listen("UNIT_SPELLCAST_STOP", function(unit) if unit == "player" then free() end end)
-- Before the fight locks the button, and on every way out.
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "POLE", "PLAYER_ENTERING_WORLD" }) do ns.Listen(event, free) end

for _, event in ipairs({ "START", "POLE", "PLAYER_ENTERING_WORLD", "WEAPON_ENCHANT_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED", "SKILL_LINES_CHANGED" }) do
	ns.Listen(event, function() ns.AfterCombat("lure", refresh) end)
end
