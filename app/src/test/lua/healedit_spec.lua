-- Run from the repo root: lua app/src/test/lua/healedit_spec.lua
-- Heal mode's toolbar on a held button (Heal mode, Lock, Delete and the choices), what the arch draws of a friend, and the preview of the Dev
-- builds, in which nothing can cast.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
local function eq(a, b, msg) if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end end
local function spell(id, heal) return { kind = "spell", id = id, name = "Spell " .. id, heal = heal } end
local casts = 0
world.cast = function() casts = casts + 1 end

-- What the faces need of the client.
RAID_CLASS_COLORS = { PRIEST = { r = 1, g = 1, b = 1 }, MAGE = { r = 0.2, g = 0.8, b = 0.9 } }
CLASS_ICON_TCOORDS = { MAGE = { 0, 0.25, 0, 0.25 } }
YOU = "You"
Enum = { StatusBarRenderMode = { Radial = 1 }, LuaCurveType = { Linear = 1, Step = 2 }, UnitIncomingHealClampMode = { MissingHealth = 1 } }
-- A secret: it can only be handed on. Arithmetic or a comparison is an error in the client and here.
local secrets = setmetatable({}, { __mode = "k" })
local function secret(value)
	local s = setmetatable({}, { __add = error, __sub = error, __mul = error, __div = error, __lt = error, __le = error, __concat = error })
	secrets[s] = value
	return s
end
issecretvalue = function(v) return secrets[v] ~= nil end
local function curve() return { points = {}, SetType = function() end, AddPoint = function(self, x, y) self.points[#self.points + 1] = { x, y } end } end
CreateColor = function(r, g, b, a) return { GetRGBA = function() return r, g, b, a end } end
C_CurveUtil = { CreateCurve = curve, CreateColorCurve = curve }
CreateUnitHealPredictionCalculator = function() return { SetIncomingHealClampMode = function() end, GetIncomingHeals = function() return secret(5) end } end
UnitGetDetailedHealPrediction = function() end
UnitHealthPercent = function() return secret(0.5) end
local auras = {}
C_UnitAuras = { GetUnitAuras = function(unit) return auras[unit] and { { auraInstanceID = 7 } } or {} end, GetAuraDispelTypeColor = function() return CreateColor(0, 0.5, 1, 1) end }
local M = world.methods
function M:SetRenderMode() end
function M:GetStatusBarTexture() self.barTex = rawget(self, "barTex") or self:CreateTexture() return self.barTex end
function M:SetMinMaxValues(a, b) self.max = b end
function M:SetValue(v) self.value = v end
function M:SetStatusBarColor(r, g, b) self.bar = { r, g, b } end
function M:SetRotation(r) self.turn = r end
function M:UnregisterAllEvents() self.events = {} end
function M:RegisterEvent(e) self.events = rawget(self, "events") or {} self.events[e] = true end
function M:GetEffectiveAlpha() return 1 end

local asks
local ns, H, E
local function boot(spec)
	casts = 0
	ns = world.boot({ forms = 1, screen = spec.screen, screens = spec.screens, portrait = spec.portrait, db = spec.db, char = { mode = spec.mode, quickSeed = 1, buttonPlaces = 4, layout = {}, quick = { n = 1, v = 3, slotless = 1, list = { spell(50) } },
		wheelSets = { v = 1, migrated = 1, [1] = { spell(101), spell(102), { kind = "macro", id = "Two" } }, [6] = { spell(601) } }, grid = spec.mode and { v = 3, pages = 2, sets = { [1] = { spell(101) } } } or nil },
		setup = function(n)
			n.Hub = { AddPage = function() end, Refresh = function() end, Open = function() end, Close = function() end, IsOpen = function() return false end }
			n.SetOverlay = function(name, a, b) if a then asks = { name, a, b } elseif asks and asks[1] == name then asks = nil end end
			n.HapticTap = function() end
		end })
	-- What the open book needs of files that are not loaded here.
	ns.BindEscape, ns.WindowStrata = function() end, function() end
	ns.Actions.Load = function() return { class = {}, racial = {}, professions = {}, macros = {}, go = {}, items = {} } end
	H, E = ns.Heal, ns.HealEdit
	return ns
end
GetMacroInfo = function() return "Two", 1, "/cast Spell 1\n/cast Spell 2" end
GetNumMacros = function() return 1, 0 end

-- A hold and the lift: the toolbar opens then (healhold_spec.lua has the drags).
local function hold(button) local l, t, r, b = world.rect(button) world.finger.hold((l + r) / 2, (t + b) / 2) world.finger.up() end
local function press(key) local l, t, r, b = world.rect(key) world.mouse = { (l + r) / 2, (t + b) / 2 } ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") assert(key:IsVisible() and key:IsEnabled(), "a key that can be pressed") key.scripts.OnClick(key) end
local function rows(field) return E.Frames().rows[field] end
local function lit(field) for _, key in ipairs(rows(field)) do if key.on then return key.value end end end

-- Hold: the row and the tooltip ------------------------------------------------------------------------------------------------------------
boot({})
local wheel = ns.Wheel.buttons
hold(wheel[1])
eq(E.Button(), wheel[1]) eq(casts, 0) eq(GameTooltip:IsVisible(), false)
local ui = E.Frames()
eq(ui.row:IsVisible(), true) eq(ui.panel:IsVisible(), false, "no choices while Heal mode is off") eq(asks[1], "edit")
-- Heal mode on: the panel, the plus on the button, and what a new one starts with.
press(ui.heal)
local function entry(i) return ns.Wheel.Entry(ns.Wheel.Ap(), i or 1) end
eq(next(entry().heal), nil) eq(ui.panel:IsVisible(), true) eq(wheel[1].attrs.fgheal, "D00") eq(rawget(wheel[1], "fgHeal"):IsShown(), true) eq(rawget(wheel[1], "fgHeal"):GetAtlas(), "groupfinder-icon-role-micro-heal") eq(E.Button(), wheel[1], "it stays open")
eq(lit("place"), false) eq(lit("stay"), false) eq(lit("again"), false)
for field, want in pairs({ place = { false, "spell", "right", "left" }, stay = { false, true }, again = { false, true } }) do
	for i, value in ipairs(want) do press(rows(field)[i]) eq(entry().heal[field], value or nil, field) eq(lit(field), value) end
end
eq(wheel[1].attrs.fgheal, "L11") eq(entry().id, 101)
press(ui.heal) eq(entry().heal, nil) eq(wheel[1].attrs.fgheal, nil) eq(rawget(wheel[1], "fgHeal"):IsShown(), false) eq(ui.panel:IsVisible(), false)
ns.Set("healStay", true) ns.Set("healAgain", true) press(ui.heal) eq(wheel[1].attrs.fgheal, "D11", "a new heal button starts as set") ns.Set("healStay", nil) ns.Set("healAgain", nil)
-- Lock.
eq(ui.lock.on, false) press(ui.lock) eq(ns.Wheel.Home(1), 1) eq(ui.lock.on, true) press(ui.lock) eq(ns.Wheel.Home(1), nil)
-- Delete: the button is empty, one Undo brings it back.
press(ui.delete) eq(entry(), nil) eq(E.Button(), nil) eq(asks, nil) eq(ns.Wheel.Undo(), true) eq(entry().id, 101)
-- A macro of two spells: greyed out. An empty button has no row.
hold(wheel[3]) eq(ui.heal:IsEnabled(), false) eq(ui.lock:IsEnabled(), true) hold(wheel[5]) eq(E.Button(), nil, "empty: nothing to edit")
-- A quick button: on every page already, so its Lock is lit and has nothing to do.
local quick = ns.Buttons.quick[1]
hold(quick) eq(E.Button(), quick) eq(ui.lock.on, true) eq(ui.lock:IsEnabled(), false) press(ui.heal) eq(ns.Buttons.QuickEntry(1).heal ~= nil, true) eq(quick.attrs.fgheal, "D00")
press(ui.delete) eq(ns.Buttons.QuickEntry(1), nil) eq(ns.Wheel.Entry(1, 2).id, 102)
-- The button the player added goes with its spell; the wheel's own places never do.
eq(ns.char.quick.n, 0, "no empty button is left") eq(quick:IsVisible(), false) hold(wheel[2]) press(ui.delete) eq(wheel[2]:IsShown(), true, "an empty place") eq(ns.Wheel.Undo(), true)

-- What closes it ----------------------------------------------------------------------------------------------------------------------------
local function closes(what, change) hold(wheel[1]) eq(E.Button(), wheel[1], what) change() eq(E.Button(), nil, what) eq(ui.row:IsVisible(), false, what) end
closes("a press beside it", function() world.mouse = { 300, 300 } ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") end)
closes("the start of a move", function() local l, t = world.rect(wheel[1]) world.mouse = { l + 9, t + 9 } ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") end)
for _, event in ipairs({ "FWT_PAGE", "FWT_SCREEN", "FWT_ENABLED", "FWT_LIFT" }) do closes(event, function() ns.Fire(event) end) end
closes("a window", function() ns.Fire("FWT_SHEET", true) end) ns.Fire("FWT_SHEET", false)
closes("a fight", function() world.fight(true) end)
-- In a fight a hold is the tooltip alone.
hold(wheel[1]) eq(E.Button(), nil) world.fight(false)
ns.EditMode.Enter() hold(wheel[1]) eq(E.Button(), nil, "Edit Mode has its own row") ns.EditMode.Cancel()
ns.EditMode.IsOpen = function() return false end

-- With the spellbook open a tap does it, and casts nothing. A second tap closes it.
ns.AddQuick(spell(50))
ns.Book.Open()
local function tap(button) local l, t, r, b = world.rect(button) world.mouse = { (l + r) / 2, (t + b) / 2 } ns.Fire("GLOBAL_MOUSE_DOWN", "LeftButton") world.click(button) end
casts = 0
tap(wheel[1]) eq(E.Button(), wheel[1]) eq(ns.Book.Chosen(wheel[1]), true, "the next spell still goes there") eq(ui.shade:IsShown(), false, "the book stays in the light")
tap(wheel[1]) eq(E.Button(), nil) tap(quick) eq(E.Button(), quick) eq(casts, 0) eq(quick.attrs.type, "spell", "and it works again after it")
E.Close() ns.Book.Close() tap(quick) eq(casts, 1) eq(E.Button(), nil)

-- The grid: the same row; Lock is the grid's own, and everything can be undone ------------------------------------------------------------------
boot({ mode = "grid" })
local grid = ns.Grid.Bar.buttons
hold(grid[1]) ui = E.Frames() press(ui.heal) eq(grid[1].attrs.fgheal, "D00") press(ui.lock) eq(ns.Grid.Data().sticky.s1, 1) eq(ui.lock.on, true)
ns.Grid.Bar.header:SetAttribute("state-page", 2) world.update() eq(grid[1].attrs.fgheal, "D00", "locked: a heal button on every page") eq(grid[1].attrs.spell, "Spell 101")
hold(grid[1]) press(ui.delete) eq(grid[1].attrs.type, nil) eq(ns.Grid.Data().hidden.s1, true, "the button goes too") eq(grid[1]:IsVisible(), false)
eq(ns.Grid.Bar.Undo(), true) eq(grid[1].attrs.fgheal, "D00") eq(ns.Grid.Data().hidden.s1, nil, "one Undo for both") eq(ns.Grid.Data().sticky.s1, 1)
-- With a spell on another page the button stays and only this page is empty, as in Edit Mode.
hold(grid[1]) press(ui.lock) E.Close() eq(ns.Grid.Data().sticky.s1, nil)
ns.Grid.Bar.SetEntry(ns.Grid.Bar.PageSet(2), 1, spell(201)) ns.Grid.Bar.header:SetAttribute("state-page", 1) world.update()
hold(grid[1]) press(ui.delete) eq(ns.Grid.Data().hidden.s1, nil, "needed on page 2") eq(grid[1].attrs.type, nil) ns.Grid.Bar.header:SetAttribute("state-page", 2) world.update() eq(grid[1].attrs.spell, "Spell 201")
-- A quick button on the grid, and its Undo.
local q = world.addQuick(spell(50)) local extra = ns.Buttons.quick[q]
hold(extra) eq(E.Button(), extra) press(ui.delete) eq(ns.Grid.Data().quick[q], nil) eq(ns.Grid.Data().items["q" .. q], nil) eq(ns.Grid.Bar.Undo(), true) eq(ns.Buttons.QuickEntry(q).id, 50)

-- The row and the panel are on every screen and never on the button ------------------------------------------------------------------------------
for _, size in ipairs({ { 1600, 738 }, { 1200, 738 }, { 1000, 840 }, { 840, 1000 }, { 738, 1600 } }) do
	local w, h = unpack(size)
	for x = 40, w - 40, 60 do for y = 40, h - 40, 60 do
		local l, t, pl, pt = E.Place(x, y, w, h)
		assert(l >= 0 and t >= 0 and l + 452 <= w and t + 76 <= h and pl >= 0 and pt >= 0 and pl + 592 <= w and pt + 322 <= h, ("%dx%d: off the screen for %d %d"):format(w, h, x, y))
		assert(l > x + 30 or l + 452 < x - 30 or t > y + 30 or t + 76 < y - 30, ("%dx%d: the row is on the button at %d %d"):format(w, h, x, y))
	end end
end
local l, t, pl, pt = E.Place(1288, 565, 1600, 738)
eq(l, 780) eq(t, 527) eq(pl, 640) eq(pt, 193)

local function centre(frame) local L, T, R, B = world.rect(frame) return math.floor((L + R) / 2 + 0.5), math.floor((T + B) / 2 + 0.5) end
-- What a face shows -------------------------------------------------------------------------------------------------------------------------------
boot({}) wheel = ns.Wheel.buttons
local stage = H.View.stage
ns.Wheel.SetEntry(1, 1, spell(101, { place = "spell", stay = true }))
world.units.party1 = { name = "Borin", class = "MAGE", role = "TANK", health = secret(20), shield = secret(3) }
world.units.party2 = { name = "Kess", class = "MAGE", dead = true }
world.units.target = { name = "Wolf", enemy = true }
auras.party1 = true world.group = "party" world.update() world.fight(true)
local f = stage.faces
world.click(wheel[1])
eq(f[1].name:GetText(), "You") eq(f[2].name:GetText(), "Borin") eq(f[2].health.value, world.units.party1.health, "a secret goes in as it is") eq(f[2].shield.value, world.units.party1.shield)
eq(f[2].health.bar[2], 0.8, "class colour") eq(f[2].role:GetAtlas(), "groupfinder-icon-role-micro-tank") eq(f[2].glow:IsShown(), true) eq(f[2].portrait.alpha, 1)
eq(f[3].skull:IsShown(), true) eq(f[3].health.max, 100) eq(f[3].pulse:IsShown(), false)
eq(f[4].skin.backdrop:IsShown(), true, "nobody: the empty place") eq(f[4].mid:IsShown(), false) eq(f[2].skin.backdrop:IsShown(), false)
eq(f[6].portrait.alpha, 0.45, "an enemy for a heal: greyed out") eq(f[6].slot.alpha, 0.45)
-- With no target the place is empty like any other, without a word. With one it has their name.
eq(f[6].name:GetText(), "Wolf") eq(f[6].skin.backdrop:IsShown(), false)
local wolf = world.units.target
world.units.target = nil world.fire("PLAYER_TARGET_CHANGED") world.tick(1)
eq(f[6].name:GetText(), "") eq(f[6].skin.backdrop:IsShown(), true)
local g = stage.g
local function spot(i) return H.Spot(i, g.raid, g.way, g.x, g.y, g.k, g.R, g.from, g.to, g.r) end
-- The leather: each piece from half a width before its first place to half a width after its last, its quads edge to edge, none over another.
local function corner(t, n) local p, c = t.points[1], t.corners[n] return p[4] + c[1] + (n < 3 and -1 or 1), p[5] + c[2] + (n % 2 == 1 and 1 or -1) end
local function leather(what, raid)
	local high = (g.r + 10 * g.size) * g.k * g.u * 112 / 96
	for n, piece in ipairs(stage.leather) do
		eq(piece.quads[1]:IsShown(), raid or n < 3, what)
		for i, t in ipairs(raid and piece.quads or n < 3 and piece.quads or {}) do
			for side = 1, 2 do
				local x, y = corner(t, side)
				if i > 1 then local x2, y2 = corner(piece.quads[i - 1], side + 2) assert((x - x2) ^ 2 + (y - y2) ^ 2 < 1e-6, what .. ": a seam in piece " .. n) end
			end
			local x1, y1 = corner(t, 1) local x2, y2 = corner(t, 2)
			assert(math.abs(math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2) - 2 * high) < 0.01, what .. ": as wide all along")
		end
		if raid or n < 3 then
			local quads, a, b = piece.quads, { spot(piece[1]) }, { spot(piece[2]) }
			if a[3] < b[3] then a, b = b, a end
			for _, v in ipairs({ { quads[1], 2, a, 1 }, { quads[#quads], 4, b, -1 } }) do
				local x, y = corner(v[1], v[2]) local x2, y2 = corner(v[1], v[2] - 1)
				local cx, cy = (x + x2) / 2, (y + y2) / 2
				local wx, wy = v[3][1] * g.u - v[4] * high * math.sin(v[3][3]), v[3][2] * g.u + v[4] * high * math.cos(v[3][3])
				assert((cx - wx) ^ 2 + (cy - wy) ^ 2 < 1e-4, what .. ": the end of piece " .. n)
			end
		end
	end
end
leather("around the spell")
world.units.target = wolf world.fire("PLAYER_TARGET_CHANGED") world.tick(1) eq(f[6].name:GetText(), "Wolf")
-- The border is the wheel's own, no finger on it, and its shadow is under the health.
local border, own = rawget(f[2].slot, "fwtSlot"), rawget(wheel[1], "fwtSlot")
eq(border.border:GetAtlas(), own.border:GetAtlas()) eq(border.selected:GetAtlas(), own.selected:GetAtlas()) eq(border.shadow:GetParent(), f[2].shade) eq(border.backdrop:IsShown(), false)
assert(f[2].slot:GetFrameLevel() > f[2].shield:GetFrameLevel() and f[2].slot:GetFrameLevel() < f[2].top:GetFrameLevel() and not f[2].slot.mouse, "over the health, under the icons")
eq(math.abs(border.d - H.faces[2].w) < 0.01, true, "as large as the button") for i = 1, 6 do local x, y = centre(H.faces[i]) eq(world.at(x, y), H.faces[i], "the face takes the finger") end
-- Every ring starts at the top, and the next heal where the health ends.
eq(f[2].health.barTex.turn, -math.pi) eq(f[2].shield.barTex.turn, -math.pi) eq(H.View.Curves().rotation.points[1][2], -math.pi) eq(H.View.Curves().rotation.points[2][2], -3 * math.pi)
eq(f[2].crit:GetAtlas(), f[2].glow:GetAtlas(), "the red pulse has art this client shows")
eq(asks[1], "heal") eq(ns.seeThrough == nil or ns.seeThrough[H.outside] == true, true)
-- The finger on a friend: the border and the beam; off again, neither.
H.faces[2].scripts.OnEnter(H.faces[2]) eq(border.selected:IsShown(), true) eq(stage.beam:IsShown(), true) eq(rawget(f[1].slot, "fwtSlot").selected:IsShown(), false)
for _, i in ipairs({ 2, 6 }) do
	H.faces[i].scripts.OnEnter(H.faces[i])
	local x, y = spot(i)
	eq(math.abs(stage.beam.turn - math.atan(y - g.y, x - g.x)) % (2 * math.pi) < 0.001, true, "the beam points at friend " .. i)
	H.faces[i].scripts.OnLeave(H.faces[i])
end
H.faces[2].scripts.OnEnter(H.faces[2])
H.faces[2].scripts.OnLeave(H.faces[2]) eq(border.selected:IsShown(), false) eq(stage.beam:IsShown(), false)
-- Who joins shows at the next look, twice a second.
world.units.party3 = { name = "New", class = "MAGE" } world.tick(0.6) eq(f[4].name:GetText(), "New") eq(f[4].mid:IsShown(), true)
-- The cast plays on the friend healed last.
local S = ns.Slotless
world.click(H.faces[2]) eq(S.follower.fgEntry.id, 101) eq(select(2, S.follower:GetPoint()), H.faces[2])
world.click(H.outside) eq(asks, nil) world.fight(false)
world.harmful = { [101] = true } world.click(wheel[1]) eq(f[6].portrait.alpha, 1, "a harmful spell: the enemy is lit") world.click(H.outside)

-- The game's own Edit Mode: no arch and no toolbar over it.
world.click(wheel[1]) eq(H.arch:IsVisible(), true)
ns.EditModeOpen = function() return true end
world.tick(0.6) eq(H.arch:IsVisible(), false) hold(wheel[1]) eq(E.Button(), nil)
world.click(wheel[1]) world.tick(0.03) eq(H.arch:IsVisible(), false, "closed in the next frame")
ns.EditModeOpen = nil

-- Every language has every word.
for code, words in pairs(H.STRINGS) do for key in pairs(H.STRINGS.enUS) do assert(words[key] and words[key] ~= "", code .. " has no " .. key) end end
local n = 0
for _ in pairs(H.STRINGS) do n = n + 1 end
eq(n, 10) eq(H.Strings("enGB"), H.STRINGS.enUS) eq(H.Strings("esMX"), H.STRINGS.esES) eq(H.Strings("xxXX"), H.STRINGS.enUS)

-- The preview: Dev builds only ----------------------------------------------------------------------------------------------------------------------
eq(ns.HealPreview, nil, "not in the addon as it is released")
local made = #world.frames
assert(loadfile("app/src/dev/assets/wow/addons/ForeverGo_Touch/HealPreview.lua"))("ForeverGo_Touch", {})
local P = ns.HealPreview
casts = 0
P.Open()
eq(P.root:IsVisible(), true)
for i = made + 1, #world.frames do
	local frame = world.frames[i]
	assert(not (frame.template or ""):find("Secure") and not frame:IsProtected() and next(frame.attrs) == nil, "a frame of the preview that could cast")
end
for _, way in ipairs({ 1, 2, 3 }) do for _, raid in ipairs({ 4, 5 }) do
	P.keys[way].scripts.OnClick(P.keys[way]) P.keys[raid].scripts.OnClick(P.keys[raid])
	for i, face in ipairs(P.faces) do
		eq(face:IsVisible(), i <= (raid == 5 and 21 or 6))
		if face:IsVisible() then local L, T, R, B = world.rect(face) assert(L >= 0 and T >= 0 and R <= 1664 and B <= 768, "on the screen") world.click(face) end
	end
end end
eq(casts, 0)
-- Every way and size has its leather under the faces, and a change of the size shows at once.
local real, smaller, larger = stage, P.keys[6], P.keys[7]
stage = nil
for i = 1, 30 do local name, value = debug.getupvalue(P.Settings and P.Open, i) if name == "paint" then for j = 1, 30 do local n2, v2 = debug.getupvalue(value, j) if n2 == "stage" then stage = v2 end end end end
for _, size in ipairs({ 80, 100, 125, 150 }) do for way = 1, 3 do for _, raid in ipairs({ 4, 5 }) do
	P.keys[way].scripts.OnClick(P.keys[way]) P.keys[raid].scripts.OnClick(P.keys[raid]) ns.Set("healSize", size)
	g = stage.g eq(g.size, 0.8 * size / 100) leather(("%d %%, way %d"):format(size, way), raid == 5)
end end end
larger.scripts.OnClick(larger) eq(ns.Get("healSize"), 150, "the largest") smaller.scripts.OnClick(smaller) eq(ns.Get("healSize"), 145) eq(math.abs(stage.g.size - 1.16) < 1e-9, true)
-- A place with nobody has the size of a friend's: its disc and its ring, for the group, the target and a raid, at every size and place.
for _, size in ipairs({ 80, 100, 125, 150 }) do for way = 1, 3 do for _, raid in ipairs({ 4, 5 }) do
	P.keys[way].scripts.OnClick(P.keys[way]) P.keys[raid].scripts.OnClick(P.keys[raid]) ns.Set("healSize", size)
	local d = 2 * stage.g.r * stage.g.k * stage.g.u
	for i = 1, raid == 5 and 21 or 6 do
		local h, sizes = stage.faces[i], {}
		for n, friend in ipairs({ P.PARTY[i] or P.RAID[i], false }) do
			stage.Pretend(i, friend or nil)
			eq(h.slot:IsShown(), true) eq(h.skin.backdrop:IsShown(), not friend) eq(h.mid:IsShown(), not not friend) eq(h.skin.selected:GetAlpha(), friend and 1 or 0)
			for _, part in ipairs({ "border", "backdrop" }) do local l, t, r, b = world.rect(h.skin[part]) sizes[n .. part] = r - l eq(math.abs(r - l - d) < 0.01 and math.abs(b - t - d) < 0.01, true, ("place %d at %d %%, %s"):format(i, size, part)) end
		end
		-- On the leather, clear of its rim and of the next place.
		eq(d < 2 * (stage.g.r + 10 * stage.g.size) * stage.g.k * stage.g.u, true)
		if i > 1 and i ~= 7 and i ~= 14 then local x, y = centre(P.faces[i]) local x2, y2 = centre(P.faces[i - 1]) eq(math.sqrt((x - x2) ^ 2 + (y - y2) ^ 2) > d, true, ("apart: %d at %d %%"):format(i, size)) end
		stage.Pretend(i, P.PARTY[i] or P.RAID[i])
	end
end end end
ns.Set("healSize", nil) eq(stage.g.size, 0.8) stage = real
-- On a small spell button, never on the main one.
P.keys[1].scripts.OnClick(P.keys[1]) P.keys[4].scripts.OnClick(P.keys[4])
local x, y = centre(P.again) local bx, by = centre(wheel[1]) eq(x, bx) eq(y, by)
world.click(P.again) eq(P.root:IsVisible(), false)
P.Open() world.fight(true) eq(P.root:IsVisible(), false, "gone in a fight") P.Open() eq(P.root:IsVisible(), false) world.fight(false)
io.write("healedit_spec ok\n")
