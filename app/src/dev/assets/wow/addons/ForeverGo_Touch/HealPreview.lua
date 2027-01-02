local ns = ForeverGoUI
if not (ns and ns.app and ns.Heal and ns.Heal.View) then return end
-- Dev builds only (this folder is no part of a release, and TouchAddonInstaller adds the file to the .toc where it is): the heal arch with
-- friends who are not there, at each of its three places, for a party and a raid of 20. The same drawing and the same places as the real one,
-- on plain frames of its own: there is no secure button and no spell in it, so nothing here can cast. The heal spell is always one of the small
-- spell buttons, never the main button.
local Heal, look, T = ns.Heal, ns.EditBar.look, ns.Heal.T
local Preview = { way = "spell" }
ns.HealPreview = Preview

local PARTY = {
	{ name = YOU or "You", class = "PALADIN", health = 1, role = "HEALER", shield = 0.14 },
	{ name = "Borin", class = "WARRIOR", health = 0.63, role = "TANK", shield = 0.38, dispel = 1 },
	{ name = "Elara", class = "MAGE", health = 0.16, role = "DAMAGER" },
	{ name = "Kess", class = "ROGUE", health = 0.5, role = "DAMAGER", incoming = 0.27 },
	{ name = "Tamsin", class = "HUNTER", health = 0.66, role = "DAMAGER", dispel = 4 },
	{ name = "Wolf", class = "WARRIOR", health = 0.79, enemy = true },
}
local RAID = {}
for i, p in ipairs(PARTY) do RAID[i] = p end
local CLASSES, HEALTH = { "WARRIOR", "HUNTER", "DRUID", "ROGUE", "MAGE", "PALADIN" }, { 0.9, 0.74, 1, 0.55, 0.88, 1, 0.21, 0.97, 0.8, 1, 0.62, 0.91, 1, 0.85, 0 }
for i, name in ipairs({ "Orla", "Dain", "Mirel", "Joss", "Petra", "Ulric", "Senna", "Brom", "Lyra", "Cade", "Wynn", "Thora", "Finn", "Isolde", "Rurik" }) do
	RAID[6 + i] = { name = name, class = CLASSES[(i - 1) % 6 + 1], health = HEALTH[i], dead = HEALTH[i] == 0 }
end
Preview.PARTY, Preview.RAID = PARTY, RAID

-- The small spell button to stand in for: its place in px, size and entry. Without one on the screen, where the drawing has it.
local function example()
	local u, lists = Heal.Px(), { ns.SpellBar().buttons, ns.Buttons.quick }
	for _, list in ipairs(lists) do
		for _, button in ipairs(list) do
			local entry = button.fgEntry
			if entry and entry.kind == "spell" and button:IsVisible() and button:GetCenter() then
				local k, x, y = button:GetEffectiveScale() / UIParent:GetEffectiveScale(), button:GetCenter()
				return x * k / u, y * k / u, button:GetWidth() * k / u, entry, (rawget(button, "fwtSlot") or {}).square
			end
		end
	end
	local w = Heal.Room()
	return w - 307, 247, 64, { kind = "spell", id = 2050, name = "Lesser Heal" }
end

local root, stage, keys
local function paint()
	local raid = Preview.raid and 1 or 0
	local x, y, d, entry, square = example()
	local w, h, cutL, cutR = Heal.Room()
	local u = Heal.Px()
	local way, cx, cy, k, R, from, to, r = Heal.Solve(({ spell = "S", right = "R", left = "L" })[Preview.way], raid, x, y, w, h, cutL, cutR, Heal.Size())
	local friends = Preview.raid and RAID or PARTY
	for i, face in ipairs(Preview.faces) do
		face:SetShown(friends[i] ~= nil)
		if friends[i] then
			local fx, fy = Heal.Spot(i, raid, way, cx, cy, k, R, from, to, r)
			face:SetSize(2 * r * k * u, 2 * r * k * u)
			face:ClearAllPoints()
			face:SetPoint("CENTER", root, "BOTTOMLEFT", fx * u, fy * u)
			stage.Pretend(i, friends[i])
		end
	end
	Preview.again:SetSize(d * u, d * u)
	Preview.again:ClearAllPoints()
	Preview.again:SetPoint("CENTER", root, "BOTTOMLEFT", x * u, y * u)
	stage.Lay({ way = way, raid = raid, x = cx, y = cy, k = k, R = R, from = from, to = to, r = r, size = Heal.Size(), d = d, u = u })
	stage.Spell(entry, square)
	for _, key in ipairs(keys) do key:Set(key.on()) end
end

local function build()
	if root then return end

	root = CreateFrame("Button", "ForeverywhereTouchHealPreview", UIParent)
	root:SetFrameStrata("DIALOG")
	root:SetAllPoints(UIParent)
	root:Hide()
	root:SetScript("OnClick", function() Preview.Close() end)
	Preview.root, Preview.faces, Preview.again = root, {}, CreateFrame("Button", nil, root)
	Preview.again:SetFrameLevel(root:GetFrameLevel() + 5)
	Preview.again:SetScript("OnClick", function() Preview.Close() end)
	for i = 1, #RAID do
		local face = CreateFrame("Button", nil, root)
		face:SetFrameLevel(root:GetFrameLevel() + 10)
		Preview.faces[i] = face
	end
	stage = Heal.View.New(root, Preview.faces, Preview.again)
	local row, x = CreateFrame("Frame", nil, root), 0
	-- Under the app's status box.
	row:SetPoint("TOP", root, "TOP", 0, -ns.Dp(34))
	row:SetFrameLevel(root:GetFrameLevel() + 40)
	keys = {}
	local function key(label, on, pick)
		local b = look.button(row, label, function() pick() paint() end)
		b:SetPoint("LEFT", row, "LEFT", x, 0)
		b.on = on
		x, keys[#keys + 1] = x + b:GetWidth() + ns.Dp(4), b
	end
	for _, way in ipairs({ "spell", "right", "left" }) do key(T[way], function() return Preview.way == way end, function() Preview.way = way end) end
	key("Party", function() return not Preview.raid end, function() Preview.raid = false end)
	key("Raid of 20", function() return Preview.raid end, function() Preview.raid = true end)
	-- The settings are closed while this is open, so their Size is here too.
	local function size(by) return function() ns.Set("healSize", math.max(80, math.min(150, ns.Get("healSize") + by))) end end
	key("-", function() return false end, size(-5))
	key("+", function() return false end, size(5))
	row:SetSize(x, ns.Dp(look.ROW))
	Preview.keys = keys
end

function Preview.Open()
	if InCombatLockdown() then return end

	build()
	if ns.Hub.Close then ns.Hub.Close() end
	root:Show()
	paint()
	if ns.SetOverlay then ns.SetOverlay("preview", root) end
end

function Preview.Close()
	if not (root and root:IsShown()) then return end

	root:Hide()
	if ns.SetOverlay then ns.SetOverlay("preview") end
end

-- In the Heal mode settings (HubWheel.lua, page heal).
function Preview.Settings(ui) ui.Button("Preview", Preview.Open) end

ns.Listen("FWT_SETTING", function(key) if key == "healSize" and root and root:IsShown() then paint() end end)
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "FWT_SCREEN", "FWT_EDIT", "FWT_ENABLED", "PLAYER_LEAVING_WORLD" }) do ns.Listen(event, Preview.Close) end
