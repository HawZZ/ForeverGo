local ns = ForeverGoUI
if not (ns and ns.app) then return end
-- Left sheet: the docked panel and its bottom tabs fill the height between the 10 dp insets, width capped at 60% of the screen and
-- floored at FLOOR_SCALE unless that would pass the right edge. It starts right of the app's Shift/Ctrl/Alt keys. That size is the
-- Window scale setting's 100%. Taint-free, the BlizzMove way: Blizzard's panel manager places the frame first, then a read-only poller
-- (its own OnUpdate, a clean execution) moves it with SetScale/SetPoint only. Nothing hooks the panel path: an addon
-- OnShow handler, and on this client even a hooksecurefunc("UpdateUIPanelPositions") post-hook, leaves ShowUIPanel
-- tainted, and CharacterFrame's status bars then throw on secret values. Nothing is written to UIPanelWindows, frame
-- attributes or Blizzard tables, and ShowUIPanel/HideUIPanel/UpdateUIPanelPositions are never called from addon code.
-- One window at a time is left to Blizzard's own left/center pushing (an addon HideUIPanel taints the delegate's slots).
-- Every window's own close button (a panel's, or any shown top-level frame found by the poller) is 1.5x with a 44 dp hit; its
-- stock scale and insets are kept in a weak table here, never on the button. The map and quest log window is one frame: it
-- keeps 5% of the screen height above and below, starts right of the camera cutout and ends at the right margin. Tabs, scroll bars and small chrome buttons only grow their hit rects, out
-- of combat. Original insets live on our entry, never as fields on the Blizzard frame. Grid buttons stay stock: a wider
-- hit there steals the next icon's tap. Panel text uses the frame scale, because SetFont on a shared FontObject would
-- taint every other user of that object.

-- POLL 0: every frame. OnUpdate runs before the frame is drawn, so a window Blizzard showed this frame is docked before it is
-- ever seen in its stock place (at 0.1 s it showed there for several frames, then jumped).
local POPUP_SCALE, CLOSE_SCALE, CLOSE_DP, FLOOR_SCALE, POLL, SCAN, MAP_EDGE = 1.3, 1.5, 44, 0.75, 0, 1.0, 0.05
local SHEET_ALPHA, DIM_ALPHA = 0.25, 0.45
-- A loot list is short: scale it so one row is a touch-sized LOOT_ROW_DP tall instead of filling the sheet. The fallback is the stock row height.
local LOOT_ROW_DP, LOOT_ROW_FALLBACK = 46, 41
-- Of the height: its rows end over the move stick.
local LOOT_END = 0.58
-- It opens by itself in play and is gone in a moment, so it is no window for the app and the HUD: the move stick stays, and so does everything
-- else. A list that would lie under the app's controls there, which take the finger first, gets lower rows, down to LOOT_LEAST_DP each. A longer
-- one opens beside them.
local PASSING = { LootFrame = true }
local LOOT_ROW, LOOT_LEAST_DP, CONTROLS = 46, 36, { "STICK", "MIC", "CHAT" }
-- dp. Keys that start within KEYS_NEAR_DP of a window's left edge are on it; KEYS_GAP_DP is the ring around them the app keeps for
-- itself (TouchSpec.SHIELD_DP). Window scale stops where a frame unit gets smaller than UNIT_DP, so 10 unit text stays 5 dp.
local KEYS_NEAR_DP, KEYS_GAP_DP, UNIT_DP = 44, 6, 0.5
local HIT_INSET, HIT_THIN, HIT_DEPTH, HIT_SMALL = 14, 4, 6, 36
-- GameMenuFrame stays stock: its Log Out/Quit buttons call protected functions, so it is never hooked, scaled or moved.
local SKIP = { CinematicFrame = true, BarberShopFrame = true, PerksProgramFrame = true, EditModeManagerFrame = true, PVPMatchScoreboard = true, PVPMatchResults = true, GameMenuFrame = true, ForeverywhereTouchMenuSheet = true, ForeverywhereTouchGoPage = true }
-- Own-frame names a client may give the talent window. PlayerSpellsFrame hosts Talents as a page (its TalentsFrame child), so it
-- docks like the map only while that page shows.
local MAPS = { WorldMapFrame = true, QuestLogFrame = true, PlayerTalentFrame = true, TalentFrame = true, ClassTalentFrame = true }
local TALENT_HOSTS = { PlayerSpellsFrame = true }
local TALENTS = { PlayerSpellsFrame = true, PlayerTalentFrame = true, TalentFrame = true, ClassTalentFrame = true }
local AREAS = { left = true, doublewide = true, center = true, centerOrLeft = true }
-- The window that moves to the right edge while ns.bagsLeft is set, and off the screen while ns.gearOpen is (Bags.lua).
local BESIDE_BAGS = "ProfessionsFrame"
local CHILDREN = { MailFrame = "OpenMailFrame" }
-- Icon pickers that open beside their window and inherit its scale: the equipment set's and the bank tabs'.
local POPUPS = {
	CharacterFrame = function() return _G.GearManagerPopupFrame end,
	GuildBankFrame = function() return _G.GuildBankPopupFrame end,
	BankFrame = function() return _G.BankPanel and _G.BankPanel.TabSettingsMenu end,
}
local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }

-- Direct children that never count as an attached side panel (none yet).
local SIDE_HIDE = {}

local GROUPS = {}
for group, names in pairs({
	winCharacter = { "CharacterFrame", "InspectFrame", "DressUpFrame" },
	winSpells = { "PlayerSpellsFrame", "ProfessionsBookFrame", "ProfessionsFrame", "ClassTrainerFrame", "MacroFrame", "SpellBookFrame", "PlayerTalentFrame", "TalentFrame", "ClassTalentFrame" },
	winMap = { "WorldMapFrame", "QuestLogFrame" },
	winNpc = {
		"QuestLogPopupDetailFrame", "QuestFrame", "GossipFrame", "ItemTextFrame", "MerchantFrame", "TaxiFrame", "FlightMapFrame", "PetitionFrame",
		"TabardFrame", "GuildRegistrarFrame", "StableFrame", "MailFrame", "OpenMailFrame", "TradeFrame", "LootFrame",
	},
	winBank = { "BankFrame", "GuildBankFrame", "AuctionHouseFrame", "AuctionFrame", "BlackMarketFrame" },
	winSocial = { "FriendsFrame", "RaidParentFrame", "CommunitiesFrame", "GuildFrame", "ChannelFrame" },
	winGroup = { "PVEFrame", "LFGParentFrame", "PVPUIFrame", "PVPFrame" },
	winCollections = { "CollectionsJournal", "EncounterJournal", "AchievementFrame", "CalendarFrame" },
	winMenus = { "SettingsPanel", "AddonList", "HelpFrame", "ChatConfigFrame", "KeyBindingFrame", "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4" },
}) do
	for _, name in ipairs(names) do GROUPS[name] = group end
end

local info, rights, pending, known = {}, {}, {}, {}
-- The keys of info, for loops in which another addon's code can run and add or take back a window: walked from the end.
local names = {}
local closes = setmetatable({}, { __mode = "k" })
local current, dim, loggedIn, refresh, panelDown, tellOther

local function safe(fn, ...)
	local ok, err = pcall(fn, ...)
	if ok then return end

	ns.Print("windows: " .. tostring(err))
	if ns.debugOn then ns.DebugError(err) end
end

-- Geometry can come back secret on the Midnight-style client; a secret number is treated as unknown, never compared.
local function num(v)
	if issecretvalue and issecretvalue(v) then return nil end

	return tonumber(v)
end

local function enabled(name) return ns.On("dockLeft") and ns.On(info[name].group) end

-- Read-only: GetUIPanelWidthUnscaled would run SetFrameAttributes (a write) from our execution on a first read.
local function size(frame)
	local function attr(key)
		local ok, v = pcall(frame.GetAttribute, frame, "UIPanelLayout-" .. key)
		return ok and num(v) or nil
	end
	-- The live height wins over a stale layout height so a footer (Settings/AddOns Okay/Cancel) is never measured away.
	local w, h = attr("width") or num(frame:GetWidth()), math.max(attr("height") or 0, num(frame:GetHeight()) or 0)
	if not (w and h > 0) then return end

	return w + (attr("extraWidth") or 0), h + (attr("extraHeight") or 0)
end

-- The frame Blizzard holds in its leftmost slot; only that one docks, a pushed center panel stays where Blizzard put it.
local function lead()
	if not GetUIPanel then return end

	return GetUIPanel("doublewide") or GetUIPanel("left") or GetUIPanel("center")
end

local function isButton(v) return type(v) == "table" and v.SetScale and v.GetHitRectInsets and v.SetHitRectInsets end

-- The frame's own close button: a parentKey, the "<Name>CloseButton" global, or a direct child named like one.
local function closeButtonOf(frame, name)
	local ok, button = pcall(function() return frame.CloseButton or frame.ClosePanelButton or (name and _G[name .. "CloseButton"]) end)
	if ok and isButton(button) then return button end
	if not frame.GetChildren then return end

	for _, child in ipairs({ frame:GetChildren() }) do
		local ok, childName = pcall(function() return child:GetName() end)
		if ok and type(childName) == "string" and childName:find("CloseButton$") and isButton(child) then return child end
	end
end

-- 1.5x, and the hit rect grown so it spans CLOSE_DP on screen. Out of combat for a protected button.
local function growClose(button, on)
	if not ns.CanTouch(button) then return end

	local saved = closes[button]
	if not on then
		if not saved then return end

		closes[button] = nil
		button:SetScale(saved.scale)
		return button:SetHitRectInsets(unpack(saved.insets))
	end
	if not saved then
		local a, b, c, d = button:GetHitRectInsets()
		saved = { scale = button:GetScale(), insets = { a, b, c, d } }
		closes[button] = saved
	end
	local scale = saved.scale * CLOSE_SCALE
	if math.abs(button:GetScale() - scale) > 0.001 then button:SetScale(scale) end

	local ratio = (button.GetEffectiveScale and button:GetEffectiveScale() or scale) / (UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1)
	local w, h = num(button:GetWidth()), num(button:GetHeight())
	if not (ratio > 0 and w and h) then return end

	local wide, tall = math.max(0, (ns.Dp(CLOSE_DP) / ratio - w) / 2), math.max(0, (ns.Dp(CLOSE_DP) / ratio - h) / 2)
	button:SetHitRectInsets(-wide, -wide, -tall, -tall)
end

local function closeTargets(name, on)
	local button = closeButtonOf(info[name].frame, name)
	if button then growClose(button, on) end
end

-- Short axis only. A tab or bar sits against its neighbour, and a fat inset on that axis steals the next tap.
local function growThin(w, h)
	if w and h and w > h then return -HIT_THIN, -HIT_THIN, -HIT_INSET, -HIT_INSET end

	return -HIT_INSET, -HIT_INSET, -HIT_THIN, -HIT_THIN
end

local function hitInsets(root, button)
	if closes[button] or button == root.CloseButton then return end

	local ok, name, w, h, kind, parent = pcall(function()
		local n = button.GetName and button:GetName() or ""
		local width, height = num(button.GetWidth and button:GetWidth()), num(button.GetHeight and button:GetHeight())
		return n, width, height, button.GetObjectType and button:GetObjectType(), button.GetParent and button:GetParent()
	end)
	if not ok then return end

	if name:find("ScrollUp") or name:find("ScrollDown") then return -HIT_INSET, -HIT_INSET, -HIT_INSET, -HIT_INSET end
	if name:find("Tab%d") or name:find("TabButton") or name:find("ScrollBar") then return growThin(w, h) end
	if kind == "Slider" then return growThin(w, h) end

	local small = w and h and w <= HIT_SMALL and h <= HIT_SMALL and (kind == "Button" or kind == "CheckButton")
	if parent == root and small then return -HIT_INSET, -HIT_INSET, -HIT_INSET, -HIT_INSET end
end

-- 0 is a real inset. A secret or failed read is skipped, and the saved row stays on our entry.
local function stockInsets(entry, button)
	local saved = entry.hits and entry.hits[button]
	if saved then return saved end

	local ok, a, b, c, d = pcall(button.GetHitRectInsets, button)
	a, b, c, d = num(a), num(b), num(c), num(d)
	if not (ok and a ~= nil and b ~= nil and c ~= nil and d ~= nil) then return end

	entry.hits = entry.hits or {}
	saved = { a, b, c, d }
	entry.hits[button] = saved
	return saved
end

local function applyHit(entry, root, button)
	if not (button and button.SetHitRectInsets and button.GetHitRectInsets) then return end

	local l, r, t, b = hitInsets(root, button)
	if l == nil or not stockInsets(entry, button) then return end

	safe(button.SetHitRectInsets, button, l, r, t, b)
end

local function expandHits(entry)
	local root = entry.frame
	-- ponytail: walk stops after HIT_DEPTH. Deeper chrome keeps its stock hit rect; raise the cap if a real bar sits lower.
	local function walk(frame, depth)
		if depth >= HIT_DEPTH or not frame then return end

		local ok, children = pcall(function() return { frame:GetChildren() } end)
		if not ok then return end

		for _, child in ipairs(children) do
			local named = pcall(function() return child:GetName() end)
			if named then
				safe(applyHit, entry, root, child)
				walk(child, depth + 1)
			end
		end
	end
	walk(root, 0)
end

local function revertHits(entry)
	local hits = entry.hits
	if not hits then return end

	for button, saved in pairs(hits) do
		-- A rebuilt button is a different object; drop the stale one instead of erroring on it.
		if not (button.SetHitRectInsets and pcall(button.SetHitRectInsets, button, unpack(saved))) then hits[button] = nil end
	end
end

-- SetHitRectInsets is a frame mutation, so it waits out of combat. Nothing is written on the Blizzard frame.
local function syncHits(name)
	-- An addon we don't know: its small buttons may stand side by side.
	if info[name].addon then return end

	ns.AfterCombat("winhit:" .. name, function()
		local entry = info[name]
		if not (entry and entry.kind == "panel") then return end
		if entry.applied then expandHits(entry) else revertHits(entry) end
	end)
end

local function setChildScale(name, scale)
	local child = CHILDREN[name] and _G[CHILDREN[name]]
	if child and ns.CanTouch(child) and math.abs(child:GetScale() - scale) > 0.001 then child:SetScale(scale) end
end

-- Back to the stock scale; the anchor offsets are rescaled so the frame stays where Blizzard (or we) last put it.
local function restore(name)
	local entry = info[name]
	if not entry.applied then return end

	local frame, orig = entry.frame, entry.orig
	local old = frame:GetScale()
	local point, rel, relPoint, x, y = frame:GetPoint(1)
	entry.applied, rights[name] = nil, nil
	if entry.own then return closeTargets(name, false) end

	frame:SetScale(orig.scale)
	setChildScale(name, orig.scale)
	if entry.kind == "panel" then
		closeTargets(name, false)
		syncHits(name)
	end
	x, y = num(x), num(y)
	if not (point and x and y) then return end

	frame:ClearAllPoints()
	frame:SetPoint(point, rel, relPoint, x * old / orig.scale, y * old / orig.scale)
end

-- Width in frame units of the frame plus its visible direct children that stick out on the right (the map's "Place Story" panel).
local function unionWidth(name, w)
	local entry = info[name]
	local frame = entry.frame
	if not (ns.On("winSideFit") and frame.GetChildren) then return w end

	local left, union = num(frame:GetLeft()), w
	for _, child in ipairs({ frame:GetChildren() }) do
		local ok, right = pcall(function()
			return child.GetRight and child:IsShown() and not SIDE_HIDE[child:GetName() or ""] and num(child:GetRight())
		end)
		if ok and left and right then union = math.max(union, right - left) end
	end

	return union
end

-- Height in frame units down to the lowest shown button that hangs below the frame (bottom tabs). Buttons only: the quest and gossip
-- pages are empty holders taller than their window.
local function unionHeight(name, h)
	local frame = info[name].frame
	if not (frame.GetChildren and frame.GetTop) then return h end

	local top, union = num(frame:GetTop()), h
	for _, child in ipairs({ frame:GetChildren() }) do
		local ok, bottom = pcall(function()
			local kind = child:GetObjectType()
			return (kind == "Button" or kind == "CheckButton") and child:IsShown() and num(child:GetBottom()) * num(child:GetScale())
		end)
		if ok and top and bottom then union = math.max(union, top - bottom) end
	end

	return union
end

-- Width in frame units from the window's left edge to the right edge of its open POPUPS frame; nil while that is closed.
local function popupWidth(name)
	local popup = POPUPS[name] and POPUPS[name]()
	if not (popup and popup:IsVisible()) then return nil end

	local left, right = num(info[name].frame:GetLeft()), num(popup:GetRight())
	return left and right and right - left
end

-- Width in frame units from the mailbox's left edge to the right edge of its open letter; nil while no letter is open. The letter
-- is a frame of its own on UIParent, so unionWidth never sees it. WoW Forever and retail anchor it to the mailbox (x = 46),
-- Blizzard's Classic file to InboxFrame, which is wider but starts at the same left edge. Adds up widths, not screen edges: the
-- letter only gets the mailbox's scale after this.
local function letterWidth(name)
	local letter = CHILDREN[name] and _G[CHILDREN[name]]
	if not (letter and letter:IsShown()) then return nil end

	local _, rel, _, x = letter:GetPoint(1)
	if not rel or (rel ~= info[name].frame and rel ~= _G.InboxFrame) then return nil end

	local base, gap, width = num(rel:GetWidth()), num(x), num(letter:GetWidth())
	return base and gap and width and base + gap + width
end

-- Where a window starts: clear of the camera cutout, and of the app's Shift/Ctrl/Alt keys on that edge (they stay up over a window).
local function leftInset()
	local left = ns.Cutout() + ns.Dp(10)
	local keys = ns.Buttons and ns.Buttons.latchEdges
	local from, to = nil, nil
	if keys then from, to = keys() end
	if not from or from > left + ns.Dp(KEYS_NEAR_DP) then return left end

	return math.max(left, to + ns.Dp(KEYS_GAP_DP))
end

ns.LeftInset = leftInset

-- Phone grid, UIParent units. T and B are the 10 dp sheet insets.
local function sheetInsets()
	return leftInset(), ns.Dp(10) + ns.CutoutTop(), ns.SheetBottom()
end

-- The player's share (Window scale) of fit, the largest scale that fits; never above it, whatever was saved. Also the share that came
-- out, which UNIT_DP can keep above the setting.
local function shareOf(fit)
	local share = math.max(ns.WINDOW_SCALE_MIN, tonumber(ns.Get("windowScale")) or 1)

	local s = math.min(fit, math.max(fit * share, ns.Dp(UNIT_DP)))
	return s, s / fit
end

-- Right edge talents must stay left of: the minimap and the wheel (on the grid the default one), whichever is further left, minus 8 dp.
local function talentLimit(W)
	local limit = W - ns.Grid().R
	-- Upright the minimap and the wheel are above and below it: it would end up a third of the screen wide.
	if ns.Upright() then return limit end

	local wheel = ns.Wheel
	local reach = wheel and wheel.Reach and wheel.GEO and wheel.Reach(wheel.GEO)
	if ns.GridSpot and ns.GridSpot("wheel") then reach = ns.WHEEL_REACH_DP end
	if reach then limit = math.min(limit, W - ns.Dp(reach)) end

	local ok, minimapLeft = pcall(function() return num(MinimapCluster:GetLeft()) end)
	if ok and minimapLeft then limit = math.min(limit, minimapLeft) end

	return limit - ns.Dp(8)
end

-- Map and quest log: 5% of the height above and below, from the left inset to the right margin; narrower than that is centred.
local function dockMap(name, w, h)
	local entry = info[name]
	local frame = entry.frame
	local W, H = ns.Screen()
	local left = leftInset()
	local talent = TALENTS[name]
	local space = (talent and talentLimit(W) or W - ns.Grid().R) - left
	local union = unionWidth(name, w)
	local s, share = shareOf(math.min(H * (1 - 2 * MAP_EDGE) / h, space / union))
	entry.share = share
	local x = talent and left or left + math.max(0, (space - union * s) / 2)

	if math.abs(frame:GetScale() - s) > 0.001 then frame:SetScale(s) end
	setChildScale(name, s)
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x / s, -H * MAP_EDGE / s)
	entry.applied, rights[name] = true, x + union * s
	closeTargets(name, ns.On("bigClose"))
	syncHits(name)
end

local function isMap(name)
	if MAPS[name] then return true end
	if not TALENT_HOSTS[name] then return false end

	local ok, shown = pcall(function()
		local talents = info[name].frame.TalentsFrame
		return talents and talents:IsShown()
	end)
	return ok and not not shown
end

-- Where the loot window opens when it is docked: a part of the screen that a first place keeps clear of (EditMode.lua).
function ns.LootRect()
	local entry = info.LootFrame
	local w = entry and ns.WindowsOn() and size(entry.frame)
	if not w then return end

	local _, H = ns.Screen()
	local left, top = sheetInsets()
	return left, top, left + w * ns.Dp(LOOT_ROW_DP) / (_G.LootButton1 and num(_G.LootButton1:GetHeight()) or LOOT_ROW_FALLBACK), H * LOOT_END
end

-- Each control of the app's that a w x h box would lie under.
local function covered(l, t, w, h)
	local out = {}
	for _, id in ipairs(CONTROLS) do
		local frame = _G["ForeverywhereTouchKey" .. id]
		local zl, zt, zr, zb
		if frame and frame:IsShown() then zl, zt, zr, zb = ns.Rect("key:" .. id) end
		if zl and zl < l + w and zr > l and zt < t + h and zb > t then out[#out + 1] = { zl, zt, zr, zb } end
	end

	return out
end

-- Where the player put the loot window in our Edit Mode, nil without a move. On the screen and clear of the app's controls, as near to that place
-- as it can be.
function ns.LootAt(w, h)
	local place = ns.char and ns.char.layout and ns.char.layout["blz:loot"]
	if type(place) ~= "table" or not place.point then return end

	local W, H = ns.Screen()
	local EM, gap = ns.EditMode, ns.Dp(KEYS_GAP_DP)
	local l, t = EM.RectOf(place.point, ns.Dp(place.x or 0), ns.Dp(place.y or 0), w, h, W, H)
	l, t = EM.Clamp(l, t, w, h, W, H)
	local zones = covered(l, t, w, h)
	if #zones == 0 then return l, t end

	local best, x, y = math.huge, l, t
	local function try(tl, tt)
		local far = math.abs(tl - l) + math.abs(tt - t)
		if far < best and tl >= 0 and tt >= 0 and tl + w <= W and tt + h <= H and #covered(tl, tt, w, h) == 0 then best, x, y = far, tl, tt end
	end
	-- Beside or over one of them, also where another one is in the way of that.
	local xs, ys = { l }, { t }
	for _, id in ipairs(CONTROLS) do
		local zl, zt, zr, zb = ns.Rect("key:" .. id)
		if zl then
			for _, at in ipairs({ zl - gap - w, zr + gap }) do xs[#xs + 1] = at end
			for _, at in ipairs({ zt - gap - h, zb + gap }) do ys[#ys + 1] = at end
		end
	end
	for _, tl in ipairs(xs) do for _, tt in ipairs(ys) do try(tl, tt) end end
	return x, y
end

-- Left edge, top and scale of a w x h loot list: the player's place, or else the dock, clear of the app's controls.
local function lootPlace(left, top, w, h, s)
	local W, H = ns.Screen()
	local place = ns.char and ns.char.layout and ns.char.layout["blz:loot"]
	local own = type(place) == "table" and type(place.scale) == "number" and place.scale > 0 and math.min(s * place.scale, W / w, H / h) or s
	local x, y = ns.LootAt(w * own, h * own)
	if x then return x, y, own end

	s = own
	if ns.Upright() then return left, top, s end

	local low, beside = H, left
	for _, zone in ipairs(covered(left, top, w * s, h * s)) do low, beside = math.min(low, zone[2]), math.max(beside, zone[3] + ns.Dp(KEYS_GAP_DP)) end
	if beside == left then return left, top, s end

	local fit = math.min(s, (low - ns.Dp(KEYS_GAP_DP) - top) / h)
	if fit >= ns.Dp(LOOT_LEAST_DP) / LOOT_ROW then return left, top, fit end
	return math.max(left, math.min(beside, W - w * s)), top, s
end

local function dockPanel(name)
	local entry = info[name]
	local frame = entry.frame
	local w, h = size(frame)
	if not (w and h and w > 0 and h > 0) then return end
	if isMap(name) then return dockMap(name, w, h) end

	local W, H = ns.Screen()
	local left, top, bottom = sheetInsets()
	local union = unionWidth(name, w)
	-- Height fills the sheet. The union (a side panel included) stays within 60% of the width (upright all of it), never under the floor.
	local s = math.max(FLOOR_SCALE, math.min((H - top - bottom) / unionHeight(name, h), (ns.Upright() and 1 or 0.6) * W / union))
	-- The window, its open letter and its open popup have to end on the screen, even if that takes them under the floor.
	s = math.min(s, (W - left) / math.max(union, letterWidth(name) or 0, popupWidth(name) or 0))
	-- Same top-left dock. Its rows are sized for a finger, so Window scale leaves it alone.
	if name == "LootFrame" then
		s = math.min(s, ns.Dp(LOOT_ROW_DP) / (_G.LootButton1 and num(_G.LootButton1:GetHeight()) or LOOT_ROW_FALLBACK))
		left, top, s = lootPlace(left, top, w, h, s)
	else
		s, entry.share = shareOf(s)
	end

	if math.abs(frame:GetScale() - s) > 0.001 then frame:SetScale(s) end
	setChildScale(name, s)
	frame:ClearAllPoints()
	local beside = name == BESIDE_BAGS and ns.bagsLeft
	-- Off the screen, not hidden: hiding it closes the trade skill, and its enchant may still wait for an item.
	local away = name == BESIDE_BAGS and ns.gearOpen
	local x = away and W or beside and math.max(left, W - ns.Grid().R - union * s) or left
	frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x / s, -top / s)
	entry.applied, rights[name] = true, not away and x + union * s or nil
	closeTargets(name, ns.On("bigClose"))
	syncHits(name)
	if not beside or ns.panelLeft == x then return end

	ns.panelLeft = x
	ns.Fire("FWT_DOCK_CHANGED")
end

-- A window that its addon places by itself: only where it is counts. At the right, the game's hover tells the app, as with the hub.
local function readOwn(name)
	local entry = info[name]
	local frame = entry.frame
	local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	local left, right = num(frame:GetLeft()), num(frame:GetRight())
	entry.applied, rights[name] = true, left and right and left * k < ns.Screen() / 2 and right * k or nil
	closeTargets(name, ns.On("bigClose"))
end

local function note(name, what)
	if not ns.debugOn then return end

	-- A window is fitted again at many events; only a different result is worth a line.
	local entry = info[name]
	local line = ("%s %s: %s"):format(name, what, ns.DebugBox(entry.frame))
	if line ~= entry.noted then ns.Debug("window", line) end
	entry.noted = line
end

-- force: the frame Blizzard is placing right now (UpdateUIPanelPositions runs before its Show).
local function apply(name, force)
	local entry = info[name]
	local frame = entry.frame
	local on = enabled(name)
	if on and entry.kind == "panel" and not (force or frame:IsShown()) then return end
	if not ns.CanTouch(frame) then return ns.AfterCombat("win:" .. name, function()
		if info[name] ~= entry then return end

		apply(name)
		refresh()
		if entry.addon and entry.state then tellOther(entry, "active") end
	end) end
	if not on then
		if entry.applied then note(name, "back to the game's place") end
		if entry.applied and entry.addon then tellOther(entry, "revoked", ns.Session() and "setting" or "mode") end
		return restore(name)
	end
	if entry.own then readOwn(name) end
	if entry.addon then
		if not entry.own then dockPanel(name) end
		if entry.quiet or entry.unseen then rights[name] = nil end
		if not entry.unseen ~= not entry.hiddenTold then
			entry.hiddenTold = entry.unseen
			if not entry.quiet then tellOther(entry, entry.unseen and "revoked" or "active", entry.unseen and "hidden" or nil) end
		end
		return
	end
	if frame.IsMaximized and frame:IsMaximized() then return end

	if entry.kind == "panel" then
		local first = lead()
		local forGear = ns.gearOpen and name == "CharacterFrame"
		if first and first ~= frame and not forGear and not (PASSING[name] and ns.LootAt(1, 1)) and UIPanelWindows and UIPanelWindows[name] then
			note(name, "left alone, another window leads")
			return restore(name)
		end
		dockPanel(name)
		note(name, (isMap(name) and "docked as a map" or "docked") .. (entry.share and (", size %.0f%%"):format(entry.share * 100) or ""))
	else
		entry.applied = true
		if math.abs(frame:GetScale() - POPUP_SCALE) > 0.001 then frame:SetScale(POPUP_SCALE) end
		if name == "StaticPopup1" then
			-- Middle of the screen; later popups chain to the first one in Blizzard's own layout.
			frame:ClearAllPoints()
			frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
		end
	end
end

-- For Hud.lua, which places the loot window while it is not docked. True when it is docked: then this is its one place, shown or not (Edit Mode's
-- box for it is where it opens).
function ns.DockLoot()
	local entry = info.LootFrame
	if not (entry and enabled("LootFrame")) then return false end

	if entry.frame:IsShown() then apply("LootFrame") else dockPanel("LootFrame") end
	return true
end

-- The lowest edge of the open windows, down from the top of the screen in UIParent units, or nil. Bags.lua puts the bags under it upright.
function ns.PanelBottom()
	local _, H = ns.Screen()
	local down
	for name in pairs(rights) do
		local frame = info[name].frame
		local bottom = frame:IsShown() and num(frame:GetBottom())
		if bottom then down = math.max(down or 0, H - bottom * frame:GetScale()) end
	end

	return down
end

local function bagsShown() return #ns.BagsShown() > 0 end

-- Spellbook only: the wheel stays solid so a spell can be dragged onto it. Other spell frames still fade the HUD.
local SPELLBOOKS = { "PlayerSpellsFrame", "SpellBookFrame" }
local sheetOpen = false

local function spellbookOpen()
	for i = 1, #SPELLBOOKS do
		local frame = _G[SPELLBOOKS[i]]
		if frame and frame.IsShown and frame:IsShown() then return true end
	end
end

local function fadeHud(open)
	local list = ns.Elements and ns.Elements()
	if not list then return end

	local book = spellbookOpen()
	for i = 1, #list do
		local def = list[i]
		local frame = def.frame
		if frame and frame.SetAlpha and not def.blizz then
			local keep = def.id == "wheel" and book
			frame:SetAlpha((open and not keep) and SHEET_ALPHA or 1)
		end
	end
	if ns.GridFade then ns.GridFade(open and SHEET_ALPHA or 1, book) end
end

local function syncSheet(open)
	open = not not open
	fadeHud(open)
	if open == sheetOpen then return end

	sheetOpen = open
	if ns.Fire then ns.Fire("FWT_SHEET", open) end
end

-- The highest strata an open window of the game's is in, or nil when none is open. Read by ours (ns.Layer), to cover them.
function ns.WindowStrata()
	local best = 0
	local function add(frame)
		if not (frame and frame:IsShown()) then return end

		local strata = frame:GetFrameStrata()
		for i = best + 1, #STRATA do if STRATA[i] == strata then best = i end end
	end
	for _, window in pairs(info) do if window.kind == "panel" and not window.addon then add(window.frame) end end

	return STRATA[best]
end

-- Every window that is open now, and those the scan below found by their close button, for fn. Read by PressPlaces.lua.
function ns.EachWindow(fn)
	for _, window in pairs(info) do if window.state then fn(window.frame) end end
	for button in pairs(closes) do if button:IsVisible() then fn(button:GetParent()) end end
end

-- Our frame only. Mouse stays off so a tap passes through the dim to the world.
local function updateDim(panelRight)
	local open = panelRight or (ns.On("bags") and bagsShown())
	local show = ns.On("dim") and open
	if not show then return dim and dim:Hide() end

	if not dim then
		dim = CreateFrame("Frame", nil, UIParent)
		dim:SetAllPoints(UIParent)
		dim.texture = dim:CreateTexture(nil, "BACKGROUND")
		dim.texture:SetAllPoints()
		dim.texture:SetTexture("Interface\\Buttons\\WHITE8X8")
	end
	dim:EnableMouse(false)
	local frame = current and info[current].frame or _G.ContainerFrameCombinedBags
	local strata = frame and frame:GetFrameStrata() or "MEDIUM"
	for i, name in ipairs(STRATA) do
		if name == strata then strata = STRATA[math.max(i - 1, 1)] break end
	end
	dim:SetFrameStrata(strata)
	dim.texture:SetVertexColor(0, 0, 0, DIM_ALPHA)
	dim:Show()
end

function refresh()
	local right
	for name, r in pairs(rights) do
		if not PASSING[name] and info[name].frame:IsShown() and (not right or r > right) then right = r end
	end
	if current and (PASSING[current] or not (info[current].frame:IsShown() and rights[current])) then current = nil end
	if not current then
		for name in pairs(rights) do
			if not PASSING[name] and info[name].frame:IsShown() then current = name break end
		end
	end
	ns.SetPanelRight(right)
	-- Upright most windows end at the same right edge, so that alone does not tell the bags to move.
	local down = ns.Upright() and ns.PanelBottom() or nil
	if down ~= panelDown then
		panelDown = down
		if ns.LayoutBags then ns.LayoutBags() end
	end
	updateDim(right)
	syncSheet(right or (ns.On("bags") and bagsShown()))
end

-- Any shown top-level frame with a close button, not only the registered panels (Group Finder, dialogs, third-party windows).
-- A frame without one is looked at again after MISS_TICKS scans.
local MISS_TICKS = 6
local misses, scans = setmetatable({}, { __mode = "k" }), 0

local function scanCloses()
	if not ns.On("bigClose") then return end

	scans = scans + 1
	for _, frame in ipairs({ UIParent:GetChildren() }) do
		-- Forbidden frames (Blizzard-only, e.g. the store) raise on any method call from addon code; IsForbidden is the one safe check.
		local open = not (frame.IsForbidden and frame:IsForbidden())
		local name = open and frame.GetName and frame:GetName()
		local skip = not open or known[frame] or (name and (SKIP[name] or name:find("^Foreverywhere"))) or (misses[frame] and scans - misses[frame] < MISS_TICKS)
		if not skip and frame.IsShown and frame:IsShown() then
			local button = closeButtonOf(frame, name)
			if not button then misses[frame] = scans elseif not closes[button] then safe(growClose, button, true) end
		end
	end
end

local function releaseCloses()
	if ns.On("bigClose") then return end

	ns.AfterCombat("closes", function()
		for button in pairs(closes) do safe(growClose, button, false) end
	end)
end

local function refreshAll()
	for i = #names, 1, -1 do if info[names[i]] then safe(apply, names[i]) end end
	releaseCloses()
	refresh()
end

local function register(name, kind)
	if info[name] or SKIP[name] then return end

	local frame = _G[name]
	if not (frame and frame.HookScript) or known[frame] then return end

	local layout = UIPanelWindows and UIPanelWindows[name]
	if kind == "panel" and not (layout and AREAS[layout.area]) and not MAPS[name] then return end

	local orig = { scale = frame:GetScale() }
	info[name] = { frame = frame, kind = kind, group = GROUPS[name] or "winOther", orig = orig }
	names[#names + 1] = name
	known[frame] = true
end

-- What the poller compares, without making a string while nothing changes. Side panels, bottom tabs, open letters and popups are
-- walked every frame too: at 10 Hz one that opens beside its window was drawn in the wrong place first. A closed window costs nothing.
local function checkWindow(name)
	local entry = info[name]
	local frame = entry.frame
	local prev = entry.state
	if not frame:IsShown() then
		if not prev then return false, false end
		entry.state = nil
		return true, false
	end

	local beside = name == BESIDE_BAGS and ns.bagsLeft or false
	local gear = ns.gearOpen or false
	local map = isMap(name) or false
	local w, h = num(frame:GetWidth()), num(frame:GetHeight())
	local _, _, _, x, y = frame:GetPoint(1)
	x, y = num(x), num(y)
	local xi = x and math.floor(x + 0.5)
	local yi = y and math.floor(y + 0.5)
	local scale = num(frame:GetScale())

	local wasOpen = prev ~= nil
	local baseChanged = not prev or prev.beside ~= beside or prev.gear ~= gear or prev.map ~= map
		or prev.w ~= w or prev.h ~= h or prev.x ~= xi or prev.y ~= yi or prev.scale ~= scale

	local uw = w and unionWidth(name, w)
	local uh = h and unionHeight(name, h)
	local lw = letterWidth(name)
	local pw = popupWidth(name)
	if not baseChanged and prev.uw == uw and prev.uh == uh and prev.lw == lw and prev.pw == pw then return false, true end

	if not prev then prev = {}; entry.state = prev end
	prev.beside, prev.gear, prev.map, prev.w, prev.h, prev.x, prev.y, prev.scale = beside, gear, map, w, h, xi, yi, scale
	prev.uw, prev.uh, prev.lw, prev.pw = uw, uh, lw, pw
	return true, true, wasOpen
end

-- Windows of addons we don't know (API.lua) ----------------------------------------------------------------------------------
-- They are in info like the game's, under a key of their own. Their frames can do anything, so each look at them is in a pcall, and one
-- that fails takes the window out. quiet: it no longer counts as docked, which gives the stick back. A fight does that, and so does an
-- error of the addon; it counts again when it is opened the next time.
-- Escape goes through one binding for all of them, and its click closes the one in front. A fight locks bindings, so it is given back as
-- one starts: a window closed in the fight would leave Escape dead.
local EXTENT_TICK = 0.25
local others, added, escape, bound, fighting = {}, 0, nil, nil, false

function tellOther(entry, state, reason) ns.AddonStatus(entry.who, "RegisterWindow", state, reason, entry.frame) end

local function forget(name, entry)
	info[name], others[entry.frame], known[entry.frame], rights[name] = nil, nil, nil, nil
	for i = #names, 1, -1 do if names[i] == name then table.remove(names, i) end end
	if current == name then current = nil end
	refresh()
end

-- What pcall gave for one of them: the results, or its end.
local function result(name, entry, ok, ...)
	if ok then return ... end

	forget(name, entry)
	ns.AddonFault(entry.who, (...))
end

-- Closed: one IsVisible. Open: its place and size every frame, what hangs over its edges and whether it can be seen a few times a second.
local function checkOther(name, entry, step)
	local frame, state = entry.frame, entry.state
	if not frame:IsVisible() then
		entry.state = nil
		return state ~= nil, false, state ~= nil
	end

	local wasOpen = state ~= nil
	if not wasOpen then
		state = { wait = 0 }
		entry.state, entry.quiet = state, fighting or InCombatLockdown()
	end
	local w, h, x, y, scale = num(frame:GetWidth()), num(frame:GetHeight()), num(frame:GetLeft()), num(frame:GetTop()), num(frame:GetScale())
	x, y = x and math.floor(x + 0.5), y and math.floor(y + 0.5)
	local diff = not wasOpen or state.w ~= w or state.h ~= h or state.x ~= x or state.y ~= y or state.scale ~= scale
	state.w, state.h, state.x, state.y, state.scale = w, h, x, y, scale
	state.wait = state.wait - step
	if state.wait > 0 and not diff then return false, true, wasOpen end

	state.wait = EXTENT_TICK
	local uw, uh, unseen = not entry.own and w and unionWidth(name, w), not entry.own and h and unionHeight(name, h), not ns.FrameSeen(frame)
	diff = diff or state.uw ~= uw or state.uh ~= uh or entry.unseen ~= unseen
	state.uw, state.uh, entry.unseen = uw, uh, unseen
	return diff, true, wasOpen
end

local function above(a, b)
	if not b then return true end

	local sa, sb = 0, 0
	for i, strata in ipairs(STRATA) do
		if strata == a:GetFrameStrata() then sa = i end
		if strata == b:GetFrameStrata() then sb = i end
	end
	return sa > sb or sa == sb and a:GetFrameLevel() > b:GetFrameLevel()
end

local function frontWindow()
	local front
	for frame, name in pairs(others) do
		if info[name].escape and info[name].state and above(frame, front) then front = frame end
	end

	return front
end

local function syncEscape()
	local want = not fighting and frontWindow() ~= nil
	if want == bound or InCombatLockdown() then return end

	bound = want
	ns.BindEscape(escape, want and "ForeverGoWindowEscape" or nil)
end

-- who: one addon's, or nil for all.
function ns.QuietWindows(who, reason)
	local list = {}
	for _, name in pairs(others) do
		local entry = info[name]
		if (not who or entry.who == who) and entry.state and not entry.quiet then
			entry.quiet, rights[name] = true, nil
			list[#list + 1] = entry
		end
	end
	if #list == 0 then return end

	refresh()
	for _, entry in ipairs(list) do tellOther(entry, "revoked", reason) end
end

local function startOthers()
	if escape then return end

	escape = CreateFrame("Button", "ForeverGoWindowEscape", UIParent)
	bound, fighting = false, InCombatLockdown()
	escape:SetScript("OnClick", function()
		local front = frontWindow()
		if not front or not ns.CanTouch(front) then return end

		local entry = info[others[front]]
		local ok, err = pcall(front.Hide, front)
		if not ok then ns.AddonFault(entry.who, err) end
	end)
	ns.Listen("PLAYER_REGEN_DISABLED", function()
		fighting = true
		ns.QuietWindows(nil, "fight")
		syncEscape()
	end)
	ns.Listen("PLAYER_REGEN_ENABLED", function()
		fighting = false
		syncEscape()
	end)
end

-- Now, or after the fight for a window that is protected. Not when it was taken back meanwhile.
local function whenFree(what, name, entry, fn)
	local function run() if info[name] == entry then fn() end end
	if ns.CanTouch(entry.frame) then run() else ns.AfterCombat(what .. name, run) end
end

-- One of the game's windows, which we place already.
function ns.WindowTaken(frame) return known[frame] and not others[frame] or false end
function ns.WindowsOn() return ns.On("dockLeft") and ns.On("winOther") end
-- Open, and whether the app has its place already as the docked edge.
function ns.WindowOpen(frame)
	local name = others[frame]
	return name ~= nil and info[name].state ~= nil, name ~= nil and rights[name] ~= nil
end

-- options: own (the addon sizes and places it), escape. Later calls change them.
function ns.AddWindow(who, frame, options)
	startOthers()
	local name = others[frame]
	if not name then
		added = added + 1
		name = "addon window " .. added
		info[name] = {
			who = who, frame = frame, kind = "panel", group = "winOther", addon = true, own = options.own,
			orig = { scale = frame:GetScale(), strata = frame:GetFrameStrata(), toplevel = frame:IsToplevel() },
		}
		others[frame], known[frame], names[#names + 1] = name, true, name
		local entry = info[name]
		whenFree("winlayer:", name, entry, function() entry.layer = ns.Layer(frame) end)
	end
	local entry = info[name]
	entry.escape = options.escape
	-- Back to its own size first, then as if it had just opened.
	whenFree("winown:", name, entry, function()
		if entry.own == options.own then return end

		restore(name)
		entry.own, entry.state = options.own, nil
	end)
	syncEscape()
end

function ns.RemoveWindow(frame)
	local name = others[frame]
	if not name then return end

	local entry = info[name]
	entry.escape, entry.quiet, rights[name] = false, true, nil
	refresh()
	syncEscape()
	whenFree("windrop:", name, entry, function()
		restore(name)
		if entry.layer then
			frame:SetFrameStrata(entry.orig.strata)
			frame:SetToplevel(entry.orig.toplevel)
		end
		forget(name, entry)
	end)
end

-- After its check: the layer, and what its addon hears when it opens.
local function tendOther(entry, opened)
	local free = ns.CanTouch(entry.frame)
	if opened then tellOther(entry, not free and "waiting" or entry.quiet and "refused" or "active", (entry.quiet or not free) and "fight" or nil) end
	if not (entry.layer and free) then return end
	if opened then entry.layer.front() else entry.layer.settle() end
end

local function scan()
	for name in pairs(UIPanelWindows or {}) do
		register(name, "panel")
	end
	for i = 1, 4 do register("StaticPopup" .. i, "popup") end
end

local function closeHudMenu()
	ns.menuOpen = false
	if ns.Fire then ns.Fire("FWT_MENU", false) end
end

-- Frames the HUD shortcuts toggle. Bags and the game menu are polled beside this set.
local SHORTCUTS = {
	CharacterFrame = true, PlayerSpellsFrame = true, SpellBookFrame = true, PlayerTalentFrame = true, TalentFrame = true, ClassTalentFrame = true,
	WorldMapFrame = true, QuestLogFrame = true, FriendsFrame = true, CommunitiesFrame = true, GuildFrame = true,
	PVEFrame = true, LFGParentFrame = true, PVPUIFrame = true,
}

-- Show, hide, resize and side panels are read every POLL seconds instead of hooked (see the header).
local bagsOpen, gameOpen, elapsed, scanElapsed = false, false, 0, 0
local poller = CreateFrame("Frame")
poller:SetScript("OnUpdate", function(_, dt)
	local step = dt or 0
	scanElapsed, elapsed = scanElapsed + step, elapsed + step
	if scanElapsed >= SCAN and loggedIn then
		scanElapsed = 0
		safe(scanCloses)
	end
	if elapsed < POLL or not loggedIn then return end

	elapsed = 0
	local changed = false
	for i = #names, 1, -1 do
		-- One taken back in this round moves the rest down.
		local name = names[i] or names[1]
		if not name then break end

		local entry = info[name]
		local other = entry.addon
		local diff, isOpen, wasOpen
		if other then diff, isOpen, wasOpen = result(name, entry, pcall(checkOther, name, entry, step)) else diff, isOpen, wasOpen = checkWindow(name) end
		if other and isOpen then result(name, entry, pcall(tendOther, entry, not wasOpen)) end
		if diff then
			if isOpen and not wasOpen then current = name end
			if not isOpen then entry.noted = nil end
			if entry.kind == "panel" and wasOpen ~= isOpen and (isOpen or SHORTCUTS[name]) then closeHudMenu() end
			changed = true
			if not other then
				safe(apply, name)
				checkWindow(name)
			elseif info[name] then
				result(name, entry, pcall(apply, name))
				-- Its place now is ours, not a change.
				if info[name] then result(name, entry, pcall(checkOther, name, entry, 0)) end
			end
		end
	end
	local bags = not not bagsShown()
	if bags ~= bagsOpen then closeHudMenu() end
	if bags ~= bagsOpen then bagsOpen, changed = bags, true end
	local game = _G.GameMenuFrame
	local gameOn = not not (game and game.IsShown and game:IsShown())
	if gameOn ~= gameOpen then closeHudMenu() end
	gameOpen = gameOn
	if not changed then return end

	safe(refresh)
	if escape then safe(syncEscape) end
	-- A window just opened or moved: its close button grows now, not at the next scan.
	if loggedIn then safe(scanCloses) end
end)

ns.Listen("PLAYER_LOGIN", function()
	loggedIn = true
	scan()
end)

ns.Listen("ADDON_LOADED", function()
	if loggedIn then scan() end
end)

for _, message in ipairs({ "FWT_SETTING", "FWT_SCREEN", "FWT_ENABLED" }) do ns.Listen(message, refreshAll) end

-- A layout re-anchors our HUD and would otherwise paint it solid over an open sheet.
ns.Listen("FWT_LAYOUT", function() if sheetOpen then fadeHud(true) end end)
