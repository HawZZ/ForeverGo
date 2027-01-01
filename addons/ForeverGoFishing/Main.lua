local addon, ns = ...
-- Fishing on the player's main button while a pole is on, or on a button of the row when there is none (the grid, a hidden wheel).
--
-- Without a target and out of a fight a tap casts once, or puts a lure on first where one is missing (Lure.lua): its picture and word tell which. While Fishing is being channelled a tap is the game's own Interact, which reels in; only
-- ForeverGo can do that, and only when the player allowed it. Without that yes the main button is the player's own again while the line is out.
-- A tap is one action of the player's, and nothing here casts, reels in, repeats or runs on a timer.
local ICON = [[Interface\Icons\Trade_Fishing]]
local Row, T = ns.Row, ns.T
local button, available, putting = nil, false, false

function ns.MainFishes() return available end

local function offer()
	local Go, spell = ns.Go, ns.Fishing() and ns.Spell()
	if not (spell and available) then Go.ClearMainAction(addon) end
	if not spell or available then Go.ClearInteractKey(addon) end
	if not spell then return end

	local reel = ("[@target,noexists,channeling:%s]"):format(spell)
	if not available then return button and Go.SetInteractKey(addon, button, reel) end

	local macro, icon = ns.LureDue()
	local lure = putting or macro
	local fish = { when = ("[@target,noexists,nocombat,novehicleui,nochanneling:%s]"):format(spell), icon = lure and icon or ICON, caption = lure and T.lure or T.fish }
	if putting then fish.none = true elseif macro then fish.macro = macro else fish.spell = spell end
	-- Without the player's yes the list is refused as a whole.
	return Go.SetMainAction(addon, { { when = reel, interact = true, icon = ICON, caption = T.reel }, fish }) or Go.SetMainAction(addon, { fish })
end

-- Interact with Target finds a bobber a long cast put far out. Only while a tap can reach for one: with a target or in a fight the main button
-- would look that far too. Not changed in a fight.
-- FEEL: it takes what lies before the player with no target picked, farther out and wider than the client's gamepad setup (arc 1, 20 yards),
-- and over it the game draws its own icon, twice as large as in that setup.
local FEEL = {
	SoftTargetInteract = "3", SoftTargetInteractArc = "2", SoftTargetInteractRange = "40", SoftTargetIconInteract = "1", SoftTargetIconGameObject = "1", SoftTargetNameplateSize = "40",
}
local far = false
local function feel(line)
	if InCombatLockdown() then return end

	local want = ns.Fishing() and (line == "fish" or line == "reel") and not ns.Other()
	if want == far then return end

	far = want
	for name, value in pairs(FEEL) do ns.TempCVar(name, far and value or nil) end
end

-- What the player's line is doing. In a fight too: the game drives it.
local line = CreateFrame("Frame")
line:SetScript("OnAttributeChanged", function(_, name, value)
	if name ~= "state-line" then return end

	feel(value)
	if button then
		button.icon:SetDesaturated(value ~= "fish" and value ~= "reel")
		-- Without ForeverGo's Interact key this button can't reel in.
		ns.Go.SetButtonActive(button, value == "reel" and ns.Go.Supports("SetInteractKey"))
	end
	ns.Fire("LINE", value)
end)
ns.Listen("PLAYER_REGEN_DISABLED", function() if line:GetAttribute("state-line") == "fish" then feel() end end)

Row.make[0] = function(parent)
	button = Row.Button("ForeverGoFishingFish", parent)
	button.icon:SetTexture(ICON)
	return button
end

local function sync()
	local spell = ns.Spell()
	local macro, icon = ns.LureDue()
	if button then
		button.icon:SetTexture((putting or macro) and icon or ICON)
		button:SetAttribute("type", not putting and "macro" or nil)
		button:SetAttribute("macrotext", spell and ("/stopmacro [@target,exists][combat][channeling:%s]\n%s"):format(spell, macro or "/cast " .. spell) or nil)
	end
	RegisterStateDriver(line, "line", spell and ns.Fishing() and ("[@target,noexists,channeling:%s] reel; [@target,noexists,nocombat] fish; none"):format(spell) or "none")
	feel(line:GetAttribute("state-line"))
	offer()
end
local function later() ns.AfterCombat("main", sync) end

ns.Listen("START", function()
	-- A temporary value outlives a UI load.
	for name in pairs(FEEL) do ns.TempCVar(name) end
	ns.Go.RegisterCallback(addon, "MAIN", function(on)
		available = on
		later()
		Row.Sync()
	end)
	Row.Add()
	-- The player said No or closed the question: the rest stays.
	ns.Go.RegisterCallback(addon, "STATUS", function(what, state, reason)
		if what == "SetMainAction" and state == "revoked" and (reason == "setting" or reason == "asked") then later() end
	end)
end)
for _, event in ipairs({ "POLE", "LURE", "PLAYER_REGEN_ENABLED", "SKILL_LINES_CHANGED", "SPELLS_CHANGED" }) do ns.Listen(event, later) end
ns.Listen("PUTTING", function(now)
	putting = now
	later()
end)
