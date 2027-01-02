local ns = ForeverGoUI
if not (ns and ns.app) then return end

-- The hub's Controls group: the action bars and the way into Edit Mode (EditMode.lua), which closes the hub, edits the HUD on screen and
-- reopens this page on its Exit; moving spells; the main button; the stick. Blizzard's Edit Mode layouts are never written: "Reset layout"
-- resets our own places, the Blizzard frames' moves and the group scale (ns.HudReset).
local EM, Hub, Buttons = ns.EditMode, ns.Hub, ns.Buttons
if not (EM and Hub) then return end

-- Greyed on portrait mode's screen: every saved place is the other screen's (Portrait.lua).
local function upright() return ns.Upright() and "" or nil end
local function onGrid() return ns.GridEdit ~= nil and ns.Grid.On() end
local RESET_TEXT = "Reset every touch button to its default place, size and visibility?"
local COPY_TEXT = "Copy the spells on your action bars to the Spellwheel? They replace the spells in the same places on the wheel. Empty bar slots change nothing."

-- Combat can start while the dialog is open, so the copy may still refuse.
local function copyBars()
	local ok, why = ns.Wheel.SyncBars()
	ns.Print(ok and "Spellwheel synced from your action bars" or why)
end

local function resetAll()
	EM.ResetAll()
	if not InCombatLockdown() then ns.HudReset() end
end

-- The addons the player was asked about (InteractKey.lua), each with the answer to change.
local function answers()
	local Key = ns.InteractKey

	return Key and Key.App() and Key.List() or {}
end

local function build(_, ui)
	local grid = onGrid()
	ui.Section("Action bars")
	ns.HubRow(ui, "wheel")
	if ns.GridEdit then ui.Choice("gridMode", "Layout", { "wheel", "grid" }, { "Wheel", "Grid" }, { get = function() return onGrid() and "grid" or "wheel" end, set = ns.Grid.SetMode }) end
	ui.Button("Edit Mode", function() EM.Enter() end, { disabled = upright })
	ui.Button("Assign spells", function() ns.Book.Open() end, { beside = true, parent = not grid and "wheel" or nil })
	if ns.Upright() then ui.Info("", nil, { desc = "Edit Mode works in Landscape mode only." }) end

	ui.Section("Spells")
	ns.HubRow(ui, "wheelHoldMove")
	ns.HubRow(ui, "lockButtons")
	if not grid then
		ui.Button("Undo", function() ns.Wheel.Undo() Hub.Refresh() end, { disabled = function() if not ns.Wheel.CanUndo() then return "" end end })
		ui.Button("Copy from bars", function() ns.Confirm(COPY_TEXT, copyBars, "Copy", CANCEL) end, { beside = true })
	end

	ui.Section("Main button")
	ns.HubRow(ui, "questSteps", "Opens, accepts and turns in quests, one tap at a time")
	ns.HubRow(ui, "blizzInteract", "Experimental")
	local asked = answers()
	if #asked > 0 then ui.Section("Addons that may press Interact") end
	for _, answer in ipairs(asked) do
		local Key, who = ns.InteractKey, answer.who
		ui.Toggle("interact:" .. who, answer.name, { get = function() return Key.Allowed(who) end, set = function(on) Key.SetAnswer(who, on) end })
	end

	ui.Section("Movement stick")
	ns.HubRow(ui, "stickLock")

	ui.Section("Reset")
	ui.Button("Reset menu order", Buttons.ResetMenuOrder, { disabled = function() if not Buttons.MenuReordered() then return "" end end })
	-- Size, gap, places and pages of the grid are in its Edit Mode.
	if not grid then ui.Button("Reset layout", function() ns.Confirm(RESET_TEXT, resetAll) end, { beside = true, disabled = upright }) end
end

Hub.AddPage("controls", { title = "Controls", order = 1, build = build, stamp = function() return tostring(onGrid()) .. tostring(ns.Upright()) .. #answers() end })
