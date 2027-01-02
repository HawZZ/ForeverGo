-- Run from the repo root: lua app/src/test/lua/haptics_spec.lua
-- A touch on a spell slot flips the beacon press bit (one tap in the app); a failed cast or a red error is not felt. Never rumble. Touch session only.
dofile("app/src/test/lua/guard.lua")

local function eq(a, b, msg)
	if a ~= b then error((msg or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end
end

local session, now = true, 1000
local calls, stops, timers, frames = {}, {}, {}, {}

CreateFrame = function()
	local frame = { events = {}, unitEvents = {}, scripts = {} }
	function frame:RegisterEvent(event) self.events[event] = true end
	function frame:RegisterUnitEvent(event, unit) self.unitEvents[event] = unit end
	function frame:SetScript(name, fn) self.scripts[name] = fn end
	frames[#frames + 1] = frame
	return frame
end
GetTime = function() return now end
C_GamePad = {
	SetVibration = function(...) calls[#calls + 1] = { select("#", ...), (select(1, ...)), (select(2, ...)) } end,
	StopVibration = function(...) stops[#stops + 1] = select("#", ...) end,
}
C_Timer = { After = function(delay, fn) timers[#timers + 1] = { delay, fn } end }

local presses, doubles, strong = 0, 0, 0
local ns = { app = {}, Session = function() return session end, BeaconPress = function() presses = presses + 1 end, BeaconDouble = function() doubles = doubles + 1 end, BeaconStrong = function() strong = strong + 1 end }
assert(loadfile("app/src/main/assets/wow/addons/ForeverGo/Haptics.lua"))("ForeverGo", ns)

local function fire(event, ...)
	for _, frame in ipairs(frames) do
		if frame.events[event] or frame.unitEvents[event] == "player" then frame.scripts.OnEvent(frame, event, ...) end
	end
end

ns.HapticTap()
eq(presses, 1, "a tap flips the press bit")
now = 1000.02
ns.HapticTap()
eq(presses, 1, "a bounce within 0.05 s is one tap")
now = 1000.1
ns.HapticTap()
eq(presses, 2, "quick taps each flip")

for _, event in ipairs({ "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_SUCCEEDED", "UI_ERROR_MESSAGE" }) do
	now = now + 1
	fire(event, "player", { secret = true })
	eq(presses + doubles + strong, 2, event .. ": nothing beside the press")
end
ns.HapticDouble()
eq(doubles, 1, "two taps, when another addon asks")
eq(#calls, 0, "never rumbles")

ns.HapticStrong()
eq(strong, 1, "the strong one")

session = false
now = 1010
ns.HapticTap()
ns.HapticStrong()
eq(strong, 1, "no session: no strong one")
eq(presses, 2, "no session: no tap")

print("haptics_spec: ok")
