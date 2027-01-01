local addon, ns = ...
-- The question as the phone is turned: to the pole when Portrait mode goes on, back to the weapons when it goes off with the pole in the hand.
-- Once for each change, and once after a login in Portrait mode. Yes is a secure button with the switch's macro (Gear.lua): nothing is put on
-- without that tap. The buttons, the sound and the vibration follow the pole, whatever way it went on.
--
-- It waits for the end of a fight, for the player's typing and for any other question on the screen, and a fight that starts sends it back to
-- waiting. ns.char.upright: how the screen was, so that a UI load alone is no change.
-- LOW: under every window of the game. BOX in dp: UP is over the rows of buttons, the cast bar and our line, LEFT keeps off the row.
local T = ns.T
local BOX = { w = 248, h = 104, pad = 14, button = 106, high = 36, up = 110, left = 54, middle = 40 }
-- At a login the game can know the bags late.
local EVERY, LOGIN_TRIES = 0.5, 10
-- due: "pole" or "weapons" while there is something to ask for.
local due, tries, waited = nil, 0, 0
local entered, typing = false, false
local box, yes, no

local wait = CreateFrame("Frame")
wait:Hide()

local function choice(name, side, x)
	local button = CreateFrame("Button", name, box, "UIPanelButtonTemplate, SecureActionButtonTemplate")
	button:RegisterForClicks("LeftButtonUp")
	button:SetAttribute("useOnKeyDown", false)
	button:SetSize(BOX.button, BOX.high)
	button:SetPoint(side, box, side, x, BOX.pad)
	return button
end

-- A yes for each way: what a button may put on never changes.
local function build()
	box = CreateFrame("Frame", "ForeverGoFishingAsk", UIParent)
	box:Hide()
	box:SetFrameStrata("LOW")
	box:SetFrameLevel(90)
	box:EnableMouse(true)
	box:SetSize(BOX.w, BOX.h)
	CreateFrame("Frame", nil, box, "DialogBorderDarkTemplate"):SetAllPoints()
	box.text = box:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	box.text:SetPoint("TOP", 0, -BOX.pad - 4)
	box.text:SetWidth(BOX.w - 2 * BOX.pad)
	yes = { pole = choice("ForeverGoFishingAskPole", "BOTTOMLEFT", BOX.pad), weapons = choice("ForeverGoFishingAskWeapons", "BOTTOMLEFT", BOX.pad) }
	no = choice("ForeverGoFishingAskNo", "BOTTOMRIGHT", -BOX.pad)
	yes.pole:SetText(YES)
	yes.weapons:SetText(T.back)
	for want, button in pairs(yes) do ns.AnswerButton(button, want) end
	for _, button in ipairs({ yes.pole, yes.weapons, no }) do button:HookScript("PostClick", function() if not InCombatLockdown() then box:Hide() end end) end
end

-- Any question over the game's windows, ForeverGo's too: they have this layer and take the mouse.
local function otherQuestion()
	for _, frame in ipairs({ UIParent:GetChildren() }) do
		if not frame:IsForbidden() and frame:IsVisible() and frame:GetFrameStrata() == "FULLSCREEN_DIALOG" and frame:IsMouseEnabled() then return true end
	end
	return false
end

local function show(want)
	if not box then build() end

	local pole, screen = want == "pole", ns.Go.GetScreen()
	box.want = want
	box.text:SetText(pole and T.fishAsk or T.backAsk)
	no:SetText(pole and T.later or T.keep)
	for which, button in pairs(yes) do button:SetShown(which == want) end
	box:SetScale(screen.dp)
	box:ClearAllPoints()
	if screen.portrait then
		box:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, (screen.height - screen.area.bottom) / screen.dp + BOX.up)
	else
		box:SetPoint("CENTER", UIParent, "CENTER", -BOX.left, BOX.middle)
	end
	box:Show()
end

wait:SetScript("OnUpdate", function(_, elapsed)
	waited = waited + elapsed
	if waited < EVERY then return end

	waited = 0
	if InCombatLockdown() or typing or ns.Go.GetMode() ~= "touch" or UnitIsDeadOrGhost("player") or ns.WindowOpen() or otherQuestion() then return end

	tries = tries - 1
	local asks = ns.CanWear(due)
	if not asks and tries > 0 then return end

	local want = due
	due = nil
	wait:Hide()
	if asks then show(want) end
end)

local function ask(want, times)
	due, tries, waited = want, times, 0
	wait:Show()
end

local function away() ns.AfterCombat("ask", function() if box then box:Hide() end end) end
local function look(times)
	local now = ns.Go.GetScreen().portrait
	if not entered or now == (ns.char.upright == true) then return end

	ns.char.upright = now or nil
	ask(now and "pole" or "weapons", times)
	away()
end

ns.Listen("START", function()
	ns.Go.RegisterCallback(addon, "SCREEN", function() look(1) end)
	ns.Go.RegisterCallback(addon, "TYPING", function(on) typing = on end)
end)
ns.Listen("LOGIN", function(first)
	entered = true
	if first then ns.char.upright = nil end
	look(LOGIN_TRIES)
end)
ns.Listen("MODE", away)
-- Our secure buttons could not be put away in the fight.
ns.Listen("FIGHT", function()
	if not (box and box:IsShown()) then return end

	box:Hide()
	ask(box.want, 1)
end)
-- The pole went on or off by another way: nothing is left to ask.
ns.Listen("PLAYER_EQUIPMENT_CHANGED", function()
	ns.AfterCombat("asked", function() if box and box:IsShown() and not ns.CanWear(box.want) then box:Hide() end end)
end)
