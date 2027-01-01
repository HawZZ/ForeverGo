local addon, ns = ...
-- Our window, from the entry in ForeverGo's menu and from the info line: the way to the pole, the three switches and what this time brought.
-- Once the same window asks about the gear ForeverGo had saved. It holds a secure button, which the
-- game would not let us close in a fight, so it closes as one begins.
local T, Row = ns.T, ns.Row
local WIDTH, HEIGHT, PAD, TALL, LINE, ICON = 340, 476, 16, 44, 30, 24
local INSIDE = WIDTH - 2 * PAD
local window, open
local fighting = false
local pages, builders = {}, {}

local function text(parent, font, y, words)
	local fs = parent:CreateFontString(nil, "ARTWORK", font)
	fs:SetPoint("TOPLEFT", PAD, -y)
	fs:SetWidth(INSIDE)
	fs:SetJustifyH("LEFT")
	fs:SetText(words)
	return fs
end

local function button(parent, words, point, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize((INSIDE - PAD) / 2, TALL)
	b:SetPoint(point, parent, point, point == "BOTTOMLEFT" and PAD or -PAD, PAD)
	b:SetText(words)
	b:SetScript("OnClick", onClick)
	return b
end

-- The words beside it take the tap too.
local function check(parent, y, words, onClick)
	local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	box:SetSize(32, 32)
	box:SetPoint("TOPLEFT", PAD, -y)
	box:SetHitRectInsets(0, 36 - INSIDE, 0, 0)
	box.words = box:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	box.words:SetPoint("LEFT", box, "RIGHT", 4, 0)
	box.words:SetWidth(INSIDE - 36)
	box.words:SetJustifyH("LEFT")
	box.words:SetText(words)
	box:SetScript("OnClick", function() onClick(not not box:GetChecked()) end)
	return box
end

function builders.gear(page)
	local words = text(page, "GameFontHighlight", 56, "")
	function page.refresh()
		page.old = ns.OldGear()
		words:SetText(T.oldGear:format(page.old and table.concat(page.old.links, "\n") or ""))
	end
	button(page, YES, "BOTTOMRIGHT", function()
		if page.old then page.old.take() end
		window:Hide()
	end)
	button(page, NO, "BOTTOMLEFT", function() window:Hide() end)
end

-- What was caught, from y down. The list follows the finger.
local function catches(page, y)
	local list = CreateFrame("ScrollFrame", nil, page)
	list:SetPoint("TOPLEFT", PAD, -y)
	list:SetSize(INSIDE, HEIGHT - y - PAD)
	list:EnableMouse(true)
	list:EnableMouseWheel(true)
	local content, lines = CreateFrame("Frame", nil, list), {}
	content:SetSize(INSIDE, LINE)
	list:SetScrollChild(content)
	local none = content:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	none:SetPoint("TOPLEFT", 0, -8)
	none:SetText(T.nothing)

	local function scrollTo(v) list:SetVerticalScroll(math.max(0, math.min(v, content:GetHeight() - list:GetHeight()))) end
	local function finger() return select(2, GetCursorPosition()) / list:GetEffectiveScale() end
	local from, at
	list:SetScript("OnMouseDown", function() from, at = finger(), list:GetVerticalScroll() end)
	list:SetScript("OnMouseUp", function() from = nil end)
	list:SetScript("OnHide", function() from = nil end)
	list:SetScript("OnUpdate", function() if from then scrollTo(at + finger() - from) end end)
	list:SetScript("OnMouseWheel", function(_, delta) scrollTo(list:GetVerticalScroll() - delta * LINE) end)

	local function line(i)
		if lines[i] then return lines[i] end

		local one = CreateFrame("Frame", nil, content)
		one:SetPoint("TOPLEFT", 0, (1 - i) * LINE)
		one:SetSize(INSIDE, LINE)
		one.icon = one:CreateTexture(nil, "ARTWORK")
		one.icon:SetSize(ICON, ICON)
		one.icon:SetPoint("LEFT", 0, 0)
		one.name, one.count = one:CreateFontString(nil, "ARTWORK", "GameFontHighlight"), one:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		one.name:SetPoint("LEFT", ICON + 8, 0)
		one.count:SetPoint("RIGHT", -8, 0)
		lines[i] = one
		return one
	end
	return function()
		local fish = Row.Catches.fish
		for i, entry in ipairs(fish) do
			local one = line(i)
			one.icon:SetTexture(entry.icon)
			one.name:SetText(entry.link)
			one.count:SetText(entry.n)
			one:Show()
		end
		for i = #fish + 1, #lines do lines[i]:Hide() end
		none:SetShown(#fish == 0)
		content:SetHeight(math.max(1, #fish) * LINE)
		scrollTo(list:GetVerticalScroll())
	end
end

function builders.main(page)
	text(page, "GameFontNormalLarge", PAD, T.title)
	local pole = ns.PoleButton(page, function() window:Hide() end)
	pole:SetSize(TALL, TALL)
	pole:SetPoint("TOPLEFT", PAD, -48)
	pole:SetHitRectInsets(0, TALL - INSIDE, 0, 0)
	local label = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	label:SetPoint("LEFT", pole, "RIGHT", 12, 0)
	label:SetText(T.pole)

	local lure = check(page, 104, T.lureFirst, ns.LureFirst)
	local bite = check(page, 140, T.bite, function(on) ns.db.bite = on end)
	local quiet = check(page, 176, T.quiet, ns.Quiet)
	local note = text(page, "GameFontDisableSmall", 208, ns.Other() and "Schmendrick Fishing Forever" or T.quietNote)
	note:SetPoint("TOPLEFT", PAD + 36, -208)
	note:SetWidth(INSIDE - 36)
	quiet:SetEnabled(not ns.Other())

	text(page, "GameFontNormal", 232, T.thisTime)
	local counts = text(page, "GameFontHighlight", 252, "")
	local refreshList = catches(page, 292)
	function page.refresh()
		local C = Row.Catches
		lure:SetChecked(ns.LureFirst())
		bite:SetChecked(ns.db.bite ~= false)
		quiet:SetChecked(ns.Quiet())
		counts:SetText(("%s: %s · %s: %d\n%s: %d · %s: %d"):format(T.time, T.minutes:format(Row.Minutes()), T.casts, C.casts, T.caught, C.caught, T.away, C.away))
		refreshList()
	end
end

local function build()
	window = CreateFrame("Frame", "ForeverGoFishingWindow", UIParent)
	window:Hide()
	window:SetSize(WIDTH, HEIGHT)
	window:SetPoint("CENTER")
	window:EnableMouse(true)
	window:SetToplevel(true)
	CreateFrame("Frame", nil, window, "DialogBorderDarkTemplate"):SetAllPoints()
	window.CloseButton = CreateFrame("Button", nil, window, "UIPanelCloseButton")
	window.CloseButton:SetPoint("TOPRIGHT", -4, -4)
	window.CloseButton:SetScript("OnClick", function() window:Hide() end)
	-- The question about the gear comes once, unless a fight closed it.
	window:SetScript("OnHide", function() if window.page == "gear" and not fighting then ns.char.asked = true end end)
	-- With ForeverGo's windows switched off it stays in the middle, and only the list has to be told.
	if not ns.Go.RegisterWindow(addon, window) then ns.Go.AddScrollArea(addon, window) end
end

function open(name)
	if InCombatLockdown() then return end
	if not window then build() end

	if not pages[name] then
		pages[name] = CreateFrame("Frame", nil, window)
		pages[name]:SetAllPoints(window)
		builders[name](pages[name])
	end
	for key, page in pairs(pages) do page:SetShown(key == name) end
	window.page = name
	if pages[name].refresh then pages[name].refresh() end
	window:Show()
end

function ns.Open()
	if window and window:IsShown() then return not InCombatLockdown() and window:Hide() end

	open(ns.OldGear() and "gear" or "main")
end

-- ForeverGo's menu. Its ring tells that the pole is on.
function ns.Menu() ns.Go.AddMenuEntry(addon, { name = T.title, icon = [[Interface\Icons\Trade_Fishing]], active = ns.Fishing(), onClick = ns.Open }) end
ns.Listen("POLE", function() ns.Menu() end)
ns.Listen("CATCH", function() if window and window:IsShown() and window.page == "main" then pages.main.refresh() end end)

ns.Listen("FIGHT", function()
	fighting = true
	if window then window:Hide() end
	fighting = false
end)
ns.Listen("LOGIN", function() ns.AfterCombat("login", function() if ns.OldGear() then open("gear") end end) end)
-- For Ask.lua: one window of ours at a time.
function ns.WindowOpen() return window ~= nil and window:IsShown() end
