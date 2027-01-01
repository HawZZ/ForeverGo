local _, ns = ...
if not ns.app then return end
-- ForeverGoAPI: what other addons may ask of ForeverGo. This file has every public function and every check of what comes in; the work
-- is done where our own code does it (Windows.lua, Buttons.lua, Beacon.lua, Haptics.lua, Elements.lua, MainOffer.lua, InteractKey.lua).
--   Wrong arguments: an error at the caller's line, and nothing has changed.
--   Right ones at the wrong moment: false and "mode", "fight", "limit", "setting", "hidden" or "app" (this app can't do it).
--   Another addon's code and frames are only touched in a pcall. When one fails, what its addon holds of the player's controls is given
--   back first, then the error goes to the game's error handler.
-- Until an addon calls something this is one table: no frame, event, timer or error handler. The app only ever hides its controls, shows
-- digits, offers a microphone or takes a finger for one on UI for these. Nothing here presses a key or sends text, but one: a finger on a
-- button the player allowed is the game's own Interact (SetInteractKey, SetMainAction).
local API = { version = 1 }

local WRONG = {}
local function wrong(text, ...) error({ [WRONG] = text:format(...) }) end

local function define(name, fn)
	API[name] = function(...)
		local ok, result, reason = pcall(fn, ...)
		if ok then return result, reason end

		-- Level 2 is the caller's line.
		local text = type(result) == "table" and result[WRONG]
		error(text and ("ForeverGoAPI.%s: %s"):format(name, text) or result, text and 2 or 0)
	end
end

-- Checks ---------------------------------------------------------------------------------------------------------------------
local function secret(v) return issecretvalue and issecretvalue(v) end

-- The folder name, lower case: the client takes it either way, and an error's path has the folder's own.
local function addonKey(addon)
	local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
	if type(addon) ~= "string" or not isLoaded(addon) then wrong("addon must be the folder name of a loaded addon (the ... of its files)") end

	return addon:lower()
end

-- A forbidden frame raises on every method, so it fails here too.
local function widget(value, what, kind)
	local ok, is = pcall(function() return value:IsObjectType(kind) end)
	if not (ok and is) then wrong("%s must be a %s", what, kind) end
end

-- Whether an addon made it, or a frame it is in: the client knows the file. A part of the game's template in an addon's window is the
-- addon's, a search box of the auction house is not. Unknown counts as an addon's, unless the game itself made its global name.
-- Other addons may be called ForeverGo_ and a name too.
local OURS = { ForeverGo = true, ForeverGo_Touch = true, ForeverGo_Controller = true }
local function isTheirs(frame)
	local name = frame:GetName()
	if type(name) == "string" and issecurevariable and _G[name] == frame and issecurevariable(name) then return false end

	local known = false
	while frame and frame ~= UIParent do
		local file = frame.GetSourceLocation and frame:GetSourceLocation()
		local folder = not secret(file) and type(file) == "string" and file:match("AddOns[\\/]([^\\/]+)[\\/]")
		if folder and not folder:find("^Blizzard_") and not OURS[folder] then return true end

		known, frame = known or not not folder, frame:GetParent()
	end
	return not known
end

local function theirs(value, what, kind)
	widget(value, what, kind)
	local ok, yes = pcall(isTheirs, value)
	if value == UIParent or value == WorldFrame or not (ok and yes) then wrong("%s must be an addon's own, not the game's or ForeverGo's", what) end
end

local function fields(value, what, kinds)
	if type(value) ~= "table" then wrong("%s must be a table", what) end
	for key, v in pairs(value) do
		local kind = kinds[key]
		if not kind then wrong("%s has no field %q", what, tostring(key)) end
		if not (" " .. kind .. " "):find(" " .. type(v) .. " ", 1, true) then wrong("%s.%s must be a %s", what, key, (kind:gsub(" ", " or "))) end
	end
end

-- Mode, app and fight --------------------------------------------------------------------------------------------------------
local MODES = { touch = "touch", pad = "controller", desktop = "desktop" }
local function mode() return MODES[ns.SessionKind()] end

-- What needs the app, and its word for it in Settings.lua.
local NEEDS = { HideControls = "controls", AddScrollArea = "areas", numbers = "digits", voice = "voice" }
local function appHas(what)
	if what == "SetInteractKey" then return ns.CanKey() end
	return ns.CanAsk() and ns.app.signal[NEEDS[what]] == true
end

-- PLAYER_REGEN_DISABLED comes before the lockdown: fighting is set by then, once somebody holds something.
local fighting = false
local function inFight() return fighting or InCombatLockdown() end

-- Events ---------------------------------------------------------------------------------------------------------------------
local callbacks = { SCREEN = {}, MODE = {}, TYPING = {}, MAIN = {}, STATUS = {} }
local dropAddon

local function call(who, fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then ns.AddonFault(who, err) end
end

-- The controls first, whatever the error handler does then.
function ns.AddonFault(who, err)
	dropAddon(who)
	local handler = geterrorhandler and geterrorhandler()
	if handler then pcall(handler, err) end
end

local function tell(event, ...)
	-- A copy: a callback may register or leave.
	local list = {}
	for i, entry in ipairs(callbacks[event]) do list[i] = entry end
	for _, entry in ipairs(list) do call(entry.who, entry.fn, ...) end
end

-- Only to the addon it is about. state: "active", "waiting", "displaced", "refused" or "revoked".
function ns.AddonStatus(who, what, state, reason, frame)
	for _, entry in ipairs(callbacks.STATUS) do
		if entry.who == who then return call(who, entry.fn, what, state, reason, frame) end
	end
end

-- Whether the Spellwheel's big button is there to be offered something.
local function mainThere() return ns.MainOffer ~= nil and not not ns.MainOffer.Available() end

local watch = {
	MAIN = function()
		local last = mainThere()
		local function check()
			local on = mainThere()
			if on == last then return end

			last = on
			tell("MAIN", on)
		end
		for _, event in ipairs({ "FWT_GRID", "FWT_SCREEN", "FWT_ENABLED", "FWT_SETTING" }) do ns.Listen(event, check) end
		ns.Listen("FWT_LAYOUT", function(id) if id == "wheel" then check() end end)
	end,
	SCREEN = function() ns.Listen("FWT_SCREEN", function() tell("SCREEN") end) end,
	-- FWT_ENABLED also comes when a master switch changes.
	MODE = function()
		local last = mode()
		ns.Listen("FWT_ENABLED", function()
			if mode() == last then return end

			last = mode()
			tell("MODE", last)
		end)
	end,
	TYPING = function()
		local last = false
		ns.Listen("FWT_FOCUS", function(box)
			local on = box ~= nil
			if on == last then return end

			last = on
			tell("TYPING", on)
		end)
	end,
}

local function checkEvent(event) if not callbacks[event or ""] then wrong('event must be "SCREEN", "MODE", "TYPING", "MAIN" or "STATUS"') end end

define("RegisterCallback", function(addon, event, fn)
	local who = addonKey(addon)
	checkEvent(event)
	if type(fn) ~= "function" then wrong("fn must be a function") end
	if watch[event] then
		watch[event]()
		watch[event] = nil
	end
	local mine
	for _, entry in ipairs(callbacks[event]) do if entry.who == who then mine = entry end end
	if mine then mine.fn = fn else table.insert(callbacks[event], { who = who, fn = fn }) end
	-- How it is now, so nobody has to ask for it.
	if event == "MAIN" then call(who, fn, mainThere()) end
	return true
end)

define("UnregisterCallback", function(addon, event)
	local who = addonKey(addon)
	checkEvent(event)
	for i, entry in ipairs(callbacks[event]) do
		if entry.who == who then
			table.remove(callbacks[event], i)
			break
		end
	end
	return true
end)

-- Facts ----------------------------------------------------------------------------------------------------------------------
define("GetMode", mode)

-- feature: a function's name, "numbers" or "voice". False for one this version does not know.
define("Supports", function(feature)
	if type(feature) ~= "string" then wrong("feature must be a string") end
	if NEEDS[feature] or feature == "SetInteractKey" then return appHas(feature) end

	return type(API[feature]) == "function"
end)

-- portrait: the shape of the screen, whatever turned it.
define("GetScreen", function()
	local width, height = ns.Screen()
	local dock = ns.Session() and ns.Dock and ns.Dock()
	return {
		width = width, height = height, portrait = height > width, dp = ns.Dp(1),
		left = ns.Cutout(), right = ns.Cutout(), top = ns.CutoutTop(),
		area = dock and { left = dock.left, top = dock.top, right = dock.right, bottom = dock.bottom } or nil,
	}
end)

-- What the app is told -------------------------------------------------------------------------------------------------------
-- holds: by frame { who, stick, buttons, on }. areas: by frame { who, order }, order from when it was opened last. windows: the same.
-- boxes: by edit box { box, numbers, voice }.
local holds, areas, windows, boxes = {}, {}, {}, {}
local hides = { stick = false, buttons = false }
-- 'A', flags, renewals, the count of focus changes, two areas of three bytes, and one to spare (AskLine in the app).
local asks = { 0x41, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
local renewals = 0
-- Our own buttons where the app's controls lie too, one or two frames. They come before the areas of other addons, and in a fight as well.
local overlay

-- For Beacon.lua, at each repaint. box has the focus.
local function askBytes(box)
	local wish = box and boxes[box]
	local voice = false
	if wish and wish.voice then
		local ok, hidden = pcall(box.IsPassword, box)
		voice = ok and not hidden
	end
	asks[2] = (hides.stick and 1 or 0) + (hides.buttons and 2 or 0) + (wish and wish.numbers and 4 or 0) + (voice and 8 or 0) + (overlay and 16 or 0)
	asks[3], asks[4] = renewals, ns.focusCount % 256
	if asks[2] == 0 and asks[7] == 0 and asks[10] == 0 then return nil end

	return asks
end

-- The part of it on the screen, in UIParent units from the bottom left: nil when nobody can see it.
local CLEAR = 0.01
local function visibleRect(frame)
	if not frame:IsVisible() or frame:GetEffectiveAlpha() < CLEAR then return end

	local l, b, w, h = frame:GetRect()
	if not l or secret(l) then return end

	local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local W, H = ns.Screen()
	local left, bottom, right, top = math.max(0, l * k), math.max(0, b * k), math.min(W, (l + w) * k), math.min(H, (b + h) * k)
	if left < right and bottom < top then return left, bottom, right, top end
end

-- A window nobody sees must not take the stick.
local MIN_DP = 100
local function seen(frame)
	local left, bottom, right, top = visibleRect(frame)
	return left ~= nil and math.min(right - left, top - bottom) >= ns.Dp(MIN_DP) - 0.5
end
ns.FrameSeen, ns.VisibleRect = seen, visibleRect

local function syncHides()
	local stick, buttons = false, false
	for _, hold in pairs(holds) do
		stick, buttons = stick or hold.on and hold.stick, buttons or hold.on and hold.buttons
	end
	if stick == hides.stick and buttons == hides.buttons then return end

	hides.stick, hides.buttons = stick, buttons
	if ns.Buttons and ns.Buttons.HideKeys then ns.Buttons.HideKeys(stick, buttons) end
	ns.BeaconRefresh()
end

local function endHold(frame, state, reason)
	local hold = holds[frame]
	if not (hold and hold.on) then return end

	hold.on = false
	syncHides()
	ns.AddonStatus(hold.who, "HideControls", state, reason, frame)
end

-- who: one addon's, or nil for all. The controls are back before anybody hears of it.
local function endHolds(who, reason, forGood)
	local list = {}
	for frame, hold in pairs(holds) do
		if not who or hold.who == who then
			if hold.on then list[#list + 1] = frame end
			hold.on = false
			if forGood then holds[frame] = nil end
			list[frame] = hold.who
		end
	end
	syncHides()
	for _, frame in ipairs(list) do ns.AddonStatus(list[frame], "HideControls", "revoked", reason, frame) end
end

function dropAddon(who)
	endHolds(who, "error", true)
	local lost = {}
	for frame, area in pairs(areas) do if area.who == who then lost[#lost + 1] = frame end end
	for _, frame in ipairs(lost) do areas[frame] = nil end
	if ns.QuietWindows then ns.QuietWindows(who, "error") end
	if ns.MainOffer then
		ns.InteractKey.Clear(who, "error")
		ns.MainOffer.Clear(who, "error")
	end
	for _, frame in ipairs(lost) do ns.AddonStatus(who, "AddScrollArea", "revoked", "error", frame) end
end

-- One frame looks after all of it, a few times a second, and only while a hold is on or an area or window is open. It sees an addon's
-- window fade or leave the screen, renews what still holds (the app gives the controls back without that), and measures the areas.
local LOOK, RENEW, STEPS = 0.1, 0.5, 63
local keeper
local looked, renewed, opened = 0, 0, 0

local function edge(v, size, up)
	local n = v / size * STEPS
	return math.max(0, math.min(STEPS, up and math.ceil(n - 0.01) or math.floor(n + 0.01)))
end

-- Left, top, right and bottom, y from the top, 6 bits each, in three bytes from `at` on.
local function putArea(at, left, bottom, right, top)
	local a, b, c = 0, 0, 0
	if left then
		local W, H = ns.Screen()
		local l, t, r, u = edge(left, W), edge(H - top, H), edge(right, W, true), edge(H - bottom, H, true)
		a, b, c = l * 4 + math.floor(t / 16), t % 16 * 16 + math.floor(r / 4), r % 4 * 64 + u
	end
	if asks[at] == a and asks[at + 1] == b and asks[at + 2] == c then return false end

	asks[at], asks[at + 1], asks[at + 2] = a, b, c
	return true
end

-- The two opened last. A window that is docked at the left is on the line already.
local function areaRect(frame, entry)
	if not frame then return end

	local ok, left, bottom, right, top = pcall(visibleRect, frame)
	if ok then return left, bottom, right, top end

	ns.AddonFault(entry.who, left)
end

local function lookAtAreas()
	if overlay then
		local first, second = overlay[1], overlay[2]
		local one = putArea(5, visibleRect(first))
		if not second then return putArea(8) or one end

		return putArea(8, visibleRect(second)) or one
	end

	local first, second
	local usable = ns.Session() and not inFight() and appHas("AddScrollArea")
	local function offer(frame, entry, open)
		if open and not entry.open then
			opened = opened + 1
			entry.order = opened
		end
		entry.open = open
		if not (open and usable) then return end
		if not first or entry.order > first.order then first, second = entry, first elseif not second or entry.order > second.order then second = entry end
	end
	for frame, entry in pairs(windows) do
		local open, docked = false, false
		if ns.WindowOpen then open, docked = ns.WindowOpen(frame) end
		offer(frame, entry, open and not docked)
	end
	for frame, entry in pairs(areas) do
		local ok, open = pcall(frame.IsVisible, frame)
		offer(frame, entry, ok and open)
	end
	local one = putArea(5, areaRect(first and first.frame, first))
	return putArea(8, areaRect(second and second.frame, second)) or one
end

local function look()
	local changed = lookAtAreas()
	renewed = renewed + LOOK
	if renewed >= RENEW - 0.001 then
		renewed = 0
		for frame, hold in pairs(holds) do
			if hold.on then
				local ok, yes = pcall(seen, frame)
				if not ok then ns.AddonFault(hold.who, yes) break end
				if not yes then endHold(frame, "revoked", "hidden") break end
			end
		end
		if hides.stick or hides.buttons or asks[7] > 0 or asks[10] > 0 then renewals, changed = (renewals + 1) % 256, true end
	end
	if changed then ns.BeaconRefresh() end
	keeper:SetShown(hides.stick or hides.buttons or next(areas) ~= nil or next(windows) ~= nil or overlay ~= nil)
end

-- An addon whose code fails can't be trusted to give the controls back. Best effort: the text names the file, and an error tool may not
-- pass errors on. As in Debug.lua ours stays in the chain and passes everything on.
local function watchErrors()
	if not (geterrorhandler and seterrorhandler) then return end

	local before = geterrorhandler()
	seterrorhandler(function(message, ...)
		pcall(function()
			local addon = not secret(message) and tostring(message):match("AddOns[\\/]([^\\/]+)[\\/]")
			if addon then dropAddon(addon:lower()) end
		end)
		if before then return before(message, ...) end
	end)
end

-- Entries of the menu that wait for the end of a fight: a spec, or false to take one away.
local pending = {}

local function keep()
	ns.Asks = askBytes
	if keeper then return keeper:Show() end

	keeper = CreateFrame("Frame", nil, UIParent)
	keeper:SetScript("OnUpdate", function(_, dt)
		looked = looked + dt
		if looked < LOOK then return end

		looked = 0
		look()
	end)
end

-- name: whose it is. No frames: it is gone, unless another one has taken its place.
function ns.SetOverlay(name, first, second)
	if not (ns.CanAsk and ns.CanAsk() and ns.app.signal.over) or not first and (overlay or {}).name ~= name then return end

	overlay = first and { first, second, name = name } or nil
	keep()
	look()
	ns.BeaconRefresh()
end

local started
local function start()
	keep()
	if started then return end

	started = true
	watchErrors()
	ns.Listen("PLAYER_REGEN_DISABLED", function()
		fighting = true
		endHolds(nil, "fight")
		look()
	end)
	ns.Listen("PLAYER_REGEN_ENABLED", function() fighting = false end)
	ns.Listen("FWT_ENABLED", function() if not ns.Session() then endHolds(nil, "mode") end end)
end

-- Move stick and buttons -----------------------------------------------------------------------------------------------------
-- Ours, in the addon's frame: it goes when that goes, also with a parent of it, and the addon's own scripts stay the addon's.
local watchers = {}
local function watchFrame(frame)
	if watchers[frame] then return end

	local child = CreateFrame("Frame", nil, frame)
	watchers[frame], child.ignoreInLayout = child, true
	child:SetAllPoints(frame)
	child:SetScript("OnHide", function() endHold(frame, "revoked", "hidden") end)
	-- A frame later: an addon often places its window right after Show.
	child:SetScript("OnShow", function()
		if not holds[frame] then return end

		C_Timer.After(0, function()
			local hold = holds[frame]
			if not hold or hold.on or not child:IsVisible() then return end

			local ok, yes = pcall(seen, frame)
			if not ok then return ns.AddonFault(hold.who, yes) end

			local reason = not ns.Session() and "mode" or inFight() and "fight" or not yes and "hidden" or nil
			hold.on = not reason
			syncHides()
			keeper:Show()
			ns.AddonStatus(hold.who, "HideControls", reason and "refused" or "active", reason, frame)
		end)
	end)
end

define("HideControls", function(addon, frame, what)
	local who = addonKey(addon)
	theirs(frame, "frame", "Frame")
	fields(what, "what", { stick = "boolean", buttons = "boolean" })
	if not (what.stick or what.buttons) then wrong("what needs stick or buttons") end
	if not ns.Session() then return false, "mode" end
	if not appHas("HideControls") then return false, "app" end
	if inFight() then return false, "fight" end
	if not seen(frame) then return false, "hidden" end

	watchFrame(frame)
	holds[frame] = { who = who, stick = not not what.stick, buttons = not not what.buttons, on = true }
	start()
	syncHides()
	return true
end)

define("ShowControls", function(frame)
	widget(frame, "frame", "Frame")
	holds[frame] = nil
	syncHides()
	return true
end)

-- Windows and lists ----------------------------------------------------------------------------------------------------------
define("RegisterWindow", function(addon, frame, options)
	local who = addonKey(addon)
	theirs(frame, "frame", "Frame")
	options = options or {}
	fields(options, "options", { fit = "string", escape = "boolean" })
	local fit = options.fit or "scale"
	if fit ~= "scale" and fit ~= "own" then wrong('options.fit must be "scale" or "own"') end
	if frame:GetParent() ~= UIParent then wrong("frame must be a child of UIParent") end
	if not frame:IsMouseEnabled() then wrong("the mouse must be enabled on frame, or fingers go through it") end

	local w, h = frame:GetSize()
	if not secret(w) and not (w > 0 and h > 0) then wrong("frame must have a size") end
	if ns.WindowTaken and ns.WindowTaken(frame) then wrong("frame is in UIPanelWindows, so ForeverGo places it already") end
	if not (ns.Session() and ns.AddWindow) then return false, "mode" end
	if not ns.WindowsOn() then return false, "setting" end

	ns.AddWindow(who, frame, { own = fit == "own", escape = options.escape ~= false })
	windows[frame] = windows[frame] or { who = who, frame = frame }
	start()
	return true
end)

define("UnregisterWindow", function(frame)
	widget(frame, "frame", "Frame")
	windows[frame] = nil
	if ns.RemoveWindow then ns.RemoveWindow(frame) end
	return true
end)

define("AddScrollArea", function(addon, frame)
	local who = addonKey(addon)
	theirs(frame, "frame", "Frame")
	if not ns.Session() then return false, "mode" end
	if not appHas("AddScrollArea") then return false, "app" end

	areas[frame] = areas[frame] or { who = who, frame = frame }
	start()
	return true
end)

define("RemoveScrollArea", function(frame)
	widget(frame, "frame", "Frame")
	areas[frame] = nil
	return true
end)

-- Keyboard and voice ---------------------------------------------------------------------------------------------------------
-- The phone keyboard follows the focus by itself. The app lays its microphone over the right end of the box: as high as the box, within
-- MIC_MIN to MIC_MAX dp (WowTouchLayer.kt, boxMicBounds).
local MIC_MIN, MIC_MAX = 32, 44

local function micOn() return ns.Get("mic") ~= false and (mode() ~= "controller" or ns.Get("padVoice") ~= false) and appHas("voice") end

-- right: the addon's own inset, set: the one we put there. Another value than ours is a new one of the addon.
local function reserve(wish, on)
	local box = wish.box
	if not ns.CanTouch(box) then return end

	local left, right, top, bottom = box:GetTextInsets()
	if not (wish.set and math.abs(right - wish.set) < 0.01) then wish.right = right end
	local k = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
	wish.set = on and wish.right + math.max(ns.Dp(MIC_MIN), math.min(ns.Dp(MIC_MAX), box:GetHeight() * k)) / k or nil
	local want = wish.set or wish.right
	if want ~= right then box:SetTextInsets(left, want, top, bottom) end
end

-- What is said for one focus is not for the next, also when that is the same box again.
local function newFocus()
	ns.focusCount = ns.focusCount + 1
	ns.BeaconRefresh()
end

local hooked, listening = {}, false

define("AddEditBox", function(addon, box, options)
	local who = addonKey(addon)
	theirs(box, "editBox", "EditBox")
	options = options or {}
	fields(options, "options", { numbers = "boolean", voice = "boolean" })
	if box == ACTIVE_CHAT_EDIT_BOX then wrong("editBox must not be a chat box") end
	if options.voice and box:IsPassword() then wrong("no voice for a password box") end
	if not (options.numbers and appHas("numbers") or options.voice and appHas("voice")) and (options.numbers or options.voice) then return false, "app" end

	ns.Asks = askBytes
	if not listening then
		listening = true
		-- Its size may have changed since.
		ns.Listen("FWT_FOCUS", function(focus)
			local wish = focus and boxes[focus]
			if wish and wish.voice then call(wish.who, reserve, wish, micOn()) end
		end)
	end
	if options.voice and not hooked[box] then
		hooked[box] = true
		box:HookScript("OnEditFocusLost", function() if boxes[box] then newFocus() end end)
	end
	local wish = boxes[box] or { box = box }
	wish.who, wish.numbers, wish.voice, boxes[box] = who, options.numbers, options.voice, wish
	if wish.voice or wish.set then reserve(wish, wish.voice and micOn()) end
	if box:HasFocus() then newFocus() end
	return true
end)

define("RemoveEditBox", function(box)
	widget(box, "editBox", "EditBox")
	local wish = boxes[box]
	if not wish then return true end

	boxes[box] = nil
	if box:HasFocus() then newFocus() end
	if wish.set then reserve(wish, false) end
	return true
end)

-- Vibration ------------------------------------------------------------------------------------------------------------------
-- The only way for another addon to make the phone vibrate. "double" is two of them, the app sends the second SECOND later.
local KINDS = { tap = "HapticTap", double = "HapticDouble", strong = "HapticStrong" }
local GAP, SPAN, MOST, SECOND = 0.1, 1, 4, 0.09
-- When the last MOST were, the newest last.
local buzzes = {}

local function vibrate(kind)
	if not ns.Session() then return false, "mode" end
	if inFight() then return false, "fight" end

	local now = GetTime()
	while buzzes[1] and now - buzzes[1] >= SPAN do table.remove(buzzes, 1) end
	local last, count = buzzes[#buzzes], kind == "double" and 2 or 1
	if last and now - last < GAP or #buzzes + count > MOST then return false, "limit" end

	for n = 1, count do buzzes[#buzzes + 1] = now + (n - 1) * SECOND end
	ns[KINDS[kind]]()
	return true
end

define("Vibrate", function(addon, kind)
	addonKey(addon)
	if not KINDS[kind or ""] then wrong('kind must be "tap", "double" or "strong"') end

	return vibrate(kind)
end)

-- Menu entry -----------------------------------------------------------------------------------------------------------------
local NAME_MAX, ID_MAX, MOST_ENTRIES = 24, 24, 2

local function idWord(id, what)
	if type(id) ~= "string" or #id > ID_MAX or not id:find("^[%w_]+$") then wrong("%s must be a word of 1 to %d letters, digits or _", what, ID_MAX) end
end

-- By entry: the addon, and after a colon the entry's id if it has one. kinds: how its button works, for good: a secure one keeps the attributes
-- it was given.
local function entryKey(who, id) return id and who .. ":" .. id or who end
local kinds, placed = {}, {}
local menuListening = false

local function setEntry(key, spec)
	placed[key] = spec and spec.who or nil
	ns.Buttons.SetEntry("addon:" .. key, spec)
end

-- Now, or once after the fight: the last call counts.
local function queueEntry(key, spec)
	if not InCombatLockdown() then return setEntry(key, spec) end

	pending[key] = spec
	if spec then ns.AddonStatus(spec.who, "AddMenuEntry", "waiting", "fight") end
	ns.AfterCombat("api-menu:" .. key, function()
		local waiting = pending[key]
		pending[key] = nil
		if waiting == nil then return end

		setEntry(key, waiting)
		if waiting then ns.AddonStatus(waiting.who, "AddMenuEntry", "active") end
	end)
end

-- The addon's entries besides this one, also those that wait for the end of the fight.
local function otherEntries(who, key)
	local count = 0
	for other, owner in pairs(placed) do if owner == who and other ~= key and pending[other] == nil then count = count + 1 end end
	for other, spec in pairs(pending) do if spec and spec.who == who and other ~= key then count = count + 1 end end
	return count
end

define("AddMenuEntry", function(addon, entry)
	local who = addonKey(addon)
	fields(entry, "entry", { id = "string", name = "string", icon = "string number", active = "boolean", dimmed = "boolean", onClick = "function", secure = "function" })
	local id, name, icon, onClick, secure = entry.id, entry.name, entry.icon, entry.onClick, entry.secure
	if id then idWord(id, "entry.id") end
	local _, letters = (name or ""):gsub("[^\128-\191]", "")
	if letters < 1 or letters > NAME_MAX then wrong("entry.name must have 1 to %d characters", NAME_MAX) end
	if not icon then wrong("entry.icon must be a texture path or a file id") end
	if not onClick == not secure then wrong("entry needs onClick or secure, and not both") end

	local key, kind = entryKey(who, id), onClick and "onClick" or "secure"
	if kinds[key] and kinds[key] ~= kind then wrong("this entry was made with %s and stays so", kinds[key]) end
	if not (ns.Session() and ns.Buttons and ns.Buttons.SetEntry) then return false, "mode" end
	if otherEntries(who, key) >= MOST_ENTRIES then return false, "limit" end

	kinds[key] = kind
	if not menuListening then
		menuListening = true
		ns.Listen("FWT_ENABLED", function()
			if ns.Session() then return end

			local lost = pending
			pending = {}
			for _, spec in pairs(lost) do if spec then ns.AddonStatus(spec.who, "AddMenuEntry", "revoked", "mode") end end
		end)
	end
	queueEntry(key, {
		id = "addon:" .. key, who = who, frame = "Addon" .. key, name = name, icon = icon, names = {}, active = entry.active, dimmed = entry.dimmed,
		onClick = onClick and function() call(who, onClick) end,
		make = secure and function(button) call(who, secure, button) end,
	})
	return true
end)

define("RemoveMenuEntry", function(addon, id)
	local who = addonKey(addon)
	if id ~= nil then idWord(id, "id") end
	local key = entryKey(who, id)
	if placed[key] then queueEntry(key, false) else pending[key] = nil end
	return true
end)

-- Buttons on the screen -----------------------------------------------------------------------------------------------------------
local MOST_ELEMENTS = 4
local POINTS = { TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true, BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true }

-- Macro conditions: one or more groups in brackets, nothing else. They go into a rule of the game's, never into code.
local function conditions(text, what)
	local rest = type(text) == "string" and text:gsub("%[[^%[%];%c]*%]", "") or "x"
	if rest:find("%S") or not text:find("%[") then wrong('%s must be macro conditions in brackets, such as "[@target,noexists]"', what) end
end

-- "[combat] hide; show": each part is hide or show, with or without conditions.
local function showRule(text, what)
	for part in (text .. ";"):gmatch("([^;]*);") do
		local groups, value = part:match("^%s*(.-)%s*(%a+)%s*$")
		if value ~= "show" and value ~= "hide" then wrong('%s must be such as "[combat] hide; show"', what) end
		if groups ~= "" then conditions(groups, what) end
	end
end

-- word: "free", "castbar" or "row"; else { point, x, y } in dp.
local function placeOf(value, what, words)
	if type(value) == "string" and words[value] then return value end
	if type(value) ~= "table" or not POINTS[value[1] or ""] or type(value[2]) ~= "number" or type(value[3]) ~= "number" then wrong("%s must be a word it knows or { point, x, y }", what) end

	return { point = value[1], x = value[2], y = value[3] }
end

local function elementId(id) idWord(id, "id") end

local function scaleOf(value, what, default)
	value = value or default
	if not (value >= 0.3 and value <= 3) then wrong("%s must be 0.3 to 3", what) end

	return value
end

define("AddElement", function(addon, id, options)
	local who = addonKey(addon)
	elementId(id)
	fields(options, "options", { name = "string", place = "string table", upright = "string table", visible = "string", minScale = "number", maxScale = "number", turns = "boolean",
		create = "function", layout = "function" })
	local name, create, layout, visible = options.name or "", options.create, options.layout, options.visible or "show"
	local _, letters = name:gsub("[^\128-\191]", "")
	if letters < 1 or letters > NAME_MAX then wrong("options.name must have 1 to %d characters", NAME_MAX) end
	if not (create and layout) then wrong("options needs create and layout") end

	showRule(visible, "options.visible")
	local spec = {
		name = name, create = create, layout = layout, visible = visible, turns = options.turns,
		place = placeOf(options.place or "free", "options.place", { free = true, castbar = true }), upright = placeOf(options.upright or "row", "options.upright", { row = true, castbar = true }),
		minScale = scaleOf(options.minScale, "options.minScale", 0.6), maxScale = scaleOf(options.maxScale, "options.maxScale", 1.4),
	}
	if spec.minScale > spec.maxScale then wrong("options.minScale must not be over maxScale") end
	if not (ns.Session() and ns.AddonElements) then return false, "mode" end

	local has, count = ns.AddonElements.Has(who, id)
	if has then wrong("this addon has an element %q already", id) end
	if count >= MOST_ELEMENTS then return false, "limit" end

	ns.AddonElements.Add(who, id, spec)
	return true
end)

define("RemoveElement", function(addon, id)
	local who = addonKey(addon)
	elementId(id)
	if ns.AddonElements then ns.AddonElements.Remove(who, id) end
	return true
end)

local function element(frame)
	widget(frame, "frame", "Frame")
	if not (ns.AddonElements and ns.AddonElements.Is(frame)) then wrong("frame must be one that create was given") end
end

define("RequestLayout", function(frame)
	element(frame)
	ns.AddonElements.Request(frame)
	return true
end)

define("SetElementShown", function(frame, shown)
	element(frame)
	if type(shown) ~= "boolean" then wrong("shown must be a boolean") end

	ns.AddonElements.Switch(frame, shown)
	return true
end)

-- Our look for a button. Its tap goes through the limit above.
define("SkinButton", function(button)
	theirs(button, "button", "Button")
	if not (ns.Session() and ns.AddonElements) then return false, "mode" end
	if InCombatLockdown() then return false, "fight" end

	return ns.AddonElements.Skin(button, function() vibrate("tap") end)
end)

define("SetButtonActive", function(button, on)
	widget(button, "button", "Button")
	if not (ns.AddonElements and ns.AddonElements.Skinned(button)) then wrong("button must be one that SkinButton had") end

	ns.Slot.Selected(button, on)
	return true
end)

-- The main button and the Interact key ----------------------------------------------------------------------------------------------
local ACTIONS, CAPTION_MAX = { "spell", "item", "macro", "interact", "none" }, 12

local function action(entry, i)
	local what = ("actions[%d]"):format(i)
	fields(entry, what, { when = "string", spell = "string number", item = "string number", macro = "string", interact = "boolean", none = "boolean", icon = "string number", caption = "string" })
	local when, icon, caption, item = entry.when, entry.icon, entry.caption or "", entry.item
	conditions(when, what .. ".when")
	local kind
	for _, name in ipairs(ACTIONS) do
		if entry[name] and entry[name] ~= "" then
			if kind then wrong("%s has %s and %s, but may have only one", what, kind, name) end
			kind = name
		end
	end
	if not kind then wrong("%s needs spell, item, interact, none or macro", what) end
	if not icon then wrong("%s.icon must be a texture path or a file id", what) end

	local _, letters = caption:gsub("[^\128-\191]", "")
	if letters > CAPTION_MAX then wrong("%s.caption must have at most %d characters", what, CAPTION_MAX) end

	return {
		when = when, icon = icon, caption = caption, type = kind == "interact" and "none" or kind, spell = entry.spell, macro = entry.macro,
		item = type(item) == "number" and "item:" .. item or item, key = kind == "interact" and "1" or nil,
	}
end

define("SetMainAction", function(addon, actions)
	local who = addonKey(addon)
	if type(actions) ~= "table" then wrong("actions must be a table") end
	local count = 0
	for _ in pairs(actions) do count = count + 1 end
	if count < 1 or count > 4 or #actions ~= count then wrong("actions must be a list of 1 to 4") end

	local list, key = {}, false
	for i, entry in ipairs(actions) do
		list[i] = action(entry, i)
		key = key or list[i].key ~= nil
	end
	if not (ns.Session() and ns.MainOffer) then return false, "mode" end
	if key and not appHas("SetInteractKey") then return false, "app" end
	if key and ns.InteractKey.Refused(who) then return false, "setting" end

	start()
	ns.MainOffer.Set(who, list)
	return true
end)

define("ClearMainAction", function(addon)
	local who = addonKey(addon)
	if ns.MainOffer then ns.MainOffer.Clear(who) end
	return true
end)

define("SetInteractKey", function(addon, button, when)
	local who = addonKey(addon)
	theirs(button, "button", "Button")
	conditions(when, "when")
	if not (ns.Session() and ns.InteractKey) then return false, "mode" end
	if not appHas("SetInteractKey") then return false, "app" end
	if ns.InteractKey.Refused(who) then return false, "setting" end

	start()
	ns.InteractKey.Set(who, button, when)
	return true
end)

define("ClearInteractKey", function(addon)
	local who = addonKey(addon)
	if ns.InteractKey then ns.InteractKey.Clear(who) end
	return true
end)

ForeverGoAPI = API
