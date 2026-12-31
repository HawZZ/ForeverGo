local ns = ForeverGoUI
if not (ns and ns.app and ns.app.fishing) then return end
-- Fishing is on while a fishing pole is in the main hand, on any screen: equipping one brings the buttons up, and putting it away takes them
-- down. That is all that happens without a tap. The kind of the item tells, never its name. In a fight nothing changes: it follows after it.
-- FWT_POLE: ns.Fishing() changed.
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
	if ns.PoleOn() == on then return end

	on = not on
	if ns.debugOn then ns.Debug("fishing", on and "pole on" or "pole off", "I", true) end
	ns.Fire("FWT_POLE")
end
local function later() ns.AfterCombat("fishing:pole", look) end
-- A login, a UI load and another map; the hand; and, for a client that has the item later than its event, the bags.
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "BAG_UPDATE_DELAYED" }) do ns.Listen(event, later) end
ns.Listen("PLAYER_EQUIPMENT_CHANGED", function(slot) if slot == MAIN then later() end end)
