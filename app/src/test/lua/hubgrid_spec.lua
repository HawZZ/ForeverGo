-- Run from the repo root: lua app/src/test/lua/hubgrid_spec.lua
-- The settings window and the grid: the Wheel | Grid switch under Controls, and groups that show what the active layout has.
dofile("app/src/test/lua/guard.lua")
local world = dofile("app/src/test/lua/grid_world.lua")
for _, name in ipairs({ "Quests", "Upright", "Hub", "HubSettings", "HubLayout", "HubWheel", "HubWhatsNew", "HubButtons" }) do table.insert(world.FILES, name) end
GetCurrentKeyBoardFocus = function() end

local ns
-- A page's rows as they show, by label; what has no label (two buttons, a choice) by its text.
local function rows(id)
	if id then assert(ns.Hub.Open(id), id) end
	local out = {}
	for _, f in ipairs(world.frames) do
		if rawget(f, "refresh") and f:IsVisible() then
			local name = f.button and f.button:GetText() or f.text and f.text:GetText() or f.label:GetText()
			out[f.kind == "section" and "# " .. name or name] = f
		end
	end
	return out
end
local function tap(row) world.click(row.button or row) end
local function boot(char)
	ns = world.boot({ char = char, forms = 3, core = { "Control", "Camera", "Options" }, setup = function(n) n.WindowStrata = function() end end })
	return ns
end

-- 1. Wheel is set for everyone; the switch is one tap, and the grid starts as a copy.
boot({ quickSeed = 1, quick = { n = 0, slotless = 1 }, wheelSets = { v = 1, migrated = 1, [1] = { { kind = "spell", id = 7, name = "Seven" } } } })
local controls = rows("controls")
local mode = controls.Layout.buttons
assert(mode[1].label:GetText() == "Wheel" and mode[2].label:GetText() == "Grid" and mode[1].lit and not mode[2].lit and not ns.char.grid)
assert(controls["Reset layout"] and controls["Edit Mode"] and controls.Undo and controls["Copy from bars"])
local buttons = rows("buttons")
assert(buttons["How many"] and buttons["Button size"] and buttons.Shape and rows("shape")["Arc start"])
tap(rows("each").Menu)
assert(ns.Hub.IsOpen() and rows().Size and world.named.ForeverGoHub.title:GetText() == "Menu", "the gear's size on the wheel")
world.click(rows("controls").Layout.buttons[2])
assert(ns.Grid.On() and ns.char.grid.sets[1][1].id == 7)

-- 2. On the grid nothing is offered that changes only the hidden wheel. The open page follows at once.
controls = rows()
assert(controls.Layout.buttons[2].lit and controls["Edit Mode"] and controls["Assign spells"] and controls["Hold to move"] and controls["Lock buttons"])
assert(not controls["Reset layout"] and not controls.Undo and not controls["Copy from bars"])
buttons = rows("buttons")
assert(buttons["Pet ring"] and buttons["Edit Mode"] and not buttons.Shape and not buttons.Size and not buttons["How many"] and not buttons["Show quick buttons"])
local each = rows("each")
assert(each.Bags and each.Pet and not each["# Quick buttons"] and not each.Menu, "the gear is fixed there")
tap(each.Pet)
assert(rows().Size and rows().Visible, "what is not on the grid is set as ever")
for _, name in ipairs({ "Bags", "Target enemy" }) do
	tap(rows("each")[name])
	local card = rows()
	assert(card["Choose spell or macro"] and not card.Size and not card.Visible, name .. ": what it does, not its wheel size")
end
ns.Buttons.SetButtonAction("bags", { kind = "spell", spell = 5, name = "Five" })
assert(ns.char.buttons.bags.spell == 5 and ns.Buttons.ButtonAction("bags").spell == 5, "one action for both layouts")

-- 3. In combat the switch says why.
world.fight(true)
local ok, why = ns.Grid.SetMode("wheel")
assert(ok == false and why:find("combat") and ns.Grid.On() and not ns.Hub.IsOpen())
world.fight(false)
world.click(rows("controls").Layout.buttons[1])
assert(not ns.Grid.On() and rows()["Reset layout"] and rows("buttons").Shape and rows("each").Menu, "the wheel's pages are back")

-- 4. A login on the grid shows the grid's pages at once.
local char = ns.char
char.mode = "grid"
boot(char)
assert(not rows("controls")["Reset layout"] and not rows("buttons").Shape)
local named = false
for _, entry in ipairs(ns.WhatsNew.NEWS) do named = named or entry.version == "0.6.0" and table.concat(entry.items, " "):find("Grid", 1, true) end
assert(named, "What's new names it")

io.write("hubgrid_spec ok\n")
