local ns = ForeverGoUI
if not (ns and ns.app) then return end
-- The one key another addon can bring about: the game's own Interact with Target, by a finger on its button (ForeverGoAPI.SetInteractKey) or
-- on the main button while its offer says so (MainOffer.lua). The game lets only a key interact, never an addon. The app lays a view over
-- the place that is painted here (Beacon.lua, paintKey) and sends KEY once for each finger.
--
-- KEY is bound to a button that does nothing. A secure driver binds it to INTERACTTARGET only while an allowed button is there and out of a
-- fight, so one that arrives late never meets a binding of the player's. The player is asked once for each addon.
local KEY, WHAT = "CTRL-SHIFT-F2", "SetInteractKey"
-- dp a side, as in the app (AddonKey.kt).
local LEAST, MOST = 26, 120
local LOOK, RENEW = 0.1, 0.5
local Interact = {}
ns.InteractKey = Interact

-- by addon { who, button, when, order, state, reason }. top: the one whose `when` the driver has.
local claims, top, opened = {}, nil, 0
local binder, editing, fighting = nil, false, false
local dialog, asking
-- Whom the player was asked about since this UI load, and who waits for it.
local asked, waiting = {}, {}

-- Answers ----------------------------------------------------------------------------------------------------------------------
-- ns.db.interactKeys[folder] = { allow, name }, for the whole account.
local function answers()
	if type(ns.db.interactKeys) ~= "table" then ns.db.interactKeys = {} end
	return ns.db.interactKeys
end

function Interact.App() return ns.CanKey ~= nil and ns.CanKey() end
-- true, false, or nil when the player has not said.
function Interact.Answer(who)
	local answer = ns.db and answers()[who]
	if type(answer) == "table" then return answer.allow == true end
end
function Interact.Allowed(who) return Interact.App() and Interact.Answer(who) == true end
-- Said No, or closed the question: not again before the next UI load.
function Interact.Refused(who) return Interact.Answer(who) == false or asked[who] == true and Interact.Answer(who) == nil end

function Interact.List()
	local out = {}
	for who, answer in pairs(ns.db and answers() or {}) do if type(answer) == "table" then out[#out + 1] = { who = who, name = answer.name or who, allow = answer.allow == true } end end
	table.sort(out, function(a, b) return a.who < b.who end)
	return out
end

-- The title without colours and pictures, or the folder.
local NAME_MAX = 40
local function nameOf(who)
	local read = C_AddOns and C_AddOns.GetAddOnMetadata
	local ok, title = pcall(read, who, "Title")
	title = ok and type(title) == "string" and title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|[TA].-|[ta]", ""):gsub("|.", ""):gsub("%c", "") or ""
	return title:find("%S") and #title <= NAME_MAX and title or who
end

-- The key ------------------------------------------------------------------------------------------------------------------------
local BIND = [[
	local on = tonumber(self:GetAttribute("state-fight")) ~= 1 and self:GetAttribute("state-open") == "1" and (self:GetAttribute("state-main") == "1" or tonumber(self:GetAttribute("state-button")) == 1)
	self:SetBinding(true, self:GetAttribute("key"), on and "INTERACTTARGET" or "CLICK ForeverGoInteractNothing:LeftButton")
]]

local function open() return ns.Session() and Interact.App() and not asking and not editing and not fighting and not InCombatLockdown() end

local function visible(claim)
	local ok, left, bottom, right, high = pcall(ns.VisibleRect, claim.button)
	if ok then return left, bottom, right, high end
	ns.AddonFault(claim.who, left)
end

-- What a finger may press now: the frame and who it is for.
local function current()
	if not (binder and open()) then return end
	if binder:GetAttribute("state-main") == "1" then return ns.Wheel.main, ns.MainOffer.KeyOwner(), true end
	if top and tonumber(binder:GetAttribute("state-button")) == 1 and visible(top) then return top.button, top.who end
end

-- For the app: owner counts every change of whom or what it is for, renewals while it is there. Its place in 65535ths of the screen, y from the top.
local live, owner, renewals = nil, 0, 0
local bytes = { 0x4B, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }

-- The middle of a larger button; nothing for one a finger can't mean.
local function rectOf(frame, main)
	local left, bottom, right, high = ns.VisibleRect(frame)
	if not left then return end
	if main then
		local cut, k = ns.Wheel.mainInsets or { left = 0, right = 0, top = 0, bottom = 0 }, frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
		left, right, bottom, high = left + cut.left * k, right - cut.right * k, bottom + cut.bottom * k, high - cut.top * k
	end
	local most = ns.Dp(MOST - 1)
	local x, y = math.max(0, right - left - most) / 2, math.max(0, high - bottom - most) / 2
	left, right, bottom, high = left + x, right - x, bottom + y, high - y
	if math.min(right - left, high - bottom) < ns.Dp(LEAST) then return end

	return left, bottom, right, high
end

-- Why a button that is there can't have the key: nobody can see it, or a finger can't mean it.
local function lacks(claim)
	if not visible(claim) then return "hidden" end
	return not rectOf(claim.button) and "size" or nil
end
function Interact.MainSmall() return ns.VisibleRect(ns.Wheel.main) ~= nil and rectOf(ns.Wheel.main, true) == nil end

-- An addon or the player can size them at any time, without an event.
local function resized()
	if InCombatLockdown() then return end

	for who, claim in pairs(claims) do
		if claim.lacks ~= lacks(claim) then
			Interact.Sync()
			break
		end
	end
	ns.MainOffer.Look()
end

local placed = {}
-- Whether what the app reads has to change.
local function look()
	local frame, who, main = current()
	local ok, left, bottom, right, high
	if frame then ok, left, bottom, right, high = pcall(rectOf, frame, main) end
	if not (ok and left) then frame = nil end
	local key = frame and tostring(who) .. (main and " main" or "") .. tostring(frame) or nil
	local changed = key ~= live
	if changed and key then owner = owner % 255 + 1 end
	live = key
	if not key then return changed end
	if not changed and placed[1] == left and placed[2] == bottom and placed[3] == right and placed[4] == high then return false end

	placed[1], placed[2], placed[3], placed[4] = left, bottom, right, high
	local W, H = ns.Screen()
	bytes[3], bytes[4] = owner, renewals
	for i, share in ipairs({ left / W, 1 - high / H, right / W, 1 - bottom / H }) do
		local n = math.floor(math.max(0, math.min(1, share)) * 65535 + 0.5)
		bytes[3 + 2 * i], bytes[4 + 2 * i] = math.floor(n / 256), n % 256
	end
	return true
end
-- For Beacon.lua: 14 bytes, or nil.
function Interact.Bytes() return live and bytes or nil end

local looked, renewed = 0, 0
local function tick(self, dt)
	looked, renewed = looked + dt, renewed + dt
	if looked < LOOK then return end

	looked = 0
	resized()
	local changed = look()
	if live and renewed >= RENEW then
		renewed, renewals = 0, (renewals + 1) % 256
		bytes[4], changed = renewals, true
	end
	if changed then ns.BeaconRefresh() end
end
-- At once: a view that stays a moment too long would send the key.
local function now() if binder and look() then ns.BeaconRefresh() end end

local function start()
	if binder then return end

	CreateFrame("Button", "ForeverGoInteractNothing", UIParent):SetScript("OnClick", function()
		if ns.debugOn then ns.Debug("api", "interact key met the button that does nothing") end
	end)
	binder = CreateFrame("Frame", "ForeverGoInteract", UIParent, "SecureHandlerStateTemplate")
	binder:SetAttribute("key", KEY)
	for _, state in ipairs({ "main", "button", "open", "fight" }) do binder:SetAttribute("_onstate-" .. state, BIND) end
	RegisterStateDriver(binder, "fight", "[combat] 1; 0")
	RegisterStateDriver(binder, "button", "0")
	binder:SetAttribute("state-open", "0")
	ns.Wheel.header:SetFrameRef("key", binder)
	binder:HookScript("OnAttributeChanged", function(_, name) if name:find("^state%-") then now() end end)
	binder:SetScript("OnUpdate", tick)
end

-- Claims of buttons ------------------------------------------------------------------------------------------------------------------
local watched = {}
local function watch(button)
	if watched[button] then return end

	local child = CreateFrame("Frame", nil, button)
	watched[button], child.ignoreInLayout = child, true
	child:SetAllPoints(button)
	for _, script in ipairs({ "OnShow", "OnHide" }) do child:SetScript(script, function() Interact.Sync() end) end
end

local ask
local function sync()
	local any = next(claims) ~= nil or ns.MainOffer.AnyKey()
	if not (any or binder) then return end

	start()
	local best
	for who, claim in pairs(claims) do
		watch(claim.button)
		claim.state0, claim.reason0, claim.lacks = claim.state, claim.reason, lacks(claim)
		if not Interact.Allowed(who) then claim.state, claim.reason = "waiting", "asked"
		elseif claim.lacks then claim.state, claim.reason = "waiting", claim.lacks
		else
			claim.state, claim.reason = "displaced", nil
			if not best or claim.order > best.order then best = claim end
		end
	end
	if best then best.state = "active" end
	if best ~= top or best and best.when ~= best.driven then
		top = best
		if best then best.driven = best.when end
		RegisterStateDriver(binder, "button", best and ("[combat] 0; %s 1; 0"):format(best.when) or "0")
	end
	local want = open() and "1" or "0"
	if binder:GetAttribute("state-open") ~= want then binder:SetAttribute("state-open", want) end
	binder:SetShown(any)
	now()

	local told = {}
	for _, claim in pairs(claims) do
		if claim.state ~= claim.state0 or claim.reason ~= claim.reason0 then
			-- What stands at once is the answer of the call itself.
			if not (claim.quiet and claim.state == "active") then told[#told + 1] = claim end
			claim.quiet = nil
		end
	end
	for _, claim in ipairs(told) do ns.AddonStatus(claim.who, WHAT, claim.state, claim.reason, claim.button) end
	ask()
end
function Interact.Sync() ns.AfterCombat("interact-key", sync) end

function Interact.Set(who, button, when)
	opened = opened + 1
	local claim = claims[who]
	if not claim or claim.button ~= button then claim = { who = who, button = button, order = opened, quiet = true } end
	claims[who], claim.when = claim, when
	if InCombatLockdown() then
		claim.state, claim.reason, claim.quiet = "waiting", "fight", nil
		ns.AddonStatus(who, WHAT, "waiting", "fight", button)
	end
	Interact.Ask(who)
	Interact.Sync()
end

function Interact.Clear(who, reason)
	local claim = claims[who]
	if not claim then return end

	claims[who] = nil
	Interact.Sync()
	if reason then ns.AddonStatus(who, WHAT, "revoked", reason, claim.button) end
end

-- The question -------------------------------------------------------------------------------------------------------------------------
local function settled()
	ns.MainOffer.Sync()
	Interact.Sync()
end

-- From the question and from our Buttons page. A Yes there counts from the addon's next call: a No ended what it had.
function Interact.SetAnswer(who, allow)
	local answer = answers()[who]
	answers()[who] = { allow = allow, name = type(answer) == "table" and answer.name or nameOf(who) }
	ns.Dirty(true)
	if type(answer) ~= "table" then ns.Fire("FWT_INTERACT_ASKED") end
	if not allow then
		Interact.Clear(who, "setting")
		ns.MainOffer.Refuse(who)
	end
	settled()
end

local WIDTH, PAD, TALL, GAP = 320, 16, 44, 8
local function build()
	dialog = CreateFrame("Frame", "ForeverGoInteractQuestion", UIParent)
	dialog:SetFrameStrata("FULLSCREEN_DIALOG")
	dialog:SetToplevel(true)
	dialog:EnableMouse(true)
	dialog:Hide()
	CreateFrame("Frame", nil, dialog, "DialogBorderDarkTemplate"):SetAllPoints()
	dialog.text = dialog:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	dialog.text:SetWidth(WIDTH - 2 * PAD - 40)
	dialog.text:SetPoint("TOP", 0, -PAD)
	local function button(text, point, x, allow)
		local b = CreateFrame("Button", nil, dialog, "UIPanelButtonTemplate")
		b:SetSize(128, TALL)
		b:SetPoint(point, dialog, "BOTTOM", x, PAD)
		b:SetText(text)
		b:SetScript("OnClick", function()
			local who = asking
			dialog.answered = true
			dialog:Hide()
			if who then Interact.SetAnswer(who, allow) end
		end)
		return b
	end
	dialog.yes, dialog.no = button("Allow", "BOTTOMRIGHT", -GAP, true), button("No", "BOTTOMLEFT", GAP, false)
	dialog.close = CreateFrame("Button", nil, dialog, "UIPanelCloseButton")
	dialog.close:SetSize(36, 36)
	dialog.close:SetPoint("TOPRIGHT", -4, -4)
	dialog.close:SetScript("OnClick", function() dialog:Hide() end)
	dialog:EnableKeyboard(true)
	dialog:SetScript("OnKeyDown", function(self, key)
		if InCombatLockdown() then return end

		self:SetPropagateKeyboardInput(key ~= "ESCAPE")
		if key == "ESCAPE" then self:Hide() end
	end)
	-- Closed: nothing is granted and nothing saved. By a fight: asked again after it.
	dialog:SetScript("OnHide", function(self)
		local who, answered = asking, self.answered
		asking, self.answered = nil, nil
		if not who or answered then return end
		if fighting then
			table.insert(waiting, 1, who)
			return
		end

		asked[who] = true
		Interact.Clear(who, "asked")
		ns.MainOffer.Refuse(who, "asked")
		settled()
	end)
end

function ask()
	while not asking and waiting[1] and ns.Session() and Interact.App() and not editing and not fighting and not InCombatLockdown() do
		local who = table.remove(waiting, 1)
		if Interact.Answer(who) == nil and (claims[who] or ns.MainOffer.Keyed(who)) then
			if not dialog then build() end
			asking = who
			dialog.text:SetText(("%s wants its buttons to press Interact."):format(nameOf(who)))
			dialog:SetScale(ns.Dp(1))
			dialog:SetSize(WIDTH, math.ceil(dialog.text:GetStringHeight() or 0) + 3 * PAD + TALL)
			dialog:ClearAllPoints()
			dialog:SetPoint("CENTER", UIParent, "CENTER")
			dialog:Show()
			settled()
		end
	end
end

local listening = false
function Interact.Ask(who)
	if not listening then
		listening = true
		ns.Listen("PLAYER_REGEN_DISABLED", function()
			fighting = true
			if dialog then dialog:Hide() end
			now()
		end)
		ns.Listen("PLAYER_REGEN_ENABLED", function()
			fighting = false
			Interact.Sync()
		end)
		ns.Listen("FWT_EDIT", function(on)
			editing = not not on
			Interact.Sync()
		end)
		ns.Listen("FWT_PICKED", now)
		ns.Listen("FWT_SCREEN", Interact.Sync)
		ns.Listen("FWT_ENABLED", function()
			if ns.Session() then return Interact.Sync() end

			waiting = {}
			if dialog and asking then
				dialog.answered = true
				dialog:Hide()
			end
			local lost = claims
			claims = {}
			Interact.Sync()
			for other, claim in pairs(lost) do ns.AddonStatus(other, WHAT, "revoked", "mode", claim.button) end
		end)
	end
	if Interact.Answer(who) ~= nil then return Interact.Sync() end
	for _, other in ipairs(waiting) do if other == who then return end end
	if asking ~= who then waiting[#waiting + 1] = who end
	Interact.Sync()
end
