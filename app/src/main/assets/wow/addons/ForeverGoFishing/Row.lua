local addon, ns = ...
-- The small fishing buttons, one group that is there while a pole is on: Fish (only while there is no main button to fish with), the switch
-- (Gear.lua), the lure (Lure.lua), the food (Food.lua, only when there was some as the pole went on) and throw again (Again.lua).
-- ForeverGo places, sizes, hides and moves it; each file makes its button in Row.make, out of a fight.
local FISH, FOOD, LAST = 0, 3, 4
local Row = { buttons = {}, make = {} }
ns.Row = Row

function Row.Refuse(text) UIErrorsFrame:AddMessage(text, 1, 0.1, 0.1) end
-- A short notice on the same line, in the game's yellow.
function Row.Notice(text) UIErrorsFrame:AddMessage(text, 1, 0.82, 0) end

function Row.SetCooldown(cooldown, start, lasts)
	if lasts > 0 then cooldown:SetCooldown(start, lasts) else cooldown:Clear() end
end

-- A button that acts once, on the release, with ForeverGo's look.
function Row.Button(name, parent)
	local button = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
	button:RegisterForClicks("LeftButtonUp")
	button:SetAttribute("useOnKeyDown", false)
	button.icon, button.cooldown = ns.Go.SkinButton(button)
	return button
end

local function present(i, editing)
	if i == FISH then return not ns.MainFishes() end
	return i ~= FOOD or Row.food or editing
end

-- One row upright. In landscape too where that has a free place, off the character and the Loot window, as beside the button grid; else two columns, as
-- beside the Spellwheel on a phone. One column when the player turned it. The food has its place without any too, so the size never changes while fishing.
local function layout(frame, info)
	local size, step = info.size, info.size + info.gap
	local count, at = ns.MainFishes() and LAST or LAST + 1, 0
	local columns = info.standing and 1 or (info.portrait or info.fits(count * step - info.gap, size)) and count or 2
	frame:SetSize(columns * step - info.gap, math.ceil(count / columns) * step - info.gap)
	for i = FISH, LAST do
		local button, there = Row.buttons[i], present(i, info.editing)
		if i == FISH or i == FOOD then button:SetShown(there) end
		if there then
			button:SetSize(size, size)
			button:ClearAllPoints()
			button:SetPoint("TOPLEFT", frame, "TOPLEFT", at % columns * step, -math.floor(at / columns) * step)
			at = at + 1
		end
	end
end

local function create(frame)
	Row.frame = frame
	for i = FISH, LAST do Row.buttons[i] = Row.make[i](frame) end
end

function Row.Sync()
	if not Row.frame then return end

	ns.Go.SetElementShown(Row.frame, ns.Fishing())
	ns.Go.RequestLayout(Row.frame)
end
-- Main.lua calls it, once it knows whether there is a main button: ForeverGo looks for the first place at the first size it sees.
function Row.Add()
	ns.Go.AddElement(addon, "row", { name = ns.T.title, turns = true, create = create, layout = layout })
	Row.Sync()
end
ns.Listen("POLE", Row.Sync)
