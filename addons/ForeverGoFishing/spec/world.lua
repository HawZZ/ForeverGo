-- The game for the addon's specs: ForeverGo's own test client (app/src/test/lua/grid_world.lua) with the real ForeverGoAPI, and what fishing needs
-- on top. Not a spec itself. The addon's files are loaded as the game does it: after ForeverGo, from the .toc, with their events.
--   local world = dofile("addons/ForeverGoFishing/spec/world.lua")
--   local go = world.start({ main = SWORD, bag = { POLE } })
local DIR = "addons/ForeverGoFishing/"
dofile("app/src/test/lua/guard.lua")
-- Its macro conditions know a "no" before exists and combat only.
local source, n = assert(io.open("app/src/test/lua/grid_world.lua")):read("a"):gsub("elseif value == nil then value = false end", 'elseif one:match("^no") then value = not condition(one:sub(3)) %0', 1)
assert(n == 1)
local world = assert(load(source, "@app/src/test/lua/grid_world.lua"))()
local M = world.methods
for _, file in ipairs({ "Quests", "Upright", "Windows" }) do table.insert(world.FILES, file) end

-- What the frames of this client also have. Show and Hide reach the children.
local function eachVisible(f, script)
	for _, child in ipairs(f:GetChildList({})) do
		if child.shown then
			if child.scripts[script] then child.scripts[script](child) end
			eachVisible(child, script)
		end
	end
end
local show, hide = M.Show, M.Hide
function M:Show()
	if self.shown then return end
	show(self)
	if self.isFrame and self:IsVisible() then eachVisible(self, "OnShow") end
end
function M:Hide()
	if not self.shown then return end
	local was = self:IsVisible()
	hide(self)
	if self.isFrame and was then eachVisible(self, "OnHide") end
end
local setSize = M.SetSize
function M:SetSize(w, h)
	setSize(self, w, h)
	if self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, w, h) end
end
function M:GetSize() return self:GetWidth(), self:GetHeight() end
function M:GetChildren() return table.unpack(self:GetChildList({})) end
function M:GetNumPoints() return #self.points end
function M:GetEffectiveAlpha()
	local a, f = 1, self
	while f do a, f = a * f.alpha, rawget(f, "parent") end
	return a
end
function M:IsObjectType(kind) return self.kind == kind or kind == "Frame" and self.isFrame == true end
function M:GetSourceLocation() return rawget(self, "src") end
function M:IsForbidden() return false end
function M:IsToplevel() return rawget(self, "top") or false end
function M:SetToplevel(v) self.top = v end
function M:Raise() end
function M:Lower() end
function M:GetHitRectInsets() return table.unpack(rawget(self, "hit") or { 0, 0, 0, 0 }) end
function M:RegisterEvent(event)
	if not rawget(self, "events") then self.events = {} end
	self.events[event] = true
end
function M:UnregisterAllEvents() self.events = {} end
-- The game knows which file made a frame.
local create = CreateFrame
function CreateFrame(...)
	local f, by = create(...), debug.getinfo(2, "S").source
	if by:find(DIR, 1, true) and not by:find("/spec/", 1, true) then f.src = "Interface/AddOns/ForeverGoFishing/" .. by:match("[^/]+$") .. ":1" end
	return f
end

-- The rest of the client -------------------------------------------------------------------------------------------------------------
UIPanelWindows, UISpecialFrames, STANDARD_TEXT_FONT, YES, NO = {}, {}, "font", "Yes", "No"
SetOverrideBinding, SetOverrideBindingClick, ClearOverrideBindings, UpdateWindow = function() end, function() end, function() end, function() end
function GetCurrentKeyBoardFocus() end
function issecurevariable() return false end
function UnitIsDeadOrGhost() return world.dead == true end
function GetProfessions() return nil, nil, nil, world.profession end
function GetProfessionInfo() return "Fishing", 1, 143, 150 end
ITEM_SPELL_TRIGGER_ONEQUIP, ERR_FISH_ESCAPED = "Equip:", "Your fish got away!"
-- world.enchant: the temporary one on the main hand. world.usable: item ids the character lacks the skill for are false in it.
C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function(slot) return slot == 16 and world.enchant or nil end }
C_Item.IsUsableItem = function(id) return (world.usable or {})[id] ~= false, false end
local function lines(link) return link and { lines = (world.items[world.idOf(link)] or {}).lines or {} } or nil end
C_TooltipInfo = { GetBagItem = function(bag, slot) return lines(world.bags[bag][slot]) end, GetInventoryItem = function(_, slot) return lines(world.worn[slot]) end }
C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return (world.auras or {})[id] end }
-- cvars: what is saved. temp: over it, and it outlives a UI load.
world.cvars, world.temp, world.reads = {}, {}, 0
function GetCVar(name)
	if name:find("^Sound_") then world.reads = world.reads + 1 end
	return world.temp[name] or world.cvars[name] or name:find("^SoftTargetIcon") and "0" or "1"
end
C_CVar = {
	SetTempCVar = function(name, v) world.temp[name] = v world.fire("CVAR_UPDATE", name, v) end,
	RemoveTempCVar = function(name) world.temp[name] = nil world.fire("CVAR_UPDATE", name, GetCVar(name)) end,
}

-- Whether a temporary value of ours is in use; ForeverGo has its own for the camera.
function world.ours()
	for name in pairs(world.temp) do if name:find("^SoftTarget") or name:find("^Sound_") then return true end end
	return false
end

world.FISHING, world.POLE = "Spell 7620", "|cff|Hitem:20|h[Fishing Pole]|h|r"
function world.wield(link)
	world.worn[16] = link
	world.fire("PLAYER_EQUIPMENT_CHANGED", 16)
end
function world.channel(what) world.channeling = what world.update() world.check() end
function world.tap(f) assert(f:IsVisible(), tostring(f.name) .. " is there") world.click(f) end

-- A Galaxy S26 both ways, and the game's picture on it. New tables each time: ForeverGo changes them when the phone turns.
local function landscape() return { w = 2340, h = 1080, density = 2.8125, heightIn = 2.7, cutout = 34, follows = true } end
local function portrait() return { w = 1080, h = 2340, density = 2.8125, heightIn = 5.9, cutout = 0, top = 34, middle = true, rects = {} } end
function world.turn(on)
	world.resize(on and 628 or 1360, on and 1360 or 628)
	world.click(ForeverGoUprightSwap, on and "UPRIGHT_ON" or "UPRIGHT_OFF")
	world.update()
	world.check()
end
-- The app's window question: its answer.
function world.answer(yes)
	local q = ForeverGoInteractQuestion
	assert(q and q:IsShown(), "the question about Interact")
	if yes == nil then world.click(q.close) else world.click(yes and q.yes or q.no) end
end
-- Our frame in ForeverGo's element.
function world.element(id) return world.named["ForeverGoAddon_forevergofishing_" .. id] end
function world.grid()
	-- items: the cells ForeverGo's own first grid gets.
	local items = {
		s1 = { "R", "B", 9, 6, 3, 3 }, s2 = { "R", "B", 9, 9, 3, 3 }, s3 = { "R", "B", 9, 12, 3, 3 }, s4 = { "R", "B", 6, 12, 3, 3 }, s5 = { "R", "B", 3, 12, 3, 3 },
		s6 = { "R", "B", 12, 6, 3, 3 }, s7 = { "R", "B", 12, 9, 3, 3 }, s8 = { "R", "B", 12, 12, 3, 3 }, s9 = { "R", "B", 12, 15, 3, 3 }, s10 = { "R", "B", 9, 15, 3, 3 },
		s11 = { "R", "B", 6, 15, 3, 3 }, s12 = { "R", "B", 3, 15, 3, 3 }, s13 = { "R", "B", 15, 6, 3, 3 }, s14 = { "R", "B", 15, 9, 3, 3 }, s15 = { "R", "B", 15, 12, 3, 3 },
		s16 = { "R", "B", 15, 15, 3, 3 }, s17 = { "R", "B", 18, 6, 3, 3 }, s18 = { "R", "B", 18, 9, 3, 3 }, s19 = { "R", "B", 18, 12, 3, 3 }, s20 = { "R", "B", 18, 15, 3, 3 },
		s21 = { "R", "B", 21, 6, 3, 3 }, s22 = { "R", "B", 21, 9, 3, 3 }, s23 = { "R", "B", 21, 12, 3, 3 }, s24 = { "R", "B", 21, 15, 3, 3 }, bags = { "R", "B", 4, 0, 3, 3 },
		clear = { "R", "B", 0, 6, 3, 3 }, enemy = { "R", "B", 0, 12, 3, 3 }, friend = { "R", "B", 0, 9, 3, 3 }, main = { "R", "B", 3, 6, 6, 6 }, page = { "R", "B", 0, 15, 3, 3 },
	}
	return { mode = "grid", buttonPlaces = 4, quickSeed = 1, quick = { n = 0, slotless = 1 }, wheelSets = { v = 1, migrated = 1 }, grid = { v = 3, pages = 2, items = items, hidden = {}, targetOnly = {}, rev = 1, sets = { [1] = { { kind = "spell", id = 101, name = "Spell 101" } } } } }
end
world.text = function(v)
	if type(v) ~= "table" then return tostring(v) end
	local keys, out = {}, {}
	for k in pairs(v) do keys[#keys + 1] = tostring(k) end
	table.sort(keys)
	for _, k in ipairs(keys) do out[#out + 1] = k .. "=" .. world.text(v[k] == nil and v[tonumber(k)] or v[k]) end
	return "{" .. table.concat(out, ",") .. "}"
end

local function files()
	local out = {}
	for line in io.lines(DIR .. "ForeverGoFishing.toc") do out[#out + 1] = line:match("^(%w+%.lua)%s*$") end
	return out
end
-- main, off, armor, bag, size, counts: what the character has. reload: a UI load, not a login. allow: true or false, what the player said about
-- Interact. fishingDb, fishingChar: the addon's saved data. go: ForeverGo's boot values. old: what ForeverGo is without the API. addons: loaded ones. frames: makes some of
-- the game's own before ForeverGo loads.
-- Returns the addon's own table and ForeverGo's.
function world.start(o)
	o = o or {}
	world.enchant, world.counts, world.usable, world.auras, world.dead, world.profession = nil, o.counts or {}, {}, {}, false, 4
	world.worn, world.bags, world.sizes = { [16] = o.main, [17] = o.off }, { [0] = o.bag or {} }, { [0] = o.size or 16 }
	world.target = false
	for slot, link in pairs(o.armor or {}) do world.worn[slot] = link end
	world.items[20] = world.items[20] or { sub = 20 }
	world.addons = { ForeverGoFishing = true, forevergofishing = true }
	for _, name in ipairs(o.addons or {}) do world.addons[name] = true end
	world.errors, world.red = {}, nil
	-- An error is one of the spec's too, and at the end of the run at the latest.
	local handler = function(text) world.errors[#world.errors + 1] = text io.stderr:write("error: ", tostring(text), "\n") end
	function geterrorhandler() return handler end
	function seterrorhandler(fn) handler = fn end
	ForeverGoUprightSwap, ForeverGoInteractQuestion = nil, nil
	ForeverGoFishingDB, ForeverGoFishingCharDB = o.fishingDb, o.fishingChar
	local go, mine = o.go or {}, {}
	if o.allow ~= nil then
		go.db = go.db or {}
		go.db.interactKeys = { forevergofishing = { allow = o.allow, name = "ForeverGo Fishing" } }
	end
	local function setup(n)
		n.Hub = { AddPage = function() end, Refresh = function() end, Open = function() end, Close = function() end, IsOpen = function() return false end }
		n.ChatOpen = function() return world.chat == true end
		n.app.signal = { asks = 1, controls = true, digits = true, voice = true, areas = true, interact = o.key ~= false or nil }
		local fire, first = n.Fire, true
		n.Fire = function(event, ...)
			if first and event == "PLAYER_ENTERING_WORLD" then
				first = false
				return n.Fire(event, not o.reload, not not o.reload)
			end
			fire(event, ...)
			if event == "PLAYER_LOGIN" then
				if o.old then ForeverGoAPI = nil end
				if o.desktop then n.SetSession(false, "pad") end
				for _, file in ipairs(files()) do assert(loadfile(DIR .. file))("ForeverGoFishing", mine) end
			end
			for i = 1, #world.frames do
				local f = world.frames[i]
				local src = rawget(f, "src")
				if src and src:find("ForeverGoFishing", 1, true) and rawget(f, "events") and f.events[event] then f.scripts.OnEvent(f, event, ...) end
			end
		end
	end
	local ns = world.boot({ char = go.char, db = go.db, forms = go.forms, screen = o.upright and portrait() or landscape(), pixels = o.upright and { 628, 1360 } or { 1360, 628 }, screens = { o.upright and landscape() or portrait() }, portrait = true, frames = o.frames,
		core = { "Line", "Control", "Beacon", "Haptics", "API" }, setup = setup })
	function UIErrorsFrame:AddMessage(text) world.red = text end
	world.fine()
	return mine, ns
end
function world.fine()
	world.check()
	assert(#world.errors == 0, world.errors[1])
end

return world
