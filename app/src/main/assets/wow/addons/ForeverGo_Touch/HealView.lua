local ns = ForeverGoUI
if not (ns and ns.app and ns.Heal and ns.EditBar) then return end
-- What the heal arch (Heal.lua) looks like: the leather band, the faces with their health, the spell and the beam to the friend under the
-- finger. Only textures and plain frames on the secure buttons, so all of it may change in a fight.
-- The faces are ForeverController Tweaks' healer ring places (ForeverControllerTweaks_Rings/View.lua, MIT, same author), scaled up by one
-- factor, in the border of every other round button (ns.Slot). Health, shields and heals are secret values in a fight: they go straight into bars and curves, never compared or added.
local Heal, Slot, look = ns.Heal, ns.Slot, ns.EditBar.look
local View = {}
Heal.View = View

local ART = [[Interface\AddOns\ForeverGo\Art\]]
local CLAMP = "CLAMPTOBLACKADDITIVE"
-- Sizes in the units of the ring they come from; the slot, the whole button, is FACE of them. The meter's art has empty space around it: its
-- ring ends just inside the slot's border. The shield's (tools/heal-arch-art.py) starts just outside it.
local HEAL = { FACE = 40, GLOW = 54, CRIT = 57, PORTRAIT = 26, METER = 45, SHIELD = 46, SKULL = 16, DISPEL = 12, LAYER = 70, ROLE = 13, RIM = 12, CAST = 36 }
local METER_ATLAS, WHITE = "gamepad-targetingradial-target-meterbg-64", [[Interface\Buttons\WHITE8X8]]
-- Dispel type ids 1-4 (GetAuraDispelTypeColor's curve x), their DEBUFF_TYPE_*_COLOR and the raid frames' icons.
local DISPEL = { { "Magic", 0, 129, 255 }, { "Curse", 159, 6, 228 }, { "Disease", 241, 106, 9 }, { "Poison", 123, 199, 0 } }
local ROLE_ATLAS = { TANK = "groupfinder-icon-role-micro-tank", HEALER = "groupfinder-icon-role-micro-heal", DAMAGER = "groupfinder-icon-role-micro-dps" }
-- The raid frames' incoming-heal teal; the tooltip bar's green for a unit without a class.
local MY_HEAL, NO_CLASS, HOSTILE, HOSTILE_NAME = { 11 / 255, 136 / 255, 105 / 255 }, { r = 0, g = 1, b = 0 }, { r = 1, g = 0, b = 0 }, { r = 0.82, g = 0.42, b = 0.38 }
local CRITICAL, DIM, DEAD_SHADE, MISSING_ALPHA, PULSE, HEAL_EVERY = 0.3, 0.45, 0.55, 0.45, 0.5, 0.5
-- A radial bar fills from the bottom; turned by this much it starts at the top.
local TOP = -math.pi
local HEAL_EVENTS = {
	"UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_AURA", "UNIT_PORTRAIT_UPDATE", "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED",
	"UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "UNIT_CONNECTION", "GROUP_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED",
}
-- The leather's picture (tools/heal-arch-art.py) is PICTURE times as wide as the leather, for its rim. STEPS quads make an arc of it.
local PICTURE, STEPS = 112 / 96, 32
-- Names, in the drawing's px: the size is the first number and the second times the arch's size, so a small arch keeps its names legible.
local SCRIM, NAME_ROOM, NAME_GAP, LIT_ROOM = 0.3, 88, 104, 170
local FONT = { S = { 11, 5 }, thumb = { 8, 10 }, raid = { 5, 10 } }
-- As ForeverController Tweaks' SlotView.HealerBadge, for a slot of 30.
local BADGE, BADGE_OUT, SLOT_UNITS = 14, 4, 30

-- A plain value, or nil for a secret one.
local function plain(value)
	if Slot.Secret(value) then return nil end
	return value
end

-- The curves the secret values go through, made once; false where the client lacks them (no pulse and no dispel tint then). rotation:
-- health -> the turn where it ends; critical: 1 under CRITICAL, else 0; glow: dispel type -> its colour; icons[i]: type i opaque.
local curves
local function makeCurves()
	local util, kind = C_CurveUtil, Enum.LuaCurveType
	local rotation = util.CreateCurve()
	rotation:SetType(kind.Linear)
	rotation:AddPoint(0, TOP)
	rotation:AddPoint(1, TOP - 2 * math.pi)
	local critical = util.CreateCurve()
	critical:SetType(kind.Step)
	critical:AddPoint(0, 1)
	critical:AddPoint(CRITICAL, 0)
	local clear, glow, icons = CreateColor(1, 1, 1, 0), util.CreateColorCurve(), {}
	glow:SetType(kind.Step)
	glow:AddPoint(0, clear)
	glow:AddPoint(#DISPEL + 1, clear)
	for i, spec in ipairs(DISPEL) do
		glow:AddPoint(i, CreateColor(spec[2] / 255, spec[3] / 255, spec[4] / 255, 1))
		local icon = util.CreateColorCurve()
		icon:SetType(kind.Step)
		icon:AddPoint(i - 1, clear)
		icon:AddPoint(i, CreateColor(1, 1, 1, 1))
		icon:AddPoint(i + 1, clear)
		icons[i] = icon
	end
	return { rotation = rotation, critical = critical, glow = glow, icons = icons }
end
local function getCurves()
	if curves == nil then
		local ok, made = pcall(makeCurves)
		curves = ok and made or false
	end
	return curves
end
View.Curves = getCurves

-- Incoming heals, no more than the missing health; false without a calculator.
local calculator
local function getCalculator()
	if calculator == nil then
		local ok, made = pcall(function()
			local calc = CreateUnitHealPredictionCalculator()
			calc:SetIncomingHealClampMode(Enum.UnitIncomingHealClampMode.MissingHealth)
			return calc
		end)
		calculator = ok and made or false
	end
	return calculator
end

-- One face ---------------------------------------------------------------------------------------------------------------------------

local function centredTex(parent, layer, size, atlas, sub)
	local t = parent:CreateTexture(nil, layer, nil, sub)
	t:SetSize(size, size)
	t:SetPoint("CENTER")
	if atlas then t:SetAtlas(atlas) end
	return t
end

-- A radial StatusBar, its fill masked to a ring (an atlas, or a file); nil where the client can't.
local function radialBar(parent, size, level, mask, file)
	local bar = CreateFrame("StatusBar", nil, parent)
	bar:SetSize(size, size)
	bar:SetPoint("CENTER")
	bar:SetFrameLevel(level)
	bar:SetStatusBarTexture(WHITE)
	local mode = Enum and Enum.StatusBarRenderMode
	if not (mode and pcall(bar.SetRenderMode, bar, mode.Radial)) then return bar:Hide() end

	local m = bar:CreateMaskTexture()
	m:SetAllPoints(bar)
	if file then m:SetTexture(mask, CLAMP, CLAMP) else m:SetAtlas(mask) end
	bar:GetStatusBarTexture():AddMaskTexture(m)
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(0)
	return bar
end

local function layer(button, depth)
	local f = CreateFrame("Frame", nil, button)
	f:SetSize(HEAL.LAYER, HEAL.LAYER)
	f:SetPoint("CENTER")
	f:SetFrameLevel(button:GetFrameLevel() + depth)
	f:EnableMouse(false)
	return f
end

local function newFace(button)
	local h = { button = button, shade = layer(button, 0), slot = layer(button, 8), back = layer(button, 1), pulse = layer(button, 2), mid = layer(button, 3), bars = layer(button, 4), top = layer(button, 9), text = layer(button, 10), icons = {} }
	h.glow = centredTex(h.back, "BACKGROUND", HEAL.GLOW, "gamepad-targetingradial-target-selected-glow")
	h.glow:SetDesaturated(true)
	-- Critical: the frame's alpha is the secret 0 or 1 from the step curve; the texture's own looping animation pulses.
	-- The dispel glow's art in red: the targeting radial's own red ring (target-incombat) does not show in this client.
	h.crit = centredTex(h.pulse, "ARTWORK", HEAL.CRIT, "gamepad-targetingradial-target-selected-glow")
	h.crit:SetDesaturated(true)
	h.crit:SetVertexColor(1, 0.1, 0.1)
	local group = h.crit:CreateAnimationGroup()
	group:SetLooping("BOUNCE")
	local fade = group:CreateAnimation("Alpha")
	fade:SetFromAlpha(0.25)
	fade:SetToAlpha(1)
	fade:SetDuration(PULSE)
	h.critAnim = group
	-- The border over the health, its shadow under everything. After the skin, whose scripts turn the mouse on.
	h.skin = Slot.Skin(h.slot)
	h.skin.shadow:SetParent(h.shade)
	h.slot:EnableMouse(false)
	h.portrait = centredTex(h.mid, "ARTWORK", HEAL.PORTRAIT)
	h.track = centredTex(h.mid, "OVERLAY", HEAL.METER, METER_ATLAS)
	local level = h.bars:GetFrameLevel()
	h.health = radialBar(h.bars, HEAL.METER, level, METER_ATLAS)
	h.incoming = radialBar(h.bars, HEAL.METER, level + 1, METER_ATLAS)
	h.absorb = radialBar(h.bars, HEAL.METER, level + 2, METER_ATLAS)
	h.shield = radialBar(h.bars, HEAL.SHIELD, level + 3, ART .. "heal-shield-mask.tga", true)
	if h.incoming then h.incoming:SetStatusBarColor(MY_HEAL[1], MY_HEAL[2], MY_HEAL[3]) end
	if h.absorb then
		h.absorb:SetReverseFill(true)
		pcall(h.absorb.SetStatusBarTexture, h.absorb, "raidframe-absorb-fill")
		h.absorb:SetStatusBarColor(1, 1, 1, 0.75)
	end
	if h.shield then pcall(h.shield.SetStatusBarTexture, h.shield, "raidframe-shield-fill") end
	for _, bar in pairs({ health = h.health, shield = h.shield }) do bar:GetStatusBarTexture():SetRotation(TOP) end
	h.skull = centredTex(h.top, "ARTWORK", HEAL.SKULL)
	h.skull:SetTexture([[Interface\TargetingFrame\UI-TargetingFrame-Skull]])
	for i, spec in ipairs(DISPEL) do
		local icon = centredTex(h.top, "ARTWORK", HEAL.DISPEL, "RaidFrame-Icon-Debuff" .. spec[1], 1)
		icon:SetPoint("CENTER", HEAL.RIM, -HEAL.RIM)
		h.icons[i] = icon
	end
	h.role = centredTex(h.top, "OVERLAY", HEAL.ROLE, nil, 1)
	h.role:SetPoint("CENTER", -HEAL.RIM, HEAL.RIM)
	h.name = h.text:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	h.name:SetWordWrap(false)
	h.scaled, h.frames = { h.back, h.pulse, h.mid, h.bars, h.top }, { h.shade, h.back, h.pulse, h.mid, h.bars, h.top }
	return h
end

-- s: what the client says of a unit, or what the preview pretends. Every value but exists, pickable, dead, role and color may be secret.
local function paint(h, s)
	-- A place with nobody is the same slot as a friend's, faint and without the finger's gold border: so it can have no other size.
	Slot.Empty(h.slot, not s.exists)
	h.skin.selected:SetAlpha(s.exists and 1 or 0)
	h.slot:SetAlpha(s.exists and 1 or MISSING_ALPHA)
	for _, f in ipairs(h.frames) do f:SetShown(s.exists) end
	if s.exists then h.critAnim:Play() else h.critAnim:Stop() end
	h.name:SetText(s.name)
	local ink = s.nameColor or s.color or NO_CLASS
	h.name:SetTextColor(ink.r, ink.g, ink.b)
	h.name:SetAlpha(s.exists and 1 or DIM)
	if not s.exists then return end

	local dim, dead, color = s.pickable and 1 or DIM, s.dead, s.color
	s.portrait(h.portrait)
	h.portrait:SetDesaturated(dead)
	local shade = dead and DEAD_SHADE or 1
	h.portrait:SetVertexColor(shade, shade, shade)
	h.skull:SetShown(dead)
	for _, f in ipairs({ h.portrait, h.track, h.bars, h.slot }) do f:SetAlpha(dim) end
	local role = ROLE_ATLAS[s.role or ""]
	h.role:SetShown(role ~= nil)
	if role then h.role:SetAtlas(role) end
	h.role:SetAlpha(dim)
	if h.health then
		h.health:SetStatusBarColor(color.r, color.g, color.b)
		h.health:SetMinMaxValues(0, s.max)
		h.health:SetValue(s.health)
	end
	for _, bar in ipairs({ h.incoming, h.absorb }) do
		bar:SetShown(not dead and s.turns)
		bar:SetMinMaxValues(0, s.max)
		if s.turns then bar:GetStatusBarTexture():SetRotation(s.turn) end
	end
	if h.incoming and s.heals then h.incoming:SetValue(s.incoming) end
	if h.absorb and s.turns then h.absorb:SetValue(s.absorb) end
	if h.shield then
		h.shield:SetShown(not dead)
		h.shield:SetMinMaxValues(0, s.max)
		h.shield:SetValue(s.shield)
	end
	h.pulse:SetShown(s.turns and s.pickable and not dead)
	if s.turns then h.pulse:SetAlpha(s.critical) end
	if s.pickable and s.dispel and pcall(s.dispel, h) then return end

	h.glow:Hide()
	for _, icon in ipairs(h.icons) do icon:Hide() end
end

-- The dispellable debuff (the first one the player can dispel) tints the glow and shows its type's icon.
local function drawDispel(h, unit, c)
	local auras = C_UnitAuras.GetUnitAuras(unit, "HARMFUL|RAID", 1)
	local aura = auras and auras[1]
	h.glow:SetShown(aura ~= nil)
	for _, icon in ipairs(h.icons) do icon:SetShown(aura ~= nil) end
	if not aura then return end

	local id, get = aura.auraInstanceID, C_UnitAuras.GetAuraDispelTypeColor
	h.glow:SetVertexColor(get(unit, id, c.glow):GetRGBA())
	for i, icon in ipairs(h.icons) do icon:SetVertexColor(get(unit, id, c.icons[i]):GetRGBA()) end
end

local function classColor(class) return class and (RAID_CLASS_COLORS or {})[class] or NO_CLASS end

-- harm: the spell can be cast on an enemy.
local function drawUnit(h, unit, harm)
	if not (unit and plain(UnitExists(unit))) then return paint(h, { exists = false, name = "" }) end

	local _, class = UnitClass(unit)
	local friend = not not plain(UnitCanAssist("player", unit))
	local c, calc = getCurves(), getCalculator()
	local color = friend and classColor(plain(class)) or HOSTILE
	local s = { exists = true, pickable = friend or harm and not not plain(UnitCanAttack("player", unit)), dead = not not plain(UnitIsDeadOrGhost(unit)), color = color,
		role = plain(UnitGroupRolesAssigned(unit)), max = UnitHealthMax(unit), health = UnitHealth(unit), shield = UnitGetTotalAbsorbs(unit), turns = not not c,
		nameColor = not friend and HOSTILE_NAME or nil, portrait = function(tex) SetPortraitTexture(tex, unit) end }
	s.name = unit == "player" and YOU or (UnitName(unit))
	if c then
		s.turn, s.critical, s.absorb = UnitHealthPercent(unit, true, c.rotation), UnitHealthPercent(unit, true, c.critical), UnitGetTotalHealAbsorbs(unit)
		s.dispel = function() drawDispel(h, unit, c) end
	end
	if c and calc then
		UnitGetDetailedHealPrediction(unit, "player", calc)
		s.heals, s.incoming = true, (calc:GetIncomingHeals())
	end
	paint(h, s)
end

-- A friend who is not there, for the preview: { name, class, health 0 to 1, role, shield, incoming, dispel = 1 to 4, dead, enemy }, nil for a
-- place with nobody.
local function drawPretend(h, p)
	if not p then return paint(h, { exists = false, name = "" }) end

	local coords = (CLASS_ICON_TCOORDS or {})[p.class] or { 0, 1, 0, 1 }
	paint(h, {
		exists = true, pickable = not p.enemy, dead = not not p.dead, name = p.name, role = p.role, max = 1, health = p.health, shield = p.shield or 0,
		color = p.enemy and HOSTILE or classColor(p.class), nameColor = p.enemy and HOSTILE_NAME or nil,
		turns = true, turn = TOP - 2 * math.pi * p.health, critical = p.health < CRITICAL and 1 or 0, absorb = 0, heals = true, incoming = p.incoming or 0,
		portrait = function(tex)
			tex:SetTexture([[Interface\TargetingFrame\UI-Classes-Circles]])
			tex:SetTexCoord(unpack(coords))
		end,
		dispel = p.dispel and function()
			local spec = DISPEL[p.dispel]
			h.glow:Show()
			h.glow:SetVertexColor(spec[2] / 255, spec[3] / 255, spec[4] / 255, 1)
			for i, icon in ipairs(h.icons) do icon:SetShown(i == p.dispel) end
		end,
	})
end

-- The heal icon -----------------------------------------------------------------------------------------------------------------------------

-- The group finder's green cross, on every button in Heal mode, on the spell of an open arch and on the toolbar.
function View.Badge(owner)
	local t = owner:CreateTexture(nil, "OVERLAY", nil, 7)
	if Slot.Atlas(ROLE_ATLAS.HEALER) then
		t:SetAtlas(ROLE_ATLAS.HEALER)
	else
		t:SetTexture([[Interface\LFGFrame\UI-LFG-ICON-PORTRAITROLES]])
		t:SetTexCoord(20 / 64, 39 / 64, 1 / 64, 20 / 64)
	end
	return t
end

-- Out of the top right corner of a slot (Slot.Skin), for the size it has now.
function View.SizeBadge(badge, slot)
	local u = slot.d / SLOT_UNITS
	badge:SetSize(BADGE * u, BADGE * u)
	badge:SetPoint("TOPRIGHT", slot.box, "TOPRIGHT", BADGE_OUT * u, BADGE_OUT * u)
end

-- From Slotless.Update, for every button of ours.
function Heal.Badge(button)
	local on, slot, badge = button.fgEntry ~= nil and button.fgEntry.heal ~= nil, rawget(button, "fwtSlot"), rawget(button, "fgHeal")
	if not slot or not (on or badge) then return end

	badge = badge or View.Badge(button)
	button.fgHeal = badge
	View.SizeBadge(badge, slot)
	badge:SetShown(on)
end

-- The whole arch ----------------------------------------------------------------------------------------------------------------------------

-- A piece of leather with round ends, of quads that share their edges: it is see-through, so nothing may lie on it twice. 0 steps make a disc.
-- The picture is a half disc on its left and a straight piece on its right. The client's corners: 1 top left, 2 bottom left, 3 top right, 4 bottom right.
local function newLeather(root, steps)
	local quads = {}
	for i = 1, steps + 2 do
		local t = root:CreateTexture(nil, "BORDER")
		t:SetTexture(ART .. "heal-band.tga")
		t:SetTexCoord(i == 1 and 0 or i == steps + 2 and 0.5 or 0.7, i == 1 and 0.5 or i == steps + 2 and 0 or 0.8, 0, 1)
		t:SetSnapToPixelGrid(false)
		t:SetTexelSnappingBias(0)
		t:SetSize(2, 2)
		quads[i] = t
	end

	-- Around x, y with radius R from angle a to b (a the larger), high: half the picture's width. All in units.
	function quads.Lay(x, y, R, a, b, high)
		local function edge(step, push)
			local angle = a + (b - a) * step / math.max(1, steps)
			local c, s = math.cos(angle), math.sin(angle)
			return (R + high) * c - push * s, (R + high) * s + push * c, (R - high) * c - push * s, (R - high) * s + push * c
		end
		for i, t in ipairs(quads) do
			local x1, y1, x2, y2 = edge(math.max(0, i - 2), i == 1 and high or 0)
			local x3, y3, x4, y4 = edge(math.min(steps, i - 1), i == steps + 2 and -high or 0)
			t:ClearAllPoints()
			t:SetPoint("CENTER", root, "BOTTOMLEFT", x, y)
			t:SetVertexOffset(1, x1 + 1, y1 - 1)
			t:SetVertexOffset(2, x2 + 1, y2 + 1)
			t:SetVertexOffset(3, x3 - 1, y3 - 1)
			t:SetVertexOffset(4, x4 - 1, y4 + 1)
		end
	end
	function quads.SetShown(_, on) for _, t in ipairs(quads) do t:SetShown(on) end end

	return quads
end

-- On root (the whole screen), with a button per place and one over the spell: the secure ones, or the preview's own.
function View.New(root, faces, again)
	-- reach: around every face, for the app.
	local stage = { faces = {}, root = root, reach = CreateFrame("Frame", nil, root) }
	local scrim = root:CreateTexture(nil, "BACKGROUND", nil, -8)
	scrim:SetAllPoints(root)
	scrim:SetColorTexture(0, 0, 0, SCRIM)
	local beam = root:CreateTexture(nil, "BACKGROUND", nil, 1)
	beam:SetTexture(ART .. "heal-beam.tga")
	beam:Hide()
	-- The own group's, the target's, and the two outer rows of a raid: the first and last place on each.
	local leather = { { 1, 5 }, { 6, 6 }, { 7, 13 }, { 14, 21 } }
	for _, piece in ipairs(leather) do piece.quads = newLeather(root, piece[1] == piece[2] and 0 or STEPS) end
	stage.leather, stage.beam, stage.again = leather, beam, again
	local slot = Slot.Skin(again)
	stage.badge = View.Badge(again)
	local font = GameFontNormal and GameFontNormal:GetFont() or STANDARD_TEXT_FONT

	for i, button in ipairs(faces) do
		stage.faces[i] = newFace(button)
		button:HookScript("OnEnter", function() stage.Light(i) end)
		button:HookScript("OnLeave", function() if stage.lit == i then stage.Light() end end)
	end

	local function spot(i, g) return Heal.Spot(i, g.raid, g.way, g.x, g.y, g.k, g.R, g.from, g.to, g.r) end

	-- g: what Heal.Solve gave, with raid, size, u (units per px), the spell's place (bx, by) and its size d in px.
	function stage.Lay(g)
		stage.g = g
		stage.Light()
		local u, k, size, raid = g.u, g.k, g.size, g.raid == 1
		local px = k * u
		for i, piece in ipairs(leather) do
			piece.quads:SetShown(raid or i < 3)
			if raid or i < 3 then
				local x, y, a = spot(piece[1], g)
				local _, _, b = spot(piece[2], g)
				local R = math.sqrt((x - g.x) ^ 2 + (y - g.y) ^ 2)
				if i == 2 then R = 0 else x, y = g.x, g.y end
				piece.quads.Lay(x * u, y * u, R * u, math.max(a, b), math.min(a, b), (g.r + 10 * size) * PICTURE * px)
			end
		end
		local text, room = FONT[raid and "raid" or g.way == "S" and "S" or "thumb"], math.min(NAME_ROOM * math.max(1, size), NAME_GAP * size)
		stage.room = room * px
		local l, b, r, t = math.huge, math.huge, 0, 0
		for i = 1, raid and #stage.faces or 6 do
			local x, y = spot(i, g)
			l, b, r, t = math.min(l, x), math.min(b, y), math.max(r, x), math.max(t, y)
		end
		local half = g.r * k
		stage.reach:SetSize((r - l + 2 * half) * u, (t - b + 2 * half) * u)
		stage.reach:ClearAllPoints()
		stage.reach:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", (l - half) * u, (b - half) * u)
		for _, h in ipairs(stage.faces) do
			for _, f in ipairs(h.scaled) do f:SetScale(2 * g.r * px / HEAL.FACE) end
			Slot.Size(h.slot, 2 * g.r * px)
			h.name:SetFont(font, (text[1] + text[2] * size) * px, "OUTLINE")
			h.name:ClearAllPoints()
			h.name:SetPoint("TOP", h.button, "CENTER", 0, -(g.r + 1) * px)
			h.name:SetWidth(stage.room)
		end
		Slot.Size(again, g.d * u)
		View.SizeBadge(stage.badge, slot)
		Slot.Selected(again, true)
	end

	-- entry and square: the tapped button's.
	function stage.Spell(entry, square)
		slot.icon:SetTexture(ns.Slotless.Icon(entry))
		Slot.Shape(again, square)
		Slot.Empty(again, false)
	end

	-- The friend under the finger: the gold border, the beam from the spell, and the whole name where the screen has the room.
	function stage.Light(i)
		local old, h, g = stage.faces[stage.lit], stage.faces[i], stage.g
		if old then
			Slot.Selected(old.slot, false)
			old.name:SetWidth(stage.room)
		end
		stage.lit = i
		beam:SetShown(h ~= nil and g.way == "S")
		if not h then return end

		Slot.Selected(h.slot, true)
		local x, _, angle = spot(i, g)
		local room = math.min(x, root:GetWidth() / g.u - x) / g.k
		if room > LIT_ROOM / 2 and g.raid ~= 1 then h.name:SetWidth(LIT_ROOM * g.k * g.u) end
		if g.way ~= "S" then return end

		-- The picture is for a radius of 215 at size 1.
		local side = 336 * (g.R - 47 * g.size) / 168 * g.k * g.u
		beam:SetSize(side, side)
		beam:ClearAllPoints()
		beam:SetPoint("CENTER", root, "BOTTOMLEFT", g.x * g.u, g.y * g.u)
		beam:SetRotation(angle)
	end

	function stage.Unit(i, unit, harm) drawUnit(stage.faces[i], unit, harm) end
	function stage.Pretend(i, friend) drawPretend(stage.faces[i], friend) end
	return stage
end

-- The real one ----------------------------------------------------------------------------------------------------------------------------

local arch = Heal.arch
local stage = View.New(arch, Heal.faces, Heal.again)
View.stage = stage
-- Under the faces, over what closes the arch.
local pager = Heal.pager
pager.edge, pager.fill = look.fill(pager, "BACKGROUND", look.EDGE), look.fill(pager, "BORDER", look.FILL, 1, ns.Dp(1))
pager.label = look.text(pager, "", "GameFontNormalLarge")
pager.label:SetPoint("CENTER")
local function tapped() if ns.HapticTap then ns.HapticTap() end end
for _, button in ipairs(Heal.faces) do button:HookScript("PostClick", tapped) end
pager:HookScript("PostClick", tapped)

-- The game's own cast animation, on the friend picked last: every place casts the same spell.
local cast = CreateFrame("CheckButton", nil, arch, "ActionButtonTemplate")
Slot.SkinAction(cast)
cast:EnableMouse(false)
cast:SetFrameLevel(arch:GetFrameLevel() + 18)
cast.fgAction = true
ns.Slotless.WireCast(cast)
for _, part in ipairs({ "shadow", "backdrop", "icon", "border", "hover" }) do rawget(cast, "fwtSlot")[part]:SetAlpha(0) end
ns.Slotless.follower = cast

local function source() return _G[arch:GetAttribute("from") or ""] end

local function draw()
	if not stage.g then return end

	local harm = arch:GetAttribute("harm") == 1
	for i, button in ipairs(Heal.faces) do if button:IsShown() then stage.Unit(i, button:GetAttribute("unit"), harm) end end
end

local function lay()
	local from = source()
	if not from then return end

	local function at(name) return arch:GetAttribute(name) end
	stage.Lay({ way = at("way"), raid = at("raid"), x = at("x"), y = at("y"), k = at("k"), R = at("radius"), from = at("first"), to = at("end"), r = at("r"), size = at("size"), bx = at("bx"), by = at("by"), d = at("d"), u = at("u") })
	stage.Spell(from.fgEntry, (rawget(from, "fwtSlot") or {}).square)
	pager.label:SetText(at("page") .. "/2")
	draw()
end

local function follow(place)
	local face = Heal.faces[place]
	cast.fgEntry = face and source() and source().fgEntry or nil
	if not face then return end

	local d = 2 * stage.g.r * stage.g.k * stage.g.u * HEAL.CAST / HEAL.FACE
	cast:SetSize(d, d)
	Slot.Size(cast, d)
	cast:ClearAllPoints()
	cast:SetPoint("CENTER", face, "CENTER")
end

-- Secure code says "drawn" when every place has its unit, and "last" with a tap on a friend.
arch:HookScript("OnAttributeChanged", function(_, name, value)
	if name == "drawn" then lay() elseif name == "last" then follow(value) end
end)

-- Shields and ranges of some units come without an event, so it is drawn twice a second as well. The game's own Edit Mode needs the taps
-- the arch would catch.
local eyes, dirty, since = CreateFrame("Frame", nil, arch), false, 0
eyes:SetScript("OnEvent", function() dirty = true end)
eyes:SetScript("OnUpdate", function(_, dt)
	since = since + dt
	if not dirty and since < HEAL_EVERY then return end

	dirty, since = false, 0
	if ns.EditModeOpen and ns.EditModeOpen() then return Heal.Close() end

	draw()
end)
arch:HookScript("OnShow", function()
	dirty = true
	for _, event in ipairs(HEAL_EVENTS) do pcall(eyes.RegisterEvent, eyes, event) end
	if ns.SetOverlay then ns.SetOverlay("heal", stage.reach, Heal.again) end
end)
arch:HookScript("OnHide", function()
	eyes:UnregisterAllEvents()
	if ns.SetOverlay then ns.SetOverlay("heal") end
	stage.Light()
	-- Hidden, it hears no end of the cast, and would show the old one on the next friend.
	for _, part in ipairs({ "SpellCastAnimFrame", "InterruptDisplay" }) do if cast[part] then cast[part]:Hide() end end
	cast.fgCast = nil
end)
