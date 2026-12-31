local ns = ForeverGoUI
if not (ns and ns.app and ns.app.fishing) then return end
-- Fishing on the wheel's main button while a pole is on (Pole.lua). On the grid, or with the wheel hidden, no button of the player's changes: Fish
-- is a button of its own in the row (Row.lua, Fish.lua), and only the reel-in on it uses what is here.
--
-- Without a target, out of a fight, the app's Use view lies over it (Beacon.lua) and sends KEY once for each tap. A state
-- driver binds KEY to a cast of Fishing, or, while Fishing is being channelled, to the game's own Interact with Target. So a tap is one
-- action of the player's, and nothing here casts, reels in, repeats or runs on a timer. It knows only whether the
-- player channels. A reel-in the game refuses ("too far") changes nothing: the next tap tries again, or casts once the
-- line is in. With a target, in a fight, or without the profession, the main button is the wheel's own.
local KEY, FISHING, ICON = "CTRL-SHIFT-F8", 7620, [[Interface\Icons\Trade_Fishing]]

-- KEY's cast. On the press only: the release of the tap that reeled in comes when KEY is bound here again, and must not cast.
local cast = CreateFrame("Button", "ForeverGoFishingKey", UIParent, "SecureActionButtonTemplate")
cast:RegisterForClicks("AnyDown")
cast:SetAttribute("useOnKeyDown", true)
cast:SetAttribute("type", "macro")

local root = CreateFrame("Frame", "ForeverGoFishing", UIParent, "SecureHandlerStateTemplate")
root:SetAttribute("key", KEY)
-- The app sends KEY as long as the last picture it read says so (Beacon.lua), so without Fishing on the button it is what its Use view always is.
root:SetAttribute("_onstate-line", [[
	self:SetBinding(true, self:GetAttribute("key"), newstate == "fish" and "CLICK ForeverGoFishingKey:LeftButton" or "INTERACTTARGET")
]])

local LINES = { fish = { icon = ICON, caption = "Fish" }, reel = { icon = ICON, caption = "Reel in" } }
local function state() return ns.Fishing() and root:GetAttribute("state-line") or nil end
-- Whether the main button fishes. Else the row has a button for it.
function ns.MainFishes() return ns.Wheel.Shown() and not ns.Grid.On() end
-- What the main button is instead of the wheel's own, or nil (Context.lua).
function ns.MainLine() return ns.MainFishes() and LINES[state()] or nil end
-- The row's Fish button while a tap on it has to reel in: only the game's own key can, so the app lays its Use view over it (Beacon.lua).
function ns.KeyFrame()
	local fish = _G.ForeverGoFishingFish
	return state() == "reel" and not ns.MainFishes() and fish and fish:IsVisible() and fish or nil
end

-- Interact with Target finds a bobber a long cast put far out. Only while a tap can reach for one: with a target or in a fight the wheel's
-- main button would look that far too. Not changed in a fight. Schmendrick Fishing Forever sets these itself and writes back what it found:
-- it would keep ours for good.
-- FEEL: it takes what lies before the player with no target picked, farther out and wider than the client's gamepad setup (arc 1, 20 yards),
-- and over it the game draws its own icon, twice as large as in that setup.
local FEEL = {
	SoftTargetInteract = "3", SoftTargetInteractArc = "2", SoftTargetInteractRange = "40", SoftTargetIconInteract = "1", SoftTargetIconGameObject = "1", SoftTargetNameplateSize = "40",
}
local far = false
function ns.FishingOther() return C_AddOns.IsAddOnLoaded("SchmendrickFishingForever") end
local function feel(line)
	if InCombatLockdown() then return end

	local want = ns.Fishing() and ns.Session() and LINES[line] ~= nil and not ns.FishingOther()
	if want == far then return end

	far = want
	for name, value in pairs(FEEL) do ns.TempCVar(name, far and value or nil) end
end
root:HookScript("OnAttributeChanged", function(_, name, line)
	if name ~= "state-line" then return end

	feel(line)
	ns.Context.Paint()
	ns.BeaconRefresh()
end)
ns.Listen("PLAYER_REGEN_DISABLED", function()
	if root:GetAttribute("state-line") == "fish" then feel() end
end)

local function known() return GetProfessions ~= nil and select(4, GetProfessions()) ~= nil end

-- By name, which casts the highest rank the player has.
local learned, up = false, nil
local function learn()
	local spell = known() and C_Spell.GetSpellName(FISHING) or nil
	if spell == learned and ns.Fishing() == up then return end

	learned, up = spell, ns.Fishing()
	cast:SetAttribute("macrotext", spell and "/cast " .. spell or nil)
	RegisterStateDriver(root, "line", spell and up and ("[@target,noexists,channeling:%s] reel; [@target,noexists,nocombat] fish; none"):format(spell) or "none")
end
learn()

local function sync()
	learn()
	feel(root:GetAttribute("state-line"))
	ns.Context.Paint()
	if ns.BeaconRefresh then ns.BeaconRefresh() end
end
for _, event in ipairs({ "FWT_POLE", "FWT_READY", "FWT_SCREEN", "FWT_ENABLED", "FWT_GRID", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }) do
	ns.Listen(event, function() ns.AfterCombat("fishing:button", sync) end)
end
ns.Listen("FWT_LAYOUT", function(id) if id == "wheel" then ns.AfterCombat("fishing:button", sync) end end)
for _, event in ipairs({ "SKILL_LINES_CHANGED", "SPELLS_CHANGED" }) do
	ns.Listen(event, function() ns.AfterCombat("fishing:learn", learn) end)
end
