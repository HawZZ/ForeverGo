local addon = ...
-- One window for the phone checks A to H of ForeverGoAPI (addon-api-contract.md). Copy this folder into the client's Interface/AddOns by hand.
-- It opens from its entry in the gear's menu and has two ways to stand:
--   Free: over the whole room for windows, with stick and buttons hidden (HideControls) and the list as a scroll area. Checks A, B, F, H.
--   Docked: registered, so ForeverGo places it at the left (RegisterWindow). Checks C and G.
-- The two edit boxes are the same in both (D, E). It casts, targets, moves and sends nothing, and it saves nothing.
local Go = ForeverGoAPI
if not Go then return end

local ROWS, ROW, GAP, LINE = 60, 32, 6, 36
local docked, held = false, false
local window, status, answer, dock, list, rows
local lines = {}

local function show(what, ok, reason) answer:SetText(("Answer: %s %s%s"):format(what, tostring(ok), reason and " " .. reason or "")) end

local function button(parent, text, onClick)
	local b = CreateFrame("Button", nil, parent)
	local back = b:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints(b)
	back:SetColorTexture(0.25, 0.25, 0.3, 1)
	b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
	b.label:SetText(text)
	b:SetScript("OnClick", onClick)
	return b
end

local function editBox(hint, numeric)
	local box = CreateFrame("EditBox", nil, window)
	local back = box:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints(box)
	back:SetColorTexture(0, 0, 0, 1)
	box:SetFontObject("ChatFontNormal")
	box:SetAutoFocus(false)
	box:SetTextInsets(8, 8, 0, 0)
	if numeric then box:SetNumeric(true) end
	local label = box:CreateFontString(nil, "ARTWORK", "GameFontDisable")
	label:SetPoint("LEFT", box, "LEFT", 8, 0)
	label:SetText(hint)
	box:SetScript("OnTextChanged", function() label:SetShown((box:GetText() or "") == "") end)
	box:SetScript("OnEscapePressed", function() box:ClearFocus() end)
	box:SetScript("OnEnterPressed", function() box:ClearFocus() end)
	return box
end

-- The list follows the finger, as a list made for a phone does.
local function makeList()
	list = CreateFrame("ScrollFrame", nil, window)
	list:EnableMouse(true)
	list:EnableMouseWheel(true)
	local back = list:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints(list)
	back:SetColorTexture(0, 0, 0, 0.6)
	rows = CreateFrame("Frame", nil, list)
	list:SetScrollChild(rows)
	for i = 1, ROWS do
		lines[i] = rows:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		lines[i]:SetText("Row " .. i)
	end

	local function scrollTo(v) list:SetVerticalScroll(math.max(0, math.min(v, rows:GetHeight() - list:GetHeight()))) end
	local function finger() return select(2, GetCursorPosition()) / list:GetEffectiveScale() end
	local from, at
	list:SetScript("OnMouseDown", function() from, at = finger(), list:GetVerticalScroll() end)
	list:SetScript("OnMouseUp", function() from = nil end)
	list:SetScript("OnHide", function() from = nil end)
	list:SetScript("OnUpdate", function() if from then scrollTo(at + finger() - from) end end)
	list:SetScript("OnMouseWheel", function(_, delta) scrollTo(list:GetVerticalScroll() - delta * rows.row) end)
end

local controls = {}

-- Everything in dp, so a finger's size is right in both orientations. Docked, ForeverGo scales the frame.
local function layout()
	local screen = Go.GetScreen()
	local dp, area = screen.dp, screen.area
	if not area then return end

	local w, h = docked and 400 * dp or area.right - area.left, docked and 320 * dp or area.bottom - area.top
	window:SetSize(w, h)
	if not docked then
		window:ClearAllPoints()
		window:SetPoint("TOPLEFT", UIParent, "TOPLEFT", area.left, -area.top)
	end

	local gap, line = GAP * dp, LINE * dp
	local left = (w - 3 * gap) * 0.48
	local y = gap
	for _, group in ipairs(controls) do
		local each = (left - (#group - 1) * gap) / #group
		for i, frame in ipairs(group) do
			frame:SetSize(each, line)
			frame:ClearAllPoints()
			frame:SetPoint("TOPLEFT", window, "TOPLEFT", gap + (i - 1) * (each + gap), -y)
		end
		y = y + line + gap
	end
	for i, text in ipairs({ status, answer }) do
		text:SetWidth(w - 2 * gap)
		text:ClearAllPoints()
		text:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", gap, gap + (2 - i) * 18 * dp)
	end
	window.CloseButton:SetSize(line, line)
	window.CloseButton:SetPoint("TOPRIGHT", window, "TOPRIGHT", -gap, -gap)

	list:SetSize(w - left - 3 * gap, h - line - 4 * gap - 36 * dp)
	list:SetPoint("TOPRIGHT", window, "TOPRIGHT", -gap, -(line + 2 * gap))
	rows.row = ROW * dp
	rows:SetSize(list:GetWidth(), ROWS * rows.row)
	for i, row in ipairs(lines) do row:SetPoint("TOPLEFT", rows, "TOPLEFT", 8 * dp, -(i - 1) * rows.row - 8 * dp) end
end

-- Once: from then on the hold follows the window by itself, which is part of what is checked. After an error it is gone for good, and
-- going to Docked and back asks again.
local function hold()
	local ok, reason = Go.HideControls(addon, window, { stick = true, buttons = true })
	held = ok
	show("HideControls", ok, reason)
end

local function setDocked(on)
	docked = on
	dock.label:SetText(on and "Now docked" or "Now free")
	if on then
		held = false
		Go.ShowControls(window)
		Go.RemoveScrollArea(list)
		layout()
		return show("RegisterWindow", Go.RegisterWindow(addon, window))
	end

	Go.UnregisterWindow(window)
	layout()
	show("AddScrollArea", Go.AddScrollArea(addon, list))
	hold()
end

local function build()
	window = CreateFrame("Frame", nil, UIParent)
	window:Hide()
	window:EnableMouse(true)
	window:SetToplevel(true)
	local back = window:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints(window)
	back:SetColorTexture(0.1, 0.1, 0.12, 0.95)
	status = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	answer = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	status:SetJustifyH("LEFT")
	answer:SetJustifyH("LEFT")
	status:SetText("STATUS: none yet")
	window.CloseButton = button(window, "X", function() window:Hide() end)

	local function vibrate(kind) return button(window, kind, function() show("Vibrate " .. kind, Go.Vibrate(addon, kind)) end) end
	dock = button(window, "Now free", function() setDocked(not docked) end)
	local price, search = editBox("Price", true), editBox("Search")
	controls = {
		{ dock }, { price }, { search }, { vibrate("tap"), vibrate("double"), vibrate("strong") },
		{ button(window, "Raise an error", function() error("on purpose, for check H") end) },
	}
	makeList()
	layout()
	Go.RegisterCallback(addon, "STATUS", function(what, state, reason) status:SetText(("STATUS: %s %s%s"):format(what, state, reason and " " .. reason or "")) end)
	Go.RegisterCallback(addon, "SCREEN", layout)
	show("AddEditBox", Go.AddEditBox(addon, price, { numbers = true }))
	show("AddEditBox", Go.AddEditBox(addon, search, { voice = true }))
	show("AddScrollArea", Go.AddScrollArea(addon, list))
end

local function toggle()
	if not window then build() end
	if window:IsShown() then return window:Hide() end

	window:Show()
	if not docked and not held then hold() end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
	Go.AddMenuEntry(addon, { name = "API Test", icon = "Interface\\Icons\\INV_Misc_Gear_01", onClick = toggle })
end)
