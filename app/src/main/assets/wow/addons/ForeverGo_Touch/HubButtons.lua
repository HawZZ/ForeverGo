local ns = ForeverGoUI
if not (ns and ns.app) then return end

-- Two further pages of the hub's Buttons group: every button by cluster (wheel, quick buttons, pet), and the card of the one that was
-- tapped: size (its element scale), visible, and what it does. Quick buttons change their action and can be removed; Bags and the target
-- buttons can run a spell or macro instead of their own (Buttons.SetButtonAction). The app's keys are moved and sized in Edit Mode. The hub
-- is closed in combat; every change lands out of combat.
local Buttons, Hub = ns.Buttons, ns.Hub
local DOES = {
	menu = ns.L("Opens the menu"), stance = ns.L("Your stances and forms"), totems = "Your totems. Hold one to change it.", pet = ns.L("Your pet's actions"),
	["key:JUMP"] = ns.L("Jump"), ["key:MIC"] = ns.L("Voice chat"),
}

local selected

local function cluster(id, def)
	if ns.Fixed(def) then return nil end
	if id == "pet" then return "pet" end
	if id:match("^quick:") then return "quick" end
	if def.link == "wheel" or id:match("^key:") then return "wheel" end
end

local function defOf(id)
	for _, def in ipairs(ns.Elements()) do if def.id == id then return def end end
end

local function actionName(entry)
	if not entry then return ns.L("Empty") end

	local kind, id = entry.kind, entry.id
	if kind == "spell" then return entry.name or ns.L("Spell") end
	if kind == "item" then return GetItemInfo and GetItemInfo(id) or ns.L("Item") end

	return entry.name or tostring(id)
end

-- Our spellbook as a picker: a tap there runs apply(item) and comes back here.
local function pick(def, apply)
	ns.Actions.Pick(def.name, function(item)
		apply(item)
		Hub.Open("button")
	end)
	ns.Book.Open()
end

local function placeQuick(i) return function(item) Buttons.SetQuick(i, ns.Slotless.FromBook(item)) end end

local function setPlace(id, key, value)
	local place = ns.Place(id)
	place[key] = value
	ns.SetPlace(id, place)
end

local function onGrid() return ns.GridEdit ~= nil and ns.Grid.On() end

local function card(ui, def)
	if not def then return end

	local id = def.id
	if id:match("^key:") then return ui.Info("Does", function() return DOES[id] or "" end, { desc = "Move and size it in Edit Mode" }) end

	if not (onGrid() and ns.Grid.Has(id)) then
		ui.Stepper("button:scale", ns.L("Size"), {
			min = def.minScale * 100, max = def.maxScale * 100, step = 5, unit = "%", fmt = "%.0f",
			get = function() return (ns.Place(id).scale or 1) * 100 end, set = function(v) setPlace(id, "scale", v / 100) end,
		})
		ui.Toggle("button:visible", ns.L("Visible"), {
			get = function() return ns.Place(id).visible ~= false end, set = function(v) setPlace(id, "visible", v) end,
			disabled = id == "menu" and function() return ns.L("The way to this menu") end or nil,
		})
	end

	local i = tonumber(id:match("^quick:(%d+)$"))
	if i then
		ui.Info("Action", function() return actionName(Buttons.QuickEntry(i)) end)
		ui.Button("Change action", function() pick(def, placeQuick(i)) end)
		ui.Button("Remove button", function() if ns.RemoveQuick(i) then Hub.Back() end end, { beside = true })
	elseif Buttons.Customizable(id) then
		ui.Info(ns.L("Action"), function()
			local cfg = Buttons.ButtonAction(id)
			return cfg and cfg.name or ns.L("Its own")
		end)
		ui.Button(ns.L("Choose spell or macro"), function()
			pick(def, function(item)
				local cfg = ns.Actions.Describe(item)
				if cfg then Buttons.SetButtonAction(id, cfg) end
			end)
		end)
		ui.Button(ns.L("Use its own action"), function() Buttons.SetButtonAction(id, nil) end, { disabled = function() return not Buttons.ButtonAction(id) and "" or nil end })
	else
		ui.Info(ns.L("Does"), function() return DOES[id] or "" end)
	end
end

local CARD = { parent = "each", build = function(_, ui) card(ui, defOf(selected)) end, stamp = function() return selected .. tostring(onGrid()) end }

-- The button's page; registered with the first one, so nothing opens it without a button.
local function open(def)
	selected, CARD.title = def.id, def.name
	Hub.AddPage("button", CARD)
	Hub.Open("button")
end

local function shown()
	local out = { wheel = {}, quick = {}, pet = {} }
	for _, def in ipairs(ns.Elements()) do
		local kind = cluster(def.id, def)
		if kind and not (kind == "quick" and onGrid()) then table.insert(out[kind], def) end
	end

	return out
end

local function list(ui, title, defs)
	if #defs == 0 then return end

	ui.Section(title)
	for _, def in ipairs(defs) do ui.Link(def.name, function() open(def) end, { icon = function(icon) ns.EditBar.PaintIcon(icon, def.icon or def.frame) end }) end
end

Hub.AddPage("each", { title = "Each button", parent = "buttons",
	build = function(_, ui)
		local defs = shown()
		list(ui, onGrid() and "Buttons" or "Around the wheel", defs.wheel)
		list(ui, "Quick buttons", defs.quick)
		list(ui, "Pet", defs.pet)
	end,
	stamp = function()
		local out, defs = {}, shown()
		for _, kind in ipairs({ "wheel", "quick", "pet" }) do for _, def in ipairs(defs[kind]) do out[#out + 1] = def.id .. tostring(def.name) end end

		return table.concat(out, "\n")
	end,
})
