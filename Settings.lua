-- Settings: BagsNasty's own settings window.
--
-- One window with a left nav: six BagsNasty pages and three Pack Yer Bags pages. It opens from
-- the minimap button, /bn options, the AddOn Compartment and Options > AddOns > BagsNasty.
-- Everything is drawn with flat textures; media/ holds the check mark, chevron, close X, slider
-- dot, fade, power and banner (made from sandy's banner by tools/make-banner.py).
--
-- A page is a list of items stacked top to bottom. Each item has place(y, width), which
-- positions it and returns the next y, and an optional refresh(), which reloads its value.
-- Widgets are added with Page methods (page:Toggle, page:Slider, page:ItemList...). A page is
-- built the first time it is shown, refreshed every time it is shown or a setting changes, and
-- laid out again when the window is resized. Each page is built by one Build<Page>(page).

local _, ns = ...

local Settings = {}
ns.Settings = Settings

local MEDIA = ns.MEDIA
local W, H = 760, 570
local MIN_W, MIN_H, MAX_W, MAX_H = 640, 500, 1200, 900
local HEADER_H, NAV_W, FOOTER_H = 92, 180, 48
local ROW_H, PAD = 34, 20
local BANNER_W, BANNER_H = 1024, 332 -- the part of media/banner (1024x512) the picture uses

-- Colors, from the logo: dark leather, gold trim, toxic green.
local C = {
	bg = { 0.075, 0.058, 0.043, 0.97 },
	panel = { 0.11, 0.085, 0.06, 1 },
	box = { 0.04, 0.03, 0.02, 1 },
	row = { 1, 0.9, 0.7, 0.035 },
	line = { 1, 0.9, 0.7, 0.08 },
	border = { 0.36, 0.28, 0.18, 1 },
	gold = { 0.95, 0.76, 0.35, 1 },
	accent = { 0.40, 0.85, 0.25, 1 },
	text = { 0.93, 0.90, 0.85, 1 },
	dim = { 0.62, 0.57, 0.50, 1 },
}

local win
local pages, navButtons, groupLabels = {}, {}, {}
local current
local PageOn, RefreshChrome -- forward: defined with the nav below

-- ----------------------------------------------------------------- drawing helpers

-- A flat color texture.
local function Tex(parent, color, layer)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND")
	t:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
	return t
end

-- A texture that fades from color on the left to clear on the right along a soft curve
-- (media/fade), so it has no hard edge where it ends.
local function Fade(parent, color, layer)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND")
	t:SetTexture(MEDIA .. "fade")
	t:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
	return t
end

-- A 1px outline drawn with four textures. Returns a function that recolors it.
local function Outline(f, color)
	local edges = {}
	for i = 1, 4 do
		edges[i] = Tex(f, color, "BORDER")
	end
	edges[1]:SetPoint("TOPLEFT")
	edges[1]:SetPoint("TOPRIGHT")
	edges[1]:SetHeight(1)
	edges[2]:SetPoint("BOTTOMLEFT")
	edges[2]:SetPoint("BOTTOMRIGHT")
	edges[2]:SetHeight(1)
	edges[3]:SetPoint("TOPLEFT")
	edges[3]:SetPoint("BOTTOMLEFT")
	edges[3]:SetWidth(1)
	edges[4]:SetPoint("TOPRIGHT")
	edges[4]:SetPoint("BOTTOMRIGHT")
	edges[4]:SetWidth(1)
	return function(c)
		for _, e in ipairs(edges) do
			e:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
		end
	end
end

-- A left-aligned font string in the game's standard font.
local function Text(parent, size, color)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFont(_G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "")
	fs:SetTextColor(color[1], color[2], color[3], color[4] or 1)
	fs:SetJustifyH("LEFT")
	return fs
end

-- A frame's width, or fallback before the game has sized it.
local function WidthOf(frame, fallback)
	local w = frame:GetWidth()
	return (type(w) == "number" and w > 0) and w or fallback
end

-- A font string's height once wrapped.
local function HeightOf(fs)
	return math.ceil(fs:GetStringHeight() or 12)
end

-- An item's name: the one given, else the client's, else "item 12345".
local function ItemName(id, name)
	local facts = not name and ns.Compat.ItemFacts(id)
	return name or (facts and facts.name) or ("item " .. id)
end

-- ----------------------------------------------------------------- controls

-- A flat button with a thin border that turns gold on hover.
local function FlatButton(parent, label, width, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(width, 26)
	Tex(b, C.panel):SetAllPoints()
	local paint = Outline(b, C.border)
	b.label = Text(b, 12, C.text)
	b.label:SetPoint("CENTER")
	b.label:SetText(label)
	b:SetScript("OnEnter", function()
		paint(C.gold)
	end)
	b:SetScript("OnLeave", function()
		paint(C.border)
	end)
	b:SetScript("OnClick", onClick)
	return b
end

-- A clean square checkbox: dark box, green fill and a dark check when on. enabled() (optional)
-- greys it out when it returns false. b.get() reads the setting.
local function Checkbox(parent, get, set, enabled)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(18, 18)
	Tex(b, C.box):SetAllPoints()
	local fill = Tex(b, C.accent, "ARTWORK")
	fill:SetPoint("TOPLEFT", 1, -1)
	fill:SetPoint("BOTTOMRIGHT", -1, 1)
	local mark = b:CreateTexture(nil, "OVERLAY")
	mark:SetTexture(MEDIA .. "check")
	mark:SetVertexColor(0.06, 0.05, 0.03)
	mark:SetPoint("TOPLEFT", 1, -1)
	mark:SetPoint("BOTTOMRIGHT", -1, 1)
	local paint = Outline(b, C.border)
	b.Paint = function()
		local on = get() and true or false
		local active = not enabled or enabled()
		fill:SetShown(on)
		mark:SetShown(on)
		b:SetAlpha(active and 1 or 0.35)
		b:SetEnabled(active)
	end
	b:SetScript("OnClick", function()
		set(not get())
		b.Paint()
	end)
	b:SetScript("OnEnter", function()
		paint(C.gold)
	end)
	b:SetScript("OnLeave", function()
		paint(C.border)
	end)
	b.get = get -- for tests
	b.isCheck = true
	return b
end

-- A slider with a box showing the value (format(value)); a number typed in the box sets it too.
local function SliderControl(parent, min, max, step, get, set, format)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(240, 22)
	local sl = CreateFrame("Slider", nil, holder)
	sl:SetOrientation("HORIZONTAL")
	sl:SetSize(170, 14)
	sl:SetPoint("LEFT")
	sl:SetMinMaxValues(min, max)
	sl:SetValueStep(step)
	sl:SetObeyStepOnDrag(true)
	local track = Tex(sl, { 1, 0.9, 0.7, 0.14 })
	track:SetHeight(4)
	track:SetPoint("LEFT")
	track:SetPoint("RIGHT")
	sl:SetThumbTexture(MEDIA .. "dot")
	local thumb = sl:GetThumbTexture()
	if thumb then
		thumb:SetSize(14, 14)
		thumb:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
	end
	local box = CreateFrame("EditBox", nil, holder)
	box:SetSize(56, 22)
	box:SetPoint("RIGHT")
	box:SetAutoFocus(false)
	box:SetFontObject("GameFontHighlightSmall")
	box:SetJustifyH("CENTER")
	Tex(box, C.box):SetAllPoints()
	Outline(box, C.border)
	local quiet = false
	holder.Refresh = function()
		quiet = true
		sl:SetValue(get())
		quiet = false
		if not box:HasFocus() then
			box:SetText(format(get()))
		end
	end
	sl:SetScript("OnValueChanged", function(_, value)
		value = math.floor(value / step + 0.5) * step
		box:SetText(format(value))
		if not quiet then
			set(value)
		end
	end)
	box:SetScript("OnEnterPressed", function(self)
		local n = tonumber((self:GetText() or ""):match("[%d%.]+"))
		if n then
			set(math.min(max, math.max(min, math.floor(n / step + 0.5) * step)))
		end
		self:ClearFocus()
		holder.Refresh()
	end)
	box:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
		holder.Refresh()
	end)
	holder.slider = sl
	return holder
end

-- A dropdown: a flat button showing the current choice; a click opens a menu of the choices.
-- list() returns { { value, label } } and is read again each time; with no choices the button
-- shows emptyText and does nothing.
local function DropdownControl(parent, list, get, set, emptyText)
	local b = FlatButton(parent, "", 220, nil)
	b.label:ClearAllPoints()
	b.label:SetPoint("LEFT", 10, 0)
	b.label:SetPoint("RIGHT", -26, 0)
	b.label:SetWordWrap(false)
	local chevron = b:CreateTexture(nil, "OVERLAY")
	chevron:SetTexture(MEDIA .. "chevron")
	chevron:SetSize(14, 14)
	chevron:SetPoint("RIGHT", -8, 0)
	chevron:SetVertexColor(C.dim[1], C.dim[2], C.dim[3])
	b.Refresh = function()
		local entries = list()
		local name
		for _, e in ipairs(entries) do
			if e[1] == get() then
				name = e[2]
			end
		end
		b.label:SetText(name or (entries[1] and entries[1][2]) or emptyText or "")
		b:SetAlpha(#entries > 0 and 1 or 0.5)
	end
	b:SetScript("OnClick", function(self)
		local M = _G.MenuUtil
		if #list() == 0 or type(M) ~= "table" or type(M.CreateContextMenu) ~= "function" then
			return
		end
		M.CreateContextMenu(self, function(_, root)
			-- A long list scrolls instead of filling the screen.
			if root.SetScrollMode then
				root:SetScrollMode(300)
			end
			for _, e in ipairs(list()) do
				root:CreateRadio(e[2], function()
					return get() == e[1]
				end, function()
					set(e[1])
					b.Refresh()
				end)
			end
		end)
	end)
	return b
end

-- A one-line text box. Enter calls apply(text), Escape puts back get().
local function EditControl(parent, width, maxLetters, get, apply)
	local box = CreateFrame("EditBox", nil, parent)
	box:SetSize(width, 24)
	box:SetAutoFocus(false)
	box:SetFontObject("GameFontHighlight")
	box:SetTextInsets(8, 8, 0, 0)
	box:SetMaxLetters(maxLetters)
	Tex(box, C.box):SetAllPoints()
	local paint = Outline(box, C.border)
	box:SetScript("OnEditFocusGained", function()
		paint(C.gold)
	end)
	box:SetScript("OnEditFocusLost", function()
		paint(C.border)
	end)
	box:SetScript("OnEnterPressed", function(self)
		apply(self:GetText() or "")
		self:SetText(get())
		self:ClearFocus()
	end)
	box:SetScript("OnEscapePressed", function(self)
		self:SetText(get())
		self:ClearFocus()
	end)
	box.Refresh = function()
		if not box:HasFocus() then
			box:SetText(get())
		end
	end
	return box
end

-- The waypoint key picker. Left-click, then press a key (or a combo like Alt + W, or a modifier
-- on its own, or a modifier + mouse click). Escape cancels, a right-click clears it.
local function KeyPickerControl(parent)
	local WP = ns.Waypoint
	local b = FlatButton(parent, "", 170, nil)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
	local capturing, modifier = false, nil
	b.Refresh = function()
		if capturing then
			b.label:SetText(modifier and (WP.Label(modifier) .. " + ...") or "Press a key...")
		else
			b.label:SetText(ns.db.wayKey and WP.Label(ns.db.wayKey) or "Not set")
		end
	end
	local function Stop()
		capturing, modifier = false, nil
		b:EnableKeyboard(false)
		b.Refresh()
	end
	local function Save(combo)
		ns.db.wayKey = combo
		Stop()
	end
	b:SetScript("OnClick", function(_, button)
		-- While capturing, a click with a modifier held is the key ("Alt + Left click").
		local click = capturing and WP.ClickCombo(button)
		if click then
			Save(click)
			return
		end
		if button == "RightButton" then
			ns.db.wayKey = nil
			Stop()
			return
		end
		if capturing or button ~= "LeftButton" then
			return
		end
		if ns.InCombat() then
			b.label:SetText("After combat")
			return
		end
		capturing, modifier = true, nil
		b:EnableKeyboard(true)
		-- The key pressed next is for this picker, not the game.
		-- restricted-ok: out of combat (checked above), from the player's click.
		b:SetPropagateKeyboardInput(false)
		b.Refresh()
	end)
	b:SetScript("OnKeyDown", function(_, key)
		if not capturing then
			return
		end
		if key == "ESCAPE" then
			Stop()
		elseif WP.MODIFIERS[key] then
			modifier = WP.MODIFIERS[key]
			b.Refresh()
		elseif not WP.REFUSED[key] then
			Save(WP.Combo(key))
		end
	end)
	-- A modifier pressed and let go on its own is the key itself ("Alt").
	b:SetScript("OnKeyUp", function(_, key)
		if capturing and modifier and WP.MODIFIERS[key] == modifier then
			Save(modifier)
		end
	end)
	b:SetScript("OnHide", Stop)
	-- Setting a key script turns keyboard input on, and a frame that takes keys without passing
	-- them on blocks the whole keyboard. The picker only listens after a click.
	Stop()
	return b
end

-- ----------------------------------------------------------------- pages

local Page = {}
Page.__index = Page

-- Adds an item ({ place = fn(y, width) -> next y, refresh = fn or nil }) and returns it.
function Page:Add(item)
	self.items[#self.items + 1] = item
	return item
end

-- Places every item top to bottom and sizes the scroll content to fit.
function Page:Layout()
	local width = WidthOf(self.content, W - NAV_W - 2 * PAD)
	local y = 0
	for _, it in ipairs(self.items) do
		y = it.place(y, width)
	end
	self.content:SetHeight(y + 12)
end

-- Reloads every item's value, then lays the page out again. Wrapped text measures right only
-- after the game draws it, so the layout runs once more on the next frame.
function Page:Refresh()
	-- A page whose group is turned off shows greyed out and takes no clicks.
	local on = PageOn(self.def)
	self.content:SetAlpha(on and 1 or 0.35)
	if on then
		self.blocker:Hide()
	else
		self.blocker:Show()
	end
	for _, it in ipairs(self.items) do
		if it.refresh then
			it.refresh()
		end
	end
	self:Layout()
	C_Timer.After(0, function()
		if self.scroll:IsVisible() then
			self:Layout()
		end
	end)
end

-- A new, empty page: a scroll frame in the window body.
local function NewPage(def)
	local scroll = CreateFrame("ScrollFrame", nil, win.body)
	scroll:SetPoint("TOPLEFT", PAD, -12)
	scroll:SetPoint("BOTTOMRIGHT", -PAD, 8)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(W - NAV_W - 2 * PAD, 10)
	scroll:SetScrollChild(content)
	-- Sits over the page and swallows clicks while the page's group is turned off.
	local blocker = CreateFrame("Frame", nil, scroll)
	blocker:SetAllPoints(scroll)
	blocker:SetFrameLevel((content:GetFrameLevel() or 1) + 50)
	blocker:EnableMouse(true)
	blocker:Hide()
	local page = setmetatable({ def = def, items = {}, scroll = scroll, content = content, blocker = blocker },
		Page)
	scroll:SetScript("OnSizeChanged", function(_, width)
		if width and width > 0 then
			content:SetWidth(width)
			page:Layout()
		end
	end)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local most = math.max(0, (content:GetHeight() or 0) - (self:GetHeight() or 0))
		self:SetVerticalScroll(math.min(most, math.max(0, (self:GetVerticalScroll() or 0) - delta * 40)))
	end)
	scroll:Hide()
	pages[def.key] = page
	return page
end

-- A section heading: small gold capitals over a thin line.
function Page:Section(label)
	local fs = Text(self.content, 11, C.gold)
	fs:SetText(label:upper())
	local line = Tex(self.content, C.line, "ARTWORK")
	line:SetHeight(1)
	local first = #self.items == 0
	return self:Add({
		place = function(y)
			local top = first and 0 or 14
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", 4, -(y + top))
			line:ClearAllPoints()
			line:SetPoint("TOPLEFT", 0, -(y + top + 16))
			line:SetPoint("TOPRIGHT", 0, -(y + top + 16))
			return y + top + 22
		end,
	})
end

-- A row: label (and a grey note under it) on the left, the control made by make(row) on the
-- right. Text wraps before the control instead of running under it. Clicking anywhere on a
-- checkbox row toggles it. Returns the item; item.control is the control.
function Page:Row(label, note, make)
	local r = CreateFrame("Frame", nil, self.content)
	r:SetHeight(ROW_H)
	local hover = Tex(r, C.row)
	hover:SetAllPoints()
	hover:Hide()
	r:EnableMouse(true)
	r:SetScript("OnEnter", function()
		hover:Show()
	end)
	r:SetScript("OnLeave", function()
		hover:Hide()
	end)
	r.label = Text(r, 13, C.text)
	r.label:SetWordWrap(true)
	r.label:SetText(label)
	r.note = false
	if note then
		r.note = Text(r, 11, C.dim)
		r.note:SetWordWrap(true)
		r.note:SetText(note)
	end
	local control = make and make(r)
	if control then
		control:ClearAllPoints()
		control:SetPoint("RIGHT", r, "RIGHT", -10, 0)
		if control.isCheck then
			r:SetScript("OnMouseUp", function()
				if control:IsEnabled() then
					control:Click()
				end
			end)
		end
	end
	return self:Add({
		frame = r,
		control = control,
		place = function(y, width)
			local textW = math.max(80, width - 32 - (control and WidthOf(control, 0) or 0))
			r.label:SetWidth(textW)
			local block = HeightOf(r.label)
			if r.note then
				r.note:SetWidth(textW)
				block = block + 2 + HeightOf(r.note)
			end
			local h = math.max(ROW_H, block + 12)
			r:SetHeight(h)
			local top = math.floor((h - block) / 2)
			r.label:ClearAllPoints()
			r.label:SetPoint("TOPLEFT", 10, -top)
			if r.note then
				r.note:ClearAllPoints()
				r.note:SetPoint("TOPLEFT", r.label, "BOTTOMLEFT", 0, -2)
			end
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 0, -y)
			r:SetPoint("TOPRIGHT", 0, -y)
			return y + h + 2
		end,
		refresh = control and control.Refresh or (control and control.Paint) or nil,
	})
end

-- A checkbox row for any setting. After set(value), the open page refreshes (so settings that
-- depend on it grey out or come back).
function Page:Check(label, note, get, set, enabled)
	local item = self:Row(label, note, function(r)
		return Checkbox(r, get, function(v)
			set(v)
			Settings.Refresh()
		end, enabled)
	end)
	item.check = item.control -- for tests
	item.refresh = item.control.Paint
	return item
end

-- A checkbox row for an on/off saved setting (on unless set to false). onChange(value) runs
-- after the setting is saved.
function Page:Toggle(key, label, note, onChange, enabled)
	return self:Check(label, note, function()
		return ns.db[key] ~= false
	end, function(v)
		ns.db[key] = v
		if onChange then
			onChange(v)
		end
	end, enabled)
end

-- A row of small labelled checkboxes for related on/off settings. items = { { key, text } };
-- text may carry a color code. item.checks = { { check, key } }.
function Page:ToggleRow(label, note, items)
	local boxes = {}
	local item = self:Row(label, note, function(r)
		local holder = CreateFrame("Frame", nil, r)
		local step = 74
		holder:SetSize(#items * step - 14, 20)
		for i, it in ipairs(items) do
			local key = it[1]
			local cb = Checkbox(holder, function()
				return ns.db[key] ~= false
			end, function(v)
				ns.db[key] = v
			end)
			cb:SetPoint("LEFT", (i - 1) * step, 0)
			local fs = Text(holder, 12, C.text)
			fs:SetText(it[2])
			fs:SetPoint("LEFT", cb, "RIGHT", 6, 0)
			boxes[i] = { check = cb, key = key }
		end
		holder.Refresh = function()
			for _, b in ipairs(boxes) do
				b.check.Paint()
			end
		end
		return holder
	end)
	item.checks = boxes -- for tests
	return item
end

-- A slider row from min to max in steps; format(value) is the text in its value box.
function Page:Slider(label, note, min, max, step, get, set, format)
	local item = self:Row(label, note, function(r)
		return SliderControl(r, min, max, step, get, set, format)
	end)
	item.slider = item.control.slider -- for tests
	return item
end

-- A dropdown row: list() returns { { value, label } }, get() the current value. emptyText
-- shows on the button when there are no choices.
function Page:Dropdown(label, note, list, get, set, emptyText)
	local item = self:Row(label, note, function(r)
		return DropdownControl(r, list, get, set, emptyText)
	end)
	item.list, item.set = list, set -- for tests
	return item
end

-- A text box row. Enter calls apply(text).
function Page:Edit(label, note, get, apply)
	return self:Row(label, note, function(r)
		return EditControl(r, 170, 24, get, apply)
	end)
end

-- Text that wraps to the page width. Returns the item; item.fs is the font string.
function Page:Text(value, size, color)
	local fs = Text(self.content, size or 12, color or C.dim)
	fs:SetWordWrap(true)
	fs:SetText(value)
	return self:Add({
		fs = fs,
		place = function(y, width)
			fs:SetWidth(width - 20)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", 10, -(y + 6))
			return y + 6 + HeightOf(fs) + 8
		end,
	})
end

-- A row of flat buttons, wrapping to a second line when the page is narrow.
-- defs = { { label, width, onClick }, ... }.
function Page:Buttons(defs)
	local buttons = {}
	for i, d in ipairs(defs) do
		buttons[i] = FlatButton(self.content, d[1], d[2], d[3])
	end
	return self:Add({
		buttons = buttons, -- for tests
		place = function(y, width)
			local x, top = 10, y + 8
			for i, b in ipairs(buttons) do
				local bw = defs[i][2]
				if x > 10 and x + bw > width then
					x, top = 10, top + 34
				end
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", x, -top)
				x = x + bw + 8
			end
			return top + 26 + 10
		end,
	})
end

-- Two lined-up columns: { { left, right }, ... }, gold on the left, wrapping text on the right.
-- A false entry leaves a small gap between groups.
function Page:Table(rows)
	local cells = {}
	for i, r in ipairs(rows) do
		if r then
			local key = Text(self.content, 12, C.gold)
			key:SetText(r[1])
			local value = Text(self.content, 12, C.text)
			value:SetWordWrap(true)
			value:SetText(r[2])
			cells[i] = { key = key, value = value }
		else
			cells[i] = false
		end
	end
	return self:Add({
		place = function(y, width)
			local keyW = 0
			for _, c in ipairs(cells) do
				if c then
					keyW = math.max(keyW, c.key:GetStringWidth() or 0)
				end
			end
			keyW = math.ceil(keyW) + 16
			y = y + 8
			for _, c in ipairs(cells) do
				if c then
					c.value:SetWidth(math.max(80, width - 20 - keyW))
					c.key:ClearAllPoints()
					c.key:SetPoint("TOPLEFT", 10, -y)
					c.value:ClearAllPoints()
					c.value:SetPoint("TOPLEFT", 10 + keyW, -y)
					y = y + math.max(HeightOf(c.key), HeightOf(c.value)) + 5
				else
					y = y + 8
				end
			end
			return y + 6
		end,
	})
end

-- A list of items with a Remove button each and a Clear all button (two clicks within a few
-- seconds, so one stray click cannot wipe the list). opts: map() -> { [itemID] = entry },
-- name(id, entry), note(entry) -> grey text or nil, summary(n) -> text, changed().
-- Returns the row frames (row.itemID, row.was, row.remove).
function Page:ItemList(opts)
	local page = self
	local summary = page:Text("", 12, C.text)
	local rows, ids = {}, {}
	-- Row i, made the first time it is needed.
	local function Row(i)
		if rows[i] then
			return rows[i]
		end
		local r = CreateFrame("Frame", nil, page.content)
		r:SetHeight(28)
		Tex(r, C.row):SetAllPoints()
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(20, 20)
		r.icon:SetPoint("LEFT", 8, 0)
		r.name = Text(r, 13, C.text)
		r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
		r.name:SetWordWrap(false)
		r.remove = FlatButton(r, "Remove", 76, function()
			local id = r.itemID
			if id then
				opts.map()[id] = nil
				opts.changed()
				page:Refresh()
			end
		end)
		r.remove:SetHeight(22)
		r.remove:SetPoint("RIGHT", -6, 0)
		r.was = Text(r, 11, C.dim)
		r.was:SetJustifyH("RIGHT")
		r.was:SetPoint("RIGHT", r.remove, "LEFT", -10, 0)
		r.was:SetWordWrap(false)
		rows[i] = r
		return r
	end
	local clearAll = FlatButton(page.content, "Clear all", 110, nil)
	clearAll:SetScript("OnClick", function(button)
		if not button.armed then
			button.armed = true
			button.label:SetText("Click again")
			C_Timer.After(3, function()
				button.armed = nil
				button.label:SetText("Clear all")
			end)
			return
		end
		button.armed = nil
		button.label:SetText("Clear all")
		wipe(opts.map())
		opts.changed()
		page:Refresh()
	end)
	page:Add({
		refresh = function()
			local map = opts.map()
			wipe(ids)
			for id in pairs(map) do
				ids[#ids + 1] = id
			end
			table.sort(ids, function(a, b)
				return opts.name(a, map[a]) < opts.name(b, map[b])
			end)
			summary.fs:SetText(opts.summary(#ids))
			for i, id in ipairs(ids) do
				local r = Row(i)
				r.itemID = id
				r.name:SetText(ns.EscapeText(opts.name(id, map[id])))
				r.icon:SetTexture(ns.Compat.ItemIcon(id))
				r.was:SetText(opts.note and opts.note(map[id]) or "")
			end
			for i = #ids + 1, #rows do
				rows[i]:Hide()
				rows[i].itemID = nil
			end
		end,
		place = function(y, width)
			for i = 1, #ids do
				local r = rows[i]
				r.name:SetWidth(math.max(80, width * 0.5 - 40))
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", 0, -y)
				r:SetPoint("TOPRIGHT", 0, -y)
				r:Show()
				y = y + 30
			end
			if #ids > 0 then
				clearAll:ClearAllPoints()
				clearAll:SetPoint("TOPLEFT", 10, -(y + 6))
				clearAll:Show()
				y = y + 40
			else
				clearAll:Hide()
			end
			return y
		end,
	})
	return rows
end

-- ----------------------------------------------------------------- page content

-- Overview: the main windows, what BagsNasty can see, and the tools.
local function BuildOverview(page)
	page:Buttons({
		{ "Open verdict list", 150, function()
			ns.Verdicts.Show()
		end },
		{ "Welcome tour", 120, function()
			ns.Welcome.Show()
		end },
		{ "Log", 80, function()
			ns.Commands.Log()
		end },
	})
	page:Section("Status")
	local status = page:Text("", 12, C.text)
	status.refresh = function()
		status.fs:SetText(table.concat(ns.Options.StatusLines(), "\n"))
	end
	page:Section("Tools")
	page:Buttons({
		{ "Rescan bags", 120, function()
			ns.ScanNow("options")
			page:Refresh()
		end },
		{ "Report an item", 130, function()
			ns.Report.Show()
		end },
		{ "Diagnostics", 120, function()
			ns.Commands.Diag()
		end },
		{ "Export as text", 130, function()
			ns.Commands.Export()
		end },
	})
	page:Text("Report an item: the last item you hovered, for when a verdict is wrong. "
		.. "Diagnostics and Export: text to paste into a bug report.")
end

-- Tooltips and bags: tooltip lines, bag slot marks, the verdict list at vendors.
local function BuildTooltips(page)
	local function Repaint()
		ns.Overlay.Refresh()
	end
	page:Section("Tooltips")
	page:Toggle("tooltips", "Verdicts on item tooltips", "Verdict, reason, quest and where to turn it in.")
	page:Toggle("hideQuestieItems", "Hide Questie's quest lines on item tooltips",
		"They repeat BagsNasty's lines. NPC tooltips are untouched.", nil, function()
			return ns.db.tooltips ~= false
		end)
	page:Section("Bags")
	page:Toggle("bagIcons", "Mark Sell and Trash on bag slots",
		"A coin or a red X. Game bags, EllesmereUI Bags and Baganator.", Repaint)
	page:Toggle("zoneIcons", "Mark items you can turn in here",
		"A yellow ? when the NPC who takes it is in this zone.", Repaint)
	page:Toggle("openAtVendor", "Open the verdict list at vendors",
		"Only when there's something to sell. Right-click a row to sell it.")
end

-- Verdicts: low level quests, auction prices, spec names.
local function BuildVerdicts(page)
	page:Section("Verdicts")
	page:Check("Low level quests read Maybe", "Grey quests in your log. Off: they stay Keep.",
		function()
			return (tonumber(ns.db.outleveledThreshold) or 0) > 0
		end,
		function(v)
			ns.db.outleveledThreshold = v and ns.DEFAULTS.outleveledThreshold or 0
			ns.RequestScan("options")
		end)
	page:Toggle("auction", "Suggest Sell on auction",
		"When Auctionator's recent prices pay clearly more than a vendor.",
		function()
			ns.RequestScan("options")
		end)
	page:Section("Spec names")
	page:Text("Forever doesn't tell addons what your spec slots are. Name them here. Enter saves.")
	for slot = 1, 2 do
		page:Edit(("Spec %d"):format(slot), nil,
			function()
				return ns.SpecName(slot, ns.snapshot) or ""
			end,
			function(value)
				value = value:gsub("^%s+", ""):gsub("%s+$", "")
				ns.Commands.Spec(("%d %s"):format(slot, value ~= "" and value or "clear"))
			end)
	end
end

-- Always keep: every marked item with Remove and Clear all.
local function BuildKeep(page)
	Settings.markRows = page:ItemList({ -- for tests
		map = ns.Assess.Marks,
		name = function(id, m)
			return ItemName(id, m.name)
		end,
		note = function(m)
			return m.was and ("BagsNasty said " .. (ns.Assess.LABELS[m.was] or m.was)) or nil
		end,
		summary = function(n)
			return n == 0
				and "Nothing marked. Right-click an item in the verdict list, or hover it and type /bn keep."
				or ("%d %s always kept. Remove one to let BagsNasty judge it again."):format(n,
					n == 1 and "item" or "items")
		end,
		changed = ns.Options.AfterUnmark,
	})
end

-- Waypoint and minimap: the waypoint key and the minimap button.
local function BuildWaypoint(page)
	page:Section("Waypoint")
	page:Row("Waypoint key", "Hover a quest item and press it to mark who takes it. Click to set, "
		.. "right-click to clear.", KeyPickerControl)
	page:Text("Works only while an item tooltip shows, so even W is safe. Uses TomTom if you have it. "
		.. "Alt is the safest modifier for clicks.")
	page:Section("Minimap")
	page:Check("Minimap button", "Left-click: settings. Right-click: verdict list. Drag to move.",
		function()
			return not ns.db.minimapHide
		end,
		function(v)
			ns.db.minimapHide = not v
			ns.Options.UpdateMinimap()
		end)
end

-- Commands: every slash command, for reference.
local function BuildCommands(page)
	page:Table({
		{ "/bn", "Summary of your bags, quest log and verdicts" },
		{ "/bn list", "The verdict list" },
		{ "/bn options", "This window" },
		false,
		{ "/bn way", "Waypoint for the last item you hovered (for macros)" },
		{ "/bn keep", "Always keep the last item you hovered (again to undo)" },
		{ "/bn report", "A short report on the last item you hovered" },
		false,
		{ "/bn pack on|off", "Pack Yer Bags on or off" },
		{ "/bn tooltip on|off", "Verdict lines on item tooltips" },
		{ "/bn minimap", "Show or hide the minimap button" },
		{ "/bn spec 1 resto", "Name a spec slot" },
		false,
		{ "/bn export", "Every verdict, then your bags, bank and quests, as text" },
		{ "/bn diag", "What the game and your other addons report" },
		{ "/bn log", "Swaps, sales and errors" },
		{ "/bn welcome", "The welcome tour again" },
		{ "/bn help", "All commands in chat" },
	})
end

-- Pack Yer Bags, swap window: when it opens and how big it is.
local function BuildSwap(page)
	page:Section("Swap")
	page:Toggle("packMakeRoom", "Also for quest rewards, mail and purchases", "Frees one slot, then you try again.")
	page:Toggle("lootMove", "Drag the game's loot window", "By its title. It opens where you left it.")
	page:Section("Window")
	page:Slider("Window size", nil, 50, 150, 5,
		function()
			return math.floor(ns.Pack.Scale() * 100 + 0.5)
		end,
		function(v)
			ns.Pack.SetScale(v / 100)
		end,
		function(v)
			return v .. "%"
		end)
	page:Text("Delete & Loot key: Key Bindings > AddOns > BagsNasty.")
end

-- Pack Yer Bags, what can be offered: gear by quality and the other kinds of items.
local function BuildOffer(page)
	page:Section("Gear")
	page:ToggleRow("Quality", "Never epic or better, upgrades, equipment sets or looks you haven't collected.", {
		{ "packGear0", "|cff9d9d9dGrey|r" },
		{ "packGear1", "|cffffffffWhite|r" },
		{ "packGear2", "|cff1eff00Green|r" },
		{ "packGear3", "|cff0070ddBlue|r" },
	})
	page:Toggle("packGearDungeon", "Only in dungeons and raids", "Out in the world, gear is left alone.")
	page:Section("Other items")
	page:Toggle("packTradeGoods", "Trade goods and cooking",
		"White cloth, herbs, ore, leather, meat, fish. Never ones that still give skill points.")
	page:Toggle("packConsumables", "Consumables", "White food, drink, potions and scrolls.")
	page:Toggle("packDump", "Junk, Sell and Trash", "Grey junk and items BagsNasty says to Sell or Trash.")
	page:Text("Never offered: quest items, keys, bags, recipes, gems, pets, mounts, and anything you always keep.")
end

-- The choices for a Pawn scale menu: { { value, label } }, empty without Pawn. optional: the
-- first choice is "None" rather than "all visible scales".
local function ScaleList(optional)
	return function()
		local out = {}
		local scales = ns.Pack.PawnScales()
		if #scales == 0 then
			return out
		end
		out[1] = { "", optional and "None" or "Pawn's visible scales" }
		for _, sc in ipairs(scales) do
			out[#out + 1] = { sc.name, sc.label }
		end
		return out
	end
end

-- A Pawn scale menu saved as ns.db[key] (nil for the first, empty choice).
local function ScaleMenu(page, label, note, key, optional)
	page:Dropdown(label, note, ScaleList(optional), function()
		return ns.db[key] or ""
	end, function(v)
		ns.db[key] = v ~= "" and v or nil
	end, "Needs Pawn")
end

-- Pack Yer Bags, upgrades and never offer: Pawn scales and the never-offer list.
local function BuildNever(page)
	page:Section("Gear upgrades (Pawn)")
	page:Toggle("packUpgrades", "Mark gear upgrades", "Upgrades on your scales always get a swap picked.")
	ScaleMenu(page, "Scale 1", nil, "packPawn1", false)
	ScaleMenu(page, "Scale 2", "Optional, for your other spec.", "packPawn2", true)
	page:Section("Never offer")
	Settings.neverRows = page:ItemList({ -- for tests
		map = ns.Pack.Never,
		name = function(id, name)
			return ItemName(id, type(name) == "string" and name or nil)
		end,
		summary = function(n)
			return n == 0 and "None yet. Right-click an item in the swap window to add it."
				or ("%d %s never offered."):format(n, n == 1 and "item" or "items")
		end,
		changed = function() end,
	})
end

-- The nav: group labels and pages, top to bottom.
local PAGES = {
	{ group = "BagsNasty" },
	{ key = "overview", label = "Overview", subtitle = "Which quest items to keep, which to dump.",
		build = BuildOverview },
	{ key = "tooltips", label = "Tooltips & bags", subtitle = "What shows on tooltips and bag slots.",
		build = BuildTooltips },
	{ key = "verdicts", label = "Verdicts", subtitle = "How items are judged.", build = BuildVerdicts },
	{ key = "keep", label = "Always keep", subtitle = "Items BagsNasty never tells you to dump.",
		build = BuildKeep },
	{ key = "waypoint", label = "Waypoint & minimap", subtitle = "The waypoint key and the minimap button.",
		build = BuildWaypoint },
	{ key = "commands", label = "Commands", subtitle = "Type these in chat.", build = BuildCommands },
	{ group = "PackYerBags", power = {
		get = function()
			return ns.Pack.Enabled()
		end,
		set = function(v)
			ns.db.pack = v
			if not v then
				ns.Pack.Close()
			end
		end,
	} },
	{ key = "swap", label = "Swap window", subtitle = "Bags full? Swap your cheapest junk for the loot.",
		build = BuildSwap },
	{ key = "offer", label = "What can be offered", subtitle = "Nothing is deleted until you press Delete & Loot.",
		build = BuildOffer },
	{ key = "never", label = "Upgrades & never offer", subtitle = "Pawn upgrades and items never offered.",
		build = BuildNever },
}

-- Each page knows its group (def.groupDef), for the group's power button.
do
	local group
	for _, def in ipairs(PAGES) do
		if def.group then
			group = def
		else
			def.groupDef = group
		end
	end
end

-- True unless the page's group has a power button that is off.
PageOn = function(def)
	local power = def.groupDef and def.groupDef.power
	return not power or power.get() and true or false
end

-- The page definition for key, or nil.
local function PageDef(key)
	for _, def in ipairs(PAGES) do
		if def.key and def.key == key then
			return def
		end
	end
	return nil
end

-- ----------------------------------------------------------------- the window

-- Shows page key (building it the first time) and remembers it for next time. A page that
-- fails to build is recorded for /bn diag and left blank, never thrown.
local function SelectPage(key)
	local def = PageDef(key) or PAGES[2]
	if current and pages[current] then
		pages[current].scroll:Hide()
	end
	if not pages[def.key] then
		local page = NewPage(def)
		local ok, err = pcall(def.build, page)
		if not ok then
			ns.Fault("settings page " .. def.key .. ": " .. tostring(err))
		end
	end
	current = def.key
	ns.db.settingsPage = def.key
	local page = pages[def.key]
	page.scroll:Show()
	page.scroll:SetVerticalScroll(0)
	win.title:SetText(def.title or def.label)
	RefreshChrome()
	page:Refresh()
end

-- One nav button at y (pixels from the top of the nav).
local function NavButton(nav, def, y)
	local b = CreateFrame("Button", nil, nav)
	b:SetHeight(30)
	b:SetPoint("TOPLEFT", 0, -y)
	b:SetPoint("TOPRIGHT", -1, -y)
	local sel = Fade(b, { C.accent[1], C.accent[2], C.accent[3], 0.32 })
	sel:SetPoint("TOPLEFT")
	sel:SetPoint("BOTTOMLEFT")
	local bar = Tex(b, C.accent, "ARTWORK")
	bar:SetWidth(3)
	bar:SetPoint("TOPLEFT")
	bar:SetPoint("BOTTOMLEFT")
	local hover = Fade(b, { 1, 0.9, 0.7, 0.07 })
	hover:SetPoint("TOPLEFT")
	hover:SetPoint("BOTTOMLEFT")
	hover:Hide()
	-- The fades end two thirds of the way across the row.
	local function Fit()
		local w = WidthOf(b, NAV_W - 1) * 2 / 3
		sel:SetWidth(w)
		hover:SetWidth(w)
	end
	Fit()
	b:SetScript("OnSizeChanged", Fit)
	local label = Text(b, 13, C.text)
	label:SetPoint("LEFT", 18, 0)
	label:SetText(def.label)
	-- Selected: green fade, bar and gold text. A page whose group is off reads dim.
	b.SetSelected = function(on)
		sel:SetShown(on)
		bar:SetShown(on)
		local c = on and C.gold or (PageOn(def) and C.text or C.dim)
		label:SetTextColor(c[1], c[2], c[3], PageOn(def) and 1 or 0.6)
	end
	b:SetScript("OnEnter", function()
		hover:Show()
	end)
	b:SetScript("OnLeave", function()
		hover:Hide()
	end)
	b:SetScript("OnClick", function()
		SelectPage(def.key)
	end)
	navButtons[def.key] = b
end

-- The header: drag handle, background fading in from the left, the banner, a quiet close X.
local function CreateHeader()
	local header = CreateFrame("Frame", nil, win)
	header:SetPoint("TOPLEFT")
	header:SetPoint("TOPRIGHT")
	header:SetHeight(HEADER_H)
	header:EnableMouse(true)
	header:RegisterForDrag("LeftButton")
	header:SetScript("OnDragStart", function()
		win:StartMoving()
	end)
	header:SetScript("OnDragStop", function()
		win:StopMovingOrSizing()
		ns.SavePoint(win, "settingsPoint")
	end)
	-- 60% on the left (so the banner stays readable), fading to solid a third of the way across.
	local p = C.panel
	local fade = Tex(header, { 1, 1, 1, 1 })
	fade:SetPoint("TOPLEFT")
	fade:SetPoint("BOTTOMLEFT")
	if fade.SetGradient and _G.CreateColor then
		fade:SetGradient("HORIZONTAL", _G.CreateColor(p[1], p[2], p[3], 0.6), _G.CreateColor(p[1], p[2], p[3], 1))
	else
		fade:SetColorTexture(p[1], p[2], p[3], 0.6)
	end
	local solid = Tex(header, p)
	solid:SetPoint("TOPLEFT", fade, "TOPRIGHT")
	solid:SetPoint("BOTTOMRIGHT")
	-- Keeps the fade at a third of the header's width.
	local function Fit()
		fade:SetWidth(WidthOf(header, W) / 3)
	end
	Fit()
	header:SetScript("OnSizeChanged", Fit)
	local line = Tex(header, C.gold, "ARTWORK")
	line:SetHeight(1)
	line:SetPoint("BOTTOMLEFT")
	line:SetPoint("BOTTOMRIGHT")
	line:SetAlpha(0.5)
	local banner = header:CreateTexture(nil, "ARTWORK")
	banner:SetTexture(MEDIA .. "banner")
	banner:SetTexCoord(0, BANNER_W / 1024, 0, BANNER_H / 512)
	banner:SetSize((HEADER_H - 4) * BANNER_W / BANNER_H, HEADER_H - 4)
	banner:SetPoint("LEFT", 8, 0)
	local close = CreateFrame("Button", nil, header)
	close:SetSize(28, 28)
	close:SetPoint("RIGHT", -12, 0)
	local x = close:CreateTexture(nil, "ARTWORK")
	x:SetTexture(MEDIA .. "close")
	x:SetSize(18, 18)
	x:SetPoint("CENTER")
	x:SetVertexColor(C.dim[1], C.dim[2], C.dim[3], 0.45)
	close:SetScript("OnEnter", function()
		x:SetVertexColor(C.text[1], C.text[2], C.text[3], 0.8)
	end)
	close:SetScript("OnLeave", function()
		x:SetVertexColor(C.dim[1], C.dim[2], C.dim[3], 0.45)
	end)
	close:SetScript("OnClick", function()
		win:Hide()
	end)
end

-- A group's name in the nav, with a power button on the right when the group can be turned off.
-- Clicking it turns the group on or off and greys out its pages.
local function GroupLabel(nav, def, y)
	local fs = Text(nav, 13, C.gold)
	fs:SetText(def.group)
	fs:SetPoint("TOPLEFT", 18, -(y + 14))
	local power = def.power
	local b
	if power then
		b = CreateFrame("Button", nil, nav)
		b:SetSize(22, 22)
		b:SetPoint("TOPRIGHT", -10, -(y + 10))
		local icon = b:CreateTexture(nil, "ARTWORK")
		icon:SetTexture(MEDIA .. "power")
		icon:SetAllPoints()
		b.icon = icon
		b:SetScript("OnClick", function()
			power.set(not power.get())
			Settings.Refresh()
		end)
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(def.group .. (power.get() and " is on" or " is off"))
			GameTooltip:AddLine(power.get() and "Click to turn it off." or "Click to turn it on.", 1, 1, 1)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function()
			GameTooltip:Hide()
		end)
	end
	groupLabels[#groupLabels + 1] = { def = def, fs = fs, button = b }
end

-- The left nav: a group label over each group's pages.
local function CreateNav()
	local nav = CreateFrame("Frame", nil, win)
	nav:SetPoint("TOPLEFT", 0, -HEADER_H)
	nav:SetPoint("BOTTOMLEFT")
	nav:SetWidth(NAV_W)
	Tex(nav, { 0, 0, 0, 0.25 }):SetAllPoints()
	local line = Tex(nav, C.line, "ARTWORK")
	line:SetWidth(1)
	line:SetPoint("TOPRIGHT")
	line:SetPoint("BOTTOMRIGHT")
	local y = 6
	for _, def in ipairs(PAGES) do
		if def.group then
			GroupLabel(nav, def, y)
			y = y + 34
		else
			NavButton(nav, def, y)
			y = y + 31
		end
	end
end

-- The footer: Preview swap and Close.
local function CreateFooter()
	local footer = CreateFrame("Frame", nil, win)
	footer:SetPoint("BOTTOMLEFT", NAV_W, 0)
	footer:SetPoint("BOTTOMRIGHT")
	footer:SetHeight(FOOTER_H)
	local line = Tex(footer, C.line, "ARTWORK")
	line:SetHeight(1)
	line:SetPoint("TOPLEFT")
	line:SetPoint("TOPRIGHT")
	local close = FlatButton(footer, "Close", 110, function()
		win:Hide()
	end)
	close:SetPoint("RIGHT", -PAD, 0)
	local preview = FlatButton(footer, "Preview swap", 120, function()
		ns.Pack.Preview()
	end)
	preview:SetPoint("RIGHT", close, "LEFT", -10, 0)
	win.preview = preview
	return footer
end

-- The resize grip, bottom right: three short diagonal lines. Remembers the size.
local function CreateGrip(footer)
	local grip = CreateFrame("Button", nil, win)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -3, 3)
	grip:SetFrameLevel((footer:GetFrameLevel() or 1) + 5)
	local lines = {}
	for i = 1, 3 do
		local l = Tex(grip, C.dim, "OVERLAY")
		l:SetSize(i * 5, 1)
		l:SetPoint("BOTTOMRIGHT", -1, i * 4 - 3)
		lines[i] = l
	end
	-- Colors the three lines.
	local function Paint(c)
		for _, l in ipairs(lines) do
			l:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
		end
	end
	grip:SetScript("OnEnter", function()
		Paint(C.gold)
	end)
	grip:SetScript("OnLeave", function()
		Paint(C.dim)
	end)
	grip:SetScript("OnMouseDown", function()
		win:StartSizing("BOTTOMRIGHT")
	end)
	grip:SetScript("OnMouseUp", function()
		win:StopMovingOrSizing()
		ns.db.settingsSize = { math.floor((win:GetWidth() or W) + 0.5), math.floor((win:GetHeight() or H) + 0.5) }
		ns.SavePoint(win, "settingsPoint")
	end)
end

-- Builds the window (hidden), at its saved size and place.
local function Create()
	win = CreateFrame("Frame", "BagsNastySettings", UIParent)
	win:SetSize(W, H)
	win:SetFrameStrata("DIALOG")
	win:SetToplevel(true)
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:EnableMouse(true)
	win:SetResizable(true)
	if win.SetResizeBounds then
		win:SetResizeBounds(MIN_W, MIN_H, MAX_W, MAX_H)
	end
	local size = ns.db.settingsSize
	if type(size) == "table" and tonumber(size[1]) and tonumber(size[2]) then
		win:SetSize(math.min(MAX_W, math.max(MIN_W, size[1])), math.min(MAX_H, math.max(MIN_H, size[2])))
	end
	if not ns.RestorePoint(win, "settingsPoint") then
		win:SetPoint("CENTER")
	end
	-- Escape closes it.
	table.insert(UISpecialFrames, "BagsNastySettings")
	-- The body background starts below the header, so the header's fade shows the game behind.
	local bg = Tex(win, C.bg)
	bg:SetPoint("TOPLEFT", 0, -HEADER_H)
	bg:SetPoint("BOTTOMRIGHT")
	Outline(win, C.border)
	CreateHeader()
	CreateNav()
	win.title = Text(win, 20, C.text)
	win.title:SetPoint("TOPLEFT", NAV_W + PAD, -(HEADER_H + 16))
	win.subtitle = Text(win, 12, C.dim)
	win.subtitle:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 0, -6)
	win.body = CreateFrame("Frame", nil, win)
	win.body:SetPoint("TOPLEFT", NAV_W, -(HEADER_H + 62))
	win.body:SetPoint("BOTTOMRIGHT", 0, FOOTER_H)
	CreateGrip(CreateFooter())
	win:SetScript("OnShow", function()
		Settings.Refresh()
	end)
	win:Hide()
	Settings.frame = win -- for tests
end

-- Brings the nav, subtitle and footer up to date: selection, power buttons, greyed-out groups.
RefreshChrome = function()
	for k, b in pairs(navButtons) do
		b.SetSelected(k == current)
	end
	for _, g in ipairs(groupLabels) do
		local on = not g.def.power or g.def.power.get()
		g.fs:SetAlpha(on and 1 or 0.45)
		if g.button then
			local c = on and C.text or C.dim
			g.button.icon:SetVertexColor(c[1], c[2], c[3], on and 0.9 or 0.5)
			g.button.on = on -- for tests
		end
	end
	local def = PageDef(current)
	if def then
		win.subtitle:SetText(PageOn(def) and (def.subtitle or "")
			or (def.groupDef.group .. " is off. Turn it on with the power button in the menu."))
	end
	local packOn = ns.Pack.Enabled()
	win.preview:SetEnabled(packOn)
	win.preview:SetAlpha(packOn and 1 or 0.4)
end

-- Opens the window on page key (or the last page shown).
function Settings.Open(key)
	if not win then
		Create()
	end
	win:Show()
	SelectPage(key or current or ns.db.settingsPage or "overview")
end

-- Opens or closes the window.
function Settings.Toggle()
	if win and win:IsShown() then
		win:Hide()
	else
		Settings.Open()
	end
end

-- True while the window is open.
function Settings.IsShown()
	return win ~= nil and win:IsShown()
end

-- Reloads the page showing (after a slash command or another window changes a setting).
function Settings.Refresh()
	local page = current and pages[current]
	if page and win and win:IsShown() then
		RefreshChrome()
		page:Refresh()
	end
end

Settings.pages = pages -- for tests
Settings.groupLabels = groupLabels -- for tests
