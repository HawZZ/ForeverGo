local _, ns = ...
if not ns.app then return end
-- The zoom by situation: closer or farther in fights, on a mount, in dungeons and while talking, and back to where the player had it after.
-- Every part is off at first (ns.Camera, the hub's Camera page). One call of the game's own zoom each way, which it glides by itself and which
-- works in a fight too; never while a finger drags the camera.
--
-- The player's own zoom wins: whatever is going on then is left alone until it ends, and nothing goes back after it.
--
-- The client saves the distance for each character, also in the middle of a situation. So ns.char keeps the way back: back, the distance
-- before; at, where the camera was put; on, the situations at that time; hands, those the player zoomed in.
--
-- A zoom by hand is seen from the distance: nothing of the game's is hooked (the core runs in controller mode too, forbidden_spec.lua).
local Camera = ns.Camera
-- Yards. TALK: close, with the character still whole beside the window.
local YARDS, TALK = { near = 8, middle = 16, far = 28 }, 6
local YARDS_PER_FACTOR, DEFAULT_FACTOR = 15, 1.9
-- GLIDE: no second zoom before the first has arrived. AFTER_FIGHT: the next enemy is often a moment away. A quest window closes and opens
-- again between two pages.
local GLIDE, AFTER_FIGHT, AFTER_TALK, SETTLE = 1.5, 4, 0.8, 0.3
local SMALL, BY_HAND = 0.5, 1
local DUNGEONS = { party = true, raid = true, scenario = true }
local WINDOWS = { "GossipFrame", "QuestFrame", "MerchantFrame", "ClassTrainerFrame" }

local fight, fights, talks, busy, waiting = false, 0, 0, 0, false

local function level(id)
	if id == "Talk" then return ns.Get("cameraTalk") and TALK or nil end

	return YARDS[ns.Get("camera" .. id)]
end

local ORDER = { "Talk", "Fight", "Mount", "Dungeon" }
local ACTIVE = {
	Talk = function() return Camera.talking end,
	Fight = function() return fight end,
	Mount = function() return IsMounted() and not UnitOnTaxi("player") end,
	Dungeon = function()
		local _, kind = IsInInstance()
		return DUNGEONS[kind]
	end,
}

local function distance()
	local ok, yards = pcall(function() return GetCameraZoom() + 0 end)
	return ok and yards or nil
end

local function zoomTo(from, to)
	to = math.min(to, (tonumber(GetCVar("cameraDistanceMaxZoomFactor")) or DEFAULT_FACTOR) * YARDS_PER_FACTOR)
	if math.abs(to - from) < SMALL then return from end

	busy = GetTime() + GLIDE
	pcall(to > from and CameraZoomOut or CameraZoomIn, math.abs(to - from))
	return to
end

local function step()
	if not (Camera.Allowed() and ns.char) then return end

	local state, on, top = ns.char.cameraZoom, {}, nil
	for _, id in ipairs(ORDER) do
		if level(id) and ACTIVE[id]() then on[id], top = true, top or id end
	end
	-- The end of the drag comes back here.
	if not (top or state) or Camera.Dragging() then return end

	local left = busy - GetTime()
	if left > 0 then
		if waiting then return end

		waiting = true
		return C_Timer.After(left, function()
			waiting = false
			step()
		end)
	end
	local now = distance()
	if not now then return end

	state = state or { on = {}, hands = {} }
	if state.at and math.abs(now - state.at) > BY_HAND then
		state.back = nil
		for id in pairs(state.on) do state.hands[id] = true end
	end
	for id in pairs(state.hands) do if not on[id] then state.hands[id] = nil end end
	state.on, ns.char.cameraZoom = on, top and state or nil
	if top and not state.hands[top] then
		state.back = state.back or now
		state.at = zoomTo(now, level(top))
		return
	end
	state.at = zoomTo(now, state.back or now)
	state.back = nil
end

-- Talking ----------------------------------------------------------------------------------------------------------------

-- The character stands in the middle: a window that reaches it would hide it, as every one does on an upright screen.
local function free()
	if ns.Upright() then return false end

	local scale = UIParent:GetEffectiveScale()
	for _, name in ipairs(WINDOWS) do
		local frame = _G[name]
		local right = frame and frame:IsShown() and frame:GetRight()
		if right and right * frame:GetEffectiveScale() / scale > UIParent:GetWidth() * 0.46 then return false end
	end
	return true
end

local function talk(on)
	if not not Camera.talking == on then return end

	Camera.talking = on
	Camera.Sync()
	step()
end

-- After the window has found its place.
local function opened()
	talks = talks + 1
	if not ns.Get("cameraTalk") then return end

	local mine = talks
	C_Timer.After(SETTLE, function() if mine == talks and Camera.Allowed() and UnitExists("npc") and free() then talk(true) end end)
end

local function closed()
	talks = talks + 1
	if not Camera.talking then return end

	local mine = talks
	C_Timer.After(AFTER_TALK, function() if mine == talks then talk(false) end end)
end
for _, event in ipairs({ "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE", "MERCHANT_SHOW", "TRAINER_SHOW" }) do ns.Listen(event, opened) end
for _, event in ipairs({ "GOSSIP_CLOSED", "QUEST_FINISHED", "MERCHANT_CLOSED", "TRAINER_CLOSED" }) do ns.Listen(event, closed) end

-- Events -----------------------------------------------------------------------------------------------------------------

ns.Listen("PLAYER_REGEN_DISABLED", function()
	fight, fights = true, fights + 1
	talk(false)
	step()
end)
ns.Listen("PLAYER_REGEN_ENABLED", function()
	if not fight then return end

	local mine = fights
	C_Timer.After(AFTER_FIGHT, function()
		if mine ~= fights then return end

		fight = false
		step()
	end)
end)
ns.Listen("PLAYER_ENTERING_WORLD", function()
	fight, fights, talks, Camera.talking = InCombatLockdown(), fights + 1, talks + 1, false
	Camera.Sync()
	-- The camera has its distance a moment after the loading screen.
	C_Timer.After(GLIDE, step)
end)
for _, event in ipairs({ "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_STOPPED_LOOKING", "PLAYER_STOPPED_TURNING", "FWT_ENABLED" }) do ns.Listen(event, function() step() end) end
ns.Listen("FWT_SCREEN", function() if ns.Upright() then talk(false) end end)
ns.Listen("FWT_SETTING", function(key)
	if key == "cameraTalk" and not ns.Get(key) then talk(false) end
	if key:find("^camera") then step() end
end)
