local _, ns = ...
-- Quieter music and a clearer splash while a fishing pole is on: the player's switch in our window, off at first (ns.db.quiet).
-- Temp values only, which the client never saves: without them the player's own volumes are back, after a crash too. The master volume and
-- what the player turned off are left alone, and with the switch off nothing here is read or set. Schmendrick Fishing Forever sets the
-- volumes itself and writes back what it found, so beside it this does nothing.
local DOWN = 0.25
local QUIET, SPLASH = { "Sound_MusicVolume", "Sound_AmbienceVolume", "Sound_DialogVolume" }, "Sound_SFXVolume"

-- name = { own = the player's, set = ours }, while ours is in use.
local held, on = {}, false

local function volume(name) return tonumber(GetCVar(name)) end
local function release(name)
	-- First: the game may tell of the change at once.
	held[name] = nil
	ns.TempCVar(name)
end
local function hold(name, make)
	local own = volume(name)
	if not own or own <= 0 then return end

	held[name] = { own = own, set = make(own) }
	ns.TempCVar(name, ("%.3f"):format(held[name].set))
end

local function set(want)
	if want == on then return end

	on = want
	if on then
		for _, name in ipairs(QUIET) do hold(name, function(own) return own * DOWN end) end
		hold(SPLASH, function() return 1 end)
	else
		for _, name in ipairs({ SPLASH, unpack(QUIET) }) do if held[name] then release(name) end end
	end
end

local function sync() set(ns.db.quiet == true and ns.Fishing() and not ns.Other()) end

-- The splash's volume in use, for what listens to it (Bite.lua); nil when it is the player's own.
function ns.Loud() return held[SPLASH] and held[SPLASH].set or nil end

function ns.Quiet(want)
	if want == nil then return ns.db.quiet == true end

	ns.db.quiet = want or nil
	sync()
end

-- The player moves a volume in the game's options: theirs from now on, until the pole goes on again.
ns.Listen("CVAR_UPDATE", function(name, value)
	local mine, now = held[name], tonumber(value)
	if not (mine and now) or math.abs(now - mine.set) < 0.002 or math.abs(now - mine.own) < 0.002 then return end

	release(name)
end)

-- After a UI load ours can still be there with nobody holding them.
ns.Listen("START", function()
	if not ns.db.quiet then return end

	for _, name in ipairs({ SPLASH, unpack(QUIET) }) do if not held[name] then release(name) end end
end)
ns.Listen("POLE", sync)
