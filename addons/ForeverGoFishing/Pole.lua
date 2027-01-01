local addon, ns = ...
-- Fishing is on while a fishing pole is in the main hand, on any screen: equipping one brings the buttons up, and putting it away takes them
-- down. That is all that happens without a tap. The kind of the item tells, never its name. In a fight nothing changes: it follows after it.
-- Not as a ghost: there the main button has to stay the player's own, for the body and the spirit healer.
local MAIN, WEAPON, POLE = 16, 2, 20

function ns.IsPole(id)
	if not id then return false end

	local class, sub = select(6, C_Item.GetItemInfoInstant(id))
	return class == WEAPON and sub == POLE
end
-- What is in the hand now, in a fight too.
function ns.PoleOn() return ns.IsPole(GetInventoryItemID("player", MAIN)) end

local on = false
function ns.Fishing() return on end

local function look()
	if (ns.PoleOn() and not UnitIsDeadOrGhost("player") and ns.Go.GetMode() == "touch") == on then return end

	on = not on
	ns.Fire("POLE")
end
local function later() ns.AfterCombat("pole", look) end
-- The last START of all (the .toc has this file at the end), so everything is there by then.
ns.Listen("START", function()
	ns.Go.RegisterCallback(addon, "MODE", function()
		ns.Fire("MODE")
		later()
	end)
	later()
end)
-- A login, a UI load and another map; the hand; and, for a client that has the item later than its event, the bags.
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "BAG_UPDATE_DELAYED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do ns.Listen(event, later) end
ns.Listen("PLAYER_EQUIPMENT_CHANGED", function(slot) if slot == MAIN then later() end end)
