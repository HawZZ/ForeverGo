local ns = ForeverGoUI
if not (ns and ns.app) then return end

-- The ForeverGo settings hub: the game's own Options window in dp, docked per ns.Dock. Words on the left, the open group on the right;
-- upright and on a narrow screen the list comes first, then the page with a way back. Pages register with AddPage and build their rows
-- with the widgets below. Own frames only: no UISpecialFrames, StaticPopup, Blizzard menus or SetCVar. Opens out of combat only; combat
-- closes it and offers to resume after.
--
--   ns.Hub.AddPage(id, { title, order, parent, badge, hidden, stamp, build = function(page, ui) end })  registers or replaces a page;
--   badge() true shows a "new" dot in the list (read on open and on Refresh). A page with a parent opens from that page's ui.Link and has
--   the way back to it. A hidden page opens only by id. stamp(): when its result changes, the page is built again.
--   ns.Hub.Open(id?)  the page id, else the last group, else the first (upright: the list). False in combat.
--   ns.Hub.Close(), ns.Hub.IsOpen(), ns.Hub.Back(), ns.Hub.Refresh() (re-reads every row of the open page).
--   ns.Hub.Track(down, over, y, x)  one poll of the finger on the page, in UIParent units.
--
-- ui widgets (each returns its row; opts.desc a short note, opts.parent a key whose off greys the row, opts.sub sets it in,
-- opts.disabled() a reason string that greys it, opts.get / opts.set in place of ns.Get / ns.Set; a set returning false, why
-- leaves the value and shows why):
--   ui.Section(title, note)  ui.Toggle(key, label, opts)  ui.Stepper(key, label, { min, max, step, unit, fmt, slide })
--   ui.Choice(key, label, ids, labels, opts)  ui.Button(label, fn, opts) with opts.beside next to the button before it
--   ui.Link(label, page id or fn, { value, badge, icon })  ui.Info(label, valueFn, opts)
-- A key the app owns (ns.OWNER) renders as Info, as does a row whose Set was refused.
--
--   ns.Confirm(text, onAccept, accept?, cancel?)  ForeverGo's own yes/no dialog, centred on screen.

local Hub = {}
ns.Hub = Hub

-- dp. SIDE: all of the window's width that is not the page, with the list beside it; EDGE: without.
local PAGE_W, PAGE_MIN, SIDE, EDGE, MAX_H, TITLE = 388, 300, 186, 24, 500, 24
local LIST_X, LIST_Y, LIST_W, PAGE_Y, BOTTOM = 8, 30, 150, 26, 8
local ROW, INFO, SECTION, BTN, BTN_ROW, PAD, INDENT, CHECK, DOT = 44, 32, 36, 44, 52, 8, 16, 28, 14
-- A slider: arrow, bar, arrow, value. The bar gives way on a narrow page.
local ARROW, BAR_MAX, BAR_MIN, THUMB, VALUE_W = 28, 114, 60, 20, 46
local SEG, SEG_GAP, SEG_MIN, SEG_SHORT = 36, 4, 72, 44
-- Blizzard's close button with a 44 dp target.
local CLOSE, CLOSE_REACH = 28, 8
-- Blizzard's Settings stepper arrows (MinimalSliderWithSteppersTemplate): 11 x 19 and 9 x 18 art, greyed at its own alpha.
local ARROW_LEFT, ARROW_RIGHT, ARROW_OFF = { 11, 19 }, { 9, 18 }, 0.5
-- The black and bronze of Edit Mode's bar (EditBar.lua), gold when chosen.
local GOLD, EDGE_COLOR, FILL, FILL_ON, INK_OFF, NOTE = { 1, 0.82, 0 }, { 0.49, 0.42, 0.35 }, { 0.02, 0.02, 0.02 }, { 0.17, 0.13, 0.03 }, { 0.47, 0.44, 0.42 }, { 0.72, 0.69, 0.64 }
local SLOP, MIN_THUMB, RESUME_SECONDS = 8, 24, 10
local APP_NOTE = "Change in the ForeverGo app"
-- The pages before the groups: Edit Mode, the saved last page and a player's habit still use these names.
local OLD = { layout = "controls", wheel = "buttons", party = "screen", feel = "game" }

local pages, hub, layer, scroll, list, offer = {}, nil, nil, nil, nil, nil
local current, resume, soon = nil, nil, false
-- As last placed: the list beside the page, and the page's width.
local wide, width = true, PAGE_W

local function find(id) return pages[id or ""] or pages[OLD[id or ""] or ""] end

local function sorted()
	local out = {}
	for _, page in pairs(pages) do if not (page.spec.hidden or page.spec.parent) then out[#out + 1] = page end end
	table.sort(out, function(a, b) return (a.spec.order or 0) < (b.spec.order or 0) end)

	return out
end

-- The entry of the list a page belongs to.
local function group(page)
	while page and find(page.spec.parent) do page = find(page.spec.parent) end

	return page
end

local function lastGroup()
	local page = group(find(ns.db.hub.page))

	return page and not page.spec.hidden and page or sorted()[1]
end

local function font(parent, template, text)
	local fs = parent:CreateFontString(nil, "ARTWORK", template)
	fs:SetJustifyH("LEFT")
	fs:SetText(ns.L(text or ""))

	return fs
end

local function fill(parent, layer, color, inset)
	local t = parent:CreateTexture(nil, layer)
	t:SetColorTexture(color[1], color[2], color[3], 1)
	t:SetPoint("TOPLEFT", inset or 0, -(inset or 0))
	t:SetPoint("BOTTOMRIGHT", -(inset or 0), inset or 0)

	return t
end

-- Rows -------------------------------------------------------------------------------------------------------------------

local function swiping() return hub and hub.moved end

local function blocked(opts)
	local reason = opts.disabled and opts.disabled()
	if reason then return reason end
	if opts.parent and not ns.Get(opts.parent) then return "" end
end

-- beside: the row it shares a line with.
local function newRow(page, height, kind, beside)
	local row = CreateFrame("Button", nil, page.content)
	local y = beside and beside.y or page.y
	if beside then beside:SetWidth(page.width / 2) end
	row:SetSize(beside and page.width / 2 or page.width, height)
	row:SetPoint("TOPLEFT", beside and page.width / 2 or 0, -y)
	row.kind, row.y = kind, y
	if not beside then page.y = y + height end
	page.content:SetHeight(page.y)
	page.rows[#page.rows + 1] = row

	return row
end

-- The whole row takes the tap; white at 10% while it is pressed, as Blizzard's HoverBackgroundTemplate.
local function tappable(row, onClick)
	row:SetPushedTexture([[Interface\Buttons\WHITE8X8]])
	local wash = row:GetPushedTexture()
	if wash then wash:SetVertexColor(1, 1, 1, 0.1) end
	row:SetScript("OnClick", function() if not swiping() then onClick() end end)
end

-- The note under the label: the reason in red when blocked or refused, else the row's own. The two stand in the middle of the row.
local function paint(row, enabled, reason)
	local why = reason and reason ~= "" and reason
	local text = ns.L(why or row.descText or "")
	row.label:SetFontObject(enabled and "GameFontNormalMed2" or "GameFontDisableMed2")
	row.desc:SetFontObject(why and "GameFontRed" or "GameFontHighlight")
	if not why then row.desc:SetTextColor(NOTE[1], NOTE[2], NOTE[3]) end
	row.desc:SetText(text)
	row.label:SetPoint("LEFT", row.left, text ~= "" and (row.desc:GetStringHeight() or 0) / 2 or 0)
end

-- right: what the control takes. A long label takes a second line, and the row grows when label and note need it.
local function labels(page, row, label, opts, right)
	row.left = PAD + (opts.sub and INDENT or 0)
	row.descText = opts.desc
	row.label, row.desc = font(row, "GameFontNormalMed2", label), font(row, "GameFontHighlight", opts.desc)
	for _, fs in ipairs({ row.label, row.desc }) do fs:SetWidth(page.width - row.left - right - PAD) end
	row.desc:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, 0)
	local need = (row.label:GetStringHeight() or 0) + (opts.desc and row.desc:GetStringHeight() or 0) + PAD
	local more = need - row:GetHeight()
	if more > 0 then
		row:SetHeight(need)
		page.y = page.y + more
		page.content:SetHeight(page.y)
	end
	paint(row, true)
end

local function info(page, label, valueFn, opts)
	local row = newRow(page, opts.desc and label ~= "" and ROW or INFO, "info")
	row:EnableMouse(false)
	labels(page, row, label ~= "" and label or opts.desc, label ~= "" and opts or {}, valueFn and page.width / 2 or 0)
	if label == "" then
		row.label:SetFontObject("GameFontHighlight")
		row.label:SetTextColor(NOTE[1], NOTE[2], NOTE[3])
	end
	row.value = font(row, "GameFontHighlightMed2")
	row.value:SetPoint("RIGHT", -PAD, 0)
	row.value:SetJustifyH("RIGHT")
	function row.refresh() row.value:SetText(valueFn and tostring(valueFn()) or "") end

	return row
end

local function onOff(v) return v and ns.L("On") or ns.L("Off") end

local function readOnly(page, key, label, show)
	return info(page, label, function() return show(ns.Get(key)) end, { desc = APP_NOTE })
end

local function binding(key, opts)
	local get = opts.get or function() return ns.Get(key) end
	local set = opts.set or function(v) return ns.Set(key, v) end

	return get, set
end

-- A refused set turns the row read-only for good: the key is the app's.
local function refuse(row, why)
	row.locked = true
	row.refused = why or APP_NOTE
	row.refresh()
end

local function toggle(page, key, label, opts)
	if ns.OWNER[key] == "app" then return readOnly(page, key, label, onOff) end

	local get, set = binding(key, opts)
	local row = newRow(page, ROW, "toggle")
	labels(page, row, label, opts, CHECK + PAD)
	local box = row:CreateTexture(nil, "BORDER")
	box:SetAtlas("checkbox-minimal")
	box:SetSize(CHECK, CHECK)
	box:SetPoint("RIGHT", -PAD, 0)
	local check = row:CreateTexture(nil, "ARTWORK")
	check:SetAllPoints(box)
	row.check = check
	function row.refresh()
		local reason = row.refused or blocked(opts)
		local live = not row.locked and not reason
		row:SetEnabled(live)
		paint(row, live, reason)
		check:SetAtlas(live and "checkmark-minimal" or "checkmark-minimal-disabled")
		check:SetShown(not not get())
	end
	tappable(row, function()
		local ok, why = set(not get())
		if ok == false then return refuse(row, why) end

		row.refresh()
	end)

	return row
end

local function round(v, step) return math.floor(v / step + 0.5) * step end

-- Every dp value prints whole; other units keep the row's format.
function Hub.Format(v, unit, fmt, step)
	if unit == " dp" then return string.format("%.0f", v) .. unit end

	return string.format(fmt or (step < 1 and "%.2f" or "%.0f"), v) .. unit
end

-- One native stepper arrow: normal, pushed (dimmed) and disabled (greyed, Blizzard's alpha).
local function arrow(parent, atlas, size)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(ARROW, ROW)
	for _, state in ipairs({ "Normal", "Pushed", "Disabled" }) do
		b["Set" .. state .. "Atlas"](b, atlas)
		local tex = b["Get" .. state .. "Texture"](b)
		if tex then
			tex:ClearAllPoints()
			tex:SetSize(size[1], size[2])
			tex:SetPoint("CENTER")
		end
	end
	local pushed, disabled = b:GetPushedTexture(), b:GetDisabledTexture()
	if pushed then pushed:SetVertexColor(0.75, 0.75, 0.75) end
	if disabled then
		disabled:SetDesaturated(true)
		disabled:SetAlpha(ARROW_OFF)
	end

	return b
end

-- The bar between the arrows. A finger that leaves it sideways drags the thumb, one that leaves it up or down scrolls (Hub.Track).
local function newBar(row, size, onShare)
	local bar = CreateFrame("Button", nil, row)
	bar:SetSize(size, ROW)
	local left, right, middle = bar:CreateTexture(nil, "ARTWORK"), bar:CreateTexture(nil, "ARTWORK"), bar:CreateTexture(nil, "ARTWORK")
	left:SetAtlas("Minimal_SliderBar_Left", true)
	left:SetPoint("LEFT")
	right:SetAtlas("Minimal_SliderBar_Right", true)
	right:SetPoint("RIGHT")
	middle:SetAtlas("_Minimal_SliderBar_Middle", true)
	middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
	middle:SetPoint("TOPRIGHT", right, "TOPLEFT")
	local thumb = bar:CreateTexture(nil, "OVERLAY")
	thumb:SetAtlas("Minimal_SliderBar_Button", true)
	function bar.Paint(share, live)
		thumb:SetPoint("CENTER", bar, "LEFT", THUMB / 2 + share * (size - THUMB), 0)
		bar:SetEnabled(live)
		bar:SetAlpha(live and 1 or ARROW_OFF)
	end
	-- x: the cursor in UIParent units.
	function bar.Slide(x)
		local at = x * UIParent:GetEffectiveScale() / bar:GetEffectiveScale() - bar:GetLeft() - THUMB / 2
		onShare(math.max(0, math.min(1, at / (size - THUMB))))
	end
	bar:SetScript("OnMouseDown", function() hub.slide = bar:IsEnabled() and bar or nil end)
	bar:SetScript("OnClick", function() if not swiping() then bar.Slide((GetCursorPosition()) / UIParent:GetEffectiveScale()) end end)

	return bar
end

-- opts.slide false: arrows only, for a value that is costly to run past.
local function stepper(page, key, label, opts)
	if ns.OWNER[key] == "app" then return readOnly(page, key, label, tostring) end

	local get, set = binding(key, opts)
	local min, max, step, unit = opts.min or 0, opts.max or 1, opts.step or 1, opts.unit or ""
	local size = opts.slide ~= false and math.max(BAR_MIN, math.min(BAR_MAX, page.width - 250)) or 0
	local row = newRow(page, ROW, "stepper")
	row:EnableMouse(false)
	labels(page, row, label, opts, 2 * ARROW + size + VALUE_W + PAD)
	local function apply(to)
		to = math.max(min, math.min(max, min + round(to - min, step)))
		if math.abs(to - (tonumber(get()) or min)) < step / 1000 then return end

		local ok, why = set(to)
		if ok == false and not opts.set then return refuse(row, why) end

		row.why = ok == false and (why or "") or nil
		row.refresh()
	end
	local minus = arrow(row, "Minimal_SliderBar_Button_Left", ARROW_LEFT)
	local plus = arrow(row, "Minimal_SliderBar_Button_Right", ARROW_RIGHT)
	row.value = font(row, "GameFontHighlightMed2")
	row.value:SetWidth(VALUE_W)
	row.minus, row.plus = minus, plus
	minus:SetHitRectInsets(-PAD, 0, 0, 0)
	plus:SetHitRectInsets(0, -PAD, 0, 0)
	if size > 0 then
		row.bar = newBar(row, size, function(share) apply(min + share * (max - min)) end)
		row.value:SetJustifyH("RIGHT")
		row.value:SetPoint("RIGHT", -PAD, 0)
		plus:SetPoint("RIGHT", -PAD - VALUE_W, 0)
		row.bar:SetPoint("RIGHT", -PAD - VALUE_W - ARROW, 0)
	else
		row.value:SetJustifyH("CENTER")
		row.value:SetPoint("RIGHT", -PAD - ARROW, 0)
		plus:SetPoint("RIGHT", -PAD, 0)
	end
	minus:SetPoint("RIGHT", -PAD - VALUE_W - ARROW - size, 0)
	function row.refresh()
		local v = tonumber(get()) or min
		local stop = blocked(opts)
		local live = not row.locked and not stop
		minus:SetEnabled(live and v > min)
		plus:SetEnabled(live and v < max)
		paint(row, live, row.refused or row.why or stop)
		row.value:SetFontObject(live and "GameFontHighlightMed2" or "GameFontDisableMed2")
		row.value:SetText(Hub.Format(v, unit, opts.fmt, step))
		if row.bar then row.bar.Paint(max > min and math.max(0, math.min(1, (v - min) / (max - min))) or 0, live) end
	end
	local function nudge(dir) if not swiping() then apply((tonumber(get()) or min) + dir * step) end end
	minus:SetScript("OnClick", function() nudge(-1) end)
	plus:SetScript("OnClick", function() nudge(1) end)

	return row
end

local function segment(parent, text, onClick)
	local b = CreateFrame("Button", nil, parent)
	local edge, back = fill(b, "BACKGROUND", EDGE_COLOR), fill(b, "BORDER", FILL, 1)
	b.label = b:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	b.label:SetPoint("LEFT", 4, 0)
	b.label:SetPoint("RIGHT", -4, 0)
	b.label:SetText(ns.L(text))
	b:SetScript("OnClick", onClick)
	function b.Paint(on, live)
		local rim, ink, body = on and GOLD or EDGE_COLOR, not live and INK_OFF or on and GOLD or { 1, 1, 1 }, on and FILL_ON or FILL
		b.lit = on
		b:SetEnabled(live)
		edge:SetColorTexture(rim[1], rim[2], rim[3], live and 1 or ARROW_OFF)
		back:SetColorTexture(body[1], body[2], body[3], 1)
		b.label:SetTextColor(ink[1], ink[2], ink[3])
	end

	return b
end

-- Beside the label when there is room, else on a line of their own.
local function choice(page, key, label, ids, names, opts)
	if ns.OWNER[key] == "app" then return readOnly(page, key, label, tostring) end

	local get, set = binding(key, opts)
	local sizes, total = {}, SEG_GAP * (#ids - 1)
	for i, id in ipairs(ids) do
		local text = tostring(names[i] or id)
		local probe = font(page.content, "GameFontHighlight", text)
		sizes[i] = math.max(#text < 3 and SEG_SHORT or SEG_MIN, (probe:GetStringWidth() or 0) + 2 * PAD)
		total = total + sizes[i]
		probe:Hide()
	end
	local stacked = total > page.width * 0.6
	local row = newRow(page, stacked and ROW + SEG or ROW, "choice")
	row:EnableMouse(false)
	labels(page, row, label, opts, stacked and 0 or total)
	row.buttons = {}
	local x = stacked and PAD or page.width - PAD - total
	for i, id in ipairs(ids) do
		local w = stacked and (page.width - 2 * PAD - SEG_GAP * (#ids - 1)) / #ids or sizes[i]
		local b = segment(row, names[i] or tostring(id), function()
			if swiping() or get() == id then return end

			local ok, why = set(id)
			if ok == false then return refuse(row, why) end

			row.refresh()
		end)
		b:SetSize(w, SEG)
		b:SetHitRectInsets(0, 0, (SEG - ROW) / 2, (SEG - ROW) / 2)
		if stacked then b:SetPoint("BOTTOMLEFT", x, (ROW - SEG) / 2) else b:SetPoint("LEFT", x, 0) end
		x = x + w + SEG_GAP
		row.buttons[i] = b
	end
	function row.refresh()
		local reason = row.refused or blocked(opts)
		local live, value = not row.locked and not reason, get()
		for i, b in ipairs(row.buttons) do b.Paint(ids[i] == value, live) end
		paint(row, live, reason)
		if stacked then
			row.label:ClearAllPoints()
			row.label:SetPoint("TOPLEFT", row.left, -PAD)
		end
	end

	return row
end

local function button(page, label, fn, opts)
	local row = newRow(page, BTN_ROW, "button", opts.beside and page.rows[#page.rows])
	row:EnableMouse(false)
	local b = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
	b:SetPoint("TOPLEFT", PAD / 2, -(BTN_ROW - BTN) / 2)
	b:SetPoint("BOTTOMRIGHT", -PAD / 2, (BTN_ROW - BTN) / 2)
	b:SetNormalFontObject("GameFontNormalMed2")
	b:SetHighlightFontObject("GameFontHighlightMed2")
	b:SetDisabledFontObject("GameFontDisableMed2")
	b:SetText(ns.L(label))
	b:SetScript("OnClick", function() if not swiping() then fn() end end)
	row.button = b
	function row.refresh() b:SetEnabled(not blocked(opts)) end

	return row
end

local function newDot(parent, label)
	local dot = parent:CreateTexture(nil, "OVERLAY")
	dot:SetAtlas("communities-icon-notification")
	dot:SetSize(DOT, DOT)
	dot:SetPoint("LEFT", label, "RIGHT", 6, 0)

	return dot
end

-- A way to a further page. to: its id, or a function.
local function link(page, label, to, opts)
	local row = newRow(page, ROW, "link")
	local icon = opts.icon and ROW - PAD or 0
	row.left = PAD + icon
	row.label = font(row, "GameFontNormalMed2", label)
	row.label:SetPoint("LEFT", row.left + (icon > 0 and PAD or 0), 0)
	if opts.icon then
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(icon, icon)
		row.icon:SetPoint("LEFT", PAD, 0)
	end
	local go = row:CreateTexture(nil, "ARTWORK")
	go:SetAtlas("Minimal_SliderBar_Button_Right")
	go:SetSize(ARROW_RIGHT[1], ARROW_RIGHT[2])
	go:SetPoint("RIGHT", -PAD - 4, 0)
	row.value = font(row, "GameFontHighlightMed2")
	row.value:SetPoint("RIGHT", go, "LEFT", -PAD, 0)
	row.badge = newDot(row, row.label)
	function row.refresh()
		row.badge:SetShown(not not (opts.badge and opts.badge()))
		row.value:SetText(opts.value and opts.value() or "")
		if opts.icon then opts.icon(row.icon) end
	end
	tappable(row, type(to) == "function" and to or function() Hub.Open(to) end)

	return row
end

local function section(page, title, note)
	local row = newRow(page, SECTION, "section")
	row:EnableMouse(false)
	row.text = font(row, "GameFontHighlightLarge", title)
	row.text:SetPoint("BOTTOMLEFT", PAD, 4)
	if note then
		row.note = font(row, "GameFontHighlight", note)
		row.note:SetTextColor(NOTE[1], NOTE[2], NOTE[3])
		row.note:SetPoint("BOTTOMLEFT", row.text, "BOTTOMRIGHT", PAD, 1)
	end
	function row.refresh() end

	return row
end

local function newUi(page)
	return {
		Section = function(title, note) return section(page, title, note) end,
		Toggle = function(key, label, opts) return toggle(page, key, label, opts or {}) end,
		Stepper = function(key, label, opts) return stepper(page, key, label, opts or {}) end,
		Choice = function(key, label, ids, names, opts) return choice(page, key, label or "", ids, names or ids, opts or {}) end,
		Button = function(label, fn, opts) return button(page, label, fn, opts or {}) end,
		Link = function(label, to, opts) return link(page, label, to, opts or {}) end,
		Info = function(label, valueFn, opts) return info(page, label, valueFn, opts or {}) end,
	}
end

-- Scroll -----------------------------------------------------------------------------------------------------------------
-- The page, and the list beside it where it does not fit.

local function maxScroll(pane)
	local content = pane == list and list.body or pane == scroll and current and current.content
	return math.max(0, (content and content:GetHeight() or 0) - (pane:GetHeight() or 0))
end

local function paintBar(pane)
	local room, max = pane:GetHeight() or 0, maxScroll(pane)
	pane.strip:SetShown(max > 0)
	if max <= 0 then return end

	local size = math.min(room, math.max(MIN_THUMB, room * room / (room + max)))
	pane.thumb:SetHeight(size)
	pane.thumb:SetPoint("TOP", 0, -(pane:GetVerticalScroll() or 0) / max * (room - size))
end

local function scrollTo(pane, y)
	pane:SetVerticalScroll(math.max(0, math.min(y, maxScroll(pane))))
	paintBar(pane)
end

-- A tap leaves the rows alone; past SLOP dp the page follows the finger and rows ignore taps until one frame after it lifts
-- (the lift's click can arrive before this poll sees the button up). A finger that went down on a slider and leaves it sideways
-- moves its thumb instead. beside: it is on the list.
function Hub.Track(down, over, y, x, beside)
	if not hub then return end
	if not (down and (hub.drag or over)) then
		hub.moved = hub.moved == true and "lift" or false
		hub.drag, hub.slide, hub.sliding = nil, nil, nil
		return
	end
	if not hub.drag then
		local pane = beside and list or scroll
		hub.drag = { y = y, x = x, pane = pane, from = pane:GetVerticalScroll() or 0 }
		return
	end
	local across, along = math.abs((x or 0) - (hub.drag.x or 0)), math.abs(y - hub.drag.y)
	if not hub.moved then
		if math.max(along, hub.slide and across or 0) < ns.Dp(SLOP) then return end

		hub.moved, hub.sliding = true, hub.slide and across > along
	end
	if hub.sliding then return hub.slide.Slide(x) end

	scrollTo(hub.drag.pane, hub.drag.from + (y - hub.drag.y) / hub.unit)
end

-- Frame ------------------------------------------------------------------------------------------------------------------

-- Visual only: the finger scrolls the pane itself.
local function newStrip(pane, parent, x, from, to)
	local strip = CreateFrame("Frame", nil, parent)
	strip:SetWidth(6)
	strip:SetPoint("TOPRIGHT", x, from)
	strip:SetPoint("BOTTOMRIGHT", x, to)
	local track = strip:CreateTexture(nil, "BACKGROUND")
	track:SetColorTexture(0, 0, 0, 0.4)
	track:SetAllPoints()
	local thumb = CreateFrame("Frame", nil, strip)
	thumb:SetWidth(8)
	local top, bottom, middle = thumb:CreateTexture(nil, "ARTWORK"), thumb:CreateTexture(nil, "ARTWORK"), thumb:CreateTexture(nil, "ARTWORK")
	top:SetAtlas("minimal-scrollbar-small-thumb-top", true)
	top:SetPoint("TOP")
	bottom:SetAtlas("minimal-scrollbar-small-thumb-bottom", true)
	bottom:SetPoint("BOTTOM")
	middle:SetAtlas("minimal-scrollbar-small-thumb-middle")
	middle:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
	middle:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT")
	pane.strip, pane.thumb = strip, thumb
end

local function build()
	if hub then return end

	hub = CreateFrame("Frame", "ForeverGoHub", UIParent, "SettingsFrameTemplate")
	layer = ns.Layer(hub)
	hub:SetFrameLevel(150)
	hub:EnableMouse(true)
	hub:Hide()
	-- The template's fill is translucent; black under it keeps the text readable over the world.
	local under = (hub.Bg or hub):CreateTexture(nil, "BACKGROUND", nil, -8)
	under:SetColorTexture(0, 0, 0, 1)
	under:SetAllPoints()
	hub.title = hub.NineSlice.Text
	hub.title:SetFontObject("GameFontNormalMed2")
	local close = hub.ClosePanelButton
	close:SetScript("OnClick", function() Hub.Close() end)
	close:SetSize(CLOSE, CLOSE)
	close:ClearAllPoints()
	close:SetPoint("TOPRIGHT", 1, 2)
	close:SetHitRectInsets(-CLOSE_REACH, -CLOSE_REACH, -CLOSE_REACH, -CLOSE_REACH)
	hub.back = arrow(hub, "Minimal_SliderBar_Button_Left", ARROW_LEFT)
	hub.back:SetSize(ROW, TITLE)
	hub.back:SetPoint("TOPLEFT", 4, 0)
	hub.back:SetHitRectInsets(0, 0, -(ROW - TITLE) / 2, -(ROW - TITLE) / 2)
	hub.back:SetFrameLevel(close:GetFrameLevel() + 1)
	hub.back:SetScript("OnClick", function() Hub.Back() end)

	list = CreateFrame("ScrollFrame", nil, hub)
	list:SetPoint("TOPLEFT", LIST_X, -LIST_Y)
	list:EnableMouse(true)
	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", function(_, delta) scrollTo(list, (list:GetVerticalScroll() or 0) - delta * ROW) end)
	list.body = CreateFrame("Frame", nil, list)
	list:SetScrollChild(list.body)
	newStrip(list, list, 0, 0, 0)
	list.strip:SetFrameLevel(list:GetFrameLevel() + 5)
	list.entries = {}
	hub.line = hub:CreateTexture(nil, "ARTWORK")
	hub.line:SetColorTexture(0.42, 0.32, 0.21, 0.8)
	hub.line:SetWidth(1)
	hub.line:SetPoint("TOPLEFT", LIST_X + LIST_W + 4, -PAGE_Y - 4)
	hub.line:SetPoint("BOTTOMLEFT", LIST_X + LIST_W + 4, BOTTOM + 4)

	scroll = CreateFrame("ScrollFrame", nil, hub)
	scroll:EnableMouse(true)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(_, delta) scrollTo(scroll, (scroll:GetVerticalScroll() or 0) - delta * ROW) end)
	scroll:SetScript("OnUpdate", function()
		layer.settle()
		local x, y = GetCursorPosition()
		local unit = UIParent:GetEffectiveScale()
		local beside = wide and list:IsMouseOver()
		Hub.Track(IsMouseButtonDown and IsMouseButtonDown("LeftButton") and true or false, (beside or scroll:IsMouseOver()) and layer.touched(), y / unit, x / unit, beside)
	end)
	newStrip(scroll, hub, -8, -PAGE_Y - 8, BOTTOM + 4)

	-- Escape through a binding: with the keyboard enabled here, the app's Reload key did nothing while the hub was open.
	CreateFrame("Button", "ForeverGoHubEscape", hub):SetScript("OnClick", Hub.Close)
	hub:SetScript("OnShow", function() ns.BindEscape(hub, "ForeverGoHubEscape") end)
	hub:SetScript("OnHide", function()
		ns.BindEscape(hub)
		-- Still shown itself: only the whole interface went (a movie).
		if not hub:IsShown() then ns.Fire("FWT_HUB_CLOSED") end
	end)
end

local function newEntry()
	local entry = CreateFrame("Button", nil, list.body)
	entry.active = entry:CreateTexture(nil, "BACKGROUND")
	entry.active:SetAtlas("Options_List_Active")
	entry.active:SetAllPoints()
	entry:SetPushedAtlas("Options_List_Hover")
	entry.label = font(entry, "GameFontNormalMed2")
	entry.label:SetPoint("LEFT", PAD * 2, 0)
	entry.badge = newDot(entry, entry.label)
	entry:SetScript("OnClick", function() if not swiping() then Hub.Open(entry.id) end end)

	return entry
end

-- The list beside the page, every entry as high as a finger needs. Where they do not fit it scrolls, apart from the page. The open one comes
-- into view when it opens; after that the list stays where the finger left it.
local function paintList()
	list:SetShown(wide)
	hub.line:SetShown(wide)
	if not wide then return end

	local groups, open = sorted(), group(current)
	local room = (hub:GetHeight() or 0) - LIST_Y - BOTTOM
	list:SetSize(LIST_W, math.min(room, ROW * #groups))
	list.body:SetSize(LIST_W, ROW * #groups)
	local at = list:GetVerticalScroll() or 0
	for i, page in ipairs(groups) do
		local entry = list.entries[i] or newEntry()
		local badge, on = page.spec.badge, page == open
		list.entries[i], entry.id = entry, page.id
		if on and (list.open ~= page.id or list.room ~= room) then at = math.max(i * ROW - room, math.min(at, (i - 1) * ROW)) end
		entry:SetSize(LIST_W, ROW)
		entry:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
		entry.label:SetText(ns.L(page.spec.title))
		entry.label:SetFontObject(on and "GameFontHighlightMed2" or "GameFontNormalMed2")
		entry.active:SetShown(on)
		entry.badge:SetShown(not not (badge and badge()))
		entry:Show()
	end
	for i = #groups + 1, #list.entries do list.entries[i]:Hide() end
	list.open, list.room = open and open.id, room
	scrollTo(list, at)
end

local function place()
	local dock = ns.Dock()
	local across = dock.edge - dock.left
	local scale = math.min(ns.Dp(1), across / (PAGE_MIN + EDGE))
	local room = across / scale
	wide = not ns.Upright() and room >= SIDE + PAGE_MIN
	width = math.min(PAGE_W, room - (wide and SIDE or EDGE))
	local w = width + (wide and SIDE or EDGE)
	local left = wide and dock.left or dock.left + (across - w * scale) / 2
	hub.unit = scale
	hub:SetScale(scale)
	hub:SetSize(w, math.min(MAX_H, (dock.bottom - dock.top) / scale))
	hub:ClearAllPoints()
	hub:SetPoint("TOPLEFT", UIParent, "TOPLEFT", left / scale, -dock.top / scale)
	scroll:ClearAllPoints()
	scroll:SetPoint("TOPLEFT", wide and SIDE - 18 or LIST_X, -PAGE_Y)
	scroll:SetSize(width, hub:GetHeight() - PAGE_Y - BOTTOM)
end

local function stampOf(page) return page.spec.stamp and page.spec.stamp() end

local function stale(page) return not page.content or page.width ~= width or page.stamp ~= stampOf(page) end

-- back: to where the page was scrolled when it was left.
local function showPage(page, back)
	if current and current.content then
		current.at = scroll:GetVerticalScroll() or 0
		if current ~= page then current.content:Hide() end
	end
	if stale(page) then
		if page.content then page.content:Hide() end
		page.width, page.stamp = width, stampOf(page)
		page.content = CreateFrame("Frame", nil, scroll)
		page.content:SetWidth(width)
		page.y, page.rows = 0, {}
		page.spec.build(page, newUi(page))
	end
	current = page
	if page.id ~= "list" then ns.db.hub.page = group(page).id end
	scroll:SetScrollChild(page.content)
	page.content:Show()
	hub.title:SetText((page.spec.parent or not wide) and ns.L(page.spec.title) or "ForeverGo")
	hub.back:SetShown(page.id ~= "list" and (page.spec.parent ~= nil or not wide))
	scrollTo(scroll, back and page.at or 0)
	Hub.Refresh()
end

-- Registry and entry points ----------------------------------------------------------------------------------------------

function Hub.AddPage(id, spec)
	local old = pages[id]
	local page = { id = id, spec = spec, at = old and old == current and scroll:GetVerticalScroll() or 0 }
	if old and old.content then old.content:Hide() end
	pages[id] = page
	if not old or old ~= current then return Hub.Refresh() end

	current = nil
	if Hub.IsOpen() then showPage(page, true) end
end

function Hub.IsOpen() return not not (hub and hub:IsShown()) end

function Hub.Open(id)
	if InCombatLockdown() then
		ns.Print(ns.L("Settings open out of combat"))
		return false
	end
	if not ns.db then return false end

	if type(ns.db.hub) ~= "table" then ns.db.hub = {} end
	build()
	resume = nil
	if offer then offer:Hide() end
	if not Hub.IsOpen() then list.open = nil end
	hub:Show()
	layer.front()
	place()
	local page = find(id)
	if not page or page == pages.list then page = wide and lastGroup() or pages.list end
	showPage(page)

	return true
end

function Hub.Back()
	local page = current and find(current.spec.parent) or not wide and pages.list
	if page then showPage(page, true) end
end

function Hub.Close()
	if hub then hub:Hide() end
end

function Hub.Refresh()
	if not (Hub.IsOpen() and current) then return end
	if stale(current) then return showPage(current, true) end

	for _, row in ipairs(current.rows) do row.refresh() end
	paintList()
	paintBar(scroll)
end

Hub.AddPage("list", { title = "ForeverGo", hidden = true,
	stamp = function()
		local out = {}
		for i, page in ipairs(sorted()) do out[i] = page.id .. page.spec.title end

		return table.concat(out, "\n")
	end,
	build = function(_, ui) for _, page in ipairs(sorted()) do ui.Link(page.spec.title, page.id, { badge = function() return page.spec.badge and page.spec.badge() end }) end end,
})

-- Confirm --------------------------------------------------------------------------------------------------------------
-- Not a StaticPopup: those are Blizzard's frames, Windows.lua docks them under the top row, and showing one from addon code
-- taints it.

local dialog

function ns.Confirm(text, onAccept, accept, cancel)
	if not dialog then
		dialog = ns.Dialog("ForeverGoConfirm")
		dialog.no:SetScript("OnClick", function() dialog:Hide() end)
		-- The secure reload cover must leave before combat: hiding a parent of a protected frame in combat is blocked.
		dialog:SetScript("OnHide", function() if ns.UncoverReload then ns.UncoverReload() end end)
		ns.Listen("PLAYER_REGEN_DISABLED", function() if dialog:IsShown() then dialog:Hide() end end)
	end
	dialog.yes:SetText(accept or YES)
	dialog.no:SetText(cancel or NO)
	dialog.yes:SetScript("OnClick", function()
		dialog:Hide()
		onAccept()
	end)
	dialog.Ask(text)
	-- ReloadUI itself is forbidden to addons here: the secure /reload button takes the tap instead.
	if onAccept == ReloadUI and ns.CoverReload then ns.CoverReload(dialog.yes) end
end

-- Combat -----------------------------------------------------------------------------------------------------------------

local function showOffer()
	if not offer then
		offer = CreateFrame("Button", nil, UIParent, "UIPanelButtonTemplate")
		offer:SetFrameStrata("DIALOG")
		offer:SetFrameLevel(150)
		offer:SetSize(240, BTN)
		offer:SetText(ns.L("Resume ForeverGo settings"))
		offer:SetScript("OnClick", function(self)
			self:Hide()
			Hub.Open(self.page)
		end)
	end
	local dock = ns.Dock()
	local serial = (offer.serial or 0) + 1
	offer.page, offer.serial, resume = resume, serial, nil
	offer:SetScale(ns.Dp(1))
	offer:ClearAllPoints()
	offer:SetPoint("TOP", UIParent, "TOP", 0, -ns.Unit(dock.top))
	offer:Show()
	if C_Timer and C_Timer.After then C_Timer.After(RESUME_SECONDS, function() if offer.serial == serial then offer:Hide() end end) end
end

ns.Listen("PLAYER_REGEN_DISABLED", function()
	-- An offer still up when the next fight starts is offered again after it.
	if offer and offer:IsShown() then
		resume = offer.page
		offer:Hide()
	end
	if not Hub.IsOpen() then return end

	resume = current and current.id
	Hub.Close()
end)

ns.Listen("PLAYER_REGEN_ENABLED", function()
	if not resume then return end

	ns.Print(ns.L("Resume settings: /ftui"))
	showOffer()
end)

ns.Listen("GLOBAL_MOUSE_DOWN", function() if Hub.IsOpen() and not InCombatLockdown() and layer.touched() then layer.front() end end)
ns.Listen("FWT_ENABLED", function(on) if not on then Hub.Close() end end)
-- Turned or folded: the page is built again for its new width. The list alone is only for a narrow window.
ns.Listen("FWT_SCREEN", function()
	if not Hub.IsOpen() then return end

	place()
	showPage(wide and current == pages.list and lastGroup() or current, true)
end)

-- One redraw per frame however many settings change in it.
local function refreshSoon()
	if soon or not Hub.IsOpen() then return end
	if not (C_Timer and C_Timer.After) then return Hub.Refresh() end

	soon = true
	C_Timer.After(0, function()
		soon = false
		Hub.Refresh()
	end)
end
for _, event in ipairs({ "FWT_SETTING", "FWT_GRID", "FWT_MENU_ORDER", "FWT_INTERACT_ASKED" }) do ns.Listen(event, refreshSoon) end
