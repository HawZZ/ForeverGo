local _, ns = ...
-- Throw again: there only while the player's line is out, for a bobber that landed badly. One tap takes the line in and casts once.
local Row = ns.Row
local button

Row.make[4] = function(parent)
	button = Row.Button("ForeverGoFishingAgain", parent)
	button:SetAttribute("type", "macro")
	button:Hide()
	button.icon:SetTexture([[Interface\Icons\Trade_Fishing]])
	-- What tells it from Fish: the game's own refresh arrow in its corner.
	local arrow = button:CreateTexture(nil, "OVERLAY", nil, 2)
	arrow:SetTexture([[Interface\Buttons\UI-RefreshButton]])
	arrow:SetPoint("BOTTOMRIGHT", button.icon, "BOTTOMRIGHT", 0, 0)
	button:HookScript("OnSizeChanged", function(_, width) arrow:SetSize(width * 0.5, width * 0.5) end)
	return button
end

local learned = false
local function learn()
	local spell = ns.Spell()
	if not button or spell == learned then return end

	learned = spell
	button:SetAttribute("macrotext", spell and "/stopcasting\n/cast " .. spell or nil)
	RegisterStateDriver(button, "visibility", spell and ("[channeling:%s] show; hide"):format(spell) or "hide")
end
for _, event in ipairs({ "START", "POLE", "PLAYER_ENTERING_WORLD", "SKILL_LINES_CHANGED", "SPELLS_CHANGED" }) do ns.Listen(event, function() ns.AfterCombat("again", learn) end) end
