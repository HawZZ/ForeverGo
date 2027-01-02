local ns = ForeverGoUI
if not (ns and ns.app and ns.Slot) then return end
-- Where a finger is a press on one of our buttons, for the app: it then ticks as the finger lands, not when the click has come back over the
-- signal line (Haptics.lua). Only the places, painted when one changes; nothing is said about a press. A place left out is no harm, its button
-- ticks with the click as before. So what is doubtful is left out: under a window, in the gear's column (a finger there may scroll).
--
-- On the line right of the Interact key's block: 'P', version 1, the number of this set of places, page * 16 + pages (from 0), how many are on the
-- page, PER times left, top, right, bottom in 1023rds of the screen (10 bits each), and two sums. Nobody tells us that a page was read, so every
-- page is painted twice and then again and again, slowly. One page alone just stays.
local FIRST, CELLS, PER, HEAD, SUMMED = 466, 224, 15, 5, 80
local LOOK, AGAIN, STEPS, CLEAR, MOST = 0.1, 0.5, 1023, 0.01, 15
local OTHERS = { "GameMenuFrame", "ForeverGoHub", "ForeverGoBook", "ForeverGoConfirm", "ForeverGoInteractQuestion", "ReadyCheckFrame", "LFGDungeonReadyPopup", "GroupLootFrame1", "GroupLootFrame2", "GroupLootFrame3", "GroupLootFrame4" }

local function known()
	local signal = ns.app.signal
	return type(signal) == "table" and signal.places == 1 and ns.LinePixels ~= nil and GetPhysicalScreenSize() >= FIRST + CELLS
end

-- left, bottom, right, top on the screen in UIParent units, where a tap counts: less the hit insets.
local function touch(frame, whole)
	local l, b, w, h = frame:GetRect()
	if not l or ns.Slot.Secret(l, b, w, h) then return end

	local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local left, right, top, bottom = 0, 0, 0, 0
	if not whole then left, right, top, bottom = frame:GetHitRectInsets() end
	return (l + (left or 0)) * k, (b + (bottom or 0)) * k, (l + w - (right or 0)) * k, (b + h - (top or 0)) * k
end

-- The open windows: left, bottom, right, top, one after another.
local covers, covered = {}, 0
local function cover(frame)
	local ok, l, b, r, t = pcall(touch, frame, true)
	if not (ok and l) then return end

	covers[covered + 1], covers[covered + 2], covers[covered + 3], covers[covered + 4] = l, b, r, t
	covered = covered + 4
end

-- Every open window for fn: the game's, other addons', the bags and our own.
function ns.EachCover(fn)
	if ns.EachWindow then ns.EachWindow(fn) end
	for _, frame in ipairs(ns.BagsShown()) do fn(frame) end
	for _, name in ipairs(OTHERS) do
		local frame = _G[name]
		if frame and frame:IsVisible() then fn(frame) end
	end
end

local function lookAtWindows()
	covered = 0
	ns.EachCover(cover)
	-- With what sticks out of a docked one. Upright it is as wide as the screen and ends above the buttons.
	local right = not ns.Upright() and ns.PanelRight()
	if right then
		covers[covered + 1], covers[covered + 2], covers[covered + 3], covers[covered + 4] = 0, 0, right, select(2, ns.Screen())
		covered = covered + 4
	end
end

local function free(l, b, r, t)
	for i = 1, covered, 4 do if l < covers[i + 2] and r > covers[i] and b < covers[i + 3] and t > covers[i + 1] then return false end end
	return true
end

-- Four numbers a place. Returns how many numbers there are, and whether one is another than before.
local places, count = {}, 0
local function look()
	local n, changed = 0, false
	local W, H = ns.Screen()
	local function put(share)
		local v = math.floor(math.max(0, math.min(1, share)) * STEPS + 0.5)
		n = n + 1
		if places[n] ~= v then places[n], changed = v, true end
	end
	local function add(frame)
		if n >= 4 * PER * MOST or not frame:IsVisible() or not frame:IsMouseEnabled() or frame:GetEffectiveAlpha() < CLEAR then return end

		local l, b, r, t = touch(frame)
		if not l or l >= r or b >= t or r <= 0 or t <= 0 or l >= W or b >= H or not free(l, b, r, t) then return end
		put(l / W) put(1 - t / H) put(r / W) put(1 - b / H)
	end
	if known() and ns.Session() and ns.Get("beacon") and not ns.railOpen then
		lookAtWindows()
		local heal = ns.Heal
		-- The open arch lies over everything else and a tap beside a friend only closes it.
		if heal and heal.IsOpen() then
			for _, face in ipairs(heal.faces) do add(face) end
			add(heal.pager)
		else
			for _, button in ipairs(ns.Slot.tapped) do add(button) end
		end
	end
	changed = changed or n ~= count
	count = n
	return changed
end

local bytes, show = {}, nil
-- Any start will do, but the one before a /reload would look like the same places.
local set = math.floor(GetTime() * 10) % 256
local function paint(page, pages)
	for i = 1, SUMMED + 4 do bytes[i] = 0 end
	local from = page * PER * 4
	local here = math.min(PER, (count - from) / 4)
	bytes[1], bytes[2], bytes[3], bytes[4], bytes[5] = 0x50, 1, set, page * 16 + pages, here
	for i = 0, here - 1 do
		local l, t, r, b = places[from + 4 * i + 1], places[from + 4 * i + 2], places[from + 4 * i + 3], places[from + 4 * i + 4]
		local at = HEAD + 5 * i
		bytes[at + 1] = math.floor(l / 4)
		bytes[at + 2] = l % 4 * 64 + math.floor(t / 16)
		bytes[at + 3] = t % 16 * 16 + math.floor(r / 64)
		bytes[at + 4] = r % 64 * 4 + math.floor(b / 256)
		bytes[at + 5] = b % 256
	end
	local a, sum = 0, 0
	for i = 1, SUMMED do
		a = a + bytes[i]
		sum = (sum + a) % 65536
	end
	bytes[SUMMED + 1], bytes[SUMMED + 2], bytes[SUMMED + 3], bytes[SUMMED + 4] = math.floor(sum / 256), sum % 256, math.floor(a / 256), a % 256
	show = show or ns.LineCells(FIRST, CELLS)
	show(ns.LinePixels(bytes))
end

local wait, page, pages, quick, again = 0, 0, 0, 0, 0
-- Without a parent: with the interface hidden every place has to go.
CreateFrame("Frame"):SetScript("OnUpdate", function(_, dt)
	wait, again = wait - dt, again - dt
	if wait <= 0 then
		wait = LOOK
		if look() then
			set, page, pages = (set + 1) % 256, 0, math.ceil(count / 4 / PER)
			quick = pages > 1 and 2 * pages or pages
			if pages == 0 and show then show(nil) end
		end
	end
	if quick == 0 and (pages < 2 or again > 0) then return end

	quick, again = math.max(0, quick - 1), AGAIN
	paint(page, pages)
	page = (page + 1) % pages
end)

local function soon() wait = 0 end
for _, event in ipairs({ "FWT_EDIT", "FWT_MENU", "FWT_PAGE", "FWT_SHEET", "FWT_SCREEN", "FWT_ENABLED", "FWT_GRID" }) do ns.Listen(event, soon) end
if ns.Heal then
	ns.Heal.arch:HookScript("OnShow", soon)
	ns.Heal.arch:HookScript("OnHide", soon)
end
