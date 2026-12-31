local ns = ForeverGoUI
if not (ns and ns.app) then return end
-- Buttons of other addons on the screen (ForeverGoAPI.AddElement, whose checks are in API.lua). The frame is ours: placed, sized, shown and
-- faded like our own elements, with a box in Edit Mode. What is in it is the addon's, made in its create() and arranged in its layout(),
-- both out of a fight and in a pcall: a failing one stops nothing else, and its buttons stay as they are.
-- LEAST: dp no button gets under by scaling. LINE: the most a line over the cast bar takes upright, OVER: from the bar's bottom to it.
-- ROWS: extra rows upright, for all addons together.
local WHAT, LEAST, LINE, OVER, ROWS, GAP = "AddElement", 32, 20, 16, 2, 4
local Addons = {}
ns.AddonElements = Addons

-- { who, id, frame, spec, on, removed, made, width and height in dp of the upright layout, lost }, in the order they were added.
local list, byFrame, skins = {}, {}, {}
local editing, entered, listening = false, false, false

local function defId(e) return "addon:" .. e.who .. ":" .. e.id end
local function saved(e)
	local place = ns.char and ns.char.layout[defId(e)]
	return type(place) == "table" and place or nil
end
-- Whether room is kept for it: also while it is hidden, but not once the player has hidden it.
local function counts(e) return e.made and not e.removed and (saved(e) or {}).visible ~= false end

local function childrenOf(e)
	local out = {}
	for _, child in ipairs({ e.frame:GetChildren() }) do if child:IsShown() then out[#out + 1] = child end end
	return out
end

-- Upright ---------------------------------------------------------------------------------------------------------------------------
-- Side by side from the left, in the first row while there is room beside the stances and custom buttons (used), then in rows of their own
-- over `count`. All in dp. Portrait.lua asks for each place, so nothing here is kept.
function ns.AddonRows(room, used, count, pitch)
	local at, row, extra, spots = 0, 0, 0, {}
	for _, e in ipairs(list) do
		if e.spec.upright == "row" and counts(e) and e.width then
			local scale = math.max(math.min(1, room / e.width, (pitch - GAP) / e.height), e.exact or 0)
			local width = e.width * scale
			local wraps = at + width > room - (row == 0 and used or 0) and (extra == 0 or at > 0)
			-- Wider than the screen, higher than a row (it would lie over the next one), or no row left for it.
			if width > room + 0.01 or e.height * scale > pitch + 0.01 or wraps and extra == ROWS then
				spots[e] = false
			else
				if wraps then at, extra, row = 0, extra + 1, count + extra end
				spots[e] = { x = at, row = row, scale = scale }
				at = at + width + GAP
			end
		end
	end
	return spots, extra
end

-- The one line over the cast bar: the first element that wants it, and its height.
local function lineOf()
	for _, e in ipairs(list) do if e.spec.upright == "castbar" and counts(e) then return e end end
end
function ns.AddonLine()
	local e = lineOf()
	return e and e.height and math.min(LINE, e.height) or 0
end

-- nil: there is no room for it.
local function uprightPlace(e)
	local U, want = ns.UPRIGHT_DP, e.spec.upright
	if type(want) == "table" then return { point = want.point, x = want.x, y = want.y, scale = 1 } end
	if want == "castbar" then
		if lineOf() ~= e then return nil end
		return { point = "BOTTOM", x = 0, y = U.cast + ns.UprightExtra() + OVER, scale = math.min(1, LINE / (e.height or LINE)) }
	end

	local spot = e.width and ns.AddonSpots()[e]
	if e.width and not spot then return nil end
	return { point = "BOTTOMLEFT", x = U.latch + (spot and spot.x or 0), y = U.row + (spot and spot.row or 0) * (ns.Buttons.QuickGrid().slot + U.gap), scale = spot and spot.scale or 1 }
end

-- Landscape -------------------------------------------------------------------------------------------------------------------------
-- Until the player moves it: the nearest place to the wheel that covers nothing, looked for once for each size of the screen and
-- each layout, wheel or grid, and again only when the element has grown. Not while the screen changes: the others are not at their places then.
local function searchKey()
	local W, H = ns.Screen()
	return ("%s %s %s"):format(W, H, ns.Grid.On() and "grid" or "wheel")
end
local function search(e, w, h) return ns.EditMode.Free(e.frame, ns.WheelLeft() - w - ns.Dp(2 * GAP), select(2, ns.Screen()) - ns.Grid().B - h, w, h, true) end

local function freePlace(e, w, h)
	local size = searchKey()
	if e.freeFor == size and w <= e.freeW + 0.5 and h <= e.freeH + 0.5 then return end
	if not entered or not ns.ScreenSettled() then return end

	e.freeFor, e.freeW, e.freeH = size, w, h
	local l, t = search(e, w, h)
	e.def.default.point, e.def.default.x, e.def.default.y = "BOTTOMLEFT", ns.Unit(l), ns.Unit(select(2, ns.Screen()) - t - h)
end

-- info.fits of layout: whether that search finds a place for this size, off the character and the loot too. An answer stays until the screen or
-- the layout in use is another one: what comes and goes on the screen, or the player's own place and scale, never changes an element's shape.
local function fits(e, w, h)
	if not (type(w) == "number" and type(h) == "number" and w > 0 and h > 0) then error("ForeverGoAPI.AddElement: fits needs a width and a height", 0) end
	if e.removed or e.spec.place ~= "free" or ns.Upright() then return false end

	local key, size = searchKey(), ("%.1f %.1f"):format(w, h)
	local answers = e.fitsFor == key and e.fits or {}
	if answers[size] ~= nil then return answers[size] end
	if not entered or not ns.ScreenSettled() then return false end

	-- Its first scale, and what makes the player's custom buttons large enough for a finger.
	local scale = math.max(e.spec.minScale, math.min(e.spec.maxScale, 1), LEAST / ns.Buttons.QuickGrid().slot)
	answers[size] = select(3, search(e, w * scale, h * scale))
	e.fitsFor, e.fits = key, answers
	return answers[size]
end

local function widePlace(e, w, h)
	local want, default = e.spec.place, e.def.default
	if want == "free" then return freePlace(e, w, h) end
	if want ~= "castbar" then
		default.point, default.x, default.y = want.point, want.x, want.y
		return
	end

	local W, H = ns.Screen()
	local cast = ns.HudRects().cast
	default.point, default.x, default.y = "BOTTOM", ns.Unit((cast.l + cast.r - W) / 2), ns.Unit(H - cast.t) + GAP
end

-- The addon's layout ----------------------------------------------------------------------------------------------------------------
-- Portrait mode writes the children's places down to bring them back in a fight: one point each, on the frame.
local function check(e)
	local w, h = e.frame:GetSize()
	if not (w > 0 and h > 0) then error("ForeverGoAPI.AddElement: layout must size the frame", 0) end

	for _, child in ipairs(childrenOf(e)) do
		if child:GetNumPoints() ~= 1 or select(2, child:GetPoint(1)) ~= e.frame then error("ForeverGoAPI.AddElement: layout must give each child one point, on the frame", 0) end
	end
end

local function arrange(e, place)
	local upright, square = ns.Upright(), not not place.square
	local ok, err = pcall(function()
		e.spec.layout(e.frame, {
			size = ns.Dp(ns.Buttons.QuickGrid().slot), gap = upright and ns.Dp(ns.UPRIGHT_DP.gap) or ns.Grid().gap, square = square, standing = not upright and e.spec.turns and place.vertical or false,
			portrait = upright, editing = editing, fits = function(w, h) return fits(e, w, h) end,
		})
		check(e)
	end)
	if not ok then return ns.AddonFault(e.who, err) end

	local least = 0
	for _, child in ipairs(childrenOf(e)) do
		local w, h = child:GetSize()
		if skins[child] then
			ns.Slot.Shape(child, square)
			ns.Slot.Size(child, math.min(w, h))
		end
		if child:IsObjectType("Button") then least = math.max(least, LEAST / ns.Unit(math.min(w, h))) end
	end
	-- As it is for upright, where nobody sizes it, and in steps of Edit Mode's.
	e.exact, e.least = least, math.ceil(least * 20 - 0.01) / 20
	e.def.minScale, e.def.maxScale = math.max(e.spec.minScale, e.least), math.max(e.spec.maxScale, e.least)
end

local function tell(e, state, reason)
	if e.state == state then return end

	e.state = state
	ns.AddonStatus(e.who, WHAT, state, reason, e.frame)
end

-- Everything upright whose place depends on an element's size.
local relaying = false
local function relay()
	if relaying or not ns.Upright() then return end

	relaying = true
	for _, def in ipairs(ns.Elements()) do if not def.blizz then ns.Fire("FWT_LAYOUT", def.id) end end
	ns.Fire("FWT_QUICK")
	relaying = false
end

local function fade(e) e.frame:SetAlpha(e.spec.upright == "castbar" and ns.ChatOpen and ns.ChatOpen() and 0 or 1) end

local function apply(e, place)
	if e.removed or not e.made then return RegisterStateDriver(e.frame, "visibility", "hide") end

	arrange(e, place)
	local w, h = e.frame:GetSize()
	local upright = ns.Upright()
	if upright then
		local width, height = ns.Unit(w), ns.Unit(h)
		local changed = e.width ~= width or e.height ~= height
		e.width, e.height = width, height
		if changed then relay() end
		local spot = uprightPlace(e)
		e.lost = spot == nil
		for _, key in ipairs({ "point", "x", "y", "scale" }) do if spot then place[key] = spot[key] end end
	else
		e.lost = false
		place.scale = math.max(e.def.minScale, math.min(e.def.maxScale, place.scale or 1))
		if not saved(e) then
			widePlace(e, w * place.scale, h * place.scale)
			place.point, place.x, place.y = e.def.default.point, e.def.default.x, e.def.default.y
		end
	end
	ns.Buttons.put(e.frame, place)
	fade(e)
	local shown = place.visible ~= false and not e.lost and (e.on or editing)
	RegisterStateDriver(e.frame, "visibility", not shown and "hide" or editing and "show" or "[petbattle][vehicleui][overridebar] hide; " .. e.spec.visible)
	if e.lost then tell(e, "refused", "limit") elseif e.state then tell(e, "active") end
end

-- Making it -------------------------------------------------------------------------------------------------------------------------
local function build(e)
	if e.removed then return end

	e.frame = CreateFrame("Frame", "ForeverGoAddon_" .. e.who .. "_" .. e.id, ns.Secure, "SecureHandlerStateTemplate")
	byFrame[e.frame] = e
	e.frame:SetSize(1, 1)
	-- Under every window of the game.
	e.frame:SetFrameStrata("LOW")
	RegisterStateDriver(e.frame, "visibility", "hide")
	local ok, err = pcall(e.spec.create, e.frame)
	if not ok then
		e.removed = true
		ns.AddonFault(e.who, err)
		return tell(e, "revoked", "error")
	end

	e.made = true
	e.def = {
		id = defId(e), name = e.spec.name, frame = e.frame, shape = true, minScale = e.spec.minScale, maxScale = e.spec.maxScale,
		default = { point = "BOTTOM", x = 0, y = 60, scale = 1, visible = true },
		apply = function(place) apply(e, place) end, option = e.spec.turns and { place = "vertical", label = "Vertical layout" } or nil,
		when = function() return not e.removed and not e.lost end, upright = function() return uprightPlace(e) or { point = "BOTTOM", x = 0, y = 0, scale = 1 } end,
		-- For Portrait.lua's snippet, which can move only protected ones. sizes: with their size.
		inside = function()
			local out = {}
			for _, child in ipairs(childrenOf(e)) do if child:IsProtected() then out[#out + 1] = child end end
			return out
		end, sizes = true,
		-- Its place stays taken while it is hidden.
		keeps = function() return counts(e) end,
	}
	ns.Element(e.def)
	if e.state then tell(e, "active") end
end

local function layoutAll()
	for _, e in ipairs(list) do if e.made and not e.removed then ns.Fire("FWT_LAYOUT", defId(e)) end end
end

local function listen()
	if listening then return end

	listening = true
	entered = not not ns.ScreenSettled()
	for _, event in ipairs({ "FWT_QUICK", "FWT_GRID" }) do ns.Listen(event, function() if not relaying then layoutAll() end end) end
	ns.Listen("PLAYER_ENTERING_WORLD", function()
		entered = true
		layoutAll()
	end)
	ns.Listen("FWT_EDIT", function(on)
		editing = not not on
		layoutAll()
	end)
	ns.Listen("FWT_CHAT", function() for _, e in ipairs(list) do if e.made then fade(e) end end end)
end

function Addons.Has(who, id)
	local has, count = false, 0
	for _, e in ipairs(list) do
		if e.who == who and not e.removed then
			count = count + 1
			has = has or e.id == id
		end
	end
	return has, count
end

function Addons.Is(frame) return byFrame[frame] ~= nil end

function Addons.Add(who, id, spec)
	listen()
	local e = { who = who, id = id, spec = spec, on = true }
	list[#list + 1] = e
	if InCombatLockdown() then tell(e, "waiting", "fight") end
	ns.AfterCombat("addon-build:" .. defId(e) .. #list, function() build(e) end)
end

function Addons.Remove(who, id)
	for _, e in ipairs(list) do
		if e.who == who and e.id == id and not e.removed then
			e.removed = true
			if e.made then
				ns.Fire("FWT_LAYOUT", defId(e))
				ns.AfterCombat("addon-rows", relay)
			end
		end
	end
end

-- Several in one frame are one.
function Addons.Request(frame)
	local e = byFrame[frame]
	if e.asked then return end

	e.asked = true
	C_Timer.After(0, function()
		e.asked = nil
		if e.made and not e.removed then ns.Fire("FWT_LAYOUT", defId(e)) end
	end)
end

function Addons.Switch(frame, on)
	local e = byFrame[frame]
	if e.on == on then return end

	e.on = on
	if e.made and not e.removed then ns.Fire("FWT_LAYOUT", defId(e)) end
end

-- Our look -------------------------------------------------------------------------------------------------------------------------
function Addons.Skinned(button) return skins[button] ~= nil end

-- tap: what a click does for the finger. Its picture and its cooldown.
function Addons.Skin(button, tap)
	local skin = skins[button]
	if not skin then
		local Slot = ns.Slot
		skin = { icon = Slot.Skin(button, nil, tap).icon, cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate") }
		skins[button] = skin
		Slot.Cooldown(button, skin.cooldown, 3, true)
		local function size() Slot.Size(button, math.min(button:GetWidth(), button:GetHeight())) end
		button:HookScript("OnSizeChanged", size)
		size()
	end
	return skin.icon, skin.cooldown
end
