local ns = ForeverGoUI
if not (ns and ns.app) then return end

-- The hub's Buttons group: the wheel's sizes and rows, its shape on a further page, the quick buttons, the pet ring and the way to each
-- button (HubButtons.lua). Geometry rows go through Wheel.SetGeo: a refusal (the 4 dp gap guard) keeps the value and shows why under the
-- row. The hub is closed in combat; a change made from elsewhere then lays out after it.
local Wheel, Buttons, Hub = ns.Wheel, ns.Buttons, ns.Hub
local LIMITS = Wheel.LIMITS
-- dp: min, max, step.
local QUICK_SLOT, QUICK_GAP = { 26, 44, 1 }, { 2, 20, 1 }

-- Counts the resets: one clears a refusal that is still on the page.
local resets = 0

-- mul shows a value scaled (the wheel's size as a percent); steps and limits come from Wheel.LIMITS.
local function stepper(ui, key, label, opts, mul)
	opts, mul = opts or {}, mul or 1
	local limit = LIMITS[key]
	opts.min, opts.max, opts.step, opts.fmt = limit[1] * mul, limit[2] * mul, limit[3] * mul, "%.0f"
	opts.get = function() return Wheel.GetGeo()[key] * mul end
	opts.set = function(v) return Wheel.SetGeo({ [key] = v / mul }) end

	return ui.Stepper(key, label, opts)
end

local function setLink(on)
	local ok, why = Wheel.SetGeo({ linkSlots = on })
	if not ok then return ns.Print(why) end

	Hub.Refresh()
end

local function onGrid() return ns.GridEdit ~= nil and ns.Grid.On() end

local function quickCount() return ns.char and ns.char.quick.n or 0 end

local function setQuickCount(v)
	local ok = v > quickCount() and ns.AddQuick() or v < quickCount() and ns.RemoveQuick(quickCount())
	if not ok then return false, "Not now" end
end

local function quickSize(ui, key, label, limit)
	ui.Stepper("quick:" .. key, label, {
		min = limit[1], max = limit[2], step = limit[3], fmt = "%.0f", parent = "quickButtons",
		get = function() return Buttons.QuickGrid()[key] end, set = function(v) Buttons.SetQuickGrid(key, v) end,
	})
end

local function buildEach(ui)
	ui.Section("Pet")
	ns.HubRow(ui, "petCluster")

	ui.Section("One at a time")
	ui.Link("Each button", "each")
end

-- What the grid shares with the wheel; its own sizes, places and pages are in its Edit Mode.
local function buildGrid(ui)
	ui.Section("Button grid")
	ui.Info("", nil, { desc = "Add, size and remove buttons in Edit Mode." })
	ui.Button("Edit Mode", function() ns.EditMode.Enter() end)
	buildEach(ui)
end

local function build(_, ui)
	if onGrid() then return buildGrid(ui) end

	local linked, pages = Wheel.GetGeo().linkSlots, {}
	for i = LIMITS.pages[1], LIMITS.pages[2] do pages[#pages + 1] = i end
	ui.Section("Wheel")
	stepper(ui, "scale", "Size", { unit = "%" }, 100)
	stepper(ui, "mainSize", "Main button")
	ui.Toggle("linkSlots", "Same size in both rows", { get = function() return Wheel.GetGeo().linkSlots end, set = setLink })
	stepper(ui, "innerSlot", linked and "Spell buttons" or "Inner row size", { sub = true })
	if not linked then stepper(ui, "outerSlot", "Outer row size", { sub = true }) end
	stepper(ui, "innerN", "Inner row buttons")
	stepper(ui, "outerN", "Outer row buttons")
	ui.Choice("pages", "Pages", pages, nil, { get = function() return Wheel.GetGeo().pages end, set = function(v) return Wheel.SetGeo({ pages = v }) end })
	ui.Link("Shape", "shape")

	ui.Section("Look")
	for _, key in ipairs({ "wheelFold", "wheelRow3Hide", "wheelEmptyFade", "wheelShadow" }) do ns.HubRow(ui, key) end

	ui.Section("Quick buttons")
	ns.HubRow(ui, "quickButtons")
	-- Arrows only: one button fewer forgets the action on it.
	ui.Stepper("quickCount", "How many", { min = 0, max = Buttons.MAX_QUICK, parent = "quickButtons", slide = false, get = quickCount, set = setQuickCount })
	quickSize(ui, "slot", "Button size", QUICK_SLOT)
	quickSize(ui, "gap", "Gap", QUICK_GAP)

	buildEach(ui)
end

Hub.AddPage("buttons", { title = "Buttons", order = 2, build = build,
	stamp = function() return ("%s %s %d"):format(tostring(onGrid()), tostring(Wheel.GetGeo().linkSlots), resets) end })

local function reset()
	Wheel.ResetGeo()
	resets = resets + 1
	Hub.Refresh()
end

Hub.AddPage("shape", { title = "Shape", parent = "buttons", stamp = function() return resets end, build = function(_, ui)
	stepper(ui, "innerGap", "Main to inner row")
	stepper(ui, "rowGap", "Between rows")
	stepper(ui, "arcStart", "Arc start", { unit = "°" })
	stepper(ui, "arcSpan", "Arc span", { unit = "°" })
	ui.Button("Reset wheel", function() ns.Confirm("Reset the wheel's sizes, rows and shape?", reset, "Reset", CANCEL) end)
end })

-- Heal mode (Heal.lua): where friends show for every button on Default, and what a new heal button starts with.
if not ns.Heal then return end

local T = ns.Heal.T
Hub.AddPage("heal", { title = T.heal, order = 3, build = function(_, ui)
	local function pair(key, label, off, on)
		ui.Choice(key, label, { "off", "on" }, { off, on }, { get = function() return ns.Get(key) and "on" or "off" end, set = function(v) ns.Set(key, v == "on") end })
	end
	ui.Section(T.heal)
	ui.Choice("healPlace", T.where, { "spell", "right", "left" }, { T.around, T.rightThumb, T.leftThumb }, { desc = T.every })
	ui.Stepper("healSize", T.size, { min = 80, max = 150, step = 5, unit = "%" })

	ui.Section(T.new)
	pair("healStay", T.after, T.close, T.stay)
	pair("healAgain", T.again, T.cancel, T.me)
	if ns.HealPreview then ns.HealPreview.Settings(ui) end
end })
