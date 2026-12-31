local ns = ForeverGoUI
if not (ns and ns.app) then return end
-- What other addons offer for the Spellwheel's main button (ForeverGoAPI.SetMainAction, whose checks are in API.lua). Wheel.lua's selector
-- has the last offer that may stand and runs it, never in a fight. The others wait here. On the grid, or with the wheel hidden, no button
-- of the player's changes, so all of them wait.
local WHAT = "SetMainAction"
local Offer = {}
ns.MainOffer = Offer

-- { who, list, key (one of them is Interact), state, reason }, in the order they came. standing: the one in the selector, installed: its list.
local offers, standing, installed = {}, nil, nil
local started, available, small = false, nil, false

function Offer.Available() return ns.Session() and ns.Wheel.Shown() and not ns.Grid.On() end

-- The action on the button now, for its picture (Context.lua).
function Offer.Shown() return installed and installed[tonumber(ns.Wheel.Picked()) or 0] or nil end
-- Who it is from, when a tap on it is Interact.
function Offer.KeyOwner()
	local action = Offer.Shown()
	return action and action.key and standing and standing.who or nil
end

local function find(who) for i, offer in ipairs(offers) do if offer.who == who then return offer, i end end end

local function install(offer)
	standing, installed = offer, offer and offer.list
	local rule = {}
	for i, action in ipairs(installed or {}) do rule[i] = ("%s %d; "):format(action.when, i) end
	ns.Wheel.SetOffer(installed, offer and "[combat] own; " .. table.concat(rule) .. "own" or nil)
	ns.Context.Paint()
end

local function sync()
	available = Offer.Available()
	small = available and Offer.AnyKey() and ns.InteractKey.MainSmall()
	local top
	for i = #offers, 1, -1 do
		local offer = offers[i]
		local asked = offer.key and not ns.InteractKey.Allowed(offer.who)
		offer.lacks = asked and "asked" or not available and "hidden" or offer.key and small and "size" or nil
		if not offer.lacks and not top then top = offer end
	end
	if top ~= standing or top and top.list ~= installed then install(top) end

	local told = {}
	for i, offer in ipairs(offers) do
		local reason = offer.lacks
		local state = reason and "waiting" or offer == top and "active" or "displaced"
		if state ~= offer.state or reason ~= offer.reason then told[#told + 1] = offer end
		offer.state, offer.reason = state, reason
	end
	for _, offer in ipairs(told) do
		-- What stands at once is the answer of the call itself.
		local quiet = offer.quiet and offer.state == "active"
		offer.quiet = nil
		if not quiet then ns.AddonStatus(offer.who, WHAT, offer.state, offer.reason) end
	end
end
-- From InteractKey.lua's look: the main button may be too small for Interact, or large enough again.
function Offer.Look()
	if started and available and Offer.AnyKey() and ns.InteractKey.MainSmall() ~= small then Offer.Sync() end
end
function Offer.Sync() if started then ns.AfterCombat("main-offer", sync) end end

local function lose(reason)
	local lost = offers
	offers = {}
	Offer.Sync()
	for _, offer in ipairs(lost) do ns.AddonStatus(offer.who, WHAT, "revoked", reason) end
end

local function start()
	if started then return end

	started = true
	for _, event in ipairs({ "FWT_GRID", "FWT_SCREEN", "FWT_SETTING", "FWT_LAYOUT" }) do
		ns.Listen(event, function(what) if (event ~= "FWT_LAYOUT" or what == "wheel") and Offer.Available() ~= available then Offer.Sync() end end)
	end
	ns.Listen("FWT_ENABLED", function() if not ns.Session() then lose("mode") end end)
end

-- list: { when, type, spell, item, macro, key, icon, caption } each. A change of an offer that stands keeps its place among them.
function Offer.Set(who, list)
	start()
	local offer = find(who)
	if not offer then
		offer = { who = who, quiet = true }
		offers[#offers + 1] = offer
	end
	offer.list, offer.key = list, false
	for _, action in ipairs(list) do offer.key = offer.key or action.key ~= nil end
	if InCombatLockdown() then
		offer.state, offer.reason, offer.quiet = "waiting", "fight", nil
		ns.AddonStatus(who, WHAT, "waiting", "fight")
	end
	Offer.Sync()
	-- After it is in the list: an answer comes back here.
	if offer.key then ns.InteractKey.Ask(who) end
end

-- reason: it did not end it itself.
function Offer.Clear(who, reason)
	local offer, i = find(who)
	if not offer then return end

	table.remove(offers, i)
	Offer.Sync()
	if reason then ns.AddonStatus(who, WHAT, "revoked", reason) end
end

-- An answer of the player's (InteractKey.lua): an offer without Interact is not about it.
function Offer.Refuse(who, reason)
	local offer = find(who)
	if offer and offer.key then Offer.Clear(who, reason or "setting") end
end

function Offer.Keyed(who)
	local offer = find(who)
	return offer ~= nil and offer.key
end
function Offer.AnyKey()
	for _, offer in ipairs(offers) do if offer.key then return true end end
	return false
end
