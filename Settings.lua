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


-- ----------------------------------------------------------------- page content


-- The preview pinned to the top of the Display page: a few slots of your bags with their marks, and the
-- tooltip lines of the one you click. It is drawn by the same code as the real marks and
-- tooltips, so every switch on the page shows here at once.
local preview = { lines = {}, slots = {} }
Settings.preview = preview -- for tests
local PREVIEW_H, PREVIEW_LINES = 104, 4
local SLOTS, SLOT_COLUMNS, SLOT, SLOT_GAP = 6, 3, 40, 4

-- The items the slots show: one of each mark first, so they differ, then more marked ones, then the rest.
local function PreviewItems()
	local a = ns.snapshot and ns.snapshot.assessment
	local first, marked, plain, seen, had = {}, {}, {}, {}, {}
	for _, e in ipairs(a and a.entries or {}) do
		local id = e.location ~= "bank" and e.group and e.group.itemID
		if id and not had[id] then
			had[id] = true
			local result = e.result
			local mark = (result.action == "VENDOR" or result.action == "DISCARD") and result.action
				or ns.Overlay.QuestState(result)
			local list = not mark and plain or seen[mark] and marked or first
			list[#list + 1] = id
			seen[mark or 0] = true
		end
	end
	for _, list in ipairs({ marked, plain }) do
		for _, id in ipairs(list) do
			first[#first + 1] = id
		end
	end
	return first
end

-- Makes the tooltip as tall as its name and count lines.
local function FitTip(count)
	preview.tip:SetHeight(28 + 15 * count)
end

-- Draws slot s for itemID, or empty: the icon, and the mark as Overlay paints it on a bag slot.
local function PaintSlot(s, itemID)
	s.itemID = itemID
	s:SetEnabled(itemID ~= nil)
	s.icon:SetShown(itemID ~= nil)
	local path, state
	if itemID then
		s.icon:SetTexture(ns.Compat.ItemIcon(itemID))
		path, state = ns.Overlay.TextureFor(itemID)
	end
	if path then
		ns.Overlay.Draw(s.mark, path, state, 15, s.icon, 1, 1)
	end
	s.mark:SetShown(path ~= nil)
	s.ring:SetShown(itemID ~= nil and itemID == preview.itemID)
end

-- Fills the slots and the tooltip of the one that is picked.
local function PaintPreview()
	if not preview.frame then
		return
	end
	local items = PreviewItems()
	local there = false
	for i = 1, SLOTS do
		there = there or items[i] ~= nil and items[i] == preview.itemID
	end
	if not there then
		preview.itemID = items[1]
	end
	for i, s in ipairs(preview.slots) do
		PaintSlot(s, items[i])
	end
	local itemID = preview.itemID
	if not itemID then
		preview.name:SetText(L["Nothing in your bags has a verdict yet."])
		for _, fs in ipairs(preview.lines) do
			fs:SetText("")
		end
		FitTip(0)
		return
	end
	preview.name:SetText(Kit.EscapeText(Kit.ItemName(itemID)))
	-- The lines, as Tooltip adds them to the item's tooltip.
	local lines = ns.Tooltip.LinesFor(itemID)
	FitTip(math.max(1, math.min(PREVIEW_LINES, lines and #lines or 0)))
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

-- A dark box inside a thin border: a bag slot or the tooltip.
local function PreviewBox(kind, frame)
	local box = CreateFrame(kind, nil, frame)
	local fill = Kit.Tex(box, C.box)
	fill:SetPoint("TOPLEFT", 2, -2)
	fill:SetPoint("BOTTOMRIGHT", -2, 2)
	Kit.Outline(box, C.border)
	return box
end

-- One bag slot of the preview. A click picks its item.
local function BuildSlot(frame, i)
	local s = PreviewBox("Button", frame)
	s:SetSize(SLOT, SLOT)
	local column, row = (i - 1) % SLOT_COLUMNS, math.floor((i - 1) / SLOT_COLUMNS)
	local top = (PREVIEW_H - 2 * SLOT - SLOT_GAP) / 2
	s:SetPoint("TOPLEFT", 10 + column * (SLOT + SLOT_GAP), -(top + row * (SLOT + SLOT_GAP)))
	s.icon = s:CreateTexture(nil, "ARTWORK")
	s.icon:SetPoint("TOPLEFT", 3, -3)
	s.icon:SetPoint("BOTTOMRIGHT", -3, 3)
	s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	s.mark = s:CreateTexture(nil, "OVERLAY")
	s.ring = s:CreateTexture(nil, "OVERLAY", nil, -1) -- the picked one: the light of the game's checked buttons
	s.ring:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	s.ring:SetBlendMode("ADD")
	s.ring:SetAllPoints()
	local glow = s:CreateTexture(nil, "HIGHLIGHT")
	glow:SetColorTexture(1, 0.9, 0.7, 0.15)
	glow:SetAllPoints(s.icon)
	s:SetScript("OnClick", function()
		preview.itemID = s.itemID
		PaintPreview()
	end)
	preview.slots[i] = s
end

-- Builds the preview: the slots at the left, the picked item's tooltip beside them.
local function BuildPreview(frame)
	Kit.Tex(frame, C.row):SetAllPoints()
	for i = 1, SLOTS do
		BuildSlot(frame, i)
	end
	local tip = PreviewBox("Frame", frame)
	tip:SetPoint("LEFT", 10 + SLOT_COLUMNS * (SLOT + SLOT_GAP) + 10, 0)
	tip:SetPoint("RIGHT", -10, 0)
	preview.tip = tip
	preview.name = Kit.Text(tip, 13, C.text)
	preview.name:SetPoint("TOPLEFT", 10, -7)
	preview.name:SetPoint("TOPRIGHT", -10, -7)
	preview.name:SetWordWrap(false)
	for i = 1, PREVIEW_LINES do
		local fs = Kit.Text(tip, 11, C.text)
		fs:SetPoint("TOPLEFT", 10, -(9 + i * 15))
		fs:SetPoint("TOPRIGHT", -10, -(9 + i * 15))
		fs:SetWordWrap(false)
		preview.lines[i] = fs
	end
	preview.frame = frame
end

-- Display: what BagsNasty shows on its own: tooltip lines, Sell and Trash marks on bag slots,
-- the verdict list at vendors and the minimap button.
local function BuildDisplay(page)
	local function Repaint()
		ns.Overlay.Refresh()
	end
	-- The preview follows every change on the page.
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
	page:Buttons({ { L["Select items"], 130, function()
		ns.Picker.Toggle("keep")
	end } })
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
				and L["Nothing on the list yet. Select items above, or right-click one in the verdict list."]
				or (n == 1 and L["%d item always kept. Remove it to let BagsNasty judge it again."]
					or L["%d items always kept. Remove one to let BagsNasty judge it again."]):format(n)
		end,
		changed = ns.Options.AfterUnmark,
	})
end

-- Always sell: the items the player said to sell whatever BagsNasty thinks, with what it said.
local function BuildSell(page)
	page:Buttons({ { L["Select items"], 130, function()
		ns.Picker.Toggle("sell")
	end } })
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
				and L["Nothing on the list yet. Select items above, or right-click one in the verdict list."]
				or (n == 1 and L["%d item always sold. Remove it to let BagsNasty judge it again."]
					or L["%d items always sold. Remove one to let BagsNasty judge it again."]):format(n)
		end,
		changed = ns.Options.AfterUnmark,
	})
end

-- Turn-ins: everything that points at who takes an item: the quest marks on bag slots, the pins on the
-- world map and the waypoint key.
local function BuildTurnins(page)
	page:Section(L["Bags"])
	page:Toggle("zoneIcons", L["Mark quest items on bag slots"],
		L["A bright green ? when you can hand it in here, light green when you can hand it in elsewhere, yellow when the quest isn't done yet, grey when you don't have the quest."], -- luacheck: no max line length
		function()
			ns.Overlay.Refresh()
			ns.Overlay.SortEllesmere()
		end)
	page:Slider(L["Opacity of the ? marks"], nil, ns.Overlay.MIN_OPACITY, 100, 5, ns.Overlay.Opacity, function(v)
		ns.db.zoneIconsOpacity = math.floor(v + 0.5)
		ns.Overlay.Refresh()
	end, function(v)
		return ("%d%%"):format(v)
	end, function()
		return ns.db.zoneIcons ~= false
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
			return ns.Keys.Picker(parent, "wayKey", true)
		end)
	page:Text(
		L["Works only while an item tooltip shows, so even W is safe. Uses TomTom if you have it. Alt is the safest modifier for clicks."]) -- luacheck: no max line length
end

-- One line for each { name, what it does }: the name bold, the rest plain and lined up. The game's font
-- has no bold cut, so the name is drawn twice, a hair apart.
local function BoldLines(page, rows)
	local lines, left = {}, 0
	for i, r in ipairs(rows) do
		local name, again = Kit.Text(page.content, 12, C.text), Kit.Text(page.content, 12, C.text)
		name:SetText(r[1])
		again:SetText(r[1])
		again:SetPoint("LEFT", name, "LEFT", 0.7, 0)
		local does = Kit.Text(page.content, 12, C.dim)
		does:SetWordWrap(true)
		does:SetText(r[2])
		lines[i] = { name = name, does = does }
	end
	local item = page:Add({
		lines = lines, -- for tests
		place = function(y, width)
			for _, l in ipairs(lines) do
				left = math.max(left, math.ceil(l.name:GetStringWidth() or 0))
			end
			for _, l in ipairs(lines) do
				l.name:SetPoint("TOPLEFT", 10, -(y + 6))
				l.does:SetWidth(math.max(80, width - 20 - left - 12))
				l.does:SetPoint("TOPLEFT", 10 + left + 12, -(y + 6))
				y = y + 6 + math.max(14, math.ceil(l.does:GetStringHeight() or 14))
			end
			return y + 8
		end,
	})
	for _, r in ipairs(rows) do
		page:Index(r[1], r[2], item)
	end
	return item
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
	BoldLines(page, {
		{ L["Export"], L["Every verdict, then your bags, bank and quests, as text you can copy."] },
		{ L["Completed quests"], L["Every quest you turned in, by zone."] },
	})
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
	-- The other rows go grey while the popup is off.
	local function On()
		return ns.db.rolls ~= false
	end
	page:Toggle("rolls", L["Show the loot roll popup"], L["Who picked what when your group rolls for an item."], Apply)
	page:Buttons({
		{ L["Reset spot"], 100, function()
			ns.Rolls.ResetSpot()
		end },
		{ L["Preview"], 90, function()
			ns.Rolls.Preview()
		end },
	})
	page:Section(L["Loot rolls"], L["(drag to move it, click an item to reopen its roll window)"])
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

-- The BagsNasty pages, top to bottom.
local PAGES = {
	{ group = "BagsNasty" },
	{ key = "display", icon = ns.MEDIA .. "page-display",
		label = L["Display"], subtitle = L["Tooltips, bag marks, the verdict list and the minimap button."],
		build = BuildDisplay, pinned = { height = PREVIEW_H, build = BuildPreview }, aliases = { "overview" } },
	{ key = "turnins", icon = ns.MEDIA .. "away",
		label = L["Turn-ins"], subtitle = L["Who takes an item, and how to get there."],
		build = BuildTurnins, aliases = { "waypoint" } },
	{ key = "verdicts", icon = ns.MEDIA .. "page-verdicts",
		label = L["Verdicts"], subtitle = L["How items are judged."], build = BuildVerdicts },
	{ key = "keep", icon = ns.MEDIA .. "keep",
		label = L["Always keep"], subtitle = L["Items BagsNasty never tells you to dump."],
		build = BuildKeep },
	{ key = "sell", icon = ns.MEDIA .. "sell",
		label = L["Always sell"], subtitle = L["Items BagsNasty always tells you to sell."],
		build = BuildSell },
	{ key = "rolls", icon = "Interface\\Buttons\\UI-GroupLoot-Dice-Up",
		label = L["Loot rolls"], subtitle = L["Who picked Need, Greed or Pass, and what they rolled."],
		build = BuildRolls },
	{ key = "help", icon = Kit.MEDIA .. "help",
		label = L["Help"], subtitle = L["Tools, and every command."], build = BuildHelp },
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
		onHide = ns.Picker.Close, -- it belongs to this window
		version = Kit.Version("BagsNasty"),
		suite = "BagsNasty",
		boxes = true,
		footer = { { L["Unlock"], 80, function()
			Settings.SetUnlocked(not Settings.IsUnlocked())
		end } },
	})
	Settings.pages = win.pages -- for tests
	return win
end

-- What can be dragged: the popups that come and go by themselves. The marker on a corpse is not one of them.
-- LootScooper's entry in the menu names the loot popup that runs, ours or that of the addon of its own.
local function Movable()
	local loot = Kit.SuiteEntry("LootScooper")
	return { ns.Rolls, loot and loot.movable or nil }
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

-- The loot key's pages are a guest's in the menu, like PackYerBags' and FullSend's. By their short names, and by
-- those they had while they were BagsNasty's own.
local LOOT_PAGES = { lootkey = "lootkey", lootpopup = "popup", marker = "marker", popup = "popup", sounds = "sounds" }

-- Lists LootScooper in the menu, under its own heading and icon. The addon of its own lists itself.
function Settings.RegisterLoot()
	if ns.LootElsewhere() then
		return
	end
	Kit.RegisterSuite({ key = "LootScooper", title = "LootScooper", icon = Kit.BadgeIcon("LootScooper"), open = function()
		Settings.Open("lootkey")
	end, host = "BagsNasty", pages = ns.LootPage.Pages(), db = function()
		return ns.db
	end, movable = ns.LootKey })
end

-- Opens the window on page key (or the last page shown).
function Settings.Open(key)
	local w = Window()
	key = key or ns.db.settingsPage or "display"
	w:Open(LOOT_PAGES[key] and Kit.GuestKey("LootScooper", LOOT_PAGES[key]) or key)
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
