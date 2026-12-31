-- LootPage: the settings of the loot key, its popup and its markers, section by section. the same pages in
-- BagsNasty's menu and in LootScooper's own. Shared with LootScooper, see LootKey.lua.

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")
local C = Kit.COLORS

local LootPage = {}
ns.LootPage = LootPage

-- The strip pinned to the top of a page: a made-up corpse's popup and its marker,
-- drawn by the same code as the real ones, so every change shows here at once.
local stages = {}
-- Low, so the settings below it get the room: the marker is shorter and smaller than on a corpse.
local STAGE_H, STAGE_REACH, STAGE_FOOT, STAGE_MARK = 92, 36, 13, 0.6

-- Paints the strip with the settings as they are now. Several pages have one.
local function PaintStage()
	for _, popup in ipairs(stages) do
		ns.LootPopup.Paint(popup, ns.LootKey.SAMPLE, L["Loot"], "", STAGE_REACH, STAGE_MARK, nil, true)
		-- A large font or look is shrunk to fit the strip.
		local high = tonumber((popup:GetHeight())) or 31
		local scale = math.min(1, (STAGE_H - STAGE_FOOT - 5) / (high + STAGE_REACH))
		popup:SetScale(scale)
		popup:ClearAllPoints()
		popup:SetPoint("BOTTOM", 0, STAGE_FOOT / scale + STAGE_REACH)
	end
end

-- Builds the strip.
local function BuildStage(frame)
	Kit.Tex(frame, C.row):SetAllPoints()
	local popup = ns.LootPopup.New(frame)
	popup:Show()
	stages[#stages + 1] = popup
	frame:SetScript("OnUpdate", function()
		ns.LootPopup.DrawMark(popup.mark, GetTime())
	end)
end
LootPage.STAGE = { height = STAGE_H, build = BuildStage } -- a page's pinned strip, for the kit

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

-- What the sections below have in common, for one page.
local function Tools(page)
	local LK, T = ns.LootKey, {}
	-- A setting changed: the strip, the tiles and a popup on screen follow.
	function T.Look()
		LK.Apply()
		page:Refresh()
	end
	function T.Whole(v)
		return ("%d"):format(v)
	end
	function T.Percent(v)
		return ("%d%%"):format(v)
	end
	-- A slider for a whole number saved under key.
	function T.Slider(key, label, note, low, high, step, format, enabled)
		return page:Slider(label, note, low, high, step, function()
			return tonumber(ns.db[key]) or ns.DEFAULTS[key]
		end, function(v)
			ns.db[key] = math.floor(v + 0.5)
			LK.Apply()
			PaintStage()
		end, format, enabled)
	end
	-- A < > choice from list, saved under key.
	function T.Choice(key, label, list)
		return page:Cycler(label, nil, function()
			return list
		end, function()
			return ns.db[key]
		end, function(v)
			ns.db[key] = v
			if key == "lootKeyLook" then
				ns.db.lootKeyLookChosen = true -- the player's own popup stays, see LootKey.lua
			end
			T.Look()
		end)
	end
	function T.Pinned()
		return ns.db.lootKeyPin == true
	end
	function T.Marked()
		return ns.db.lootKeyMark ~= "none"
	end
	-- The saved name of one of the shown marker's own settings.
	function T.Mine(what)
		return "lootKey_" .. ns.LootFun.Style() .. "_" .. what
	end
	return T
end

-- The key that loots the corpse beside you.
function LootPage.Key(page)
	local LK = ns.LootKey
	page:Section(L["Loot nearby"], L["(uses the game's Interact Key option)"])
	page:Row(L["Keybind"],
		L["A key, a side mouse button or the wheel. Right-click to turn off. Away from corpses it does what it always did."],
		function(parent)
			return ns.Keys.Picker(parent, "lootKeyBind", false, LK.Apply, true)
		end)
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

-- The marker on the corpse.
function LootPage.Marker(page)
	local LK = ns.LootKey
	local T = Tools(page)
	local LP = ns.LootPopup
	page:Section(L["Marker"], L["on the corpse"])
	MarkTiles(page, T.Pinned, function(key)
		ns.LootFun.Pick(key)
		T.Look()
	end)
	OnlyWhen(page:Row(L["Colors"], L["Without color it is white."], function(parent)
		return MarkColors(parent, T.Mine, T.Look)
	end, T.Pinned), T.Marked)
	-- Shown as the height above the ground, saved as the way down from the nameplate.
	OnlyWhen(page:Slider(L["Adjust marker height"], L["0 is on the ground. Each marker has its own height."],
		LK.GROUND - LK.DROP_HIGH, LK.GROUND - LK.DROP_LOW, 5, function()
			return LK.GROUND - (tonumber(ns.db[T.Mine("Drop")]) or LK.GROUND)
		end, function(v)
			ns.db[T.Mine("Drop")] = LK.GROUND - math.floor(v + 0.5)
			LK.Apply()
			PaintStage()
		end, T.Whole, T.Pinned), T.Marked)
	OnlyWhen(page:Cycler(L["Team colors"], nil, function()
		return TeamList(T.Mine)
	end, function()
		return TeamOf(T.Mine)
	end, function(team)
		SetTeam(T.Mine, team)
		T.Look()
	end), T.Marked)
	OnlyWhen(page:Slider(L["Opacity"], nil, 10, 100, 5, function()
		return ns.db[T.Mine("Opacity")] or 100
	end, function(v)
		ns.db[T.Mine("Opacity")] = math.floor(v + 0.5)
		LK.Apply()
		PaintStage()
	end, T.Percent, T.Pinned), T.Marked)
	OnlyWhen(T.Slider("lootKeyMarkSize", L["Size"], nil, 50, 200, 5, T.Percent, T.Pinned), T.Marked)
	OnlyWhen(T.Slider("lootKeyMarkCount", L["How many"], nil, 1, LP.MAX_LIGHTS, 1, T.Whole, T.Pinned), function()
		return LP.Counts(ns.LootFun.Style())
	end)
end

-- The extras on the marker, and the sparkle on a kill.
function LootPage.Extras(page)
	local T = Tools(page)
	page:Section(L["Extras"])
	page:Check(L["Seasonal markers"],
		L["Hallow's End, Winter Veil, Easter, July 4th and more, for 5 corpses that day. Your own pick wins."],
		function()
			return ns.db.lootKeySeason
		end, function(on)
			ns.LootFun.ChooseSeason(on)
			T.Look()
		end)
	page:Toggle("lootKeyNoIcon", L["Hide the game's loot icon"], L["The bag that floats over the corpse."], T.Look)
	page:Check(L["Hide Questie's nameplate icons"],
		L["The small bags and swords over quest creatures. Questie's target frame icon stays."],
		ns.LootFun.NoQuestie, function(on)
			ns.db.lootKeyQuestie = on and "hide" or "show"
			T.Look()
		end, ns.LootFun.HasQuestie)
	if ns.QuestData.Drops then -- LootScooper can't tell
		page:Toggle("lootKeyQuest", L["Quest mark"],
			L["A gold ! over corpses that can drop an item your quests still need. Needs Questie."], T.Look, function()
				return ns.QuestData.Provider() ~= nil
			end)
	end
	page:Toggle("lootKeyCrown", L["Crown"], L["Over rares and bosses, and over elites outside dungeons."], T.Look)
	page:Toggle("lootKeyRarity", L["Rarity colors"],
		L["A blue, purple or orange burst as you loot. The marker keeps that color while the item is still there."], T.Look)
	page:Toggle("lootKeyStreak", L["Kill streak"],
		L["Gold flames after 5 kills, orange after 10, blue after 20. Dying puts them out."], T.Look)

	local function KillSparkle()
		return ns.db.lootKeyKill
	end
	page:Toggle("lootKeyKill", L["Sparkle on a kill"],
		L["One short burst the moment something dies. Needs enemy nameplates."], T.Look)
	OnlyWhen(page:Row(L["Kill sparkle colors"], nil, function(parent)
		return MarkColors(parent, function(what)
			return "lootKey_kill_" .. what
		end, T.Look)
	end), KillSparkle)
	OnlyWhen(T.Slider("lootKey_kill_Opacity", L["Kill sparkle opacity"], nil, 10, 100, 5, T.Percent), KillSparkle)
end

-- The sounds.
function LootPage.Sounds(page)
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
end

-- How much the popup shows, from a name on a plaque to nothing. No heading: it is the first row of its page.
function LootPage.Look(page)
	Tools(page).Choice("lootKeyLook", L["Popup"], ns.LootPopup.LOOKS)
end

-- The plaque above the corpse.
function LootPage.Plaque(page)
	local T = Tools(page)
	local LP = ns.LootPopup
	page:Section(L["Plaque"], L["above the corpse"], function()
		return ns.db.lootKeyLook ~= "none"
	end)
	OnlyWhen(T.Choice("lootKeyFont", L["Font"], LP.FONTS), LP.Worded)
	OnlyWhen(T.Slider("lootKeyFontSize", L["Font size"], nil, 12, 36, 1, T.Whole), LP.Worded)
	local function Backed()
		return ns.db.lootKeyLook == "plaque" or ns.db.lootKeyLook == "ribbon"
	end
	OnlyWhen(page:Row(L["Colors"], nil, function(parent)
		return PlaqueColors(parent, { { "lootKeyNameColor", L["Name"], function()
			return ns.db.lootKeyLook ~= "key" and LP.Worded()
		end }, { "lootKeyCapColor", L["Keybind"], function()
			return ns.db.lootKeyLook ~= "none"
		end }, { "lootKeyBackColor", L["Background"], Backed } }, T.Look)
	end), function()
		return ns.db.lootKeyLook ~= "none"
	end)
	for _, key in ipairs({ "lootKeyNameColor", "lootKeyCapColor", "lootKeyBackColor" }) do
		page.probes[#page.probes + 1] = function() -- for "Reset page"
			return ns.db[key]
		end
	end
	OnlyWhen(T.Slider("lootKeyBack", L["Background opacity"], nil, 0, 100, 5, T.Percent), Backed)
	OnlyWhen(page:Toggle("lootKeyStripes", L["Stripes in the marker's colors"], nil, T.Look), Backed)
	OnlyWhen(page:Toggle("lootKeySlots", L["Say when bags are nearly full"],
		L["Out of combat, at 4 free slots or less."], T.Look), LP.Worded)
end

-- Where the popup stands.
function LootPage.Position(page)
	local LK = ns.LootKey
	local T = Tools(page)
	page:Section(L["Position"], L["(drag it with Unlock, at the bottom of this window)"])
	page:Toggle("lootKeyPin", L["Pin it to the corpse"],
		L["Off, or when the game shows no nameplate there: it uses the spot you drag it to with Unlock."], T.Look)
	OnlyWhen(T.Slider("lootKeyHeight", L["Height above the corpse"], nil, 10, 120, 2, T.Whole, T.Pinned), function()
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
end

-- What the key does in a fight.
function LootPage.Combat(page)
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

-- Keeps a page's strip in step with its settings.
function LootPage.Follow(page)
	page:Add({ refresh = PaintStage, place = function(y)
		return y
	end })
end

-- A page made of the sections named, with the strip on top.
local function Sections(...)
	local names = { ... }
	return function(page)
		LootPage.Follow(page)
		for _, name in ipairs(names) do
			LootPage[name](page)
		end
	end
end

-- The heading and the pages, for Kit.NewSettings or a guest in BagsNasty's window (Kit.RegisterSuite). A new list
-- each time, so the caller can add its own.
function LootPage.Pages()
	local pages = {
		{ group = "LootScooper", power = { get = function()
			return ns.LootKey.IsOn()
		end, set = function(on)
			ns.LootKey.Choose(on)
		end } },
		{ key = "lootkey", icon = "Interface\\Icons\\INV_Misc_Bag_08",
			label = L["Loot key"], subtitle = L["Run to the corpse and loot it with one key."],
			build = Sections("Key", "Combat"), pinned = LootPage.STAGE },
		{ key = "marker", icon = "Interface\\Icons\\Ability_Hunter_SniperShot",
			label = L["Marker"], subtitle = L["What stands on the corpse."],
			build = Sections("Marker", "Extras"), pinned = LootPage.STAGE },
		{ key = "popup", icon = "Interface\\Icons\\INV_Misc_Note_01",
			label = L["Popup"], subtitle = L["The words and the key above the corpse."],
			build = Sections("Look", "Plaque", "Position"), pinned = LootPage.STAGE },
		{ key = "sounds", icon = "Interface\\Icons\\INV_Misc_Bell_01",
			label = L["Sounds"], subtitle = L["A sound when you loot, off unless you pick one."],
			build = LootPage.Sounds },
	}
	for i = 2, #pages do
		pages[i].defaults = ns.DEFAULTS
		pages[i].onReset = function()
			ns.LootKey.Apply()
		end
	end
	return pages
end
