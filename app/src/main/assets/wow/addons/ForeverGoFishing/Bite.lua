local addon, ns = ...
-- A bite on the player's own line: the app vibrates once, and that is all. Nothing here casts, reels in or presses anything.
-- Once a line, through ForeverGo and never in a fight. With the player's switch off (ns.db.bite, in our window, on at first) nothing runs.
--
-- The game tells addons nothing about a bite, but how loud each sound it plays is. In 14 logged casts the splash was 0.75 to 0.83 of full
-- volume, a throw 1.0, and nothing else came over 0.36 (2026-12-28). Sounds are numbered in the order they start: one of ours at
-- volume 0, stopped at once, gives the newest number, and the ones before it are looked at. With the game's sound off there is no number.
-- ponytail: a splash of another player's bobber right beside ours sounds the same. Nothing the game gives tells them apart.
local EVERY, QUIET, BACK, LOW, HIGH = 0.1, 3, 10, 0.6, 0.95
local SILENT = SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856
local out = false
local ear = CreateFrame("Frame")
ear:Hide()
local began, waited, first, full = 0, 0, nil, 1

local function bite()
	if not (out and ns.db.bite ~= false and ns.Fishing()) then return end

	ear:Hide()
	ns.Go.Vibrate(addon, "strong")
end

local function number(v) return not (issecretvalue and issecretvalue(v)) and tonumber(v) or nil end
local function newest()
	local ok, _, handle = pcall(PlaySound, SILENT, "Master", false, false, nil, 0)
	handle = ok and number(handle)
	if handle then pcall(StopSound, handle) end

	return handle
end

local function listen()
	local now = newest()
	-- The game's sound is off.
	if not now then return ear:Hide() end

	first = first or now
	for n = math.max(first, now - BACK), now - 1 do
		local ok, volume = pcall(C_Sound.GetSoundScaledVolume, n)
		volume = ok and number(volume) or 0
		if volume / full >= LOW and volume / full < HIGH then return bite() end
	end
end
ear:SetScript("OnUpdate", function(_, elapsed)
	waited = waited + elapsed
	if waited < EVERY then return end

	waited = 0
	if GetTime() - began >= QUIET then listen() end
end)

-- The game's numbers are taken to follow the volume in use (Sound.lua may have it up).
local function share(name) return tonumber(GetCVar(name)) or 1 end
local function throw()
	began, waited, first = GetTime(), 0, nil
	full = math.max(share("Sound_MasterVolume") * (ns.Loud() or share("Sound_SFXVolume")), 0.01)
	ear:SetShown(ns.db.bite ~= false)
end

ns.Listen("LINE", function(line)
	if (line == "reel") == out then return end

	out = line == "reel"
	if out then throw() else ear:Hide() end
end)
-- Throw again: a new line without the old one coming in.
ns.Listen("UNIT_SPELLCAST_CHANNEL_START", function(unit) if unit == "player" and out then throw() end end)
