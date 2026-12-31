local ns = ForeverGoUI
if not (ns and ns.app and ns.app.fishing) then return end
-- Fish as a button of the row, for the grid and a hidden wheel. A tap casts once. With the line out it does nothing itself: a reel-in is only
-- the game's own key, which the app's Use view over it sends (Button.lua ns.KeyFrame). With a target or in a fight it is grey, as the wheel's
-- main button does not fish then either.
local Row = ns.FishRow
local root = _G.ForeverGoFishing

local button = Row.Button("ForeverGoFishingFish", 0)
button:SetAttribute("type", "macro")
button.icon:SetTexture([[Interface\Icons\Trade_Fishing]])
button:SetScript("PreClick", function() Row.Log("fish") end)

local function paint(line)
	button.icon:SetDesaturated(line ~= "fish" and line ~= "reel")
	ns.Slot.Selected(button, line == "reel")
end
root:HookScript("OnAttributeChanged", function(_, name, line) if name == "state-line" then paint(line) end end)

local function learn()
	local spell = Row.Spell()
	button:SetAttribute("macrotext", spell and ("/stopmacro [@target,exists][combat][channeling:%s]\n/cast %s"):format(spell, spell) or nil)
	paint(root:GetAttribute("state-line"))
end
for _, event in ipairs({ "FWT_POLE", "FWT_READY", "PLAYER_ENTERING_WORLD", "SKILL_LINES_CHANGED", "SPELLS_CHANGED" }) do
	ns.Listen(event, function() ns.AfterCombat("fishing:fish", learn) end)
end
