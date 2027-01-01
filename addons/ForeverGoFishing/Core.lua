local addon, ns = ...
-- ForeverGo Fishing uses ForeverGo only through ForeverGoAPI, here ns.Go. This file has the start, the events and what waits for the end of a
-- fight.
-- Own signals: LOGIN the world is there (isInitialLogin, isReloadingUi), START everything may begin, FIGHT one begins (before the lockdown), POLE ns.Fishing() changed (Pole.lua),
-- LINE fish, reel or none (Main.lua), PUTTING a lure is being put on, LURE whether one is due changed (Lure.lua), CATCH the counts changed (Catches.lua),
-- MODE ForeverGo's mode changed and the UI load is still to come (Pole.lua).
local T, OLD = ns.T, "ForeverGo_Fishing"
local heard, waiting = {}, {}
local started, entered = false, false
local frame = CreateFrame("Frame")

function ns.Listen(event, fn)
	if not heard[event] then heard[event] = {} end
	table.insert(heard[event], fn)
end
function ns.Fire(event, ...) for _, fn in ipairs(heard[event] or {}) do xpcall(fn, geterrorhandler(), ...) end end

-- Now, or once after the fight; the last fn of a key counts.
function ns.AfterCombat(key, fn)
	if InCombatLockdown() then waiting[key] = fn else fn() end
end

-- A temporary value over the player's own, which the client never saves; nil takes it away.
function ns.TempCVar(name, value)
	if value then pcall(C_CVar.SetTempCVar, name, value) else pcall(C_CVar.RemoveTempCVar, name) end
end

-- By name, which casts the highest rank the player has; nil without the profession.
function ns.Spell() return GetProfessions and select(4, GetProfessions()) and C_Spell.GetSpellName(7620) or nil end
-- It sets the same volumes, targets and display, and writes back what it found: ours would stay for good.
function ns.Other() return C_AddOns.IsAddOnLoaded("SchmendrickFishingForever") end

local function start()
	started = true
	for event in pairs(heard) do if event:find("_") then frame:RegisterEvent(event) end end
	ns.Fire("START")
end

local function login()
	local Go = ForeverGoAPI
	if not (Go and Go.Supports("SetMainAction")) or C_AddOns.IsAddOnLoaded(OLD) then
		frame:UnregisterAllEvents()
		return print(T.needs)
	end
	-- Another mode loads the interface again.
	if Go.GetMode() ~= "touch" then return frame:UnregisterAllEvents() end

	ForeverGoFishingDB, ForeverGoFishingCharDB = ForeverGoFishingDB or {}, ForeverGoFishingCharDB or {}
	ns.Go, ns.db, ns.char = Go, ForeverGoFishingDB, ForeverGoFishingCharDB
	-- From 0.8.0, which had a warning to accept.
	ns.db.accepted, ns.db.warned = nil, nil
	ns.Menu()
	ns.AfterCombat("start", start)
end

local function flush()
	local due = waiting
	waiting = {}
	for _, fn in pairs(due) do xpcall(fn, geterrorhandler()) end
end

frame:SetScript("OnEvent", function(_, event, ...)
	if event == "PLAYER_LOGIN" then return login() end

	if event == "PLAYER_REGEN_DISABLED" then ns.Fire("FIGHT") end
	if event == "PLAYER_REGEN_ENABLED" then flush() end
	if event == "PLAYER_ENTERING_WORLD" and not entered then
		entered = true
		ns.Fire("LOGIN", ...)
	end
	if started then ns.Fire(event, ...) end
end)
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do frame:RegisterEvent(event) end
