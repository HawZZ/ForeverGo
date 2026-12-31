local addon, ns = ...
-- One line over the cast bar: the skill the game reports, and what was caught and got away since the pole went on (Catches.lua). A tap on it
-- opens our window. Not beside Schmendrick Fishing Forever, whose own display says the same.
-- Before Row.lua in the .toc: the row looks for its first place once, and keeps off what is there by then.
-- dp. WIDE: the room for it, REACH: how far over the line a tap still counts.
local T, HEIGHT, WIDE, REACH = ns.T, 14, 220, 14
local frame, line

local function paint()
	if not line then return end

	local index = select(4, GetProfessions())
	if not index then return end

	local name, _, rank, most = GetProfessionInfo(index)
	line.text:SetText(("%s %d/%d · %s"):format(name, rank, most, T.counts:format(ns.Row.Catches.caught, ns.Row.Catches.away)))
	line:SetWidth(line.text:GetStringWidth() + REACH)
end

local ELEMENT = {
	name = ("%s: %s"):format(T.title, T.caught), place = "castbar", upright = "castbar",
	create = function(parent)
		frame = parent
		-- Not a Button: ForeverGo makes those at least 32 dp high, which is more than a line over the cast bar has.
		line = CreateFrame("Frame", "ForeverGoFishingInfo", parent)
		line:EnableMouse(true)
		line:SetHitRectInsets(0, 0, -REACH, 0)
		line:SetScript("OnMouseUp", function() ns.Open() end)
		line.text = line:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		line.text:SetPoint("CENTER")
	end,
	layout = function(parent)
		local dp = ns.Go.GetScreen().dp
		parent:SetSize(WIDE * dp, HEIGHT * dp)
		line:SetScale(dp)
		line:SetHeight(HEIGHT)
		line:ClearAllPoints()
		line:SetPoint("CENTER", parent, "CENTER", 0, 0)
		paint()
	end,
}

local added = false
local function sync()
	if not added and ns.Spell() and not ns.Other() then added = ns.Go.AddElement(addon, "info", ELEMENT) end
	if frame then ns.Go.SetElementShown(frame, ns.Fishing() and ns.Spell() ~= nil) end
	paint()
end
for _, event in ipairs({ "START", "POLE", "PLAYER_ENTERING_WORLD", "SKILL_LINES_CHANGED" }) do ns.Listen(event, function() ns.AfterCombat("info", sync) end) end
ns.Listen("CATCH", paint)
