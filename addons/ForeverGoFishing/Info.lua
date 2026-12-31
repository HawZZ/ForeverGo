local ns = ForeverGoUI
if not (ns and ns.app and ns.app.fishing) then return end
-- One line over the cast bar: the skill the game reports, and what was caught and got away since the pole went on (Catches.lua).
-- A tap on it opens the Fishing page (Page.lua). Not drawn while the chat covers its place, or beside Schmendrick Fishing Forever, whose own display says the same.
local Row = ns.FishRow
-- REACH: how far over the line a tap still counts, dp. GAP: from the cast bar in landscape.
local HEIGHT, OVER, REACH, GAP = 14, 14, 14, 4

local frame = CreateFrame("Button", "ForeverGoFishingInfo", UIParent)
frame:SetFrameStrata("LOW")
frame:Hide()
Row.Info = frame
frame.text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
frame.text:SetPoint("CENTER")

local function wanted() return ns.Fishing() and ns.Session() and Row.Spell() and not ns.FishingOther() end
-- dp it takes from what lies over the cast bar upright (Hud.lua). Without a pole too, so that equipping one moves nothing.
function ns.CastTaken() return ns.Session() and Row.Spell() and not ns.FishingOther() and HEIGHT or 0 end

local function paint()
	if not frame:IsShown() then return end

	local name, _, rank, most = GetProfessionInfo((select(4, GetProfessions())))
	frame.text:SetText(("%s %d/%d · %s"):format(name, rank, most, Row.T.counts:format(Row.Catches.caught, Row.Catches.away)))
	frame:SetWidth(frame.text:GetStringWidth() + REACH)
end

local function sync()
	frame:SetScale(ns.Dp(1))
	frame:SetHeight(HEIGHT)
	frame:SetHitRectInsets(0, 0, -REACH, 0)
	frame:ClearAllPoints()
	local bar = _G.PlayerCastingBarFrame
	if ns.Upright() or not bar then
		frame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, ns.Upright() and ns.UPRIGHT_DP.cast + ns.UprightExtra() + OVER or OVER)
	else
		frame:SetPoint("BOTTOM", bar, "TOP", 0, GAP)
	end
	frame:SetShown(wanted() and not (ns.ChatOpen and ns.ChatOpen()))
	paint()
end
for _, event in ipairs({ "FWT_POLE", "FWT_READY", "FWT_SCREEN", "FWT_ENABLED", "FWT_QUICK", "FWT_CHAT", "PLAYER_ENTERING_WORLD", "SKILL_LINES_CHANGED" }) do ns.Listen(event, sync) end
ns.Listen("FWT_CATCH", paint)
-- Behind an open window as faint as the row (Windows.lua).
ns.Listen("FWT_SHEET", function(open) frame:SetAlpha(open and ns.SHEET_ALPHA or 1) end)
frame:SetScript("OnClick", function() ns.Hub.Open("fishing") end)
