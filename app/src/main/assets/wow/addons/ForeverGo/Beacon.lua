local _, ns = ...
if not ns.app then return end
-- What the app has to know, painted on the line at the bottom of the picture (Line.lua) and read back by the app's BeaconReader. 21 bytes,
-- most significant bit first, three bits a pixel: 'G', version 3, four bytes of state (bit n of encode() is bit n % 8 of byte n / 8, bit 25
-- says that the interface is on screen, 26 to 28 are throughNow()), the 11 bytes of payload(), and sums() of all that.
-- The client runs Lua 5.1: no bit operators, so bits are plain arithmetic.
local PAYLOAD, UI, FIRST, CELLS = 25, 11, 2, 56
local MAGIC, VERSION = 0x47, 3
local DOCK_STEPS, HOVER_TICK = 63, 0.03
local ALERT_KIND = {
	CHAT_MSG_WHISPER = 0, CHAT_MSG_BN_WHISPER = 0,
	PARTY_INVITE_REQUEST = 1, TRADE_SHOW = 1,
	READY_CHECK = 2, LFG_PROPOSAL_SHOW = 2,
	RESURRECT_REQUEST = 3, CONFIRM_SUMMON = 3,
}

local show = ns.LineCells(FIRST, CELLS)

local hover, bagsOpen, bookOpen = false, false, false
local arch, portrait, nudge = false, false, false
-- What the client says has the keyboard, as it was at the last refresh.
local keyFocus, typingIn
-- Counts every change of the edit box that has the focus.
ns.focusCount = 0
local addonEdit, alertFlip, alertKind, pressFlip, doubleFlip = false, false, 0, false, false
local sampler

-- Touch only: a controller session only reads Blizzard frames, and not these. Allocation-free fast check for the 30 ms sampler.
local function bagShown()
	if not ns.Session() then return false end
	if ns.AnyBagShown then return ns.AnyBagShown() end
	return #ns.BagsShown() > 0
end

-- Frames of ours the camera turns through (Heal.lua): a drag there is one on the world.
ns.seeThrough = {}
local function hoverNow()
	local focus = (GetMouseFoci() or {})[1] or (GetMouseFocus and GetMouseFocus())
	return focus ~= nil and focus ~= WorldFrame and not ns.seeThrough[focus]
end
ns.OverUI = hoverNow

-- Two places where a camera drag needs another press than usual (GestureReducer.kt): heal mode's arch is open, and the pointer is on the pet
-- portrait. The portrait has no mouse motion, so GetMouseFoci never names it. And one where it only nudges the view (Camera.lua).
local function throughNow()
	local hold = ns.petHold
	return not not (ns.Heal and ns.Heal.IsOpen()), not not (hold and hold:IsVisible() and hold:IsMouseOver()), not not (ns.Camera and ns.Camera.Nudging and ns.Camera.Nudging())
end

local function editOpen()
	local manager = EditModeManagerFrame
	return addonEdit or not not (manager and (manager.editModeActive or (manager.IsShown and manager:IsShown())))
end

-- Only an edit box that really holds keyboard focus counts: ACTIVE_CHAT_EDIT_BOX can stay set after a chat style hides
-- the box, and an EditBox that is merely shown (bag or spellbook search) must not raise the Android keyboard.
local function hasFocus(box)
	local ok, focused = pcall(function() return box and box:HasFocus() end)
	return ok and focused == true
end

local function focused()
	if hasFocus(ACTIVE_CHAT_EDIT_BOX) then return ACTIVE_CHAT_EDIT_BOX end
	local box = GetCurrentKeyBoardFocus()
	if hasFocus(box) then return box end
end

-- Not while the gear's column is up: a box keeps the focus through it (Buttons.lua), but the phone's keyboard would cover it.
local function typing() return focused() ~= nil and not ns.railOpen end

local function gamepadUI() return not not (InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()) end

-- The game lists no gamepad. After a long AFK it can drop the app's virtual pad and never list it again; the app re-plugs it
-- (only once the stick has claimed the pad this run, so a fresh login without a push stays pad-free).
local function noPad()
	local ok, ids = pcall(C_GamePad and C_GamePad.GetAllDeviceIDs)
	return ok and type(ids) == "table" and #ids == 0
end

-- Right edge of the left UI column (docked panel or bags) as 0..63, most significant bit first;
-- 0 when nothing is open. The app treats a finger that lands left of it as a UI drag (spell pickup), never a camera turn.
local function bagRight()
	if not ns.Session() then return 0 end

	local right = 0
	for _, frame in ipairs(ns.BagsShown()) do
		local r = frame:GetRight()
		if r and not (issecretvalue and issecretvalue(r)) then right = math.max(right, r * frame:GetEffectiveScale() / UIParent:GetEffectiveScale()) end
	end
	return right
end

-- Our touch spellbook (Spellbook.lua) counts as a docked window: the app hides the stick under it and treats a finger in it as UI.
local function bookRight() return ns.Book and ns.Book.Right() or 0 end

-- The hub docks like a window while it sits on the left; on the right its right edge would mark the whole screen as UI.
local function hubRight()
	local f = ForeverGoHub
	if not (ns.Hub and ns.Hub.IsOpen() and f) then return 0 end

	local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
	if (f:GetLeft() or 0) * k > ns.Screen() / 2 then return 0 end

	return (f:GetRight() or 0) * k
end

local function dockValue()
	local right = math.max(ns.PanelRight() or 0, bagRight(), bookRight(), hubRight())
	if right <= 0 then return 0 end

	local width = ns.Screen()
	return math.min(DOCK_STEPS, math.floor(right / width * DOCK_STEPS + 0.5))
end

local encodedBits = {}
local function encode()
	local bits, dock = encodedBits, dockValue()
	local function put(bit, on) bits[bit] = on and 1 or 0 end

	put(0, ns.Session())
	put(1, ns.PanelRight() ~= nil or bagsOpen or bookRight() > 0)
	put(2, hover)
	put(3, typing())
	put(4, editOpen())
	put(5, gamepadUI())
	-- Blizzard's terms: the beacon carries UI state only. Combat, health and spell targeting never leave the game, so the
	-- app can't react to combat (this client also hides those values from addons on purpose).
	put(6, false)
	put(7, false)
	-- Bit 8 (once spell targeting, never sent): UI state, the game has no gamepad listed.
	put(8, ns.Session() and noPad())
	put(9, GetCursorInfo() ~= nil)
	for k = 0, 5 do put(10 + k, math.floor(dock / 2 ^ (5 - k)) % 2 == 1) end
	put(16, alertFlip)
	put(17, alertKind >= 2)
	put(18, alertKind % 2 == 1)
	-- UI state, not combat: the main button's icon says "interact" (Context.lua: a soft interact in reach, or a lootable or
	-- interactable target, native's rows 2-5), so the app puts the real Interact key over it.
	local kind = ns.Context and ns.Context.Kind()
	put(19, (not ns.Wheel or ns.Wheel.Shown()) and (kind == "interact" or not ns.Context and select(2, pcall(UnitExists, "softinteract")) == true))
	put(20, ns.Hub and ns.Hub.IsOpen())
	-- Hub edits not in SavedVariables yet (ns.Dirty). The app only logs it: closing the game always saves.
	put(21, ns.IsDirty())
	-- UI state: flips on every touch press of one of our buttons, so the app taps the phone like its own Jump button.
	put(22, pressFlip)
	-- Flips when another addon asks for two taps (API.lua).
	put(23, doubleFlip)
	-- The mode changed since this UI load, or the voice button's Edit Mode saved: the app sends RELOAD (Core ns.reloadWanted).
	put(24, ns.reloadWanted)
	put(26, arch)
	put(27, portrait)
	put(28, nudge)

	return bits
end

-- A movie or a hidden interface takes UIParent off the screen, but not the line: without bit 25 the app reads no state, only payload().
local shown = true
local watching = false

-- The sum of the sums and the sum, two bytes each. Never cut short: in a Fletcher-16 a dark byte and a lit one count the same, and a window
-- over part of the line would pass.
local function sums(bytes)
	local a, b = 0, 0
	for _, x in ipairs(bytes) do
		a = a + x
		b = b + a
	end

	return math.floor(b / 256), b % 256, math.floor(a / 256), a % 256
end

-- Pixel values 0-7 (red * 4 + green * 2 + blue); three bytes are eight pixels.
local function toCells(bytes)
	local out = {}
	for n = 0, #bytes / 3 - 1 do
		local v = bytes[3 * n + 1] * 65536 + bytes[3 * n + 2] * 256 + bytes[3 * n + 3]
		for k = 8, 1, -1 do
			out[8 * n + k] = v % 8
			v = math.floor(v / 8)
		end
	end

	return out
end

-- The pixels of a message, and its bytes.
local function lineCells(bits, up, ui)
	local bytes = { MAGIC, VERSION, 0, 0, 0, up and 2 or 0 }
	for n = 0, PAYLOAD - 1 do
		local at = 3 + math.floor(n / 8)
		bytes[at] = bytes[at] + bits[n] * 2 ^ (n % 8)
	end
	bytes[6] = bytes[6] + (bits[26] or 0) * 4 + (bits[27] or 0) * 8 + (bits[28] or 0) * 16
	for n = 1, UI do bytes[6 + n] = ui[n] or 0 end
	bytes[18], bytes[19], bytes[20], bytes[21] = sums(bytes)

	return toCells(bytes), bytes
end

-- Right of the log, for other addons, two blocks of their own, so the message above is the same with every app: what they ask for (API.lua,
-- ns.Asks: 11 bytes in 40 pixels) and where a finger is Interact (InteractKey.lua: 14 in 48). Each has its bytes, or nothing, and the sums of the
-- message's own four check bytes with them. Painted only for an app that knows the block (Settings.lua `signal`), and there are no pixels
-- before the first time.
local ASKS = { first = 378, cells = 40, size = 11 }
local KEY = { first = 418, cells = 48, size = 14 }

local function knows(block, name, value)
	local signal = ns.app.signal
	return type(signal) == "table" and signal[name] == value and GetPhysicalScreenSize() >= block.first + block.cells
end
function ns.CanAsk() return knows(ASKS, "asks", 1) end
function ns.CanKey() return knows(KEY, "interact", true) end

local function blockCells(data, size, message)
	local all, bytes = { message[18], message[19], message[20], message[21] }, {}
	for n = 1, size do all[4 + n], bytes[n] = data[n], data[n] end
	bytes[size + 1], bytes[size + 2], bytes[size + 3], bytes[size + 4] = sums(all)

	return toCells(bytes)
end

local function paintBlock(block, data, message)
	if not (data or block.show) then return end

	block.show = block.show or ns.LineCells(block.first, block.cells)
	block.show(data and blockCells(data, block.size, message))
end

local function paintBlocks(message)
	paintBlock(ASKS, message and ns.Asks and ns.CanAsk() and ns.Asks(focused()) or nil, message)
	paintBlock(KEY, message and ns.InteractKey and ns.CanKey() and ns.InteractKey.Bytes() or nil, message)
end

-- Shown and not asking "skip?": Escape opens that dialog, and while it is up a tap must reach its buttons.
local function playing(frame, dialog) return frame and frame:IsShown() and not (frame[dialog] and frame[dialog]:IsShown()) end
local function movie() return not not (playing(MovieFrame, "CloseDialog") or playing(CinematicFrame, "closeDialog")) end
local function movieShown() return not not (MovieFrame and MovieFrame:IsShown() or CinematicFrame and CinematicFrame:IsShown()) end

local function u16(v)
	local n = math.floor(math.max(0, math.min(1, v)) * 65535 + 0.5)
	return math.floor(n / 256), n % 256
end

-- Focused edit box as screen fractions, y from the top: left, top, right, bottom. The app pans the game over the keyboard.
local function boxBytes(box, insets)
	local ok, l, b, w, h = pcall(function() return box:GetRect() end)
	if not (ok and l and h) or issecretvalue and issecretvalue(l) then return nil end

	if insets then
		l, b = l + insets.left, b + insets.bottom
		w, h = w - insets.left - insets.right, h - insets.top - insets.bottom
	end
	if w <= 0 or h <= 0 then return end
	local k, scale = box:GetEffectiveScale(), UIParent:GetEffectiveScale()
	local sw, sh = UIParent:GetWidth() * scale, UIParent:GetHeight() * scale
	local out = {}
	for _, v in ipairs({ l * k / sw, 1 - (b + h) * k / sh, (l + w) * k / sw, 1 - b * k / sh }) do
		local hi, lo = u16(v)
		out[#out + 1], out[#out + 2] = hi, lo
	end

	return out
end

-- Taps on the gear column's Quick Options since this UI load, 1 to 255 and round again; 0 is none yet. A count stays on screen until the
-- next tap, so a skipped or torn frame loses none. The app opens its Quick Menu only when it sees the count go up by one.
local menuTaps = 0
-- Haptics.lua's strong one: flips, as the press bit does.
local strongFlip = false

-- The focused field (2) has priority over the wheel's Use hit area (4). 8: portrait mode's upright screen is up, 16: with the chat open.
-- 32: strongFlip. 64 is never used again: released apps send a key of their own for it.
-- Movie is bit 0. Byte 10 is menuTaps. Byte 11 stays 0 and is never used again: Beta 6 turns the phone when it goes up.
local function payload()
	local rect = typing() and boxBytes(focused())
	local flag = rect and 2 or 0
	if not rect and ns.Wheel and ns.Wheel.Shown() then
		rect = boxBytes(ns.Wheel.main, ns.Wheel.mainInsets)
		if rect then flag = 4 end
	end
	local bytes = { (movie() and 1 or 0) + flag + (ns.Upright() and 8 or 0) + (ns.ChatOpen and ns.ChatOpen() and 16 or 0) + (strongFlip and 32 or 0) }
	for n = 1, 8 do bytes[n + 1] = rect and rect[n] or 0 end
	bytes[10], bytes[11] = menuTaps, 0

	return bytes
end

local function paint()
	local cells, bytes
	if ns.Get("touch") and ns.Get("beacon") then cells, bytes = lineCells(encode(), shown, payload()) end
	show(cells)
	paintBlocks(bytes)
end

-- Without a parent, so it runs while a movie hides UIParent, and only then: the Escape dialog can change a movie or cinematic.
local watcher = CreateFrame("Frame")
local watchElapsed = 0
local function watch(_, dt)
	watchElapsed = watchElapsed + dt
	if watchElapsed < HOVER_TICK then return end

	watchElapsed = 0
	watching = movieShown()
	paint()
	if not watching then watcher:SetScript("OnUpdate", nil) end
end

local function refresh()
	hover, keyFocus = ns.Session() and hoverNow() or false, GetCurrentKeyBoardFocus()
	if ns.Session() then arch, portrait, nudge = throughNow() else arch, portrait, nudge = false, false, false end
	local box = focused()
	local moved = box ~= typingIn
	typingIn, ns.focusCount = box, ns.focusCount + (moved and 1 or 0)
	bagsOpen, bookOpen = not not bagShown(), bookRight() > 0
	paint()
	sampler:SetShown(ns.Session())
	watcher:SetScript("OnUpdate", watching and watch or nil)
	if moved then ns.Fire("FWT_FOCUS", typingIn) end
end

local interface = CreateFrame("Frame", nil, UIParent)

-- UIHOVER changes with the mouse, not with an event, and bags are read rather than hooked (an addon OnShow handler on a
-- Blizzard frame taints the handlers after it): sample both while the touch session is live. The same for the edit box with the focus:
-- the chat's is hooked (TouchCore.lua), any other is not.
sampler = CreateFrame("Frame", nil, UIParent)
local elapsed = 0
sampler:SetScript("OnUpdate", function(_, dt)
	elapsed = elapsed + dt
	if elapsed < HOVER_TICK then return end

	elapsed = 0
	local archIs, portraitIs, nudgeIs = throughNow()
	if archIs ~= arch or portraitIs ~= portrait or nudgeIs ~= nudge or hoverNow() ~= hover or GetCurrentKeyBoardFocus() ~= keyFocus or bagShown() ~= bagsOpen or (bookRight() > 0) ~= bookOpen then refresh() end
end)

local function raise(kind)
	alertFlip, alertKind = not alertFlip, kind
	refresh()
end

function ns.BeaconPress()
	pressFlip = not pressFlip
	refresh()
end

function ns.BeaconDouble()
	doubleFlip = not doubleFlip
	refresh()
end

function ns.BeaconStrong()
	strongFlip = not strongFlip
	refresh()
end

function ns.BeaconMenu()
	menuTaps = menuTaps % 255 + 1
	refresh()
end

function ns.BeaconBits()
	local bits = encode()
	local out = {}
	for n = 0, PAYLOAD - 1 do out[n + 1] = bits[n] end

	return table.concat(out)
end

ns.BeaconCells, ns.BeaconPayload, ns.LinePixels = lineCells, payload, toCells
-- ForeverGo_Touch hooks chat, Blizzard's Edit Mode and the hub with this and sets ns.beaconHooked. The core hooks nothing.
ns.BeaconRefresh = refresh

-- Without those hooks (controller mode) typing (bit 3, the Android keyboard on chat) and Blizzard's Edit Mode (bit 4) are polled:
-- reads only, a few times a second.
local POLL_TICK = 0.2
local poller = CreateFrame("Frame")
local polled, typed, edited = 0, nil, false
poller:SetScript("OnUpdate", function(_, dt)
	if ns.beaconHooked then
		poller:SetScript("OnUpdate", nil)
		return
	end

	polled = polled + dt
	if polled < POLL_TICK then return end

	polled = 0
	local nowTyping, nowEdit = focused(), editOpen()
	if nowTyping == typed and nowEdit == edited then return end

	typed, edited = nowTyping, nowEdit
	refresh()
end)

ns.Listen("PLAYER_LOGIN", function()
	shown = interface:IsVisible()
	interface:SetScript("OnShow", function() shown = true refresh() end)
	interface:SetScript("OnHide", function() shown = false refresh() end)
	refresh()
end)
ns.Listen("FWT_ENABLED", refresh)
ns.Listen("FWT_RELOAD", refresh)
ns.Listen("FWT_DOCK_CHANGED", refresh)
ns.Listen("FWT_SETTING", refresh)
ns.Listen("FWT_MENU", refresh)
ns.Listen("FWT_SCREEN", refresh)
ns.Listen("FWT_EDIT", function(on) addonEdit = not not on; refresh() end)
ns.Listen("CURSOR_CHANGED", refresh)
ns.Listen("PLAYER_SOFT_INTERACT_CHANGED", refresh)
ns.Listen("FWT_CONTEXT", refresh)
ns.Listen("INPUT_DEVICE_INTERFACE_TRANSITION", refresh)
ns.Listen("GAME_PAD_CONNECTED", refresh)
ns.Listen("GAME_PAD_DISCONNECTED", refresh)
for event, kind in pairs(ALERT_KIND) do ns.Listen(event, function() raise(kind) end) end
-- Blizzard shows its movie frames on these same events, maybe after us: watch() reads them from the next frame.
for _, event in ipairs({ "PLAY_MOVIE", "CINEMATIC_START", "STOP_MOVIE", "CINEMATIC_STOP" }) do
	ns.Listen(event, function()
		watching, watchElapsed = true, HOVER_TICK
		refresh()
	end)
end
