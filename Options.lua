-- Options: the settings panel (Game Menu > Options > AddOns > BagsNasty), the minimap button
-- and the AddOn Compartment entry, which both open it.
--
-- Each page is a canvas in a scroll frame (NewPage). Widgets are added with Page methods
-- (page:Check, page:Toggle, page:Header...). Each widget is an item with place(y), which
-- positions it and returns the next y, and an optional refresh(), which reloads its value.
-- Every widget on a page is refreshed when the page opens. The page content is built by one
-- small Add<Section>(page) function per heading.

local _, ns = ...

local Options = {}
ns.Options = Options

local X0 = 16
local WIDE = 560
local ICON = ns.MEDIA .. "icon"

local pages = {} -- every settings page, for Options.refresh

-- The game's Settings API, or nil on a client without canvas categories.
local function SettingsAPI()
	local S = _G.Settings
	if type(S) == "table" and type(S.RegisterCanvasLayoutCategory) == "function"
		and type(S.RegisterAddOnCategory) == "function" then
		return S
	end
	return nil
end

-- One line per fact about what BagsNasty can see right now.
function Options.StatusLines()
	local lines = {}
	local ok, why = ns.QuestData.Provider()
	lines[#lines + 1] = ok and "QuestieDB: ready, quest verdicts on"
		or ("QuestieDB: |cffff6060%s|r Quest items read Maybe until it is installed."):format(why or "missing.")
	local auctionator = type(Auctionator) == "table" and type(Auctionator.API) == "table"
	lines[#lines + 1] = auctionator and "Auctionator: found, prices used for Sell on auction"
		or "Auctionator: not installed, Sell always means vendor"
	local counts = ns.Assess.CountsText(ns.snapshot)
	lines[#lines + 1] = "Your bags: " .. (counts or "nothing judged yet")
	lines[#lines + 1] = ("Version %s"):format(ns.Version())
	return lines
end

-- ----------------------------------------------------------------- pages and widgets

local Page = {}
Page.__index = Page

-- Adds a widget item ({ place = fn(y) -> next y, refresh = fn or nil }) and returns it.
function Page:Add(item)
	self.items[#self.items + 1] = item
	return item
end

-- Positions every widget top to bottom and sizes the canvas to fit.
function Page:Layout()
	local y = -16
	for _, it in ipairs(self.items) do
		y = it.place(y)
	end
	self.content:SetHeight(-y + 24)
end

-- Reloads every widget's value, then lays the page out again.
function Page:RefreshAll()
	for _, it in ipairs(self.items) do
		if it.refresh then
			it.refresh()
		end
	end
	self:Layout()
end

-- A checkbox for an on/off saved setting (on unless set to false). onChange(value) runs after
-- the setting is saved.
function Page:Toggle(key, label, help, onChange)
	return self:Check(label, help, function()
		return ns.db[key] ~= false
	end, function(v)
		ns.db[key] = v
		if onChange then
			onChange(v)
		end
	end)
end

-- A new settings page: a canvas in a scroll frame. Widgets are added with its Page methods.
local function NewPage(name)
	local pg = setmetatable({ items = {} }, Page)
	local panel = CreateFrame("Frame")
	-- Created hidden: a frame starts shown, and then the first time the settings window shows it
	-- OnShow never fires, so the page would open with nothing loaded.
	panel:Hide()
	panel.name = name
	local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 4, -4)
	scroll:SetPoint("BOTTOMRIGHT", -28, 4)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(600, 1000)
	scroll:SetScrollChild(content)
	pg.panel, pg.content, pg.scroll = panel, content, scroll
	-- The settings window sizes the panel only after showing it, so on the first open of a
	-- session the scroll frame has no size yet and the page draws blank. Lay out again on the
	-- next frame, and whenever the scroll frame gets its size.
	scroll:SetScript("OnSizeChanged", function(_, width)
		if width and width > 0 then
			content:SetWidth(width)
		end
		pg:RefreshAll()
		scroll:UpdateScrollChildRect()
	end)
	panel:SetScript("OnShow", function()
		pg:RefreshAll()
		C_Timer.After(0, function()
			if panel:IsVisible() then
				pg:RefreshAll()
				scroll:UpdateScrollChildRect()
			end
		end)
	end)
	pages[#pages + 1] = pg
	return pg
end

-- A line or paragraph of text in a font template. Returns the item; item.fs is the font string.
function Page:Text(template, value)
	local fs = self.content:CreateFontString(nil, "ARTWORK", template)
	fs:SetWidth(WIDE)
	fs:SetJustifyH("LEFT")
	fs:SetText(value)
	return self:Add({
		fs = fs,
		place = function(y)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", X0, y)
			return y - fs:GetStringHeight() - 8
		end,
	})
end

-- Two lined-up columns: { { left, right }, ... }, gold on the left, wrapping text on the right.
-- A false entry leaves a small gap between groups.
function Page:Table(rows)
	local cells = {}
	for _, r in ipairs(rows) do
		if r then
			local key = self.content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
			key:SetJustifyH("LEFT")
			key:SetText(r[1])
			local text = self.content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
			text:SetJustifyH("LEFT")
			text:SetText(r[2])
			cells[#cells + 1] = { key = key, text = text }
		else
			cells[#cells + 1] = false
		end
	end
	self:Add({
		place = function(y)
			local keyW = 0
			for _, c in ipairs(cells) do
				if c then
					keyW = math.max(keyW, c.key:GetStringWidth() or 0)
				end
			end
			keyW = math.ceil(keyW) + 16
			for _, c in ipairs(cells) do
				if c then
					c.text:SetWidth(WIDE - keyW)
					c.key:ClearAllPoints()
					c.key:SetPoint("TOPLEFT", X0, y)
					c.text:ClearAllPoints()
					c.text:SetPoint("TOPLEFT", X0 + keyW, y)
					y = y - math.max(c.key:GetStringHeight(), c.text:GetStringHeight()) - 3
				else
					y = y - 8
				end
			end
			return y - 8
		end,
	})
end

-- A section heading.
function Page:Header(label)
	local fs = self.content:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	fs:SetText(label)
	self:Add({
		place = function(y)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", X0, y - 14)
			return y - 14 - 24
		end,
	})
end

-- The page title.
function Page:Title(label)
	local fs = self.content:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
	fs:SetText(label)
	self:Add({
		place = function(y)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", X0, y)
			return y - 32
		end,
	})
end

-- A checkbox with a label and a grey line under it saying what it does.
function Page:Check(label, help, get, set)
	local cb = CreateFrame("CheckButton", nil, self.content, "UICheckButtonTemplate")
	local fs = self.content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	fs:SetText(label)
	fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
	local hint = self.content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	hint:SetWidth(WIDE - 30)
	hint:SetJustifyH("LEFT")
	hint:SetText(help)
	cb:SetScript("OnClick", function(button)
		set(button:GetChecked() and true or false)
	end)
	self:Add({
		check = cb, -- for tests
		place = function(y)
			cb:ClearAllPoints()
			cb:SetPoint("TOPLEFT", X0 - 4, y)
			hint:ClearAllPoints()
			hint:SetPoint("TOPLEFT", X0 + 28, y - 26)
			return y - 26 - hint:GetStringHeight() - 10
		end,
		refresh = function()
			cb:SetChecked(get() and true or false)
		end,
	})
end

-- A label over a row of small checkboxes for related on/off settings, with a grey line under
-- them. items = { { key, text }, ... }; text may carry a color code.
function Page:ToggleRow(label, help, items)
	local title = self.content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	title:SetText(label)
	local boxes = {}
	for i, it in ipairs(items) do
		local key = it[1]
		local cb = CreateFrame("CheckButton", nil, self.content, "UICheckButtonTemplate")
		local fs = self.content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		fs:SetText(it[2])
		fs:SetPoint("LEFT", cb, "RIGHT", 0, 0)
		cb:SetScript("OnClick", function(button)
			ns.db[key] = button:GetChecked() and true or false
		end)
		boxes[i] = { check = cb, key = key }
	end
	local hint = self.content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	hint:SetWidth(WIDE - 30)
	hint:SetJustifyH("LEFT")
	hint:SetText(help)
	self:Add({
		checks = boxes, -- for tests
		place = function(y)
			title:ClearAllPoints()
			title:SetPoint("TOPLEFT", X0, y - 4)
			for i, b in ipairs(boxes) do
				b.check:ClearAllPoints()
				b.check:SetPoint("TOPLEFT", X0 + 44 + (i - 1) * 84, y + 2)
			end
			hint:ClearAllPoints()
			hint:SetPoint("TOPLEFT", X0 + 28, y - 26)
			return y - 26 - hint:GetStringHeight() - 10
		end,
		refresh = function()
			for _, b in ipairs(boxes) do
				b.check:SetChecked(ns.db[b.key] ~= false)
			end
		end,
	})
end

-- A slider from min to max in steps, with a label showing the value (format(value)).
function Page:Slider(label, min, max, step, get, set, format)
	local fs = self.content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	local sl = CreateFrame("Slider", nil, self.content, "UISliderTemplate")
	sl:SetSize(220, 16)
	sl:SetMinMaxValues(min, max)
	sl:SetValueStep(step)
	sl:SetObeyStepOnDrag(true)
	local quiet = false
	sl:SetScript("OnValueChanged", function(_, value)
		value = math.floor(value / step + 0.5) * step
		fs:SetText(label .. ": " .. format(value))
		if not quiet then
			set(value)
		end
	end)
	self:Add({
		slider = sl, -- for tests
		place = function(y)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", X0, y)
			sl:ClearAllPoints()
			sl:SetPoint("TOPLEFT", X0 + 4, y - 20)
			return y - 46
		end,
		refresh = function()
			quiet = true
			sl:SetValue(get())
			fs:SetText(label .. ": " .. format(get()))
			quiet = false
		end,
	})
end

-- A dropdown of choices: list() returns { { value, label } }, get() the current value.
-- Falls back to a grey line when the client has no dropdown template.
function Page:Dropdown(label, list, get, set, emptyText)
	local fs = self.content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	fs:SetText(label)
	local ok, dd = pcall(CreateFrame, "DropdownButton", nil, self.content, "WowStyle1DropdownTemplate")
	if not ok or not dd or type(dd.SetupMenu) ~= "function" then
		dd = nil
	end
	local none = self.content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	none:SetWidth(WIDE - 30)
	none:SetJustifyH("LEFT")
	local function Setup()
		local entries = list()
		none:SetText(#entries == 0 and emptyText or "")
		if not dd then
			return
		end
		dd:SetWidth(240)
		-- The list is read again each time the menu opens (Pawn may finish loading later), and
		-- a long list scrolls instead of filling the screen.
		dd:SetupMenu(function(_, root)
			if root.SetScrollMode then
				root:SetScrollMode(300)
			end
			for _, e in ipairs(list()) do
				root:CreateRadio(e[2], function()
					return get() == e[1]
				end, function()
					set(e[1])
				end)
			end
		end)
		if dd.GenerateMenu then
			dd:GenerateMenu()
		end
	end
	self:Add({
		dropdown = dd, list = list, set = set, -- for tests
		place = function(y)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", X0, y - 6)
			local x = X0 + 170
			if dd then
				dd:ClearAllPoints()
				dd:SetPoint("TOPLEFT", x, y)
			end
			none:ClearAllPoints()
			none:SetPoint("TOPLEFT", X0 + 4, y - 30)
			local extra = none:GetText() ~= "" and (none:GetStringHeight() + 6) or 0
			return y - 32 - extra
		end,
		refresh = Setup,
	})
end

-- A row of buttons: defs = { { label, width, x, onClick }, ... }.
function Page:Buttons(defs)
	local row = {}
	for _, d in ipairs(defs) do
		local b = CreateFrame("Button", nil, self.content, "UIPanelButtonTemplate")
		b:SetSize(d.width, 24)
		b:SetText(d.label)
		b:SetScript("OnClick", d.onClick)
		row[#row + 1] = { b = b, x = d.x }
	end
	self:Add({
		place = function(y)
			for _, e in ipairs(row) do
				e.b:ClearAllPoints()
				e.b:SetPoint("TOPLEFT", X0 + e.x, y)
			end
			return y - 34
		end,
	})
end

-- A one-line text box. Enter calls apply(text), Escape puts back get().
function Page:Edit(label, get, apply)
	local fs = self.content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	fs:SetText(label)
	local box = CreateFrame("EditBox", nil, self.content, "InputBoxTemplate")
	box:SetSize(180, 20)
	box:SetAutoFocus(false)
	box:SetMaxLetters(24)
	box:SetScript("OnEnterPressed", function(editBox)
		apply(editBox:GetText() or "")
		editBox:SetText(get())
		editBox:ClearFocus()
	end)
	box:SetScript("OnEscapePressed", function(editBox)
		editBox:SetText(get())
		editBox:ClearFocus()
	end)
	self:Add({
		place = function(y)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", X0, y - 3)
			box:ClearAllPoints()
			box:SetPoint("TOPLEFT", X0 + 90, y)
			return y - 30
		end,
		refresh = function()
			if not box:HasFocus() then
				box:SetText(get())
			end
		end,
	})
end

-- The waypoint key picker. Left-click, then press a key (or a combo like Alt + W, or a
-- modifier on its own, or a modifier + mouse click). Escape cancels, a bare right-click clears.
function Page:KeyPicker(help)
	local W = ns.Waypoint
	local b = CreateFrame("Button", nil, self.content, "UIPanelButtonTemplate")
	b:SetSize(220, 24)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
	local hint = self.content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	hint:SetWidth(WIDE - 30)
	hint:SetJustifyH("LEFT")
	hint:SetText(help)
	local capturing, modifier = false, nil
	local function Show()
		if capturing then
			b:SetText(modifier and (W.Label(modifier) .. " + ...") or "Press a key...")
		else
			b:SetText("Waypoint key: " .. W.Label(ns.db.wayKey))
		end
	end
	local function Stop()
		capturing, modifier = false, nil
		b:EnableKeyboard(false)
		Show()
	end
	local function Save(combo)
		ns.db.wayKey = combo
		Stop()
		ns.Print("Waypoint key: " .. W.Label(combo) .. ". Hover an item and press it.")
	end
	b:SetScript("OnClick", function(_, button)
		-- While capturing, a click with a modifier held is the key ("Alt + Left click").
		local click = capturing and W.ClickCombo(button)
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
			ns.Print("Set the waypoint key after combat.")
			return
		end
		capturing, modifier = true, nil
		b:EnableKeyboard(true)
		-- The key pressed next is for this picker, not the game.
		-- restricted-ok: out of combat (checked above), from the player's click.
		b:SetPropagateKeyboardInput(false)
		Show()
	end)
	b:SetScript("OnKeyDown", function(_, key)
		if not capturing then
			return
		end
		if key == "ESCAPE" then
			Stop()
		elseif W.MODIFIERS[key] then
			modifier = W.MODIFIERS[key]
			Show()
		elseif not W.REFUSED[key] then
			Save(W.Combo(key))
		end
	end)
	-- A modifier pressed and let go on its own is the key itself ("Alt").
	b:SetScript("OnKeyUp", function(_, key)
		if capturing and modifier and W.MODIFIERS[key] == modifier then
			Save(modifier)
		end
	end)
	b:SetScript("OnHide", Stop)
	-- Setting a key script turns keyboard input on, and a frame that takes keys without passing
	-- them on blocks the whole keyboard. The picker only listens after a click.
	Stop()
	self:Add({
		place = function(y)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", X0, y)
			hint:ClearAllPoints()
			hint:SetPoint("TOPLEFT", X0 + 4, y - 28)
			return y - 28 - hint:GetStringHeight() - 10
		end,
		refresh = Show,
	})
end

-- A list of items with a Remove button each and a Clear all button (two clicks within a few
-- seconds, so one stray click cannot wipe the list). opts: map() -> { [itemID] = entry },
-- name(id, entry), note(entry) -> grey text or nil, summary(n) -> text, changed().
function Page:ItemList(opts)
	local p = self
	local summary = p:Text("GameFontHighlight", "")
	local rows, ids = {}, {}
	local function Row(i)
		local r = rows[i]
		if r then
			return r
		end
		r = CreateFrame("Frame", nil, p.content)
		r:SetSize(WIDE, 22)
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(18, 18)
		r.icon:SetPoint("LEFT", 0, 0)
		r.name = r:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		r.name:SetPoint("LEFT", 24, 0)
		r.name:SetWidth(260)
		r.name:SetJustifyH("LEFT")
		r.name:SetWordWrap(false)
		r.was = r:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
		r.was:SetPoint("LEFT", 290, 0)
		r.was:SetWidth(150)
		r.was:SetJustifyH("LEFT")
		r.remove = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
		r.remove:SetSize(80, 20)
		r.remove:SetPoint("LEFT", 450, 0)
		r.remove:SetText("Remove")
		r.remove:SetScript("OnClick", function()
			local id = r.itemID
			if id then
				opts.map()[id] = nil
				opts.changed()
				p:RefreshAll()
			end
		end)
		rows[i] = r
		return r
	end
	local clearAll = CreateFrame("Button", nil, p.content, "UIPanelButtonTemplate")
	clearAll:SetSize(110, 22)
	clearAll:SetText("Clear all")
	clearAll:SetScript("OnClick", function(button)
		if not button.armed then
			button.armed = true
			button:SetText("Click again")
			C_Timer.After(3, function()
				button.armed = nil
				button:SetText("Clear all")
			end)
			return
		end
		button.armed = nil
		button:SetText("Clear all")
		wipe(opts.map())
		opts.changed()
		p:RefreshAll()
	end)
	p:Add({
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
		place = function(y)
			for i = 1, #ids do
				local r = rows[i]
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", X0 + 4, y)
				r:Show()
				y = y - 24
			end
			if #ids > 0 then
				clearAll:ClearAllPoints()
				clearAll:SetPoint("TOPLEFT", X0, y - 4)
				clearAll:Show()
				y = y - 34
			else
				clearAll:Hide()
			end
			return y
		end,
	})
	return rows
end

-- ----------------------------------------------------------------- page content

-- An item's name: the one given, else the client's, else "item 12345".
local function ItemName(id, name)
	local facts = not name and ns.Compat.ItemFacts(id)
	return name or (facts and facts.name) or ("item " .. id)
end

-- Main page, top: title and one line on what BagsNasty does.
local function AddIntro(page)
	page:Title("BagsNasty")
	page:Text("GameFontHighlight", "Which quest items to keep, which to dump. Hover over an item to see details "
		.. "and turn in information.")
	page:Buttons({
		{ label = "Open verdict list", width = 160, x = 0, onClick = function()
			ns.Verdicts.Show()
		end },
	})
end

-- Tooltip settings.
local function AddTooltips(page)
	page:Header("Tooltips")
	page:Toggle("tooltips", "Show verdicts on item tooltips",
		"Adds the verdict, the reason, the quest, and who takes the item in and where, at the bottom of the tooltip.")
	page:Toggle("hideQuestieItems", "Hide Questie's quest lines on item tooltips",
		"Questie adds the quest name and progress to item tooltips, which repeats BagsNasty's lines. "
			.. "Questie's NPC and object tooltips are not affected. Only applies while verdicts show on tooltips.")
end

-- Bag slot marks and the verdict list at vendors.
local function AddBags(page)
	local function Repaint()
		ns.Overlay.Refresh()
	end
	page:Header("Bags")
	page:Toggle("bagIcons", "Mark Sell and Trash items on their bag slot",
		"A small coin (Sell) or red X (Trash) on the item's slot, in the game's bags, EllesmereUI Bags "
			.. "and Baganator. Keep, Use and Maybe get no mark.", Repaint)
	page:Toggle("zoneIcons", "Mark items you can turn in in this zone",
		"A yellow ? on the item's slot when you can hand it in right now to an NPC in the zone you are in: "
			.. "its quest is complete in your log, or it is a delivery like a library book. Changes as you travel.",
		Repaint)
	page:Toggle("openAtVendor", "Open the verdict list at vendors",
		"When you talk to a vendor and have something to sell, the verdict list opens beside it. "
			.. "Right-click a Sell row to sell it.")
end

-- One row per marked item: icon, name, what BagsNasty said before, and a Remove button.
local function AddAlwaysKeep(page)
	page:Header("Always keep")
	Options.markRows = page:ItemList({ -- for tests
		map = ns.Assess.Marks,
		name = function(id, m)
			return ItemName(id, m.name)
		end,
		note = function(m)
			return m.was and ("BagsNasty said " .. (ns.Assess.LABELS[m.was] or m.was)) or nil
		end,
		summary = function(n)
			return n == 0
				and "Nothing marked. Right-click an item in the verdict list, or hover it and type /bn keep, "
					.. "to always keep it."
				or ("%d %s marked to always keep, even if BagsNasty says otherwise. Remove one to let "
					.. "BagsNasty judge it again."):format(n, n == 1 and "item" or "items")
		end,
		changed = Options.AfterUnmark,
	})
end

-- Settings that change verdicts (low level quests, auction prices).
local function AddVerdicts(page)
	page:Header("Verdicts")
	page:Check("Low level quests read Maybe",
		"Items for quests that are grey in your quest log read Maybe instead of Keep. Off: they stay Keep.",
		function()
			return (tonumber(ns.db.outleveledThreshold) or 0) > 0
		end,
		function(v)
			ns.db.outleveledThreshold = v and ns.DEFAULTS.outleveledThreshold or 0
			ns.RequestScan("options")
		end)
	page:Toggle("auction", "Suggest Sell on auction",
		"Uses Auctionator's recent prices (3 days or newer) to say \"Sell on auction\" when it pays clearly "
			.. "more than a vendor. Off: Sell always says vendor.",
		function()
			ns.RequestScan("options")
		end)
end

-- The waypoint key.
local function AddWaypoint(page)
	page:Header("Waypoint")
	page:KeyPicker("Hover a quest item and press this key to set a waypoint on the NPC who takes it in (or the "
		.. "creature it summons). Uses TomTom if you have it, otherwise the game's map pin.\n"
		.. "The key only does this while an item tooltip is showing, out of combat. The rest of the time "
		.. "it does its normal job, so even W is safe to use.\n"
		.. "Left-click to set it, then press a key, a combination like Alt + W, or a modifier with a mouse "
		.. "click like Alt + Left click. Escape cancels. Right-click to clear it.\n"
		.. "A click still does its usual job too (Shift + Left click links the item in chat), so Alt is "
		.. "the safest modifier for clicks.")
end

-- Names for the two spec slots.
local function AddSpecNames(page)
	page:Header("Spec names")
	page:Text("GameFontDisableSmall", "Forever does not tell addons what your two spec slots are. Name them so "
		.. "BagsNasty can mention them. Press Enter to save.")
	for slot = 1, 2 do
		page:Edit(("Spec %d"):format(slot),
			function()
				return ns.SpecName(slot, ns.snapshot) or ""
			end,
			function(value)
				value = value:gsub("^%s+", ""):gsub("%s+$", "")
				ns.Commands.Spec(("%d %s"):format(slot, value ~= "" and value or "clear"))
			end)
	end
end

-- Minimap button on or off.
local function AddMinimap(page)
	page:Header("Minimap")
	page:Check("Show the minimap button",
		"Left-click opens this panel, right-click shows your verdict list. Drag it around the minimap.",
		function()
			return not ns.db.minimapHide
		end,
		function(v)
			ns.db.minimapHide = not v
			Options.UpdateMinimap()
		end)
end

-- Buttons for the other windows.
local function AddTools(page)
	page:Header("Tools")
	page:Buttons({
		{ label = "Welcome tour", width = 130, x = 0, onClick = function()
			ns.Welcome.Show()
		end },
		{ label = "Report an item", width = 130, x = 140, onClick = function()
			ns.Report.Show()
		end },
		{ label = "Log", width = 130, x = 280, onClick = function()
			ns.Commands.Log()
		end },
	})
	page:Buttons({
		{ label = "Rescan bags", width = 130, x = 0, onClick = function()
			ns.ScanNow("options")
			page:RefreshAll()
		end },
		{ label = "Diagnostics", width = 130, x = 140, onClick = function()
			ns.Commands.Diag()
		end },
		{ label = "Export as text", width = 130, x = 280, onClick = function()
			ns.Commands.Export()
		end },
	})
	page:Text("GameFontDisableSmall", "Report an item: a short report on the last item you hovered, to paste "
		.. "into a GitHub issue when a verdict is wrong. "
		.. "Export as text: every verdict, then your bags, bank and quests, as text you can copy. "
		.. "Diagnostics: what the game and your other addons report, for bug reports. "
		.. "Log: swaps, sales and errors (the last 500 lines), kept out of chat.")
end

-- Every slash command, for reference.
local function AddCommands(page)
	page:Header("Commands")
	page:Table({
		{ "/bn", "Summary of your bags, quest log and verdicts" },
		{ "/bn list", "The verdict list" },
		{ "/bn options", "Open this panel" },
		false,
		{ "/bn way", "Waypoint for the last item you hovered (for macros)" },
		{ "/bn keep", "Always keep the last item you hovered (again to undo)" },
		{ "/bn report", "A short report on the last item you hovered, for a bug report" },
		false,
		{ "/bn pack on|off", "Pack Yer Bags: offer a swap when bags are full while looting" },
		{ "/bn tooltip on|off", "Verdict lines on item tooltips" },
		{ "/bn minimap", "Show or hide the minimap button" },
		{ "/bn spec 1 resto", "Name a spec slot" },
		false,
		{ "/bn export", "Every verdict, then your bags, bank and quests, as text you can copy" },
		{ "/bn diag", "What the game and your other addons report, for bug reports" },
		{ "/bn log", "Swaps, sales and errors, as text you can copy" },
		{ "/bn welcome", "The welcome tour again" },
		{ "/bn help", "All commands in chat" },
	})
end

-- What BagsNasty can see right now (Options.StatusLines).
local function AddStatus(page)
	page:Header("Status")
	local status = page:Text("GameFontNormal", "")
	status.refresh = function()
		status.fs:SetText(table.concat(Options.StatusLines(), "\n"))
	end
end

-- Pack Yer Bags page.

-- Pack Yer Bags page, top: when the swap window is offered.
local function AddPackSwap(page)
	page:Title(ns.Pack.NAME)
	page:Text("GameFontDisableSmall", "Bags full? Swap your cheapest junk for the loot. Nothing is deleted until you "
		.. "press Delete & Loot.")
	page:Toggle("pack", "Offer a swap when your bags are full",
		"Choose what can be offered below.",
		function(v)
			if not v then
				ns.Pack.Close()
			end
		end)
	page:Toggle("lootMove", "Drag the game's loot window",
		"Drag it by its title. It opens where you left it, even with loot at mouse on.")
	page:Toggle("packMakeRoom", "Also for quest rewards, mail and purchases",
		"Frees one slot, then you try again.")
end

-- What can be offered: gear by quality and the other kinds of items.
local function AddPackOffer(page)
	page:Header("What can be offered")
	page:ToggleRow("Gear", "Never epic or better, Pawn upgrades, equipment sets or looks you haven't collected.", {
		{ "packGear0", "|cff9d9d9dGrey|r" },
		{ "packGear1", "|cffffffffWhite|r" },
		{ "packGear2", "|cff1eff00Green|r" },
		{ "packGear3", "|cff0070ddBlue|r" },
	})
	page:Toggle("packGearDungeon", "Gear only in dungeons and raids", "Out in the world, gear is left alone.")
	page:Toggle("packTradeGoods", "Trade goods and cooking",
		"White cloth, herbs, ore, leather, meat, fish. Never ones that still give you skill points.")
	page:Toggle("packConsumables", "Consumables", "White food, drink, potions and scrolls.")
	page:Toggle("packDump", "Junk, Sell and Trash", "Grey junk and items BagsNasty says to Sell or Trash.")
	page:Text("GameFontDisableSmall", "Never offered: quest items, keys, bags, recipes, gems, pets, mounts, "
		.. "and anything you mark to always keep.")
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
local function ScaleMenu(page, label, key, optional, emptyText)
	page:Dropdown(label, ScaleList(optional), function()
		return ns.db[key] or ""
	end, function(v)
		ns.db[key] = v ~= "" and v or nil
	end, emptyText)
end

-- Pawn upgrade marks and which scales to use.
local function AddPackUpgrades(page)
	page:Header("Gear upgrades (Pawn)")
	page:Toggle("packUpgrades", "Mark gear upgrades", "Upgrades on your scales always get a swap picked.")
	ScaleMenu(page, "Scale 1", "packPawn1", false, "Needs Pawn.")
	ScaleMenu(page, "Scale 2 (optional)", "packPawn2", true, "")
end

-- Window size, preview and the never-offer list.
local function AddPackWindow(page)
	page:Header("Window")
	page:Slider("Window size", 50, 150, 5,
		function()
			return math.floor(ns.Pack.Scale() * 100 + 0.5)
		end,
		function(v)
			ns.Pack.SetScale(v / 100)
		end,
		function(v)
			return v .. "%"
		end)
	page:Buttons({
		{ label = "Preview the window", width = 170, x = 0, onClick = function()
			ns.Pack.Preview()
		end },
	})
	page:Text("GameFontDisableSmall", "Key binding: Key Bindings > AddOns > BagsNasty.")
	Options.neverRows = page:ItemList({ -- for tests
		map = ns.Pack.Never,
		name = function(id, name)
			return ItemName(id, type(name) == "string" and name or nil)
		end,
		summary = function(n)
			return n == 0
				and "Never offer: none yet. Right-click an item in the window to add it."
				or ("Never offer (%d)"):format(n)
		end,
		changed = function() end,
	})
end

-- ----------------------------------------------------------------- registration

-- Builds both pages and registers them with the game's settings window (BagsNasty, with Pack
-- Yer Bags under it). Returns false on a client without the Settings API.
function Options.Create()
	local S = SettingsAPI()
	if not S then
		return false
	end
	pages = {}

	local main = NewPage("BagsNasty")
	for _, add in ipairs({ AddIntro, AddTooltips, AddBags, AddAlwaysKeep, AddVerdicts, AddWaypoint, AddSpecNames,
		AddMinimap, AddTools, AddCommands, AddStatus }) do
		add(main)
	end
	local category = S.RegisterCanvasLayoutCategory(main.panel, main.panel.name)
	S.RegisterAddOnCategory(category)
	Options.category = category

	local pack = NewPage("PackYerBags")
	AddPackSwap(pack)
	AddPackOffer(pack)
	AddPackUpgrades(pack)
	AddPackWindow(pack)
	if type(S.RegisterCanvasLayoutSubcategory) == "function" then
		Options.packCategory = S.RegisterCanvasLayoutSubcategory(category, pack.panel, pack.panel.name)
	end

	-- Reloads whichever page is showing (after a slash command changes a setting).
	Options.refresh = function()
		for _, pg in ipairs(pages) do
			if pg.panel:IsVisible() then
				pg:RefreshAll()
			end
		end
	end
	Options.pages = pages -- for tests
	return true
end

-- New verdicts after marks were removed, in the verdict list too if it is open.
function Options.AfterUnmark()
	if ns.Verdicts.IsShown() then
		ns.Verdicts.Show(true)
	else
		ns.ScanNow("unmark")
	end
end

-- Opens the BagsNasty settings page (or says how to get help without it).
function Options.Open()
	local S = _G.Settings
	if Options.category and type(S) == "table" and type(S.OpenToCategory) == "function" then
		local ok = pcall(S.OpenToCategory, Options.category:GetID())
		if ok then
			return
		end
	end
	ns.Print("The options panel is not available here. Type /bn help for the commands.")
end

-- ----------------------------------------------------------------- minimap button

-- Puts the minimap button at its saved angle around the minimap.
local function Place(button)
	local angle = math.rad(tonumber(ns.db.minimapAngle) or 200)
	local radius = (Minimap:GetWidth() / 2) + 5
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

-- Shows or hides the minimap button per the setting.
function Options.UpdateMinimap()
	local b = Options.minimapButton
	if not b then
		return
	end
	if ns.db.minimapHide then
		b:Hide()
	else
		Place(b)
		b:Show()
	end
end

-- The minimap and AddOn Compartment tooltip: counts, payoff and what each click does.
local function FillTooltip(tooltip)
	tooltip:AddLine("BagsNasty")
	local counts = ns.Assess.CountsText(ns.snapshot)
	tooltip:AddLine(counts and ("Your bags: " .. counts) or "Nothing judged yet.", 1, 1, 1, true)
	local payoff = ns.Assess.PayoffText(ns.snapshot)
	if payoff then
		tooltip:AddLine(payoff:sub(1, 1):upper() .. payoff:sub(2) .. ".", 1, 0.82, 0, true)
	end
	tooltip:AddLine(" ")
	tooltip:AddLine("Left-click: settings", 0.7, 0.7, 0.7)
	tooltip:AddLine("Right-click: verdict list", 0.7, 0.7, 0.7)
end
Options.FillTooltip = FillTooltip

-- Creates the minimap button: left-click settings, right-click the verdict list, drag to move.
function Options.CreateMinimap()
	if type(Minimap) ~= "table" or Options.minimapButton then
		return
	end
	local b = CreateFrame("Button", "BagsNastyMinimapButton", Minimap)
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	local border = b:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT")
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(ICON)
	icon:SetSize(20, 20)
	icon:SetPoint("TOPLEFT", 7, -6)
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	b:SetScript("OnClick", function(_, button)
		if button == "RightButton" then
			ns.Verdicts.Show()
		else
			Options.Open()
		end
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		FillTooltip(GameTooltip)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	b:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", function()
			local mx, my = Minimap:GetCenter()
			local px, py = GetCursorPosition()
			local scale = Minimap:GetEffectiveScale()
			ns.db.minimapAngle = math.deg(math.atan2(py / scale - my, px / scale - mx))
			Place(self)
		end)
	end)
	b:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	Options.minimapButton = b
	Options.UpdateMinimap()
end

-- ----------------------------------------------------------------- AddOn Compartment (TOC globals)

-- Same as the minimap button: left-click settings, right-click the verdict list.
function BagsNasty_OnCompartmentClick(_, button)
	if button == "RightButton" then
		ns.Verdicts.Show()
	else
		Options.Open()
	end
end

-- AddOn Compartment hover (named in the TOC).
function BagsNasty_OnCompartmentEnter(_, frame)
	GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
	FillTooltip(GameTooltip)
	GameTooltip:Show()
end

-- AddOn Compartment hover ends (named in the TOC).
function BagsNasty_OnCompartmentLeave()
	GameTooltip:Hide()
end

-- At login: the settings pages and the minimap button. A failure is recorded for /bn diag,
-- never thrown.
function Options.Setup()
	local ok, err = pcall(Options.Create)
	if not ok then
		ns.Fault("options: " .. tostring(err))
	end
	ok, err = pcall(Options.CreateMinimap)
	if not ok then
		ns.Fault("minimap: " .. tostring(err))
	end
end
