-- Settings: BagsNasty's own settings window, built with the shared kit (Libs/ForeverKit).
--
-- One window with a left nav: the BagsNasty pages, then the PackYerBags heading (with its power
-- button) over PackYerBags' own pages, which come from whichever PackYerBags copy is running
-- (the bundled one or the standalone addon). It opens from the minimap button, /bn options, the
-- AddOn Compartment and Options > AddOns > BagsNasty. The banner is media/banner (made from
-- sandy's banner by tools/make-banner.py).
--
-- Widgets are kit Page methods (page:Toggle, page:Slider, page:ItemList...). Each BagsNasty page
-- is built by one Build<Page>(page), listed in PAGES.

local _, ns = ...
local Kit = LibStub("ForeverKit-1")

local Settings = {}
ns.Settings = Settings

local C = Kit.COLORS
local BANNER_W, BANNER_H = 1024, 332 -- the part of media/banner (1024x512) the picture uses

-- ----------------------------------------------------------------- controls

-- The waypoint key picker. Left-click, then press a key (or a combo like Alt + W, or a modifier
-- on its own, or a modifier + mouse click). Escape cancels, a right-click clears it.
local function KeyPickerControl(parent)
	local WP = ns.Waypoint
	local b = Kit.FlatButton(parent, "", 170, nil)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
	local capturing, modifier = false, nil
	b.Refresh = function()
		if capturing then
			b.label:SetText(modifier and (WP.Label(modifier) .. " + ...") or "Press a key...")
		else
			b.label:SetText(ns.db.wayKey and WP.Label(ns.db.wayKey) or "Off")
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
			ns.db.wayKey = false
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


-- ----------------------------------------------------------------- page content


-- Overview: the main windows and what BagsNasty can see.
local function BuildOverview(page)
	page:Buttons({
		{ "Open verdict list", 150, function()
			ns.Verdicts.Show()
		end },
		{ "Welcome tour", 120, function()
			ns.Welcome.Show()
		end },
	})
	page:Section("Status")
	local status = page:Text("", 12, C.text)
	status.refresh = function()
		status.fs:SetText(table.concat(ns.Options.StatusLines(), "\n"))
	end
end

-- Display: everything BagsNasty shows on its own: tooltip lines, bag slot marks, the verdict
-- list at vendors and the minimap button.
local function BuildDisplay(page)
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
		"A coin or a red X on the bag slot.", Repaint)
	page:Toggle("zoneIcons", "Mark items you can turn in here",
		"A yellow ? when the NPC who takes it is in this zone.", Repaint)
	page:Section("Verdict list")
	page:Toggle("openAtVendor", "Open the verdict list at vendors",
		"Only when there's something to sell. Right-click a row to sell it.")
	page:Section("Minimap")
	page:Check("Minimap button", "Left-click: verdict list. Right-click: settings. Drag to move.",
		function()
			return not ns.db.minimapHide
		end,
		function(v)
			ns.db.minimapHide = not v
			ns.Options.UpdateMinimap()
		end)
	page:Check("Swap the minimap button's clicks", "Left-click: settings. Right-click: verdict list.",
		function()
			return ns.db.minimapSwap == true
		end,
		function(v)
			ns.db.minimapSwap = v and true or false
		end)
end

-- Verdicts: low level quests, auction prices, spec names.
local function BuildVerdicts(page)
	page:Section("Verdicts")
	page:Check("Low level quests read Maybe", "Grey quests you have not started. Off: they stay Keep.",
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
			return Kit.ItemName(id, m.name)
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

-- Waypoint: the waypoint key.
local function BuildWaypoint(page)
	page:Section("Waypoint")
	page:Row("Waypoint key", "Hover a quest item and press it to mark who takes it. Click to change, "
		.. "right-click to turn off.", KeyPickerControl)
	page:Text("Works only while an item tooltip shows, so even W is safe. Uses TomTom if you have it. "
		.. "Alt is the safest modifier for clicks.")
end

-- Help: the tools for when something looks wrong, then every slash command for reference.
local function BuildHelp(page)
	page:Section("Tools")
	page:Buttons({
		{ "Report an item", 130, function()
			ns.Report.Show()
		end },
		{ "Export as text", 130, function()
			ns.Commands.Export()
		end },
		{ "Diagnostics", 120, function()
			ns.Commands.Diag()
		end },
		{ "Log", 80, function()
			ns.Commands.Log()
		end },
	})
	page:Buttons({
		{ "Completed quests", 140, function()
			ns.Commands.Quests()
		end },
		{ "Rescan bags", 120, function()
			ns.ScanNow("options")
			page:Refresh()
		end },
	})
	page:Text("Report an item: the last item you hovered, for when a verdict is wrong. "
		.. "Diagnostics and Export: text to paste into a bug report. "
		.. "Completed quests: every quest you turned in, by zone.")
	page:Section("Commands")
	page:Table({
		{ "/bn", "Summary of your bags, quest log and verdicts" },
		{ "/bn list", "The verdict list" },
		{ "/bn options", "This window" },
		false,
		{ "/bn way", "Waypoint for the last item you hovered (for macros)" },
		{ "/bn keep", "Always keep the last item you hovered (again to undo)" },
		{ "/bn report", "A short report on the last item you hovered" },
		false,
		{ "/bn pack on|off", "PackYerBags on or off" },
		{ "/bn tooltip on|off", "Verdict lines on item tooltips" },
		{ "/bn minimap", "Show or hide the minimap button" },
		{ "/bn spec 1 resto", "Name a spec slot" },
		false,
		{ "/bn export", "Every verdict, then your bags, bank and quests, as text" },
		{ "/bn quests", "Every quest you have completed, by zone" },
		{ "/bn diag", "What the game and your other addons report" },
		{ "/bn log", "Swaps, sales and errors" },
		{ "/bn welcome", "The welcome tour again" },
		{ "/bn notes", "The latest patch notes" },
		{ "/bn help", "All commands in chat" },
	})
end


-- The BagsNasty pages, top to bottom.
local PAGES = {
	{ group = "BagsNasty" },
	{ key = "overview", label = "Overview", subtitle = "Which quest items to keep, which to dump.",
		build = BuildOverview },
	{ key = "display", label = "Display", subtitle = "Tooltips, bag marks, the verdict list and the minimap button.",
		build = BuildDisplay },
	{ key = "verdicts", label = "Verdicts", subtitle = "How items are judged.", build = BuildVerdicts },
	{ key = "keep", label = "Always keep", subtitle = "Items BagsNasty never tells you to dump.",
		build = BuildKeep },
	{ key = "waypoint", label = "Waypoint", subtitle = "A key that points you to who takes an item.",
		build = BuildWaypoint },
	{ key = "help", label = "Help", subtitle = "Tools for bug reports, and every command.", build = BuildHelp },
}

-- ----------------------------------------------------------------- the window

local win -- the kit window, made on first use

-- The window: BagsNasty's pages, then the running PackYerBags' heading and pages (its Swap
-- window page has the Preview swap button).
local function Window()
	if win then
		return win
	end
	local defs = {}
	for _, def in ipairs(PAGES) do
		defs[#defs + 1] = def
	end
	local P = ns.PackYerBags()
	if P then
		defs[#defs + 1] = P.GROUP
		for _, def in ipairs(P.PAGES) do
			defs[#defs + 1] = def
		end
		-- A PackYerBags setting changed elsewhere (its own window, /pyb): reload this page too.
		P.watchers[#P.watchers + 1] = function()
			Settings.Refresh()
		end
	end
	win = Kit.NewSettings({
		name = "BagsNastySettings",
		db = function()
			return ns.db
		end,
		header = { texture = ns.MEDIA .. "banner", width = BANNER_W, height = BANNER_H, texWidth = 1024,
			texHeight = 512, margin = 4, x = 8, fadeFrom = 0.7 },
		pages = defs,
		onError = ns.Fault,
	})
	Settings.pages = win.pages -- for tests
	return win
end

-- Opens the window on page key (or the last page shown).
function Settings.Open(key)
	local w = Window()
	w:Open(key or ns.db.settingsPage or "overview")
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
