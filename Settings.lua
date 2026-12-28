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
local function KeyPickerControl(parent, key, alone, changed)
	local WP = ns.Waypoint
	local b = Kit.FlatButton(parent, "", 170, nil)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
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
		local click = capturing and WP.ClickCombo(button)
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
	local function On()
		return ns.db.rolls ~= false
	end
	local row
	row = page:Buttons({
		{ L["Unlock"], 100, function()
			ns.Rolls.SetUnlocked(not ns.Rolls.IsUnlocked())
			Settings.Refresh()
		end },
		{ L["Reset spot"], 100, function()
			ns.Rolls.ResetSpot()
		end },
		{ L["Preview"], 90, function()
			ns.Rolls.Preview()
		end },
	})
	-- The first button reads Lock while the popup is unlocked.
	local lock = row and row.buttons and row.buttons[1]
	if lock and lock.label then
		page:Add({ refresh = function()
			lock.label:SetText(ns.Rolls.IsUnlocked() and L["Lock"] or L["Unlock"])
		end, place = function(y)
			return y
		end })
	end
	page:Section(L["Loot rolls"])
	page:Toggle("rolls", L["Show who picks what on group loot"],
		L["Need, Greed, Pass, who hasn't picked yet, and the rolls at the end. Click an item to reopen its roll window."],
		Apply)
	page:Toggle("rollsPass", L["List players who passed"], nil, Apply, On)
	page:Slider(L["Stays after the roll"], L["Then it fades out. The X closes it right away."], 3, 30, 1, function()
		return tonumber(ns.db.rollsHold) or ns.DEFAULTS.rollsHold
	end, function(v)
		ns.db.rollsHold = math.floor(v + 0.5)
	end, function(v)
		return L["%d s"]:format(v)
	end, On)
	page:Slider(L["Players listed per item"], L["In a raid the rest read \"+12 more\"."], 5, 40, 1, function()
		return tonumber(ns.db.rollsRows) or ns.DEFAULTS.rollsRows
	end, function(v)
		ns.db.rollsRows = math.floor(v + 0.5)
		Apply()
	end, function(v)
		return ("%d"):format(v)
	end, On)
	page:Section(L["Size"], L["or unlock and pull its corner"])
	page:Slider(L["Size"], nil, 60, 160, 5, function()
		return tonumber(ns.db.rollsScale) or ns.DEFAULTS.rollsScale
	end, function(v)
		ns.db.rollsScale = math.floor(v + 0.5)
		Apply()
	end, function(v)
		return ("%d%%"):format(v)
	end, On)
	page:Slider(L["Width"], nil, ns.Rolls.MIN_W, ns.Rolls.MAX_W, 10, function()
		return tonumber(ns.db.rollsWidth) or ns.DEFAULTS.rollsWidth
	end, function(v)
		ns.db.rollsWidth = math.floor(v + 0.5)
		Apply()
	end, function(v)
		return ("%d"):format(v)
	end, On)
end

-- Autoloot Popup, first half: the key that loots the corpse beside you, and what it does in a fight.
local function LootKeyRows(page)
	local LK = ns.LootKey
	local function Apply()
		LK.Apply()
	end
	local function On()
		return LK.IsOn()
	end
	page:Section(L["Loot key"])
	page:Check(L["Loot nearby corpses with a keybind"],
		L["Turns on the game's Interact Key option. Away from corpses your keybind does what it always did."], On, LK.Choose)
	page:Row(L["Keybind"], L["Click to change, right-click to turn off."], function(parent)
		return KeyPickerControl(parent, "lootKeyBind", false, Apply)
	end, On)
	page:Toggle("lootKeyWalk", L["Walk to the corpse"], nil, Apply, On)
	local other = page:Text("")
	other.refresh = function()
		other.fs:SetText(not LK.OtherLoots() and "" or On()
			and L["Another addon already loots corpses out of combat, so this one only works in combat."]
			or L["Off, because another addon already loots corpses with a keybind. Turn it on to use it in combat."])
	end
	page:Section(L["In combat"])
	page:Check(L["Works in combat"],
		L["Takes over the keybind near any corpse, even an empty one, so pick one you don't fight with."],
		LK.InFights, LK.ChooseCombat, On)
	local ability = page:Text("")
	ability.refresh = function()
		ability.fs:SetText(On() and LK.KeptForAbility()
			and L["Off, because this keybind has an ability on it. Turn it on to use it in combat too."] or "")
	end
	local function Fight()
		return On() and LK.InFights()
	end
	page:Toggle("lootKeyWalkCombat", L["Walk to the corpse in combat"], nil, Apply, function()
		return Fight() and ns.db.lootKeyWalk == true
	end)
	page:Toggle("lootKeyTwice", L["Living enemy targeted: press twice"],
		L["The first press targets the corpse, the second loots it. You lose your target."], Apply, On)
end

-- The strip pinned to the top of the Autoloot Popup page: a made-up corpse's popup and its marker,
-- drawn by the same code as the real ones, so every change shows here at once.
local stage = {}
-- Low, so the settings below it get the room: the marker is shorter and smaller than on a corpse.
local STAGE_H, STAGE_REACH, STAGE_FOOT, STAGE_MARK = 92, 36, 13, 0.6

-- Paints the strip with the settings as they are now.
local function PaintStage()
	if stage.popup then
		ns.LootPopup.Paint(stage.popup, ns.LootKey.SAMPLE, L["Loot"], "", STAGE_REACH, STAGE_MARK)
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

-- A row of tiles, one for each marker, each showing itself. pick(key) is called on a click.
local TILE_H, TILE_GAP = 84, 5
local function MarkTiles(page, enabled, pick)
	local row = CreateFrame("Frame", nil, page.content)
	row:SetHeight(TILE_H)
	local tiles = {}
	for i, def in ipairs(ns.LootPopup.MARKS) do
		local tile = CreateFrame("Button", nil, row)
		Kit.Tex(tile, C.row):SetAllPoints()
		tile.rim = Kit.Outline(tile, C.border)
		tile.label = Kit.Text(tile, 11, C.text)
		tile.label:SetPoint("BOTTOMLEFT", 2, 7)
		tile.label:SetPoint("BOTTOMRIGHT", -2, 7)
		tile.label:SetJustifyH("CENTER")
		tile.label:SetText(def[2])
		tile.mark = ns.LootPopup.NewMark(tile)
		tile.mark:SetPoint("BOTTOM", 0, 32)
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
		local w = math.floor((width - 20 - TILE_GAP * (#tiles - 1)) / #tiles)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 10, -(y + 4))
		row:SetPoint("TOPRIGHT", -10, -(y + 4))
		for i, tile in ipairs(tiles) do
			tile:ClearAllPoints()
			tile:SetPoint("TOPLEFT", (i - 1) * (w + TILE_GAP), 0)
			tile:SetSize(w, TILE_H)
		end
		return y + TILE_H + 12
	end, refresh = function()
		row:SetAlpha(enabled() and 1 or 0.35)
		for i, def in ipairs(ns.LootPopup.MARKS) do
			local on = ns.db.lootKeyMark == def[1]
			tiles[i].rim(on and C.gold or C.border)
			tiles[i].label:SetTextColor(unpack(on and C.gold or C.text))
			ns.LootPopup.SetMark(tiles[i].mark, def[1], 0.42, 5, 46)
		end
	end })
	-- What the row is set to, for "Reset page".
	page.probes[#page.probes + 1] = function()
		return ns.db.lootKeyMark
	end
	page:Index(L["Marker"], nil, item)
	return item
end

-- Autoloot Popup: the loot key, then the marker on the corpse and the plaque above it.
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
		page:Slider(label, note, low, high, step, function()
			return tonumber(ns.db[key]) or ns.DEFAULTS[key]
		end, function(v)
			ns.db[key] = math.floor(v + 0.5)
			LK.Apply()
			PaintStage()
		end, format, enabled)
	end
	-- A color saved under key. The color window calls this while the player drags.
	local function Color(key, label, enabled)
		page:Color(label, nil, function()
			return ns.db[key]
		end, function(c)
			ns.db[key] = c
			Look()
		end, enabled)
	end
	-- A < > choice from list, saved under key.
	local function Choice(key, label, list)
		page:Cycler(label, nil, function()
			return list
		end, function()
			return ns.db[key]
		end, function(v)
			ns.db[key] = v
			Look()
		end)
	end
	local function Pinned()
		return ns.db.lootKeyPin == true
	end
	local function Marked()
		return Pinned() and ns.db.lootKeyMark ~= "none"
	end
	-- These markers have small lights to count and color.
	local function Lights()
		local m = ns.db.lootKeyMark
		return Pinned() and (m == "beam" or m == "sparkles" or m == "fireflies")
	end
	page:Add({ refresh = PaintStage, place = function(y)
		return y
	end })
	LootKeyRows(page)

	page:Section(L["Marker"], L["on the corpse"])
	MarkTiles(page, Pinned, function(key)
		ns.db.lootKeyMark = key
		Look()
	end)
	Color("lootKeyMarkColor", L["Marker color"], Marked)
	Color("lootKeySparkColor", L["Color of the small lights"], Lights)
	Slider("lootKeyMarkOpacity", L["Marker opacity"], nil, 10, 100, 5, Percent, Marked)
	Slider("lootKeyMarkSize", L["Marker size"], nil, 50, 200, 5, Percent, Marked)
	Slider("lootKeyMarkCount", L["Small lights"], nil, 1, LP.MAX_LIGHTS, 1, Whole, Lights)
	Slider("lootKeyDrop", L["Reach down to the body"], L["Raise it if the marker floats over the corpse."],
		0, 250, 5, Whole, Marked)

	page:Section(L["Plaque"], L["above the corpse"])
	Choice("lootKeyLook", L["Look"], LP.LOOKS)
	Choice("lootKeyFont", L["Font"], LP.FONTS)
	Slider("lootKeyFontSize", L["Font size"], nil, 12, 36, 1, Whole)
	Color("lootKeyNameColor", L["Name color"], function()
		return ns.db.lootKeyLook ~= "key"
	end)
	Color("lootKeyCapColor", L["Keybind color"])
	local function Backed()
		return ns.db.lootKeyLook == "plaque" or ns.db.lootKeyLook == "ribbon"
	end
	Color("lootKeyBackColor", L["Background color"], Backed)
	Slider("lootKeyBack", L["Background opacity"], nil, 0, 100, 5, Percent, Backed)
	page:Toggle("lootKeySlots", L["Say when bags are nearly full"], L["Out of combat, at 4 free slots or less."], Look)

	page:Section(L["Position"])
	page:Toggle("lootKeyPin", L["Pin it to the corpse"],
		L["Off, or when the game shows no nameplate there: it uses the spot you drag it to with Unlock."], Look)
	Slider("lootKeyHeight", L["Height above the corpse"], nil, 10, 120, 2, Whole, Pinned)
	local row
	row = page:Buttons({
		{ L["Unlock"], 100, function()
			LK.SetUnlocked(not LK.IsUnlocked())
			Settings.Refresh()
		end },
		{ L["Reset spot"], 100, function()
			LK.ResetSpot()
		end },
		{ L["Preview"], 90, function()
			LK.Preview()
		end },
	})
	-- The first button reads Lock while the popup is unlocked.
	local lock = row and row.buttons and row.buttons[1]
	if lock and lock.label then
		page:Add({ refresh = function()
			lock.label:SetText(LK.IsUnlocked() and L["Lock"] or L["Unlock"])
		end, place = function(y)
			return y
		end })
	end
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
		build = BuildRolls },
	{ key = "lootkey", label = L["Autoloot Popup"], subtitle = L["Loot the corpse beside you with one keybind."],
		build = BuildLoot, pinned = { height = STAGE_H, build = BuildStage }, aliases = { "lootpopup" } },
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
	})
	Settings.pages = win.pages -- for tests
	return win
end

-- Opens the window on page key (or the last page shown).
function Settings.Open(key)
	local w = Window()
	w:Open(key or ns.db.settingsPage or "display")
	Settings.frame = w.frame -- for tests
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
	end
end

-- The kit window, for tests.
function Settings.Window()
	return Window()
end
