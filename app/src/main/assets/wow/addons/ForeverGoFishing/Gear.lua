local addon, ns = ...
-- The switch between the player's own gear and the fishing pole, hat, gloves and boots: in the row while a pole is on, and in ForeverGo's menu and
-- our window (Window.lua) always, as the way to the pole. Both are closed in a fight.
--
-- Only a tap equips: all run the same macro, written out of a fight.
-- What the hands held is saved per character right before the pole goes on (ns.char.gear: main, off = item links, on = the pole was seen
-- worn) and forgotten once both are back, or when the player puts on something else. The same for
-- each piece of armour (armor[slot]: old, piece = item links, on = the piece was seen worn). A piece for an empty slot is not saved: a
-- macro can't take anything off, so it stays on.
-- In a fight normal code can't write a macro, so a tap there turns the switch to its other macro in restricted code.
-- The game changes no armour in a fight, so only the macro of a tap outside one has it.
local Row, T = ns.Row, ns.T
local MAIN, OFF = 16, 17
local ARMOR, EQUIP_LOC = { 1, 8, 10 }, { INVTYPE_HEAD = 1, INVTYPE_FEET = 8, INVTYPE_HAND = 10 }
-- Fishing hats and boots whose tooltip may not say a number, by the client's tables.
local KNOWN = { [7996] = true, [19969] = true, [19972] = true, [259846] = true, [276272] = true }
local POLE_ICON, WEAPON_ICON = [[Interface\Icons\INV_Fishingpole_02]], [[Interface\Icons\INV_Sword_04]]

local function worn(slot) return GetInventoryItemLink("player", slot) end
local function idOf(link) return link and tonumber(link:match("item:(%d+)")) end

-- An item with its enchant, gems and suffix. What follows in a link changes with the player's level.
local FIELDS = "item" .. (":[^:|]*"):rep(7)
local function key(link) return link and (link:match(FIELDS) or link:match("item:%d+")) end

local function isPole(link) return ns.IsPole(idOf(link)) end

local function scan(each)
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info then each(info.hyperlink, bag, slot) end
		end
	end
end

-- The Fishing an item gives, by its tooltip: "Equip: ... Fishing ... 20", or "+20 Fishing". anyEquip: a number after "Equip:" is enough.
local function bonus(data, anyEquip)
	local best = 0
	local onEquip, name = ITEM_SPELL_TRIGGER_ONEQUIP, ns.Spell()
	for _, line in ipairs(data and data.lines or {}) do
		local text = line.leftText or ""
		local named = name and text:find(name, 1, true)
		local n = onEquip and text:find(onEquip, 1, true) and (anyEquip or named) and text:match("%d+") or named and text:match("%+(%d+)")
		best = math.max(best, tonumber(n) or 0)
	end

	return best
end

local function armorBonus(link, data) return link and math.max(bonus(data), KNOWN[idOf(link)] and 1 or 0) or 0 end

local function pieces() return ns.char.gear and ns.char.gear.armor or {} end

-- The best hat, boots and gloves in the bags, by slot, where they give more than what is worn. Not over a piece that is on already.
local function findPieces()
	local found, most = {}, {}
	for _, slot in ipairs(ARMOR) do most[slot] = armorBonus(worn(slot), C_TooltipInfo.GetInventoryItem("player", slot)) end
	scan(function(link, bag, at)
		local slot = EQUIP_LOC[(select(4, C_Item.GetItemInfoInstant(idOf(link))))]
		if not slot or pieces()[slot] and pieces()[slot].on then return end

		local gives = armorBonus(link, C_TooltipInfo.GetBagItem(bag, at))
		if gives > most[slot] then found[slot], most[slot] = { old = worn(slot), piece = link }, gives end
	end)

	return found
end

local function findPole()
	local best, most
	scan(function(link, bag, slot)
		if not isPole(link) then return end

		local gives = bonus(C_TooltipInfo.GetBagItem(bag, slot), true)
		if not best or gives > most then best, most = link, gives end
	end)

	return best
end

-- A bag for anything, not a quiver.
function Row.FreeSlot()
	for bag = 0, NUM_BAG_SLOTS or 4 do
		local free, family = C_Container.GetContainerNumFreeSlots(bag)
		if free > 0 and (family or 0) == 0 then return true end
	end

	return false
end

-- used: the places in the bags that are taken, for a macro that runs right away: it names the exact place, so of two alike each hand gets
-- its own. Without it by name: what is in which place may change before the tap.
local function equip(slot, link, used)
	if not link then return nil end

	local place
	if used then
		scan(function(one, bag, at)
			local here = bag .. " " .. at
			if place or used[here] or key(one) ~= key(link) then return end

			place, used[here] = here, true
		end)
	end
	local name = link:match("%[(.-)%]")
	return ("/equipslot %d %s"):format(slot, place or name and name ~= "" and name or "item:" .. idOf(link))
end
local function weapons(main, off, used)
	local lines = {}
	lines[1] = equip(MAIN, main, used)
	lines[#lines + 1] = equip(OFF, off, used)
	return #lines > 0 and table.concat(lines, "\n") or nil
end

-- The lines for the armour: which = "piece" puts the found ones on, "old" the player's own ones back, where a piece
-- did go on: a fight that starts in between refuses it.
local function armor(list, which, used)
	local lines = {}
	for _, slot in ipairs(ARMOR) do
		local entry = list[slot]
		lines[#lines + 1] = entry and (which == "piece" or entry.on) and equip(slot, entry[which], used) or nil
	end
	return #lines > 0 and table.concat(lines, "\n") or nil
end
local function join(a, b) return a and b and a .. "\n" .. b or a or b end

-- The first piece of armour that is on for fishing: its own old one is still to come back.
local function pending()
	for _, slot in ipairs(ARMOR) do if pieces()[slot] and pieces()[slot].on then return pieces()[slot] end end
	return nil
end

local function prune()
	local saved = ns.char.gear
	if saved.armor and not next(saved.armor) then saved.armor = nil end
	if not (saved.main or saved.off or saved.armor) then ns.char.gear = nil end
end
local function forgetHands()
	local saved = ns.char.gear
	saved.main, saved.off, saved.on = nil, nil, nil
end

-- What the saved weapons are worth after a change of what is worn.
local function settleHands(saved)
	local main, off = worn(MAIN), worn(OFF)
	if isPole(main) then saved.on = true return end
	if not saved.on then return end

	local mainBack, offBack = key(main) == key(saved.main), key(off) == key(saved.off)
	if mainBack and offBack then return forgetHands() end
	if main and not mainBack or off and not offBack then forgetHands() end
end
-- The same for the armour. In a fight too: it only reads.
local function settle()
	local saved = ns.char.gear
	if not saved then return end

	settleHands(saved)
	for _, slot in ipairs(ARMOR) do
		local entry, now = pieces()[slot], key(worn(slot))
		if entry and now == key(entry.piece) then
			entry.on = true
		elseif entry and entry.on and now then
			-- Back, or changed by hand.
			saved.armor[slot] = nil
		end
	end
	if saved.on or not saved.main and not saved.off then prune() end
end

-- Sold, banked or mailed.
local function dropGone()
	local saved = ns.char.gear
	if not saved then return end

	local have, any = {}, false
	local function count(link) have[key(link)] = (have[key(link)] or 0) + 1 end
	scan(function(link)
		count(link)
		any = true
	end)
	-- Bags the client has not read yet.
	if not any then return end

	for _, slot in ipairs({ MAIN, OFF, 1, 8, 10 }) do if worn(slot) then count(worn(slot)) end end
	-- Whether link is still there, once for each copy.
	local function there(link)
		local left = have[key(link)] or 0
		have[key(link)] = left - 1
		return left > 0
	end
	if saved.on and saved.main and not there(saved.main) then saved.main = nil end
	if saved.on and saved.off and not there(saved.off) then saved.off = nil end
	for _, slot in ipairs(ARMOR) do
		local entry = pieces()[slot]
		if entry and entry.on and not there(entry.old) then saved.armor[slot] = nil end
	end
	prune()
end

-- switch: the row's, which also keeps what a tap does. entry: the window's, once that was opened. buttons: these, the menu's and the question's.
-- only: what a button may put on, for those that stand for one way.
local switch, entry
local buttons, only = {}, {}

-- now: what a tap puts on, "pole" or "weapons"; nil and why when it can't. The other macro waits for a tap in a fight.
-- used: see equip, for the tap that comes right now. Only that one has the armour, and with only armour to bring back, that is what it does,
-- unless the button is for the pole.
local why, found
local function arm(used, want)
	local main, off = worn(MAIN), worn(OFF)
	local saved, on = ns.char.gear, isPole(main)
	local now, pole, back, more
	why, found = nil, nil
	if on then
		pole, back = main, saved and weapons(saved.main, saved.off, used)
		if back or pending() then now = "weapons" else why = "noWeapons" end
	elseif saved and saved.on then
		-- The game took one hand and refused the other: the next tap is for that one.
		now, pole, back = "weapons", findPole(), weapons(not main and saved.main, not off and saved.off, used)
	elseif used and pending() and want ~= "pole" then
		now = "weapons"
	else
		pole, back = findPole(), weapons(main, off)
		if not pole then why = "noPole" elseif main and off and not Row.FreeSlot() then why = "full" else now = "pole" end
	end
	local macros = { pole = equip(MAIN, pole, used), weapons = back }
	if used and now == "weapons" then more = armor(pieces(), "old", used) end
	if used and now == "pole" then
		found = findPieces()
		more = armor(found, "piece", used)
	end
	local text = now and join(macros[now], more)
	switch:SetAttribute("now", now)
	switch:SetAttribute("pole", macros.pole)
	switch:SetAttribute("weapons", macros.weapons)
	for _, button in ipairs(buttons) do
		local does = text and (not only[button] or only[button] == now) and text or nil
		button:SetAttribute("type", does and "macro")
		button:SetAttribute("macrotext", does)
	end
end

-- The entry in ForeverGo's menu, from the start on (START below). Its look is told only when it changes.
local menuButton, told
local function tellMenu(icon, on)
	local dimmed = switch:GetAttribute("now") == nil
	local look = ("%s %s %s"):format(icon, tostring(on), tostring(dimmed))
	if look == told then return end

	told = look
	ns.Go.AddMenuEntry(addon, { id = "pole", name = T.pole, icon = icon, active = on, dimmed = dimmed, secure = menuButton })
end

-- What a tap will put on.
local function paint(fight)
	if not switch then return end

	local saved, on = ns.char.gear, isPole(worn(MAIN))
	local piece = saved and pending()
	piece = piece and piece.old
	local link
	if saved and on then link = saved.main or saved.off or piece
	elseif saved and saved.on then link = not worn(MAIN) and saved.main or saved.off
	elseif not (fight or InCombatLockdown()) then link = piece end
	local icon = link and C_Item.GetItemIconByID(idOf(link)) or on and WEAPON_ICON or POLE_ICON
	for _, button in ipairs({ switch, entry }) do
		button.icon:SetTexture(icon)
		button.icon:SetDesaturated(switch:GetAttribute("now") == nil)
	end
	if entry then ns.Go.SetButtonActive(entry, on) end
	if not (fight or InCombatLockdown()) then tellMenu(icon, on) end
end

local function refresh()
	if not switch then return end

	arm()
	paint()
end

local function before(self)
	if not InCombatLockdown() then arm({}, only[self]) end
	local now = switch:GetAttribute("now")
	if not now then return Row.Refuse(T[why]) end

	-- Armour in a fight.
	if not self:GetAttribute("type") then return end

	local main, off = worn(MAIN), worn(OFF)
	if now == "pole" and not isPole(main) then
		local list = pieces()
		for slot, entry in pairs(found or {}) do
			if entry.old then list[slot] = entry end
		end
		ns.char.gear = { main = main, off = off, armor = list }
		prune()
	end
end

-- Back to names: the next tap may come in a fight.
local function after()
	if not InCombatLockdown() then arm() end
	paint()
end

-- For the snippet below, which needs a secure frame of ours to run in.
local secure = CreateFrame("Frame", nil, nil, "SecureHandlerBaseTemplate")
-- In a fight only the row's button is there.
Row.make[1] = function(parent)
	switch = Row.Button("ForeverGoFishingSwitch", parent)
	buttons[#buttons + 1] = switch
	switch:HookScript("PreClick", before)
	switch:HookScript("PostClick", after)
	SecureHandlerWrapScript(switch, "OnClick", secure, "return nil, true", [[
		if not self:GetAttribute("type") then return end
		local now = self:GetAttribute("now")
		if not PlayerInCombat() or not now then return end
		now = now == "pole" and "weapons" or "pole"
		local macro = self:GetAttribute(now)
		if not macro then return end
		self:SetAttribute("now", now)
		self:SetAttribute("macrotext", macro)
	]])
	return switch
end
-- ForeverGo's own button in its menu, which closes by itself after a tap.
function menuButton(button)
	buttons[#buttons + 1] = button
	button:HookScript("PreClick", before)
	button:HookScript("PostClick", after)
	refresh()
end
-- For the question (Ask.lua), which is never there in a fight. want: "pole" or "weapons".
function ns.AnswerButton(button, want)
	buttons[#buttons + 1], only[button] = button, want
	button:HookScript("PreClick", before)
	button:HookScript("PostClick", after)
	refresh()
end
-- Whether want is worth asking for. With full bags it is: the tap says why it does nothing.
function ns.CanWear(want)
	if not (switch and ns.Spell()) then return false end

	arm()
	local now, on = switch:GetAttribute("now"), isPole(worn(MAIN))
	if want == "pole" then return not on and (now == "pole" or why == "full") end

	return on and now == "weapons"
end
-- For the window. done: after a tap that did something.
function ns.PoleButton(parent, done)
	entry = Row.Button("ForeverGoFishingPole", parent)
	buttons[#buttons + 1] = entry
	local works
	entry:HookScript("PreClick", function(self)
		before(self)
		works = self:GetAttribute("type") ~= nil
	end)
	entry:HookScript("PostClick", function()
		after()
		if works then done() end
	end)
	refresh()
	return entry
end

-- What ForeverGo up to Beta 6 had saved from before the pole, once and only read: { links, take }, or nil.
function ns.OldGear()
	local old = type(ForeverGoCharDB) == "table" and ForeverGoCharDB.fishGear
	if type(old) ~= "table" or ns.char.gear or ns.char.asked then return nil end

	local function text(v) return type(v) == "string" and v or nil end
	local gear, links = { main = text(old.main), off = text(old.off), on = old.on == true or nil, armor = {} }, {}
	links[1] = gear.main
	links[#links + 1] = gear.off
	for _, slot in ipairs(ARMOR) do
		local entry = type(old.armor) == "table" and old.armor[slot]
		if type(entry) == "table" and text(entry.old) and text(entry.piece) then
			gear.armor[slot] = { old = entry.old, piece = entry.piece, on = entry.on == true or nil }
			links[#links + 1] = entry.old
		end
	end
	if #links == 0 then return nil end

	return { links = links, take = function()
		ns.char.gear = gear
		prune()
		settle()
		dropGone()
		ns.AfterCombat("gear", refresh)
	end }
end

local function later() ns.AfterCombat("gear", refresh) end
ns.Listen("PLAYER_EQUIPMENT_CHANGED", function(slot)
	if slot ~= MAIN and slot ~= OFF and slot ~= 1 and slot ~= 8 and slot ~= 10 then return end

	settle()
	paint()
	later()
end)
ns.Listen("BAG_UPDATE_DELAYED", function()
	ns.AfterCombat("bags", function()
		dropGone()
		refresh()
	end)
end)

ns.Listen("PLAYER_REGEN_DISABLED", function() paint(true) end)

-- What the game refused leaves something saved that never came on.
local function tidy()
	settle()
	local saved = ns.char.gear
	if not saved then return end

	if not saved.on and (saved.main or saved.off) then forgetHands() end
	for _, slot in ipairs(ARMOR) do if pieces()[slot] and not pieces()[slot].on then saved.armor[slot] = nil end end
	prune()
end
ns.Listen("PLAYER_ENTERING_WORLD", function()
	tidy()
	later()
end)
ns.Listen("START", function()
	tidy()
	later()
end)
ns.Listen("POLE", function()
	if not ns.Fishing() then tidy() end
	later()
end)
