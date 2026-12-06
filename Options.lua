-- Options: the settings panel (Game Menu > Options > AddOns > BagsNasty), the minimap button
-- and the AddOn Compartment entry, which both open it.
--
-- The panel is a canvas in a scroll frame. Each widget is an item with place(y), which positions
-- it and returns the next y, and an optional refresh(), which reloads its value. Everything is
-- refreshed when the panel opens.

local _, ns = ...

local Options = {}
ns.Options = Options

local X0 = 16
local WIDE = 560
local ICON = "Interface\\AddOns\\BagsNasty\\media\\icon"

local function Settings_()
	local S = _G.Settings
	if type(S) == "table" and type(S.RegisterCanvasLayoutCategory) == "function"
		and type(S.RegisterAddOnCategory) == "function" then
		return S
	end
	return nil
end

-- One line per fact about what Bags Nasty can see right now.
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

function Options.Create()
	local S = Settings_()
	if not S then
		return false
	end
	local db = ns.db

	local pages = {}
	-- One settings page: a canvas in a scroll frame. Widgets go on the current `page`.
	local function NewPage(name)
		local pg = { items = {} }
		local panel = CreateFrame("Frame")
		panel.name = name
		local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
		scroll:SetPoint("TOPLEFT", 4, -4)
		scroll:SetPoint("BOTTOMRIGHT", -28, 4)
		local content = CreateFrame("Frame", nil, scroll)
		content:SetSize(600, 1000)
		scroll:SetScrollChild(content)
		pg.panel, pg.content = panel, content
		function pg.add(item)
			pg.items[#pg.items + 1] = item
			return item
		end
		function pg.layout()
			local y = -16
			for _, it in ipairs(pg.items) do
				y = it.place(y)
			end
			content:SetHeight(-y + 24)
		end
		function pg.refreshAll()
			for _, it in ipairs(pg.items) do
				if it.refresh then
					it.refresh()
				end
			end
			pg.layout()
		end
		-- The settings window sizes the panel only after showing it, so on the first open of a
		-- session the scroll frame has no size yet and the page draws blank. Lay out again on the
		-- next frame, and whenever the scroll frame gets its size.
		scroll:SetScript("OnSizeChanged", function(_, width)
			if width and width > 0 then
				content:SetWidth(width)
			end
			pg.layout()
			scroll:UpdateScrollChildRect()
		end)
		panel:SetScript("OnShow", function()
			pg.refreshAll()
			C_Timer.After(0, function()
				if panel:IsVisible() then
					pg.refreshAll()
					scroll:UpdateScrollChildRect()
				end
			end)
		end)
		pages[#pages + 1] = pg
		return pg
	end
	local page = NewPage("BagsNasty")

	-- ------------------------------------------------------------- widgets

	local function text(template, value)
		local fs = page.content:CreateFontString(nil, "ARTWORK", template)
		fs:SetWidth(WIDE)
		fs:SetJustifyH("LEFT")
		fs:SetText(value)
		return page.add({
			fs = fs,
			place = function(y)
				fs:ClearAllPoints()
				fs:SetPoint("TOPLEFT", X0, y)
				return y - fs:GetStringHeight() - 8
			end,
		})
	end

	local function header(label)
		local fs = page.content:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
		fs:SetText(label)
		page.add({
			place = function(y)
				fs:ClearAllPoints()
				fs:SetPoint("TOPLEFT", X0, y - 14)
				return y - 14 - 24
			end,
		})
	end

	-- An on/off switch with a label and a grey line under it saying what it does. The knob slides
	-- right and the track turns green when it is on.
	local function check(label, help, get, set)
		local sw = CreateFrame("Button", nil, page.content)
		sw:SetSize(38, 18)
		sw.track = sw:CreateTexture(nil, "BACKGROUND")
		sw.track:SetAllPoints()
		sw.border = sw:CreateTexture(nil, "BORDER")
		sw.border:SetPoint("TOPLEFT", -1, 1)
		sw.border:SetPoint("BOTTOMRIGHT", 1, -1)
		sw.border:SetColorTexture(0, 0, 0, 0.9)
		sw.border:SetDrawLayer("BACKGROUND", -1)
		sw.knob = sw:CreateTexture(nil, "ARTWORK")
		sw.knob:SetSize(14, 14)
		sw.knob:SetColorTexture(0.95, 0.95, 0.95, 1)
		sw:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
		local fs = page.content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		fs:SetText(label)
		fs:SetPoint("LEFT", sw, "RIGHT", 8, 0)
		local hint = page.content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
		hint:SetWidth(WIDE - 50)
		hint:SetJustifyH("LEFT")
		hint:SetText(help)
		local function show(on)
			sw.on = on
			sw.knob:ClearAllPoints()
			if on then
				sw.track:SetColorTexture(0.2, 0.65, 0.25, 1)
				sw.knob:SetPoint("RIGHT", -2, 0)
			else
				sw.track:SetColorTexture(0.25, 0.25, 0.25, 1)
				sw.knob:SetPoint("LEFT", 2, 0)
			end
		end
		sw:SetScript("OnClick", function(self)
			local on = not self.on
			set(on)
			show(on)
		end)
		page.add({
			switch = sw, -- for tests
			place = function(y)
				sw:ClearAllPoints()
				sw:SetPoint("TOPLEFT", X0, y - 3)
				hint:ClearAllPoints()
				hint:SetPoint("TOPLEFT", X0 + 46, y - 24)
				return y - 24 - hint:GetStringHeight() - 12
			end,
			refresh = function()
				show(get() and true or false)
			end,
		})
	end

	-- A slider from min to max in steps, with a label showing the value (format(value)).
	local function slider(label, min, max, step, get, set, format)
		local fs = page.content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		local sl = CreateFrame("Slider", nil, page.content, "UISliderTemplate")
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
		page.add({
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
	local function dropdown(label, list, get, set, emptyText)
		local fs = page.content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		fs:SetText(label)
		local ok, dd = pcall(CreateFrame, "DropdownButton", nil, page.content, "WowStyle1DropdownTemplate")
		if not ok or not dd or type(dd.SetupMenu) ~= "function" then
			dd = nil
		end
		local none = page.content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
		none:SetWidth(WIDE - 30)
		none:SetJustifyH("LEFT")
		local function setup()
			local entries = list()
			none:SetText(#entries == 0 and emptyText or "")
			if not dd then
				return
			end
			dd:SetWidth(240)
			dd:SetupMenu(function(_, root)
				for _, e in ipairs(entries) do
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
		page.add({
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
			refresh = setup,
		})
	end

	local function buttons(defs)
		local row = {}
		for _, d in ipairs(defs) do
			local b = CreateFrame("Button", nil, page.content, "UIPanelButtonTemplate")
			b:SetSize(d.width, 24)
			b:SetText(d.label)
			b:SetScript("OnClick", d.onClick)
			row[#row + 1] = { b = b, x = d.x }
		end
		page.add({
			place = function(y)
				for _, e in ipairs(row) do
					e.b:ClearAllPoints()
					e.b:SetPoint("TOPLEFT", X0 + e.x, y)
				end
				return y - 34
			end,
		})
	end

	local function edit(label, get, apply)
		local fs = page.content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		fs:SetText(label)
		local box = CreateFrame("EditBox", nil, page.content, "InputBoxTemplate")
		box:SetSize(180, 20)
		box:SetAutoFocus(false)
		box:SetMaxLetters(24)
		box:SetScript("OnEnterPressed", function(self)
			apply(self:GetText() or "")
			self:SetText(get())
			self:ClearFocus()
		end)
		box:SetScript("OnEscapePressed", function(self)
			self:SetText(get())
			self:ClearFocus()
		end)
		page.add({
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
	local function keyPicker(help)
		local W = ns.Waypoint
		local b = CreateFrame("Button", nil, page.content, "UIPanelButtonTemplate")
		b:SetSize(220, 24)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
		local hint = page.content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
		hint:SetWidth(WIDE - 30)
		hint:SetJustifyH("LEFT")
		hint:SetText(help)
		local capturing, modifier = false, nil
		local function show()
			if capturing then
				b:SetText(modifier and (W.Label(modifier) .. " + ...") or "Press a key...")
			else
				b:SetText("Waypoint key: " .. W.Label(db.wayKey))
			end
		end
		local function stop()
			capturing, modifier = false, nil
			b:EnableKeyboard(false)
			show()
		end
		local function save(combo)
			db.wayKey = combo
			stop()
			ns.Print("Waypoint key: " .. W.Label(combo) .. ". Hover an item and press it.")
		end
		b:SetScript("OnClick", function(_, button)
			-- While capturing, a click with a modifier held is the key ("Alt + Left click").
			local click = capturing and W.ClickCombo(button)
			if click then
				save(click)
				return
			end
			if button == "RightButton" then
				db.wayKey = nil
				stop()
				return
			end
			if capturing or button ~= "LeftButton" then
				return
			end
			if InCombatLockdown() then
				ns.Print("Set the waypoint key after combat.")
				return
			end
			capturing, modifier = true, nil
			b:EnableKeyboard(true)
			-- The key pressed next is for this picker, not the game.
			-- restricted-ok: out of combat (checked above), from the player's click.
			b:SetPropagateKeyboardInput(false)
			show()
		end)
		b:SetScript("OnKeyDown", function(_, key)
			if not capturing then
				return
			end
			if key == "ESCAPE" then
				stop()
			elseif W.MODIFIERS[key] then
				modifier = W.MODIFIERS[key]
				show()
			elseif not W.REFUSED[key] then
				save(W.Combo(key))
			end
		end)
		-- A modifier pressed and let go on its own is the key itself ("Alt").
		b:SetScript("OnKeyUp", function(_, key)
			if capturing and modifier and W.MODIFIERS[key] == modifier then
				save(modifier)
			end
		end)
		b:SetScript("OnHide", stop)
		-- Setting a key script turns keyboard input on, and a frame that takes keys without passing
		-- them on blocks the whole keyboard. The picker only listens after a click.
		stop()
		page.add({
			place = function(y)
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", X0, y)
				hint:ClearAllPoints()
				hint:SetPoint("TOPLEFT", X0 + 4, y - 28)
				return y - 28 - hint:GetStringHeight() - 10
			end,
			refresh = show,
		})
	end

	-- ------------------------------------------------------------- content

	local function title(label)
		local fs = page.content:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
		fs:SetText(label)
		page.add({
			place = function(y)
				fs:ClearAllPoints()
				fs:SetPoint("TOPLEFT", X0, y)
				return y - 32
			end,
		})
	end

	title("Bags Nasty")
	text("GameFontHighlight", "Which quest items to keep, which to dump. Hover over an item to see details "
		.. "and turn in information.")

	header("Tooltips")
	check("Show verdicts on item tooltips",
		"Adds the verdict, the reason, the quest, and who takes the item in and where, at the bottom of the tooltip.",
		function()
			return db.tooltips ~= false
		end,
		function(v)
			db.tooltips = v
		end)

	check("Hide Questie's quest lines on item tooltips",
		"Questie adds the quest name and progress to item tooltips, which repeats Bags Nasty's lines. "
			.. "Questie's NPC and object tooltips are not affected. Only applies while verdicts show on tooltips.",
		function()
			return db.hideQuestieItems ~= false
		end,
		function(v)
			db.hideQuestieItems = v
		end)

	header("Bags")
	check("Mark Sell and Trash items on their bag slot",
		"A small coin (Sell) or red X (Trash) on the item's slot, in the game's bags, EllesmereUI Bags "
			.. "and Baganator. Keep, Use and Maybe get no mark.",
		function()
			return db.bagIcons ~= false
		end,
		function(v)
			db.bagIcons = v
			ns.Overlay.Refresh()
		end)
	check("Mark items you can turn in in this zone",
		"A yellow ? on the item's slot when you can hand it in right now to an NPC in the zone you are in: "
			.. "its quest is complete in your log, or it is a delivery like a library book. Changes as you travel.",
		function()
			return db.zoneIcons ~= false
		end,
		function(v)
			db.zoneIcons = v
			ns.Overlay.Refresh()
		end)
	check("Open the verdict list at vendors",
		"When you talk to a vendor and have something to sell, the verdict list opens beside it. "
			.. "Right-click items in your bags to sell them: Bags Nasty never sells for you.",
		function()
			return db.openAtVendor ~= false
		end,
		function(v)
			db.openAtVendor = v
		end)

	-- A list of items with a Remove button each and a Clear all button (two clicks within a few
	-- seconds, so one stray click cannot wipe the list). opts: map() -> { [itemID] = entry },
	-- name(id, entry), note(entry) -> grey text or nil, summary(n) -> text, changed().
	local function itemList(opts)
		local p = page
		local summary = text("GameFontHighlight", "")
		local rows, ids = {}, {}
		local function row(i)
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
					p.refreshAll()
				end
			end)
			rows[i] = r
			return r
		end
		local clearAll = CreateFrame("Button", nil, p.content, "UIPanelButtonTemplate")
		clearAll:SetSize(110, 22)
		clearAll:SetText("Clear all")
		clearAll:SetScript("OnClick", function(self)
			if not self.armed then
				self.armed = true
				self:SetText("Click again")
				C_Timer.After(3, function()
					self.armed = nil
					self:SetText("Clear all")
				end)
				return
			end
			self.armed = nil
			self:SetText("Clear all")
			wipe(opts.map())
			opts.changed()
			p.refreshAll()
		end)
		p.add({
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
					local r = row(i)
					r.itemID = id
					r.name:SetText(ns.EscapeText(opts.name(id, map[id])))
					local C = C_Item
					local icon = type(C) == "table" and type(C.GetItemIconByID) == "function"
						and select(2, pcall(C.GetItemIconByID, id))
					r.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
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

	local function ItemName(id, name)
		local facts = not name and ns.Compat.ItemFacts(id)
		return name or (facts and facts.name) or ("item " .. id)
	end

	header("Always keep")
	-- One row per marked item: icon, name, what Bags Nasty said before, and a Remove button.
	Options.markRows = itemList({ -- for tests
		map = ns.Assess.Marks,
		name = function(id, m)
			return ItemName(id, m.name)
		end,
		note = function(m)
			return m.was and ("Bags Nasty said " .. (ns.Assess.LABELS[m.was] or m.was)) or nil
		end,
		summary = function(n)
			return n == 0
				and "Nothing marked. Right-click an item in the verdict list, or hover it and type /bn keep, "
					.. "to always keep it."
				or ("%d %s marked to always keep, even if Bags Nasty says otherwise. Remove one to let Bags "
					.. "Nasty judge it again."):format(n, n == 1 and "item" or "items")
		end,
		changed = Options.AfterUnmark,
	})

	header("Verdicts")
	check("Low level quests read Maybe",
		"Items for quests that are grey in your quest log read Maybe instead of Keep. Off: they stay Keep.",
		function()
			return (tonumber(db.outleveledThreshold) or 0) > 0
		end,
		function(v)
			db.outleveledThreshold = v and 10 or 0
			ns.RequestScan("options")
		end)
	check("Suggest Sell on auction",
		"Uses Auctionator's recent prices (3 days or newer) to say \"Sell on auction\" when it pays clearly "
			.. "more than a vendor. Off: Sell always says vendor.",
		function()
			return db.auction ~= false
		end,
		function(v)
			db.auction = v
			ns.RequestScan("options")
		end)

	header("Waypoint")
	keyPicker("Hover a quest item and press this key to set a waypoint on the NPC who takes it in (or the "
		.. "creature it summons). Uses TomTom if you have it, otherwise the game's map pin.\n"
		.. "The key only does this while an item tooltip is showing, out of combat. The rest of the time "
		.. "it does its normal job, so even W is safe to use.\n"
		.. "Left-click to set it, then press a key, a combination like Alt + W, or a modifier with a mouse "
		.. "click like Alt + Left click. Escape cancels. Right-click to clear it.\n"
		.. "A click still does its usual job too (Shift + Left click links the item in chat), so Alt is "
		.. "the safest modifier for clicks.")

	header("Spec names")
	text("GameFontDisableSmall", "Forever does not tell addons what your two spec slots are. Name them so "
		.. "Bags Nasty can mention them. Press Enter to save.")
	for slot = 1, 2 do
		edit(("Spec %d"):format(slot),
			function()
				return ns.SpecName(slot, ns.snapshot) or ""
			end,
			function(value)
				value = value:gsub("^%s+", ""):gsub("%s+$", "")
				ns.Commands.Spec(("%d %s"):format(slot, value ~= "" and value or "clear"))
			end)
	end

	header("Minimap")
	check("Show the minimap button",
		"Left-click opens this panel, right-click shows your verdict list. Drag it around the minimap.",
		function()
			return not db.minimapHide
		end,
		function(v)
			db.minimapHide = not v
			Options.UpdateMinimap()
		end)

	header("Tools")
	buttons({
		{ label = "Welcome tour", width = 130, x = 0, onClick = function()
			ns.Welcome.Show()
		end },
		{ label = "Report an item", width = 130, x = 140, onClick = function()
			ns.Report.Show()
		end },
	})
	buttons({
		{ label = "Verdict list", width = 130, x = 0, onClick = function()
			ns.Verdicts.Show()
		end },
		{ label = "Rescan bags", width = 130, x = 140, onClick = function()
			ns.ScanNow("options")
			page.refreshAll()
		end },
		{ label = "Diagnostics", width = 130, x = 280, onClick = function()
			ns.Commands.Diag()
		end },
		{ label = "Export as text", width = 130, x = 420, onClick = function()
			ns.Commands.Export()
		end },
	})
	text("GameFontDisableSmall", "Report an item: a short report on the last item you hovered, to paste "
		.. "into a GitHub issue when a verdict is wrong. "
		.. "Verdict list: a table of every item Bags Nasty judged, most urgent first. "
		.. "Export as text: every verdict, then your bags, bank and quests, as text you can copy. "
		.. "Diagnostics: what the game and your other addons report, for bug reports.")

	header("Commands")
	text("GameFontHighlight",
		"/bn    Summary of your bags, quest log and verdicts\n"
		.. "/bn options    Open this panel\n"
		.. "/bn list    The verdict list\n"
		.. "/bn export    Every verdict, then your bags, bank and quests, as text you can copy\n"
		.. "/bn way    Waypoint for the last item you hovered (for macros)\n"
		.. "/bn keep    Always keep the last item you hovered (again to undo)\n"
		.. "/bn report    A short report on the last item you hovered, for a bug report\n"
		.. "/bn welcome    The welcome tour again\n"
		.. "/bn pack on|off    Pack Yer Bags: offer a swap when bags are full while looting\n"
		.. "/bn tooltip on|off    Verdict lines on item tooltips\n"
		.. "/bn spec 1 resto    Name a spec slot\n"
		.. "/bn minimap    Show or hide the minimap button\n"
		.. "/bn diag    What the game and your other addons report, for bug reports\n"
		.. "/bn help    All commands in chat")

	header("Status")
	local status = text("GameFontNormal", "")
	status.refresh = function()
		status.fs:SetText(table.concat(Options.StatusLines(), "\n"))
	end

	local main = page
	local category = S.RegisterCanvasLayoutCategory(main.panel, main.panel.name)
	S.RegisterAddOnCategory(category)
	Options.category = category

	-- Pack Yer Bags gets its own page under Bags Nasty in the AddOns list.
	page = NewPage("PackYerBags")
	title(ns.Pack.NAME)
	text("GameFontDisableSmall", "When your bags are full and you try to loot, a window shows the loot and the "
		.. "three cheapest junk items in your bags. The cheapest is picked when it is worth less than "
		.. "the loot. Press Delete & Loot, or Cancel to leave the loot. Nothing is ever deleted without "
		.. "that button. Values are the vendor price or a recent Auctionator price, whichever is higher.")
	check("Offer a swap when your bags are full",
		"Only grey items, and items Bags Nasty says to Sell or Trash, are offered. Never gear (unless grey), "
			.. "bags, gems, recipes, keys, or anything Bags Nasty says to Keep, Use or Maybe.",
		function()
			return db.pack ~= false
		end,
		function(v)
			db.pack = v
			if not v then
				ns.Pack.Close()
			end
		end)
	check("Also offer white trade goods",
		"Cloth, leather, herbs, ore and other white trade goods can be offered too, when they are worth "
			.. "less than the loot.",
		function()
			return db.packTradeGoods == true
		end,
		function(v)
			db.packTradeGoods = v
		end)
	check("Also when a quest reward, mail or purchase won't fit",
		"The same window opens to free one bag slot. Nothing is picked up afterwards: try again once the "
			.. "slot is free.",
		function()
			return db.packMakeRoom ~= false
		end,
		function(v)
			db.packMakeRoom = v
		end)
	text("GameFontDisableSmall", "Materials that still give skill points in your professions are never offered. "
		.. "Open each profession window once so Bags Nasty can read which recipes are not grey yet. Loot a "
		.. "quest needs, or a gear upgrade, always gets a choice picked for it.")

	header("Gear upgrades (Pawn)")
	check("Mark gear upgrades",
		"When the loot is an upgrade on your Pawn scales, the window says so and picks a choice even if it "
			.. "is worth more than the loot.",
		function()
			return db.packUpgrades ~= false
		end,
		function(v)
			db.packUpgrades = v
		end)
	local function scaleList(optional)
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
	local NO_PAWN = "Pawn is not loaded, so gear upgrades are not marked."
	dropdown("Scale 1", scaleList(false), function()
		return db.packPawn1 or ""
	end, function(v)
		db.packPawn1 = v ~= "" and v or nil
	end, NO_PAWN)
	dropdown("Scale 2 (optional)", scaleList(true), function()
		return db.packPawn2 or ""
	end, function(v)
		db.packPawn2 = v ~= "" and v or nil
	end, "")
	text("GameFontDisableSmall", "Pick the scales you play with, for example one per spec. Any scale in Pawn "
		.. "can be picked, even hidden ones.")

	header("Window")
	slider("Window size", 50, 150, 5,
		function()
			return math.floor(ns.Pack.Scale() * 100 + 0.5)
		end,
		function(v)
			ns.Pack.SetScale(v / 100)
		end,
		function(v)
			return v .. "%"
		end)
	buttons({
		{ label = "Preview the window", width = 170, x = 0, onClick = function()
			ns.Pack.Preview()
		end },
	})
	text("GameFontDisableSmall", "The preview uses your own bags and deletes nothing. You can also hold Ctrl "
		.. "and scroll the mouse wheel over the window to resize it. To press Delete & Loot with a key, set "
		.. "one in the game's Key Bindings, under AddOns > Bags Nasty.")
	Options.neverRows = itemList({ -- for tests
		map = ns.Pack.Never,
		name = function(id, name)
			return ItemName(id, type(name) == "string" and name or nil)
		end,
		summary = function(n)
			return n == 0
				and "Never offer: nothing yet. Right-click an item in the Pack Yer Bags window to never offer it."
				or ("Never offered (%d). Remove one to let Pack Yer Bags offer it again."):format(n)
		end,
		changed = function() end,
	})

	if type(S.RegisterCanvasLayoutSubcategory) == "function" then
		Options.packCategory = S.RegisterCanvasLayoutSubcategory(category, page.panel, page.panel.name)
	end

	Options.refresh = function()
		for _, pg in ipairs(pages) do
			if pg.panel:IsVisible() then
				pg.refreshAll()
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

local function Place(button)
	local angle = math.rad(tonumber(ns.db.minimapAngle) or 200)
	local radius = (Minimap:GetWidth() / 2) + 5
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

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

local function FillTooltip(tooltip)
	tooltip:AddLine("Bags Nasty")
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

function BagsNasty_OnCompartmentEnter(_, frame)
	GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
	FillTooltip(GameTooltip)
	GameTooltip:Show()
end

function BagsNasty_OnCompartmentLeave()
	GameTooltip:Hide()
end

function Options.Setup()
	local ok, err = pcall(Options.Create)
	if not ok then
		ns.lastError = "options: " .. tostring(err)
	end
	ok, err = pcall(Options.CreateMinimap)
	if not ok then
		ns.lastError = "minimap: " .. tostring(err)
	end
end
