-- Settings: BagsNasty's own settings window, built with the shared kit (Libs/ForeverKit).
--
-- One window with a left nav: a search box and the BagsNasty pages. It opens from the minimap
-- button, /bn, the AddOn Compartment and Options > AddOns > BagsNasty. The banner is media/banner (cut from
-- the painted banner by ForeverKit's tools/make-banner.py).
--
-- Widgets are kit Page methods (page:Toggle, page:Slider, page:ItemList...). Each BagsNasty page
-- is built by one Build<Page>(page), listed in PAGES.

local _, ns = ...
local Kit = LibStub("ForeverKit-1")
local L = ns.L

local Settings = {}
ns.Settings = Settings

local C = Kit.COLORS
-- The part of media/banner.tga (1024x256) the art uses; cut by ForeverKit's tools/make-banner.py.
local BANNER_W, BANNER_H = 803, 256

-- ----------------------------------------------------------------- controls

-- A key picker for the setting ns.db[key]. Left-click, then press a key (or a combo like Alt + W,
-- or a modifier + mouse click, or with alone a modifier on its own). Escape cancels, a right-click
-- clears it. changed() runs after a change.
local function KeyPickerControl(parent, key, alone, changed, mouse)
	local WP = ns.Waypoint
	local b = Kit.FlatButton(parent, "", 170, nil)
	if mouse then
		b:RegisterForClicks("AnyUp")
	else
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
	end
	local capturing, modifier = false, nil
	b.Refresh = function()
		if capturing then
			b.label:SetText(modifier and (WP.Label(modifier) .. " + ...") or L["Press a key..."])
		else
			b.label:SetText(ns.db[key] and WP.Label(ns.db[key]) or L["Off"])
		end
	end
	b.Value = function() -- for the window's "Reset page"
		return ns.db[key]
	end
	local function Stop()
		capturing, modifier = false, nil
		b:EnableKeyboard(false)
		b:EnableMouseWheel(false) -- the page scrolls again
		b.Refresh()
	end
	local function Save(combo)
		ns.db[key] = combo
		Stop()
		if changed then
			changed()
		end
	end
	b:SetScript("OnClick", function(_, button)
		-- While capturing, a click with a modifier held is the key ("Alt + Left click").
		local click = capturing and (mouse and WP.MouseCombo(button) or WP.ClickCombo(button))
		if click then
			Save(click)
			return
		end
		if button == "RightButton" then
			Save(false)
			return
		end
		if capturing or button ~= "LeftButton" then
			return
		end
		if ns.InCombat() then
			b.label:SetText(L["After combat"])
			return
		end
		capturing, modifier = true, nil
		b:EnableKeyboard(true)
		b:EnableMouseWheel(mouse == true)
		-- The key pressed next is for this picker, not the game.
		-- restricted-ok: out of combat (checked above), from the player's click.
		b:SetPropagateKeyboardInput(false)
		b.Refresh()
	end)
	b:SetScript("OnKeyDown", function(_, pressed)
		if not capturing then
			return
		end
		if pressed == "ESCAPE" then
			Stop()
		elseif WP.MODIFIERS[pressed] then
			modifier = WP.MODIFIERS[pressed]
			b.Refresh()
		elseif not WP.REFUSED[pressed] then
			Save(WP.Combo(pressed))
		end
	end)
	if mouse then
		b:SetScript("OnMouseWheel", function(_, delta)
			if capturing then
				Save(WP.MouseCombo(delta))
			end
		end)
	end
	-- A modifier pressed and let go on its own is the key itself ("Alt").
	b:SetScript("OnKeyUp", function(_, pressed)
		if capturing and modifier and WP.MODIFIERS[pressed] == modifier then
			if alone then
				Save(modifier)
			else
				modifier = nil
				b.Refresh()
			end
		end
	end)
	b:SetScript("OnHide", Stop)
	-- Setting a key script turns keyboard input on, and a frame that takes keys without passing
	-- them on blocks the whole keyboard. The picker only listens after a click.
	Stop()
	return b
end


-- ----------------------------------------------------------------- page content


-- The preview strip pinned to the top of the Display page: one item from your bags as BagsNasty
-- shows it, with its bag slot mark on the icon and its tooltip lines beside it. It is drawn by
-- the same code as the real marks and tooltips, so every switch on the page shows here at once.
local preview = { at = 1, lines = {} }
Settings.preview = preview -- for tests
local PREVIEW_H, PREVIEW_LINES = 104, 4

-- The items the preview can show: everything in the bags with a verdict, marked ones first.
local function PreviewItems()
	local a = ns.snapshot and ns.snapshot.assessment
	local marked, plain = {}, {}
	for _, e in ipairs(a and a.entries or {}) do
		if e.location ~= "bank" and e.group and e.group.itemID then
			local result = e.result
			local list = (result.action == "VENDOR" or result.action == "DISCARD" or result.readyTurnin ~= nil)
				and marked or plain
			list[#list + 1] = e.group.itemID
		end
	end
	for _, id in ipairs(plain) do
		marked[#marked + 1] = id
	end
	return marked
end

-- Fills the strip for the item it is on.
local function PaintPreview()
	if not preview.frame then
		return
	end
	local items = PreviewItems()
	local n = #items
	preview.next:SetShown(n > 1)
	if n == 0 then
		preview.icon:Hide()
		preview.mark:Hide()
		preview.name:SetText(L["Nothing in your bags has a verdict yet."])
		for _, fs in ipairs(preview.lines) do
			fs:SetText("")
		end
		return
	end
	preview.at = (preview.at - 1) % n + 1
	local itemID = items[preview.at]
	preview.icon:SetTexture(ns.Compat.ItemIcon(itemID))
	preview.icon:Show()
	-- The mark, as Overlay paints it on a bag slot.
	local path, tint = ns.Overlay.TextureFor(itemID)
	if path then
		preview.mark:SetTexture(path)
		ns.Overlay.Tint(preview.mark, tint)
	end
	preview.mark:SetShown(path ~= nil)
	preview.name:SetText(Kit.EscapeText(Kit.ItemName(itemID)))
	-- The lines, as Tooltip adds them to the item's tooltip.
	local lines = ns.Tooltip.LinesFor(itemID)
	for i, fs in ipairs(preview.lines) do
		local line = lines and lines[i]
		if line then
			fs:SetText(line[1])
			fs:SetTextColor(line[2], line[3], line[4])
		elseif i == 1 then
			fs:SetText(ns.db.tooltips == false and L["Tooltip lines are off."] or "")
			fs:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
		else
			fs:SetText("")
		end
	end
end

-- Builds the strip: label, the item's icon with its mark, its name, the tooltip lines and a
-- button that steps to another item.
local function BuildPreview(frame)
	Kit.Tex(frame, C.row):SetAllPoints()
	local label = Kit.Text(frame, 10, C.gold)
	label:SetPoint("TOPLEFT", 8, -6)
	label:SetText(L["Preview"]:upper())
	preview.icon = frame:CreateTexture(nil, "ARTWORK")
	preview.icon:SetSize(40, 40)
	preview.icon:SetPoint("TOPLEFT", 12, -28)
	preview.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	preview.mark = frame:CreateTexture(nil, "OVERLAY")
	preview.mark:SetSize(18, 18)
	preview.mark:SetPoint("TOPRIGHT", preview.icon, "TOPRIGHT", 3, 3)
	preview.name = Kit.Text(frame, 12, C.text)
	preview.name:SetPoint("TOPLEFT", 64, -22)
	preview.name:SetPoint("TOPRIGHT", -12, -22)
	preview.name:SetWordWrap(false)
	for i = 1, PREVIEW_LINES do
		local fs = Kit.Text(frame, 11, C.text)
		fs:SetPoint("TOPLEFT", 64, -(24 + i * 15))
		fs:SetPoint("TOPRIGHT", -12, -(24 + i * 15))
		fs:SetWordWrap(false)
		preview.lines[i] = fs
	end
	preview.next = Kit.FlatButton(frame, L["Another item"], 110, function()
		preview.at = preview.at + 1
		PaintPreview()
	end)
	preview.next:SetHeight(20)
	preview.next:SetPoint("TOPRIGHT", -6, -4)
	preview.frame = frame
end

-- Display: what BagsNasty shows on its own: tooltip lines, Sell and Trash marks on bag slots,
-- the verdict list at vendors and the minimap button.
local function BuildDisplay(page)
	local function Repaint()
		ns.Overlay.Refresh()
	end
	-- The preview strip follows every change on the page.
	page:Add({ refresh = PaintPreview, place = function(y)
		return y
	end })
	page:Buttons({
		{ L["Open verdict list"], 150, function()
			ns.Verdicts.Show()
		end },
		{ L["Welcome tour"], 120, function()
			ns.Welcome.Show()
		end },
		{ L["Export gear"], 110, function()
			ns.Commands.Gear()
		end },
	})
	page:Section(L["Tooltips"])
	page:Toggle("tooltips", L["Verdicts on item tooltips"], L["Verdict, reason, quest and where to turn it in."])
	page:Toggle("hideQuestieItems", L["Hide Questie's quest lines on item tooltips"],
		L["They repeat BagsNasty's lines. NPC tooltips are untouched."], nil, function()
			return ns.db.tooltips ~= false
		end)
	page:Toggle("recipeTooltips", L["Show Craftable on reagent tooltips"],
		L["What you can make with a herb, cloth or other reagent, on any of your characters. Open each profession window once so BagsNasty knows its recipes."])  -- luacheck: no max line length
	page:Section(L["Bags"])
	page:Toggle("bagIcons", L["Mark Sell and Trash on bag slots"],
		L["A coin or a red X on the bag slot."], Repaint)
	page:Section(L["Verdict list"])
	page:Toggle("openAtVendor", L["Open the verdict list at vendors"],
		L["Right-click a Sell row to sell it."])
	page:Toggle("vendorSellOnly", L["Only when there's something to sell"], nil, nil, function()
		return ns.db.openAtVendor ~= false
	end)
	page:Toggle("sellGreys", L["Sell grey junk when a vendor opens"],
		L["Hold Shift as you open the vendor to skip it. Buyback undoes it."])
	page:Cycler(L["Font size"], L["Also on a right-click of the list's header."], function()
		return ns.Verdicts.FONT_SIZES
	end, function()
		return tonumber(ns.db.listFont) or 0
	end, function(v)
		ns.Verdicts.SetFontSize(v)
	end)
	page:Section(L["Minimap"])
	page:Check(L["Minimap button"], L["Left-click: settings. Right-click: verdict list. Drag to move."],
		function()
			return not ns.db.minimapHide
		end,
		function(v)
			ns.db.minimapHide = not v
			ns.Options.UpdateMinimap()
		end)
	page:Check(L["Swap the minimap button's clicks"], L["Left-click: verdict list. Right-click: settings."],
		function()
			return ns.db.minimapListLeft == true
		end,
		function(v)
			ns.db.minimapListLeft = v and true or false
		end)
end

-- Verdicts: low level quests, auction prices, spec names.
local function BuildVerdicts(page)
	page:Section(L["Verdicts"])
	page:Check(L["Low level quests read Maybe"], L["Grey quests you have not started. Off: they stay Keep."],
		function()
			return (tonumber(ns.db.outleveledThreshold) or 0) > 0
		end,
		function(v)
			local now = tonumber(ns.db.outleveledThreshold) or 0
			if v then
				local last = tonumber(ns.db.outleveledLast) or 0
				ns.db.outleveledThreshold = last > 0 and last or ns.DEFAULTS.outleveledThreshold
			else
				if now > 0 then
					ns.db.outleveledLast = now -- a custom value comes back when it is turned on again
				end
				ns.db.outleveledThreshold = 0
			end
			ns.RequestScan("options")
		end)
	page:Toggle("auction", L["Suggest Sell on auction"],
		L["When Auctionator's recent prices pay clearly more than a vendor."],
		function()
			ns.RequestScan("options")
		end)
	page:Section(L["Spec names"])
	page:Text(L["Forever doesn't tell addons what your spec slots are. Name them here. Enter saves."])
	for slot = 1, 2 do
		page:Edit((L["Spec %d"]):format(slot), nil,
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
			return Kit.ItemName(id, m.name)
		end,
		note = function(m)
			return m.was and L["BagsNasty said %s"]:format(ns.Assess.LABELS[m.was] or m.was) or nil
		end,
		summary = function(n)
			return n == 0
				and L["Nothing marked. Right-click an item in the verdict list, or hover it and type /bn keep."]
				or (n == 1 and L["%d item always kept. Remove it to let BagsNasty judge it again."]
					or L["%d items always kept. Remove one to let BagsNasty judge it again."]):format(n)
		end,
		changed = ns.Options.AfterUnmark,
	})
end

-- Always sell: the items the player said to sell whatever BagsNasty thinks, with what it said.
local function BuildSell(page)
	Settings.sellRows = page:ItemList({ -- for tests
		map = ns.Assess.SellMarks,
		name = function(id, m)
			return Kit.ItemName(id, m.name)
		end,
		note = function(m)
			return m.was and L["BagsNasty said %s"]:format(ns.Assess.LABELS[m.was] or m.was) or nil
		end,
		summary = function(n)
			return n == 0
				and L["Nothing marked. Right-click an item in the verdict list, or hover it and type /bn sell."]
				or (n == 1 and L["%d item always sold. Remove it to let BagsNasty judge it again."]
					or L["%d items always sold. Remove one to let BagsNasty judge it again."]):format(n)
		end,
		changed = ns.Options.AfterUnmark,
	})
end

-- Turn-ins: everything that points at who takes an item: the quest ? on bag slots, the pins on the
-- world map and the waypoint key.
local function BuildTurnins(page)
	page:Section(L["Bags"])
	page:Toggle("zoneIcons", L["Mark quest items on bag slots"],
		L["A green ? when you can hand it in, yellow when the quest isn't done yet, grey when you don't have the quest."],
		function()
			ns.Overlay.Refresh()
			ns.Overlay.SortEllesmere()
		end)
	if ns.Overlay.hooks and ns.Overlay.hooks.ellesmereCategories then
		page:Toggle("questCategory", L["Put them in Quest Items in EllesmereUI Bags"],
			L["Every item with a ? goes there. Items you filed yourself stay put."],
			ns.Overlay.SortEllesmere, function()
				return ns.db.zoneIcons ~= false
			end)
	end
	page:Section(L["World map"])
	page:Toggle("mapPins", L["Mark turn-ins on the world map"],
		L["A ? where an NPC takes something you carry now. Click it for a waypoint. Off while Questie is loaded."],
		function()
			ns.MapPins.Refresh()
		end)
	page:Section(L["Waypoint"])
	page:Row(L["Waypoint key"],
		L["Hover a quest item and press it to mark who takes it. Click to change, right-click to turn off."],
		function(parent)
			return KeyPickerControl(parent, "wayKey", true)
		end)
	page:Text(
		L["Works only while an item tooltip shows, so even W is safe. Uses TomTom if you have it. Alt is the safest modifier for clicks."]) -- luacheck: no max line length
end

-- Help: the tools for when something looks wrong, then every slash command for reference.
local function BuildHelp(page)
	page:Section(L["Tools"])
	page:Buttons({
		{ L["Export as text"], 130, function()
			ns.Commands.Export()
		end },
		{ L["Log"], 80, function()
			ns.Commands.Log()
		end },
	})
	page:Buttons({
		{ L["Completed quests"], 140, function()
			ns.Commands.Quests()
		end },
		{ L["Rescan bags"], 120, function()
			ns.ScanNow("options")
			page:Refresh()
		end },
	})
	page:Text(L["Export: every verdict, then your bags, bank and quests, as text you can copy. Completed quests: every quest you turned in, by zone."]) -- luacheck: no max line length
	page:Section(L["Status"])
	local status = page:Text("", 12, C.text)
	status.refresh = function()
		status.fs:SetText(table.concat(ns.Options.StatusLines(), "\n"))
	end
	page:Section(L["Commands"])
	page:Table({
		{ "/bn", L["This window"] },
		{ "/bn summary", L["Summary of your bags, quest log and verdicts"] },
		{ "/bn list", L["The verdict list"] },
		false,
		{ "/bn way", L["Waypoint for the last item you hovered (for macros)"] },
		{ "/bn keep", L["Always keep the last item you hovered (again to undo)"] },
		{ "/bn sell", L["Always sell the last item you hovered (again to undo)"] },
		false,
		{ "/bn tooltip on|off", L["Verdict lines on item tooltips"] },
		{ "/bn minimap", L["Show or hide the minimap button"] },
		{ "/bn spec 1 resto", L["Name a spec slot"] },
		false,
		{ "/bn export", L["Every verdict, then your bags, bank and quests, as text"] },
		{ "/bn quests", L["Every quest you have completed, by zone"] },
		{ "/bn gear", L["Your gear, equipped first, as text you can copy"] },
		{ "/bn log", L["Swaps, sales and errors"] },
		{ "/bn welcome", L["The welcome tour again"] },
		{ "/bn notes", L["The latest patch notes"] },
		{ "/bn rolls", L["The loot roll popup's settings"] },
		{ "/bn loot", L["The loot key's settings"] },
		{ "/bn help", L["All commands in chat"] },
	})
end


-- Loot rolls: the small popup that lists who picked what on group loot.
local function BuildRolls(page)
	local function Apply()
		ns.Rolls.Apply()
	end
	page:Buttons({
		{ L["Reset spot"], 100, function()
			ns.Rolls.ResetSpot()
		end },
		{ L["Preview"], 90, function()
			ns.Rolls.Preview()
		end },
	})
	page:Section(L["Loot rolls"], L["(click an item to reopen its roll window)"])
	page:Toggle("rollsPass", L["List players who passed"], nil, Apply)
	page:Slider(L["Stays after the roll"], L["Then it fades out. The X closes it right away."], 3, 30, 1, function()
		return tonumber(ns.db.rollsHold) or ns.DEFAULTS.rollsHold
	end, function(v)
		ns.db.rollsHold = math.floor(v + 0.5)
	end, function(v)
		return L["%d s"]:format(v)
	end)
	page:Slider(L["Players listed per item"], L["In a raid the rest read \"+12 more\"."], 5, 40, 1, function()
		return tonumber(ns.db.rollsRows) or ns.DEFAULTS.rollsRows
	end, function(v)
		ns.db.rollsRows = math.floor(v + 0.5)
		Apply()
	end, function(v)
		return ("%d"):format(v)
	end)
	page:Section(L["Size"], L["or unlock and pull its corner"])
	page:Slider(L["Size"], nil, 60, 160, 5, function()
		return tonumber(ns.db.rollsScale) or ns.DEFAULTS.rollsScale
	end, function(v)
		ns.db.rollsScale = math.floor(v + 0.5)
		Apply()
	end, function(v)
		return ("%d%%"):format(v)
	end)
	page:Slider(L["Width"], nil, ns.Rolls.MIN_W, ns.Rolls.MAX_W, 10, function()
		return tonumber(ns.db.rollsWidth) or ns.DEFAULTS.rollsWidth
	end, function(v)
		ns.db.rollsWidth = math.floor(v + 0.5)
		Apply()
	end, function(v)
		return ("%d"):format(v)
	end)
end

-- Autoloot Popup, first section: the key that loots the corpse beside you, and how much the popup shows.
local function LootKeyRows(page, choice)
	local LK = ns.LootKey
	page:Section(L["Loot nearby"], L["(uses the game's Interact Key option)"])
	page:Row(L["Keybind"],
		L["A key, a side mouse button or the wheel. Right-click to turn off. Away from corpses it does what it always did."],
		function(parent)
			return KeyPickerControl(parent, "lootKeyBind", false, LK.Apply, true)
		end)
	choice("lootKeyLook", L["Popup"], ns.LootPopup.LOOKS)
	page:Slider(L["Range"], nil, LK.RANGE_LOW, LK.RANGE_HIGH, 1, LK.Range, function(v)
		ns.db.lootKeyRange = math.floor(v + 0.5)
		LK.Apply()
	end, function(v)
		return L["%d yards"]:format(v)
	end)
	page:Toggle("lootKeyPast", L["Loot with another enemy targeted"],
		L["Out of combat only. After the loot, press again to get your last target back."], function()
			LK.Apply()
		end)
	page:Toggle("lootKeyObjects", L["Quest objects and chests"],
		L["Out of combat only. The same key uses them. Not herbs or ore."], function()
			LK.Apply()
		end)
	page:Slider(L["Size of \"Target last\""], L["The font size of the popup that offers your last target back."],
		ns.LootPopup.HINT_LOW, ns.LootPopup.HINT_HIGH, 1, function()
			return tonumber(ns.db.lootKeyBackSize) or ns.DEFAULTS.lootKeyBackSize
		end, function(v)
			ns.db.lootKeyBackSize = math.floor(v + 0.5)
			LK.PreviewBack()
		end, function(v)
			return ("%d"):format(v)
		end)
	local other = page:Text("")
	other.refresh = function()
		other.fs:SetText(not LK.OtherLoots() and "" or LK.IsOn()
			and L["Another addon already loots corpses out of combat, so this one only works in combat."]
			or L["Off, because another addon already loots corpses with a keybind. Turn it on to use it in combat."])
	end
end

-- Autoloot Popup, last section: what the key does in a fight.
local function LootCombatRows(page)
	local LK = ns.LootKey
	page:Section(L["In combat"],
		L["(off may slow down responsiveness as keybind needs to take over once combat ends)"])
	page:Check(L["Works in combat"],
		L["Takes over the keybind near any corpse, even an empty one, so pick one you don't fight with."],
		LK.InFights, LK.ChooseCombat)
	page:Check(L["Keep the keybind ready in combat"],
		L["Near a corpse the keybind is already taken over, but does nothing until combat ends."], function()
			return LK.Wants("lootKeyWait")
		end, function(on)
			LK.ChooseWants("lootKeyWait", on)
		end, function()
			return not LK.InFights()
		end)
	page:Check(L["Press twice in combat"],
		L["Target the corpse, then loot. Combat lasts a moment after a kill, so a quick loot takes two presses too."],
		function()
			return LK.Wants("lootKeyTwice")
		end, function(on)
			LK.ChooseWants("lootKeyTwice", on)
		end, LK.InFights)
end

-- The strip pinned to the top of the Autoloot Popup page: a made-up corpse's popup and its marker,
-- drawn by the same code as the real ones, so every change shows here at once.
local stage = {}
-- Low, so the settings below it get the room: the marker is shorter and smaller than on a corpse.
local STAGE_H, STAGE_REACH, STAGE_FOOT, STAGE_MARK = 92, 36, 13, 0.6

-- Paints the strip with the settings as they are now.
local function PaintStage()
	if stage.popup then
		ns.LootPopup.Paint(stage.popup, ns.LootKey.SAMPLE, L["Loot"], "", STAGE_REACH, STAGE_MARK, nil, true)
		-- A large font or look is shrunk to fit the strip.
		local high = tonumber((stage.popup:GetHeight())) or 31
		local scale = math.min(1, (STAGE_H - STAGE_FOOT - 5) / (high + STAGE_REACH))
		stage.popup:SetScale(scale)
		stage.popup:ClearAllPoints()
		stage.popup:SetPoint("BOTTOM", 0, STAGE_FOOT / scale + STAGE_REACH)
	end
end

-- Builds the strip.
local function BuildStage(frame)
	Kit.Tex(frame, C.row):SetAllPoints()
	local label = Kit.Text(frame, 10, C.gold)
	label:SetPoint("TOPLEFT", 8, -6)
	label:SetText(L["Preview"]:upper())
	stage.popup = ns.LootPopup.New(frame)
	stage.popup:Show()
	frame:SetScript("OnUpdate", function()
		ns.LootPopup.DrawMark(stage.popup.mark, GetTime())
	end)
end

-- A color swatch: get() -> { r, g, b }. A click opens the game's color window, and each pick there
-- calls set({ r, g, b }).
local function Swatch(parent, get, set)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(30, 22)
	local fill = Kit.Tex(b, { 1, 1, 1, 1 }, "ARTWORK")
	fill:SetPoint("TOPLEFT", 3, -3)
	fill:SetPoint("BOTTOMRIGHT", -3, 3)
	local rim = Kit.Outline(b, C.border)
	b.Refresh = function()
		local c = get()
		fill:SetColorTexture(c[1], c[2], c[3], 1)
	end
	b:SetScript("OnEnter", function()
		rim(C.gold)
	end)
	b:SetScript("OnLeave", function()
		rim(C.border)
	end)
	b:SetScript("OnClick", function()
		local picker = _G.ColorPickerFrame
		if not (picker and picker.SetupColorPickerAndShow) then
			return
		end
		local c = get()
		picker:SetupColorPickerAndShow({ r = c[1], g = c[2], b = c[3], hasOpacity = false,
			swatchFunc = function()
				local red, green, blue = picker:GetColorRGB()
				set({ red, green, blue })
			end,
			cancelFunc = function(before)
				if type(before) == "table" and before.r then
					set({ before.r, before.g, before.b })
				end
			end })
	end)
	return b
end

-- The control of the marker's Colors row: the swatches in use, then None, 1, 2, 3.
-- key(what) -> the saved name of the picked marker's Colors or Color1 to Color3.
local function MarkColors(parent, key, changed)
	local box = CreateFrame("Frame", nil, parent)
	box:SetSize(262, 24)
	box.swatches, box.counts = {}, {}
	local previous
	for n = 3, 0, -1 do
		local b = CreateFrame("Button", nil, box)
		b:SetSize(n == 0 and 56 or 26, 22)
		Kit.Tex(b, C.row):SetAllPoints()
		b.rim = Kit.Outline(b, C.border)
		b.label = Kit.Text(b, 11, C.text)
		b.label:SetPoint("CENTER")
		b.label:SetText(n == 0 and L["None"] or n)
		if previous then
			b:SetPoint("RIGHT", previous, "LEFT", -4, 0)
		else
			b:SetPoint("RIGHT")
		end
		b:SetScript("OnClick", function()
			ns.db[key("Colors")] = n
			changed()
		end)
		box.counts[n], previous = b, b
	end
	for i = 1, 3 do
		box.swatches[i] = Swatch(box, function()
			return ns.db[key("Color" .. i)] or { 1, 1, 1 }
		end, function(c)
			ns.db[key("Color" .. i)] = c
			changed()
		end)
	end
	box.Refresh = function()
		local used = ns.db[key("Colors")] or 0 -- no marker, no colors
		for n, b in pairs(box.counts) do
			b.rim(n == used and C.gold or C.border)
			b.label:SetTextColor(unpack(n == used and C.gold or C.text))
		end
		for i, b in ipairs(box.swatches) do
			b:SetShown(i <= used)
			b:ClearAllPoints()
			b:SetPoint("RIGHT", box.counts[0], "LEFT", -10 - (used - i) * 34, 0)
			b.Refresh()
		end
	end
	return box
end

-- The control of the plaque's Colors row: a word and its swatch, side by side.
-- defs = { { saved name, word, shown() } }.
local function PlaqueColors(parent, defs, changed)
	local box = CreateFrame("Frame", nil, parent)
	box.swatches = {}
	local words = {}
	for i, def in ipairs(defs) do
		words[i] = Kit.Text(box, 11, C.dim)
		words[i]:SetText(def[2])
		box.swatches[i] = Swatch(box, function()
			return ns.db[def[1]]
		end, function(c)
			ns.db[def[1]] = c
			changed()
		end)
		words[i]:SetPoint("RIGHT", box.swatches[i], "LEFT", -6, 0)
	end
	box.Refresh = function()
		local x = 0
		for i = #defs, 1, -1 do
			local on = not defs[i][3] or defs[i][3]()
			box.swatches[i]:SetShown(on)
			words[i]:SetShown(on)
			box.swatches[i].Refresh()
			if on then
				box.swatches[i]:ClearAllPoints()
				box.swatches[i]:SetPoint("RIGHT", -x, 0)
				x = x + 30 + 6 + math.ceil(tonumber((words[i]:GetStringWidth())) or 60) + 16
			end
		end
		box:SetSize(math.max(1, x - 16), 24)
	end
	return box
end

-- Leaves an item out of the page while shown() is false.
local function OnlyWhen(item, shown)
	local place = item.place
	item.place = function(y, width)
		local on = shown() and true or false
		item.frame:SetShown(on)
		return on and place(y, width) or y
	end
	return item
end

-- Tiles, one for each marker, each showing itself. pick(key) is called on a click.
local TILE_H, TILE_GAP, TILES_WIDE = 66, 4, 8
local function MarkTiles(page, enabled, pick)
	local row = CreateFrame("Frame", nil, page.content)
	local lines = math.ceil(#ns.LootPopup.MARKS / TILES_WIDE)
	row:SetHeight(lines * (TILE_H + TILE_GAP) - TILE_GAP)
	local tiles = {}
	for i, def in ipairs(ns.LootPopup.MARKS) do
		local tile = CreateFrame("Button", nil, row)
		Kit.Tex(tile, C.row):SetAllPoints()
		tile.rim = Kit.Outline(tile, C.border)
		tile.label = Kit.Text(tile, 10, C.text)
		tile.label:SetWordWrap(true) -- two words may take two lines
		tile.label:SetSpacing(0)
		tile.label:SetPoint("BOTTOMLEFT", 1, 3)
		tile.label:SetPoint("BOTTOMRIGHT", -1, 3)
		tile.label:SetHeight(24)
		tile.label:SetJustifyV("MIDDLE")
		tile.label:SetJustifyH("CENTER")
		tile.label:SetText(def[2])
		tile.mark = ns.LootPopup.NewMark(tile)
		tile.mark:SetPoint("BOTTOM", 0, 30)
		tile:SetScript("OnClick", function()
			if enabled() then
				pick(def[1])
			end
		end)
		tiles[i] = tile
	end
	row:SetScript("OnUpdate", function()
		for _, tile in ipairs(tiles) do
			ns.LootPopup.DrawMark(tile.mark, GetTime())
		end
	end)
	local item = page:Add({ frame = row, tiles = tiles, place = function(y, width)
		local w = math.floor((width - 20 - TILE_GAP * (TILES_WIDE - 1)) / TILES_WIDE)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 10, -(y + 4))
		row:SetPoint("TOPRIGHT", -10, -(y + 4))
		for i, tile in ipairs(tiles) do
			tile:ClearAllPoints()
			tile:SetPoint("TOPLEFT", (i - 1) % TILES_WIDE * (w + TILE_GAP),
				-math.floor((i - 1) / TILES_WIDE) * (TILE_H + TILE_GAP))
			tile:SetSize(w, TILE_H)
		end
		return y + lines * (TILE_H + TILE_GAP) + 8
	end, refresh = function()
		row:SetAlpha(enabled() and 1 or 0.35)
		local style = ns.LootFun.Style()
		for i, def in ipairs(ns.LootPopup.MARKS) do
			local on = style == def[1]
			tiles[i].rim(on and C.gold or C.border)
			tiles[i].label:SetTextColor(unpack(on and C.gold or C.text))
			ns.LootPopup.SetMark(tiles[i].mark, def[1], 0.29, 5, 30)
		end
	end })
	-- What the row is set to, for "Reset page".
	page.probes[#page.probes + 1] = function()
		return ns.db.lootKeyMark .. ns.db.lootKeySeasonPick
	end
	-- ...and what each marker is set to, also those whose settings are not on the page now.
	local all = { { "kill" } }
	for _, def in ipairs(ns.LootPopup.MARKS) do
		all[#all + 1] = def
	end
	for _, def in ipairs(all) do
		for _, what in ipairs({ "Colors", "Color1", "Color2", "Color3", "Opacity", "Drop" }) do
			page.probes[#page.probes + 1] = function()
				return ns.db["lootKey_" .. def[1] .. "_" .. what]
			end
		end
	end
	page:Index(L["Marker"], nil, item)
	return item
end

-- The team colors a marker wears now: a key of LootPopup.TEAMS, "own" for its first colors, or "custom".
-- key(what) -> the saved name of its Colors or Color1 to Color3.
local function TeamOf(key)
	local count = ns.db[key("Colors")]
	local function Wears(colors)
		for i, c in ipairs(colors) do
			local mine = ns.db[key("Color" .. i)]
			for k = 1, 3 do
				if type(mine) ~= "table" or math.abs(mine[k] - c[k]) > 0.004 then
					return false
				end
			end
		end
		return count == #colors
	end
	for _, team in ipairs(ns.LootPopup.TEAMS) do
		if Wears(team[3]) then
			return team[1]
		end
	end
	local first = {}
	for i = 1, ns.DEFAULTS[key("Colors")] or 0 do
		first[i] = ns.DEFAULTS[key("Color" .. i)]
	end
	return Wears(first) and "own" or "custom"
end

-- What the Team colors row offers. "Custom" only while the player's own mix is on.
local function TeamList(key)
	local list = { { "own", L["Off"] } }
	if TeamOf(key) == "custom" then
		list[2] = { "custom", L["Your own colors"] }
	end
	for _, team in ipairs(ns.LootPopup.TEAMS) do
		list[#list + 1] = { team[1], team[2] }
	end
	return list
end

-- Puts a team's colors on a marker, or with "own" the colors it came with.
local function SetTeam(key, pick)
	local db, first = ns.db, ns.DEFAULTS
	for _, team in ipairs(ns.LootPopup.TEAMS) do
		if team[1] == pick then
			db[key("Colors")] = #team[3]
			for i, c in ipairs(team[3]) do
				db[key("Color" .. i)] = { c[1], c[2], c[3] }
			end
		end
	end
	if pick == "own" then
		db[key("Colors")] = first[key("Colors")]
		for i = 1, 3 do
			db[key("Color" .. i)] = first[key("Color" .. i)]
		end
	end
end

-- Autoloot Popup: the loot key, the marker on the corpse, the plaque above it, its place, and combat.
local function BuildLoot(page)
	local LK, LP = ns.LootKey, ns.LootPopup
	-- A setting changed: the strip, the tiles and a popup on screen follow.
	local function Look()
		LK.Apply()
		page:Refresh()
	end
	local function Whole(v)
		return ("%d"):format(v)
	end
	local function Percent(v)
		return ("%d%%"):format(v)
	end
	-- A slider for a whole number saved under key.
	local function Slider(key, label, note, low, high, step, format, enabled)
		return page:Slider(label, note, low, high, step, function()
			return tonumber(ns.db[key]) or ns.DEFAULTS[key]
		end, function(v)
			ns.db[key] = math.floor(v + 0.5)
			LK.Apply()
			PaintStage()
		end, format, enabled)
	end
	-- A < > choice from list, saved under key.
	local function Choice(key, label, list)
		return page:Cycler(label, nil, function()
			return list
		end, function()
			return ns.db[key]
		end, function(v)
			ns.db[key] = v
			if key == "lootKeyLook" then
				ns.db.lootKeyLookChosen = true -- the player's own popup stays, see LootKey.lua
			end
			Look()
		end)
	end
	local function Pinned()
		return ns.db.lootKeyPin == true
	end
	local function Marked()
		return ns.db.lootKeyMark ~= "none"
	end
	-- The saved name of one of the shown marker's own settings.
	local function Mine(what)
		return "lootKey_" .. ns.LootFun.Style() .. "_" .. what
	end
	page:Add({ refresh = PaintStage, place = function(y)
		return y
	end })
	LootKeyRows(page, Choice)

	page:Section(L["Marker"], L["on the corpse"])
	MarkTiles(page, Pinned, function(key)
		ns.LootFun.Pick(key)
		Look()
	end)
	OnlyWhen(page:Row(L["Colors"], L["Without color it is white."], function(parent)
		return MarkColors(parent, Mine, Look)
	end, Pinned), Marked)
	-- Shown as the height above the ground, saved as the way down from the nameplate.
	OnlyWhen(page:Slider(L["Adjust marker height"], L["0 is on the ground. Each marker has its own height."],
		LK.GROUND - LK.DROP_HIGH, LK.GROUND - LK.DROP_LOW, 5, function()
			return LK.GROUND - (tonumber(ns.db[Mine("Drop")]) or LK.GROUND)
		end, function(v)
			ns.db[Mine("Drop")] = LK.GROUND - math.floor(v + 0.5)
			LK.Apply()
			PaintStage()
		end, Whole, Pinned), Marked)
	OnlyWhen(page:Cycler(L["Team colors"], nil, function()
		return TeamList(Mine)
	end, function()
		return TeamOf(Mine)
	end, function(team)
		SetTeam(Mine, team)
		Look()
	end), Marked)
	OnlyWhen(page:Slider(L["Opacity"], nil, 10, 100, 5, function()
		return ns.db[Mine("Opacity")] or 100
	end, function(v)
		ns.db[Mine("Opacity")] = math.floor(v + 0.5)
		LK.Apply()
		PaintStage()
	end, Percent, Pinned), Marked)
	OnlyWhen(Slider("lootKeyMarkSize", L["Size"], nil, 50, 200, 5, Percent, Pinned), Marked)
	OnlyWhen(Slider("lootKeyMarkCount", L["How many"], nil, 1, LP.MAX_LIGHTS, 1, Whole, Pinned), function()
		return LP.Counts(ns.LootFun.Style())
	end)

	page:Section(L["Extras"])
	page:Check(L["Seasonal markers"],
		L["Hallow's End, Winter Veil, Easter, July 4th and more, all of that day. Your own pick wins."],
		function()
			return ns.db.lootKeySeason
		end, function(on)
			ns.LootFun.ChooseSeason(on)
			Look()
		end)
	page:Toggle("lootKeyNoIcon", L["Hide the game's loot icon"], L["The bag that floats over the corpse."], Look)
	page:Check(L["Hide Questie's nameplate icons"],
		L["The small bags and swords over quest creatures. Questie's target frame icon stays."],
		ns.LootFun.NoQuestie, function(on)
			ns.db.lootKeyQuestie = on and "hide" or "show"
			Look()
		end, ns.LootFun.HasQuestie)
	page:Toggle("lootKeyQuest", L["Quest mark"],
		L["A gold ! over corpses that can drop an item your quests still need. Needs Questie."], Look, function()
			return ns.QuestData.Provider() ~= nil
		end)
	page:Toggle("lootKeyCrown", L["Crown"], L["Over rares and bosses, and over elites outside dungeons."], Look)
	page:Toggle("lootKeyRarity", L["Rarity colors"],
		L["A blue, purple or orange burst as you loot. The marker keeps that color while the item is still there."], Look)
	page:Toggle("lootKeyStreak", L["Kill streak"],
		L["Gold flames after 5 kills, orange after 10, blue after 20. Dying puts them out."], Look)

	local function KillSparkle()
		return ns.db.lootKeyKill
	end
	page:Toggle("lootKeyKill", L["Sparkle on a kill"],
		L["One short burst the moment something dies. Needs enemy nameplates."], Look)
	OnlyWhen(page:Row(L["Kill sparkle colors"], nil, function(parent)
		return MarkColors(parent, function(what)
			return "lootKey_kill_" .. what
		end, Look)
	end), KillSparkle)
	OnlyWhen(Slider("lootKey_kill_Opacity", L["Kill sparkle opacity"], nil, 10, 100, 5, Percent), KillSparkle)

	page:Section(L["Sounds"])
	page:Cycler(L["Sound"], nil, function()
		return { { "off", L["Off"] }, { "chime", L["Chime"] }, { "coin", L["Coin clink"] },
			{ "bling", L["Retro bling"] } }
	end, function()
		return ns.db.lootKeySound
	end, function(v)
		ns.db.lootKeySound = v
		ns.LootFun.Ring()
		page:Refresh()
	end)
	local function Sounding()
		return ns.db.lootKeySound ~= "off"
	end
	OnlyWhen(page:Toggle("lootKeySoundCorpse", L["When a corpse is ready"]), Sounding)
	OnlyWhen(page:Toggle("lootKeySoundRare", L["Louder for rare drops, rares and elites"]), Sounding)

	page:Section(L["Plaque"], L["above the corpse"], function()
		return ns.db.lootKeyLook ~= "none"
	end)
	OnlyWhen(Choice("lootKeyFont", L["Font"], LP.FONTS), LP.Worded)
	OnlyWhen(Slider("lootKeyFontSize", L["Font size"], nil, 12, 36, 1, Whole), LP.Worded)
	local function Backed()
		return ns.db.lootKeyLook == "plaque" or ns.db.lootKeyLook == "ribbon"
	end
	OnlyWhen(page:Row(L["Colors"], nil, function(parent)
		return PlaqueColors(parent, { { "lootKeyNameColor", L["Name"], function()
			return ns.db.lootKeyLook ~= "key" and LP.Worded()
		end }, { "lootKeyCapColor", L["Keybind"], function()
			return ns.db.lootKeyLook ~= "none"
		end }, { "lootKeyBackColor", L["Background"], Backed } }, Look)
	end), function()
		return ns.db.lootKeyLook ~= "none"
	end)
	for _, key in ipairs({ "lootKeyNameColor", "lootKeyCapColor", "lootKeyBackColor" }) do
		page.probes[#page.probes + 1] = function() -- for "Reset page"
			return ns.db[key]
		end
	end
	OnlyWhen(Slider("lootKeyBack", L["Background opacity"], nil, 0, 100, 5, Percent), Backed)
	OnlyWhen(page:Toggle("lootKeyStripes", L["Stripes in the marker's colors"], nil, Look), Backed)
	OnlyWhen(page:Toggle("lootKeySlots", L["Say when bags are nearly full"],
		L["Out of combat, at 4 free slots or less."], Look), LP.Worded)

	page:Section(L["Position"], L["(drag it with Unlock, at the bottom of this window)"])
	page:Toggle("lootKeyPin", L["Pin it to the corpse"],
		L["Off, or when the game shows no nameplate there: it uses the spot you drag it to with Unlock."], Look)
	OnlyWhen(Slider("lootKeyHeight", L["Height above the corpse"], nil, 10, 120, 2, Whole, Pinned), function()
		return ns.db.lootKeyLook ~= "none"
	end)
	page:Buttons({
		{ L["Reset spot"], 100, function()
			LK.ResetSpot()
		end },
		{ L["Preview"], 90, function()
			LK.Preview()
		end },
	})
	LootCombatRows(page)
end

-- The BagsNasty pages, top to bottom.
local PAGES = {
	{ group = "BagsNasty" },
	{ key = "display", label = L["Display"], subtitle = L["Tooltips, bag marks, the verdict list and the minimap button."],
		build = BuildDisplay, pinned = { height = PREVIEW_H, build = BuildPreview }, aliases = { "overview" } },
	{ key = "turnins", label = L["Turn-ins"], subtitle = L["Who takes an item, and how to get there."],
		build = BuildTurnins, aliases = { "waypoint" } },
	{ key = "verdicts", label = L["Verdicts"], subtitle = L["How items are judged."], build = BuildVerdicts },
	{ key = "keep", label = L["Always keep"], subtitle = L["Items BagsNasty never tells you to dump."],
		build = BuildKeep },
	{ key = "sell", label = L["Always sell"], subtitle = L["Items BagsNasty always tells you to sell."],
		build = BuildSell },
	{ key = "rolls", label = L["Loot rolls"], subtitle = L["Who picked Need, Greed or Pass, and what they rolled."],
		build = BuildRolls, power = { plain = true, get = function()
			return ns.db.rolls ~= false
		end, set = function(on)
			ns.db.rolls = on
			ns.Rolls.Apply()
		end } },
	{ key = "lootkey", label = L["Autoloot Popup"], subtitle = L["Loot the corpse beside you with one keybind."],
		build = BuildLoot, pinned = { height = STAGE_H, build = BuildStage }, aliases = { "lootpopup" },
		power = { plain = true, get = function()
			return ns.LootKey.IsOn()
		end, set = function(on)
			ns.LootKey.Choose(on)
		end } },
	{ key = "help", label = L["Help"], subtitle = L["Tools, and every command."], build = BuildHelp },
}

-- ----------------------------------------------------------------- the window

local win -- the kit window, made on first use

-- Settings changed under the addon ("Reset page" or its undo): everything that draws from them
-- follows, as if each had been set by hand.
function Settings.Apply()
	ns.Options.UpdateMinimap()
	ns.Overlay.Refresh()
	ns.Overlay.SortEllesmere()
	ns.MapPins.Refresh()
	ns.Rolls.Apply()
	ns.LootKey.Apply()
	ns.RequestScan("options")
end

-- The window with BagsNasty's pages.
local function Window()
	if win then
		return win
	end
	local defs = {}
	for _, def in ipairs(PAGES) do
		defs[#defs + 1] = def
	end
	win = Kit.NewSettings({
		name = "BagsNastySettings",
		db = function()
			return ns.db
		end,
		header = { texture = ns.MEDIA .. "banner", width = BANNER_W, height = BANNER_H, texWidth = 1024,
			texHeight = 256 },
		pages = defs,
		onError = ns.Fault,
		defaults = ns.DEFAULTS,
		onReset = Settings.Apply,
		version = Kit.Version("BagsNasty"),
		suite = "BagsNasty",
		footer = { { L["Unlock"], 80, function()
			Settings.SetUnlocked(not Settings.IsUnlocked())
		end } },
	})
	Settings.pages = win.pages -- for tests
	return win
end

-- What can be dragged: the popups that come and go by themselves. The marker on a corpse is not one of them.
local function Movable()
	return { ns.LootKey, ns.Rolls }
end

-- True while they are unlocked.
function Settings.IsUnlocked()
	for _, piece in ipairs(Movable()) do
		if piece.IsUnlocked() then
			return true
		end
	end
	return false
end

-- The footer's button reads Lock while they are unlocked.
local function PaintLock()
	local b = win and win.frame and win.frame.footerButtons and win.frame.footerButtons[1]
	if b then
		b.label:SetText(Settings.IsUnlocked() and L["Lock"] or L["Unlock"])
	end
end

-- Unlock shows them all with made-up contents, to drag anywhere; lock puts them away. Not in a fight, which
-- also locks them.
function Settings.SetUnlocked(on)
	on = on and not ns.InCombat()
	for _, piece in ipairs(Movable()) do
		piece.SetUnlocked(on)
	end
	Settings.Refresh()
end

-- A right-click on an unlocked popup locks them all, also with the window closed. For OnMouseUp.
function Settings.LockOnRight(_, button)
	if button == "RightButton" and Settings.IsUnlocked() then
		Settings.SetUnlocked(false)
	end
end

-- Opens the window on page key (or the last page shown).
function Settings.Open(key)
	local w = Window()
	w:Open(key or ns.db.settingsPage or "display")
	Settings.frame = w.frame -- for tests
	PaintLock()
end

-- Opens or closes the window.
function Settings.Toggle()
	if Settings.IsShown() then
		win:Close()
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
	if win then
		win:Refresh()
		PaintLock()
	end
end

-- The kit window, for tests.
function Settings.Window()
	return Window()
end
