-- Run from the repo root: lua app/src/test/lua/buffremove_spec.lua
-- Hold a buff: its tooltip and a Remove button, and only a tap on that one removes the buff it was shown for (BuffRemove.lua, Hud.lua). The
-- finger goes as the app sends it (world.finger), and the secure click does what Blizzard's SecureTemplates.lua and BuffFrame.lua do with it.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
table.insert(world.FILES, "Upright")
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local finger = world.finger

-- The client's buffs and weapon enchants, and Blizzard's icons of them: the enchants first. gone: what was removed, in order.
local buffs, enchants, gone, icons, secret
issecretvalue = function(v) return secret ~= nil and v == secret end
local function listed(n, filter) if filter == "HELPFUL" and buffs[n] then return { auraInstanceID = buffs[n].id } end end
C_UnitAuras = {
	GetAuraDataByIndex = function(_, n, filter) return listed(n, filter) end,
	IsAuraFilteredOutByInstanceID = function(_, id, filter)
		eq(filter, "HELPFUL|CANCELABLE")
		for _, b in ipairs(buffs) do if b.id == id then return b.stays == true end end
		return true
	end,
}
local function paint()
	local all = {}
	for _, e in ipairs(enchants) do all[#all + 1] = { kind = "TempEnchant", info = { ID = e.hand, expirationTime = e.ends, OnCancel = function() gone[#gone + 1] = e.name end } } end
	for i, b in ipairs(buffs) do all[#all + 1] = { kind = "Buff", info = { auraInstanceID = b.id, index = i, expirationTime = 0 } } end
	for i, icon in ipairs(icons) do
		local one = all[i]
		icon.hasValidInfo, icon.auraType, icon.buttonInfo = one ~= nil, one and one.kind, one and one.info or icon.buttonInfo
		icon:SetShown(one ~= nil)
	end
	world.fire("UNIT_AURA", "player", nil)
end
-- What the secure button does (SecureTemplates.lua): a left click on the player counts as its "helpbutton".
world.cast = function(kind)
	local a = world.named.ForeverywhereTouchBuffRemove.attrs
	if kind == "cancelaura" then
		assert(a.spell == nil and a["target-slot"] == nil, "by its place, not by a name") eq(a.filter, "HELPFUL")
		gone[#gone + 1] = table.remove(buffs, a.index).id
	elseif kind == "click" then
		eq(a.unit, "player") eq(a.helpbutton, "RightButton")
		a.clickbutton.buttonInfo.OnCancel()
	end
end

local ns, overlay, ticks
local function boot(spec)
	spec = spec or {}
	gone, secret, overlay, ticks = {}, nil, nil, 0
	buffs, enchants = { { id = 11 }, { id = 12 }, { id = 13 }, { id = 14, stays = true } }, {}
	GetCurrentKeyBoardFocus = function() end
	ns = world.boot({ portrait = spec.turn, screens = spec.turn and { spec.turn } or nil, screen = spec.screen, pixels = spec.pixels, height = spec.height, char = { quickSeed = 1, buttonPlaces = 4, layout = spec.layout or {}, quick = { n = 0, v = 3, slotless = 1, list = {} },
		wheelSets = { v = 1, migrated = 1, [1] = { { kind = "spell", id = 101, name = "Spell 101", heal = {} } } } },
		frames = function()
			PlayerFrame = CreateFrame("Frame", "PlayerFrame", UIParent)
			PlayerFrame:SetSize(232, 100) PlayerFrame.unit = "player"
			MinimapCluster = CreateFrame("Frame", "MinimapCluster", UIParent)
			MinimapCluster:SetSize(200, 220) MinimapCluster:SetPoint("TOPRIGHT", 0, 0)
			for _, name in ipairs({ "BuffFrame", "DebuffFrame" }) do
				local frame = CreateFrame("Frame", name, UIParent)
				frame:SetSize(360, 150) frame:SetPoint("TOPRIGHT", -210, -10) frame.auraFrames = {}
				for _, method in ipairs({ "SetPoint", "ClearAllPoints", "SetScale" }) do rawset(frame, method .. "Base", world.methods[method]) end
				for i = 1, 8 do
					local icon = CreateFrame("Button", nil, frame)
					icon:SetSize(30, 30) icon:SetPoint("TOPRIGHT", -(i - 1) * 32, 0) icon:Hide()
					frame.auraFrames[i] = icon
				end
			end
			icons = BuffFrame.auraFrames
			local debuff = DebuffFrame.auraFrames[1]
			debuff.hasValidInfo, debuff.auraType, debuff.buttonInfo = true, "Debuff", { auraInstanceID = 90, index = 1, expirationTime = 0 }
			debuff:Show()
			GameTooltip:SetSize(spec.tipW or 260, spec.tipH or 90) GameTooltip:Hide()
			rawset(GameTooltip, "GetOwner", function(self) return rawget(self, "owner") end)
			rawset(GameTooltip, "SetOwner", function(self, owner) self.owner = owner self:Hide() end)
			rawset(GameTooltip, "SetUnitAuraByAuraInstanceID", function(self, _, id) self.aura = id end)
			rawset(GameTooltip, "SetInventoryItem", function(self, _, slot) self.aura = "slot " .. slot end)
		end,
		setup = function(n)
			n.Hub = { AddPage = function() end, Refresh = function() end, Open = function() end, Close = function() end, IsOpen = function() return false end }
			n.SetOverlay = function(name, a) if a then overlay = { name, a } elseif overlay and overlay[1] == name then overlay = nil end end
			n.HapticTap = function() ticks = ticks + 1 end
		end })
	for _, icon in ipairs(icons) do rawset(icon, "GetID", function(self) return self.buttonInfo.ID end) end
	if spec.turn then
		world.resize(628, 1360)
		eq(ns.Upright(), true)
	end
	ns.Fire("FWT_SCREEN")
	paint()
end
local function centre(f) local l, t, r, b = world.rect(f) return (l + r) / 2, (t + b) / 2 end
local function button() return world.named.ForeverywhereTouchBuffRemove end
local function shown() local b = button() return b ~= nil and b:IsVisible() end
local function hold(i) finger.hold(centre(icons[i])) end
local function keep(i) hold(i) finger.up() end
local function tap() finger.tap(centre(button())) end
local function removed(want, msg) eq(table.concat(gone, " "), want, msg) end

-- The hold shows both, lifting removes nothing and leaves both, a tap on the button removes that buff and no other ----------------------------------
boot()
eq(shown(), false)
hold(2)
eq(GameTooltip:IsVisible(), true) eq(GameTooltip.aura, 12) eq(shown(), true, "with the finger down") removed("")
finger.up()
world.tick(0.5)
eq(shown(), true, "after the finger") eq(GameTooltip:IsVisible(), true, "and its tooltip") eq(GameTooltip.aura, 12) removed("", "neither the hold nor the lift removes")
eq(overlay[1], "buff") eq(overlay[2], button(), "the app lets a tap there through to the game")
local before = ticks
tap()
removed("12") eq(shown(), false) eq(ticks, before + 1) eq(overlay, nil)
world.tick(0.02) eq(GameTooltip:IsVisible(), false, "the tooltip goes with it")
-- A tap on a buff, and a hold that misses them all, show no button.
finger.tap(centre(icons[1])) eq(shown(), false) removed("12")

-- Exactly that buff, whatever the others do between the hold and the tap ------------------------------------------------------------------------------
boot()
keep(2)
table.insert(buffs, 1, { id = 20 }) paint() world.tick(0.02)
eq(shown(), true) tap() removed("12", "one came in front of it")
boot()
keep(3)
table.remove(buffs, 1) paint()
tap() removed("13", "one in front of it is gone")
boot()
keep(1)
table.insert(buffs, 1, { id = 21 })
button().scripts.PreClick(button(), "LeftButton") eq(button().attrs.index, 2, "looked up at the tap itself, not when it was shown")
-- The buffs move while the finger lies there: the tooltip and the button are both for the one that is there at the hold.
boot()
local x, y = centre(icons[2])
world.mouse = { x, y } world.tick(0.02) eq(GameTooltip.aura, 12)
table.insert(buffs, 1, { id = 22 }) paint()
keep(2) eq(GameTooltip.aura, 11) tap() removed("11")

-- The buff is gone: so is the button. And a tap in the same moment removes nothing.
boot()
keep(2)
table.remove(buffs, 2) paint() world.tick(0.02)
eq(shown(), false, "gone by itself")
boot()
keep(2)
table.remove(buffs, 2)
world.click(button()) removed("", "nothing in its place")

-- Only what can be removed --------------------------------------------------------------------------------------------------------------------------------
boot()
keep(4) eq(shown(), false, "a buff that can't be removed") finger.hold(centre(icons[1])) finger.up() eq(shown(), true)
keep(4) eq(shown(), false, "the other one's button does not stay")
finger.hold(centre(DebuffFrame.auraFrames[1])) finger.up() eq(shown(), false, "never a debuff")
secret = 11 keep(1) eq(shown(), false, "a secret is left alone") secret = nil
PlayerFrame.unit = "vehicle" keep(1) eq(shown(), false, "a vehicle's buffs are not the player's") PlayerFrame.unit = "player"

-- Weapon enchants, by Blizzard's own icon. The same hand can hold two.
boot()
enchants = { { name = "oil", hand = 16, ends = world.now + 900 }, { name = "imbue", hand = 16, ends = world.now + 300 }, { name = "poison", hand = 17, ends = world.now + 900 } } paint()
keep(2) eq(GameTooltip.aura, "slot 16") eq(shown(), true)
enchants[1], enchants[3] = enchants[3], enchants[1] table.remove(enchants, 1) paint()
tap() removed("imbue")
keep(3) eq(GameTooltip.aura, 11, "the buffs lie after them") tap() removed("imbue 11")
enchants = { { name = "poison", hand = 17, ends = world.now + 900 } } paint()
keep(1) enchants[1].ends = world.now + 1800 paint() world.tick(0.02) eq(shown(), false, "a new one on the same hand is another one")
enchants[1].ends = 0 paint() keep(1) eq(shown(), false, "an enchant that never ends")

-- A fight: no button, no blocked call (world.check) ------------------------------------------------------------------------------------------------------
boot()
keep(1) world.fight(true) eq(shown(), false, "a fight starts")
keep(1) eq(shown(), false, "in a fight") eq(GameTooltip:IsVisible(), false)
hold(1) eq(GameTooltip.aura, 11, "the tooltip is there as always") eq(GameTooltip:IsVisible(), true) finger.up()
world.fight(false) keep(1) eq(shown(), true, "after it") tap() removed("11")
-- The first hold ever in a fight makes no protected frame.
boot() world.named.ForeverywhereTouchBuffRemove = nil world.fight(true) keep(1) world.fight(false)

-- What closes it ------------------------------------------------------------------------------------------------------------------------------------------
boot()
local function closes(what, act, undo)
	keep(1) eq(shown(), true, what) act() world.tick(0.02) eq(shown(), false, what) removed("", what)
	if undo then undo() end
end
closes("a tap elsewhere", function() finger.tap(700, 400) end)
closes("a camera drag", function() world.fire("GLOBAL_MOUSE_DOWN", "RightButton") end)
closes("time", function() world.tick(8.1) end)
closes("a window", function()
	local w = CreateFrame("Frame", nil, UIParent) w:SetSize(100, 100) w:SetPoint("TOPLEFT", 0, 0)
	ns.EachWindow = function(fn) fn(w) end
end)
keep(1) world.tick(0.02) eq(shown(), true, "a window that was open before does not matter") finger.tap(700, 400) ns.EachWindow = nil
closes("the gear menu", function() ns.Fire("FWT_MENU", true) end, function() ns.Fire("FWT_MENU", false) end)
closes("a docked window", function() ns.Fire("FWT_SHEET", true) end, function() ns.Fire("FWT_SHEET", false) end)
closes("Edit Mode", function() ns.Fire("FWT_EDIT", true) end, function() ns.Fire("FWT_EDIT", false) end)
closes("a loading screen", function() ns.Fire("PLAYER_LEAVING_WORLD") end)
closes("the phone turns", function() ns.Fire("FWT_TURN") end)
closes("another screen", function() ns.Fire("FWT_SCREEN") end)
closes("another tooltip", function() GameTooltip:SetOwner(UIParent) GameTooltip:Show() end)
closes("the heal arch", function() world.click(ns.Wheel.buttons[1]) eq(ns.Heal.IsOpen(), true) end)
keep(1) eq(shown(), false, "over the arch nothing opens") ns.Heal.Close()
-- Either order of the press's two reports (the client's is not known).
world.globalLast = true keep(1) eq(shown(), true) keep(2) eq(shown(), true) tap() removed("12") world.globalLast = nil

-- Where it is: 44 dp high or more, on the screen, over neither the tooltip, the held buff nor the minimap, and a finger reaches it ----------------------------------------
local function hits(a, b) return a[1] < b[3] - 0.5 and b[1] < a[3] - 0.5 and a[2] < b[4] - 0.5 and b[2] < a[4] - 0.5 end
for name, spec in pairs({
	phone = {}, cutout = { screen = { w = 3120, h = 1440, density = 3.75, cutout = 40 } }, tablet = { screen = { w = 2560, h = 1600, density = 2 } }, square = { screen = { w = 2200, h = 2000, density = 2.6, cutout = 0 } },
	upright = { screen = { w = 2340, h = 1080, density = 2.8125, heightIn = 2.7, cutout = 34, follows = true }, pixels = { 1360, 628 }, turn = { w = 1080, h = 2340, density = 2.8125, heightIn = 5.9, cutout = 0, top = 34, middle = true, rects = {} } },
	small = { screen = { w = 1280, h = 720, density = 2 } }, scaled = { height = 1100 }, tall = { tipH = 420 }, wide = { tipW = 700 },
	left = { layout = { ["blz:buffs"] = { point = "TOPLEFT", x = 0, y = 0, scale = 1, moved = true } } }, bottom = { layout = { ["blz:buffs"] = { point = "BOTTOMRIGHT", x = 10, y = 20, scale = 1, moved = true } } },
}) do
	boot(spec)
	for i = 1, 3 do
		keep(i) world.tick(0.02)
		eq(shown(), true, name)
		local r, W, H = { world.rect(button()) }, ns.Screen()
		assert(r[4] - r[2] >= ns.Dp(44) and r[3] - r[1] >= ns.Dp(44), name .. ": too small for a finger")
		assert(r[1] >= ns.Cutout() and r[2] >= ns.CutoutTop() and r[3] <= W and r[4] <= H, name .. ": off the screen")
		for what, f in pairs({ tooltip = GameTooltip, minimap = MinimapCluster, buff = icons[i] }) do assert(not hits(r, { world.rect(f) }), name .. ": over the " .. what) end
		eq(world.at(centre(button())), button(), name)
		tap() eq(#gone, i, name)
		table.insert(buffs, i, { id = 100 + i }) paint()
	end
end
-- Nothing of ours is protected through it: what a secure button hangs on can't be moved in a fight.
eq(button().points[1][2], UIParent)

-- For the app's vibration at the touch it is a button like the others, and every client's language has its word.
local told = false
for _, b in ipairs(ns.Slot.tapped) do told = told or b == button() end
eq(told, true)
local n = 0
for locale, t in pairs(ns.Heal.STRINGS) do n = n + 1 assert(t.remove and t.remove ~= "" and (locale == "enUS" or t.remove ~= "Remove"), locale) end
eq(n, 10)
io.write("buffremove_spec ok\n")
