local _, ns = ...
if not ns.app then return end

-- Touch haptics ride the beacon (the game drops gamepad rumble while the mouse is its active input, and a touch is a mouse
-- click): a press of one of our buttons flips the press bit (one tap in the app, like its Jump button), and ns.HapticStrong, for what
-- a player must feel while tapping, flips the strong one (one short pulse, more than a tap). None of them says what it is for.
-- A failed cast has none of its own: the press was felt already (the owner, 2027-01-01).
local TAP_GAP = 0.05
local lastTap = 0

function ns.HapticTap()
	if not (ns.Session() and ns.BeaconPress) or GetTime() - lastTap < TAP_GAP then return end

	lastTap = GetTime()
	ns.BeaconPress()
end

function ns.HapticStrong() if ns.Session() and ns.BeaconStrong then ns.BeaconStrong() end end

-- Two taps, for another addon only (API.lua).
function ns.HapticDouble() ns.BeaconDouble() end
