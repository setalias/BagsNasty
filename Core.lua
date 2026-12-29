-- BagsNasty: shared namespace, saved settings, events and the scan scheduler.
-- Nothing reads the game at file scope: setup waits for PLAYER_LOGIN.

local ADDON, ns = ...
local Kit = LibStub("ForeverKit-1")

ns.ADDON = ADDON
ns.TITLE = "BagsNasty"
-- Translations: L[english] gives the client's language (Locales/*.lua fill it), or the
-- English text itself.
ns.L, ns.AddLocale = Kit.NewLocale()
ns.DB_VERSION = 1

-- -------------------------------------------------------------------- helpers

-- Shared with the kit (Libs/ForeverKit/Kit.lua), under the names BagsNasty's files use.
-- Midnight-era clients can hand addons "secret" values that may not be compared or used in
-- arithmetic; BagsNasty treats every secret value as unknown (Known, Number and String turn
-- them into nil).
ns.IsSecret = Kit.IsSecret
ns.Known = Kit.Known
ns.Number = Kit.Number
ns.String = Kit.String
ns.EscapeText = Kit.EscapeText -- "|" escaped, so text shows as typed
ns.StripColors = Kit.StripColors -- "|cffff0000Red|r" -> "Red"
ns.PlainText = Kit.PlainText -- for the log: links become their [name], colors and icons go
ns.InCombat = Kit.InCombat -- BagsNasty reads nothing and opens nothing in combat
ns.Now = Kit.Now -- seconds since the client started

-- Where the addon's textures live: ns.MEDIA .. "keep" and so on.
ns.MEDIA = "Interface\\AddOns\\BagsNasty\\media\\"

-- "|cffrrggbb" for a color given as { r, g, b } (0 to 1).
function ns.ColorCode(c)
	return ("|cff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255)
end

-- A group's item name, or "item 12345" while the client has not loaded it.
function ns.GroupName(group)
	return (group.item and group.item.name) or ns.L["item %d"]:format(group.itemID)
end


-- A value for a report line: escaped text, or "?" when unknown.
function ns.TextOrUnknown(value)
	if value == nil then
		return "?"
	end
	return ns.EscapeText(value)
end

-- How many entries a table has (any keys).
function ns.Count(t)
	local n = 0
	for _ in pairs(t or {}) do
		n = n + 1
	end
	return n
end


-- Saves where a window sits as ns.db[key] = { point, relativePoint, x, y }.
function ns.SavePoint(frame, key)
	Kit.SavePoint(ns.db, frame, key)
end

-- Puts a window back where ns.SavePoint left it. Returns true when there was a saved place.
function ns.RestorePoint(frame, key)
	return Kit.RestorePoint(ns.db, frame, key)
end

-- The addon's version from the TOC, or "dev" in an unpackaged copy.
function ns.Version()
	return Kit.Version(ADDON)
end

-- -------------------------------------------------------------------- chat

local PREFIX = "|cff9acd32BagsNasty:|r "

-- A chat line with the BagsNasty prefix.
function ns.Print(message)
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. message)
end

ns.LOG_MAX = Kit.LOG_MAX

-- Adds a line to the log (/bn log), newest last, at most LOG_MAX lines, account-wide. Swaps,
-- sales and errors go here instead of chat. The same line twice in a row is kept once.
function ns.Log(message)
	Kit.Log(ns.db, message)
end

-- Records an error: the last one shows in /bn diag, every one goes to the log.
function ns.Fault(text)
	ns.lastError = text
	ns.Log("Error: " .. text)
	ns.Debug(text)
end

-- A grey chat line, only with /bn debug on.
function ns.Debug(message)
	if ns.db and ns.db.debug then
		DEFAULT_CHAT_FRAME:AddMessage("|cff808080BagsNasty debug:|r " .. message)
	end
end

-- -------------------------------------------------------------------- saved settings

-- Every saved setting and its default. Other modules read defaults from here (ns.DEFAULTS).
local DEFAULTS = {
	debug = false,
	tooltips = true, -- verdict lines on item tooltips
	recipeTooltips = true, -- the account's recipes that use a crafting material, on its tooltip (2026-12-23)
	outleveledThreshold = 10, -- above 0: grey (low level) quests read REVIEW; 0 turns it off
	auction = true, -- "Sell on auction" from Auctionator's prices
	minimapHide = false,
	minimapListLeft = false, -- true: left-click the verdict list, right-click settings
	hideQuestieItems = true, -- leave out Questie's quest lines on item tooltips (ours cover them)
	bagIcons = true, -- coin / cross on the bag slot of Sell and Trash items
	zoneIcons = true, -- quest "?" on the bag slot (green: hand it in, yellow: quest not done, grey: quest not in the log)
	questCategory = true, -- EllesmereUI Bags: items with the quest "?" go to its Quest Items category (2026-12-25)
	mapPins = true, -- "?" on the world map where something carried can be turned in now
	openAtVendor = true, -- open the verdict list beside every vendor
	vendorSellOnly = false, -- ...or only when something reads Sell
	sellGreys = false, -- sell grey items that read Sell by themselves when a vendor opens (2026-12-17)
	listFont = 0, -- points added to the verdict list's text (Verdicts.FONT_SIZES)
	wayKey = "ALT-BUTTON2", -- waypoint key: Alt + Right click on a hovered item; false = turned off
	rolls = true, -- the loot roll popup: who picked Need, Greed or Pass on group loot (2026-12-21)
	rollsPass = true, -- ...lists players who passed too
	rollsHold = 10, -- ...seconds it stays after the roll is over, fade included
	rollsScale = 100, -- ...its size in percent
	rollsWidth = 230, -- ...its width
	rollsRows = 8, -- ...most players listed per item; the rest read "+N more"
	lootKey = true, -- one key loots the corpse beside you (LootKey.lua, 2026-12-28)
	lootKeyChosen = false, -- the player set lootKey: then it holds even beside an addon that does the same
	lootKeyBind = "F", -- ...the key; false = none
	lootKeyCombat = "auto", -- ...works in fights: on, off, or auto = on unless the key already casts something
	lootKeyWait = "auto", -- ...not in fights, but the key is kept near a corpse there and does nothing: on, off, or
	-- auto = on unless the key already casts something (LootKey.Wants)
	lootKeyPast = true, -- ...out of fights it loots a body even with a living enemy targeted
	lootKeyRange = 30, -- ...how far away a body may be, in yards
	lootKeyBackSize = 12, -- ...the font size of "Target last"
	lootKeyTwice = "auto", -- ...in fights the first press targets the corpse, the second loots: on, off, or auto =
	-- on, but a key that already casts something stays the player's while a living enemy is targeted
	lootKeySlots = true, -- ...the popup says when bags are nearly full
	lootKeyPin = true, -- ...the popup stands over the corpse on a pin; off: at its own spot
	lootKeyHeight = 34, -- ...how far above it
	lootKeyLook = "key", -- ...the popup's look: LootPopup.LOOKS
	lootKeyMark = "fireflies", -- ...the marker on the body: LootPopup.MARKS
	lootKeyMarkSize = 100, -- ...in percent
	lootKeySeason = true, -- ...events bring their own marker (LootFun.lua)
	lootKeySeasonPick = "", -- ...the event ("winter2026") the player picked another marker in
	lootKeyRarity = false, -- ...a burst in the color of a rare, epic or legendary drop
	lootKeyQuest = false, -- ...a gold "!" over what can drop an item a quest in the log needs
	lootKeyCrown = true, -- ...a crown over rares and elites
	lootKeyStreak = false, -- ...flames for a kill streak
	lootKeyNoIcon = true, -- ...the game's own loot bag icon over corpses is hidden
	lootKeyQuestie = "auto", -- ...Questie's quest icons on nameplates: hide, show, or auto (LootFun.NoQuestie)
	lootKeyKill = false, -- ...a sparkle over what just died, before the loot is ready (LootKill.lua)
	lootKeyStripes = false, -- ...the marker's colors as stripes on the plaque
	lootKeySound = "off", -- ...its sound: off, chime, coin or bling
	lootKeySoundCorpse = true, -- ...when a corpse is ready
	lootKeySoundRare = true, -- ...louder, for rare drops, rares and elites
	lootKeyMarkCount = 6, -- ...how many small lights or butterflies it has
	lootKeyNameColor = { 1, 1, 1 },
	lootKeyCapColor = { 1, 0.80, 0.30 },
	lootKeyBackColor = { 0.10, 0.07, 0.14 }, -- ...behind the Plaque and Ribbon looks
	lootKeyBack = 85, -- ...in percent
	lootKeyFont = "game", -- ...its font: LootPopup.FONTS
	lootKeyFontSize = 12, -- ...the size of the name; the rest follows
}

-- Every marker keeps its own colors and opacity, so each looks right the first time it is picked:
-- { how many colors it uses (0: none, plain white), opacity in percent, its three colors }.
local GOLD, WARM, SKY = { 1, 0.80, 0.30 }, { 1, 0.96, 0.85 }, { 0.40, 0.68, 1 }
local EMBER, ROSE = { 1, 0.42, 0.20 }, { 0.95, 0.48, 0.78 }
for mark, def in pairs({
	line = { 1, 50, GOLD, EMBER, ROSE },
	pin = { 1, 50, GOLD, EMBER, ROSE },
	ring = { 1, 50, GOLD, EMBER, ROSE },
	beam = { 2, 50, GOLD, WARM, SKY },
	sparkles = { 1, 100, WARM, GOLD, SKY },
	fireflies = { 1, 50, WARM, GOLD, SKY },
	butterflies = { 3, 90, { 1, 0.55, 0.15 }, SKY, ROSE },
	ghosts = { 2, 80, { 0.55, 0.95, 0.90 }, { 0.68, 0.72, 1 }, { 0.80, 1, 0.72 } },
	wisps = { 2, 80, { 0.60, 0.85, 1 }, { 0.80, 0.70, 1 }, { 0.70, 1, 0.85 } },
	moths = { 3, 90, { 1, 0.82, 0.45 }, { 0.86, 0.76, 0.60 }, { 0.70, 0.62, 0.56 } },
	frogs = { 2, 95, { 0.45, 0.85, 0.32 }, { 0.30, 0.72, 0.62 }, { 0.95, 0.68, 0.25 } },
	snow = { 3, 75, { 0.90, 0.96, 1 }, { 0.62, 0.82, 1 }, { 0.318, 0.510, 1 } }, -- the third is 5182FF
	aurora = { 3, 85, { 0.22, 1, 0.52 }, { 0.20, 0.72, 0.95 }, { 0.66, 0.32, 1 } },
	hearts = { 2, 90, { 1, 0.30, 0.42 }, { 1, 0.60, 0.75 }, { 1, 0.90, 0.92 } },
	bats = { 3, 90, { 1, 0.48, 0.10 }, { 0.50, 0.36, 0.72 }, { 0.40, 0.38, 0.46 } },
	fireworks = { 3, 90, GOLD, { 1, 0.28, 0.28 }, SKY },
	coin = { 1, 95, { 1, 0.82, 0.25 }, { 0.85, 0.88, 0.95 }, { 0.90, 0.55, 0.30 } },
	bang = { 1, 95, { 1, 0.80, 0.12 }, EMBER, ROSE },
	glitch = { 1, 80, { 0.25, 1, 0.95 }, { 0.70, 1, 0.30 }, { 1, 0.40, 0.90 } },
	d20 = { 1, 95, { 0.86, 0.20, 0.26 }, SKY, GOLD },
	felfire = { 2, 80, { 0.30, 1, 0.12 }, { 0.72, 1, 0.20 }, { 0.10, 0.85, 0.35 } },
	runes = { 2, 80, { 0.62, 0.42, 1 }, { 0.35, 0.62, 1 }, { 0.95, 0.50, 1 } },
	spirit = { 1, 85, { 0.62, 0.80, 1 }, { 0.72, 0.62, 1 }, { 0.60, 1, 0.85 } },
	shadow = { 2, 90, { 0.50, 0.16, 0.85 }, { 0.07, 0.03, 0.12 }, { 0.16, 0.05, 0.26 } },
	snail = { 1, 95, { 0.98, 0.78, 0.52 }, { 0.72, 0.85, 0.62 }, ROSE },
	bubbles = { 3, 90, { 0.78, 0.92, 1 }, { 1, 0.80, 0.95 }, { 0.80, 1, 0.88 } },
	confetti = { 3, 95, { 0.95, 0.25, 0.30 }, { 1, 0.80, 0.18 }, { 0.22, 0.60, 1 } },
	spotlight = { 2, 70, { 1, 0.96, 0.85 }, { 0.70, 0.84, 1 }, GOLD },
	sparklers = { 3, 90, { 1, 0.35, 0.30 }, { 1, 0.95, 0.85 }, { 0.40, 0.58, 1 } },
	shamrocks = { 2, 90, { 0.28, 0.80, 0.32 }, { 0.14, 0.62, 0.28 }, GOLD },
	eggs = { 3, 90, { 1, 0.66, 0.82 }, { 0.60, 0.82, 1 }, { 1, 0.90, 0.48 } },
	feathers = { 3, 90, { 0.78, 0.40, 0.18 }, { 0.92, 0.64, 0.24 }, { 0.62, 0.22, 0.14 } },
	kill = { 1, 50, { 0.62, 0.80, 1 }, { 0.80, 0.66, 1 }, WARM }, -- not a marker: something just died
}) do
	local key = "lootKey_" .. mark
	DEFAULTS[key .. "_Colors"], DEFAULTS[key .. "_Opacity"] = def[1], def[2]
	for i = 1, 3 do
		DEFAULTS[key .. "_Color" .. i] = def[2 + i]
	end
end

-- How far below the corpse's nameplate each marker's foot stands, in pixels. What stands on the ground is at 160.
for mark, drop in pairs({
	beam = 160, line = 160, pin = 160, ring = 160, runes = 160, coin = 160, bang = 160, d20 = 160, frogs = 160,
	snail = 160, eggs = 160, shadow = 160, felfire = 160, spotlight = 160, confetti = 160,
	-- Around the body, or rising out of it.
	sparkles = 110, fireflies = 110, butterflies = 110, moths = 110, bats = 110, spirit = 110, glitch = 110,
	sparklers = 110, ghosts = 110, wisps = 110, hearts = 110, bubbles = 110, shamrocks = 110, fireworks = 110,
	kill = 110,
	-- Falling, and the sky.
	snow = 55, feathers = 55, aurora = 0,
}) do
	DEFAULTS["lootKey_" .. mark .. "_Drop"] = drop
end

ns.DEFAULTS = DEFAULTS

-- Fills in missing settings. A database from a newer or unknown format is set aside (kept under
-- `previous`) rather than read, so a bad file can never break loading.
function ns.InitDB()
	local db = BagsNastyDB
	if type(db) ~= "table" then
		db = {}
	end
	if db.version ~= nil and db.version ~= ns.DB_VERSION then
		db = { previous = db }
	end
	db.version = ns.DB_VERSION
	-- Until 2.20.2 the loot key was off in fights unless turned on, and that was saved as true or false.
	if type(db.lootKeyCombat) == "boolean" then
		db.lootKeyCombat = db.lootKeyCombat and "on" or "auto"
	end
	for key, value in pairs(DEFAULTS) do
		-- A value of the wrong type (a damaged file) goes back to the default. A key may be false.
		local off = (key == "wayKey" or key == "lootKeyBind") and db[key] == false
		if db[key] == nil or (type(db[key]) ~= type(value) and not off) then
			db[key] = value
		end
	end
	-- Until 2.17 the list was on the left click, and minimapSwap turned that around. Now everyone
	-- starts with settings on the left click (minimapListLeft).
	db.minimapSwap = nil
	ns.CleanDB(db)
	BagsNastyDB = db
	ns.db = db
	return db
end

-- Drops saved tables a damaged file left in the wrong shape, so they are rebuilt empty.
function ns.CleanDB(db)
	if type(db.chars) ~= "table" then
		db.chars = nil
	else
		for key, record in pairs(db.chars) do
			if type(record) ~= "table" then
				db.chars[key] = nil
			end
		end
	end
	if db.recipes ~= nil and type(db.recipes) ~= "table" then
		db.recipes = nil
	end
	for _, key in ipairs({ "rollsPoint", "lootKeyPoint", "lootKeyBackPoint" }) do
		local spot = db[key]
		if spot ~= nil and not (type(spot) == "table" and type(spot[1]) == "string" and tonumber(spot[3])) then
			db[key] = nil
		end
	end
	for key, value in pairs(DEFAULTS) do
		if key:find("^lootKey.*Color%d?$") then
			local c = db[key]
			if not (type(c) == "table" and type(c[1]) == "number" and type(c[2]) == "number" and type(c[3]) == "number") then
				db[key] = value
			end
		end
	end
	for _, key in ipairs({ "verdictsSize", "settingsSize" }) do
		local size = db[key]
		if size ~= nil and not (type(size) == "table" and tonumber(size[1]) and tonumber(size[2])) then
			db[key] = nil
		end
	end
end

-- -------------------------------------------------------------------- per character

-- This character's saved record (bank copy, spec names), or nil before the first scan.
function ns.CharRecord(key)
	key = key or (ns.snapshot and ns.snapshot.characterKey)
	if not key or not ns.db then
		return nil
	end
	ns.db.chars = ns.db.chars or {}
	local chars = ns.db.chars
	if not chars[key] then
		-- Saved before the key carried the surname ("Name-?"): the record moves to the full key.
		local old = (key:match("^([^%-]+)%-") or "") .. "-?"
		if old ~= key and chars[old] then
			chars[key], chars[old] = chars[old], nil
		end
	end
	chars[key] = chars[key] or {}
	return chars[key]
end

-- What a spec slot (1 or 2) is: the name the player gave it with /bn spec, else the talent
-- tree with the most points. Returns name, source ("set" | "talents") or nil.
function ns.SpecName(group, snapshot)
	snapshot = snapshot or ns.snapshot
	local record = ns.CharRecord(snapshot and snapshot.characterKey)
	local set = record and record.specNames and record.specNames[group]
	if set then
		return set, "set"
	end
	local spec = snapshot and snapshot.character and snapshot.character.specialization
	local main = type(spec) == "table" and spec.main and spec.main[group]
	if main then
		return main, "talents"
	end
	return nil
end

-- -------------------------------------------------------------------- PackYerBags

-- The PackYerBags that runs: the copy built in here (Libs/PackYerBags) or the addon of its own,
-- whichever started. nil before login.
function ns.PackYerBags()
	return _G.PackYerBags
end

-- What PackYerBags and FullSend ask BagsNasty: the verdict for an item from the last scan,
-- and whether the player marked it always keep or always sell.
BagsNastyAPI = {
	-- BagsNasty's menu lists PackYerBags' and FullSend's pages and its minimap button is the one
	-- door: the addons of their own, when installed too, then add no minimap button.
	HostsMenus = true,
	-- BagsNasty's result for an item ({ action = "DISCARD" | "VENDOR" | "KEEP" | ... }), or nil.
	Verdict = function(itemID)
		local a = ns.snapshot and ns.snapshot.assessment
		return a and a.byItem and a.byItem[itemID] or nil
	end,
	-- True when the player marked the item always keep.
	IsKept = function(itemID)
		return ns.Assess ~= nil and ns.Assess.Marked(itemID) == true
	end,
	-- True when the player marked the item always sell (its verdict is then Sell).
	IsSold = function(itemID)
		return ns.Assess ~= nil and ns.Assess.SellMarked(itemID) == true
	end,
	-- True when the last scan looked at this item (verdict or not) and nothing since could have
	-- changed its verdict. PackYerBags never offers an item while this is false. (Assess.Judged)
	Judged = function(itemID)
		return ns.Assess ~= nil and ns.Assess.Judged(itemID)
	end,
	-- Judges the bags right now instead of after the usual short wait, so PackYerBags need not
	-- hold an item back. Not in combat (BagsNasty reads nothing then). True when it scanned.
	ScanNow = function()
		return ns.ScanNow("PackYerBags") ~= nil
	end,
	-- Puts the item on Always keep, as the verdict list's right-click does, and rescans. In
	-- effect at once: IsKept(itemID) is true when this returns. Returns true when it is kept.
	Keep = function(itemID, name)
		if type(itemID) ~= "number" or not ns.Assess or not ns.db then
			return false
		end
		if not ns.Assess.Marked(itemID) then
			ns.Verdicts.ToggleMark(itemID, ns.Assess.ForItem(itemID), name)
		end
		return ns.Assess.Marked(itemID)
	end,
	-- The last scan of the bags with its verdicts (snapshot.assessment), or nil before the
	-- first one. Read only: FullSend plans its letters from it, so the bags are scanned once.
	Snapshot = function()
		return ns.snapshot
	end,
	-- Calls fn(snapshot) after every scan, once its verdicts are in.
	OnScan = function(fn)
		if type(fn) == "function" then
			ns.Listen("SNAPSHOT_UPDATED", fn)
		end
	end,
}

-- -------------------------------------------------------------------- events

local frame = CreateFrame("Frame")
local handlers = {}

-- Several modules may listen to one event; each handler runs under pcall so one failure
-- cannot stop the others.
function ns.On(event, handler)
	if not handlers[event] then
		handlers[event] = {}
		frame:RegisterEvent(event)
	end
	table.insert(handlers[event], handler)
end

frame:SetScript("OnEvent", function(_, event, ...)
	-- A player on the kit's block list: BagsNasty never starts (Kit.BLOCKED).
	if Kit.IsBlocked() then
		frame:UnregisterAllEvents()
		return
	end
	local list = handlers[event]
	if not list then
		return
	end
	for _, handler in ipairs(list) do
		local ok, err = pcall(handler, event, ...)
		if not ok then
			ns.Fault(event .. ": " .. tostring(err))
		end
	end
end)

-- Internal notifications between modules (not game events).
local listeners = {}

-- Calls fn(...) whenever a module sends message with ns.Notify.
function ns.Listen(message, fn)
	listeners[message] = listeners[message] or {}
	table.insert(listeners[message], fn)
end

-- Tells every listener; each runs under pcall, so one failure cannot stop the others.
function ns.Notify(message, ...)
	for _, fn in ipairs(listeners[message] or {}) do
		local ok, err = pcall(fn, ...)
		if not ok then
			ns.Fault(message .. ": " .. tostring(err))
		end
	end
end

-- -------------------------------------------------------------------- scan scheduling

local SCAN_DELAY = 0.5 -- seconds; bag and quest events come in bursts

local scanState = { queued = false, waitingForCombat = false, stale = true, token = 0 }
ns.scanState = scanState

-- Runs a scan now, unless the player is in combat: then it waits for combat to end.
function ns.ScanNow(reason)
	if ns.InCombat() then
		scanState.waitingForCombat = true
		return nil
	end
	scanState.queued = false
	scanState.waitingForCombat = false
	scanState.stale = false
	local snapshot = ns.Scanner.Build()
	if ns.Assess then
		local ok, err = pcall(ns.Assess.Run, snapshot)
		if not ok then
			ns.Fault("assessment: " .. tostring(err))
		end
	end
	ns.snapshot = snapshot
	ns.Debug(("scanned (%s): %d stacks, %d waiting for item data"):format(
		reason or "?",
		#snapshot.stacks,
		snapshot.pendingItems
	))
	ns.Notify("SNAPSHOT_UPDATED", snapshot)
	-- An open PackYerBags swap window redoes its choices with the new verdicts.
	local pyb = ns.PackYerBags()
	if type(pyb) == "table" and type(pyb.OnVerdictsChanged) == "function" then
		local ok, err = pcall(pyb.OnVerdictsChanged)
		if not ok then
			ns.Fault("PackYerBags: " .. tostring(err))
		end
	end
	return snapshot
end

-- Asks for a scan soon. Many requests in a short burst become one scan.
function ns.RequestScan(reason)
	if ns.Assess then
		ns.Assess.NoteRescan(scanState, reason)
	end
	if ns.InCombat() then
		scanState.waitingForCombat = true
		return
	end
	scanState.token = scanState.token + 1
	local token = scanState.token
	scanState.queued = true
	C_Timer.After(SCAN_DELAY, function()
		if token == scanState.token then
			ns.ScanNow(reason)
		end
	end)
end

-- Events that change what the player carries or what the quest log asks for.
local RESCAN_EVENTS = {
	"BAG_UPDATE_DELAYED",
	"QUEST_LOG_UPDATE",
	"QUEST_TURNED_IN",
	"QUEST_REMOVED",
	"PLAYER_LEVEL_UP",
	"SKILL_LINES_CHANGED",
	"PLAYERBANKSLOTS_CHANGED",
}

ns.On("PLAYER_LOGIN", function()
	ns.InitDB()
	ns.Options.Setup()
	ns.Waypoint.Setup()
	-- PackYerBags (built in, Libs/PackYerBags) starts here, unless the addon of its own runs.
	local started, why = pcall(ns.PYB.StartBundled, ns.db)
	if not started then
		ns.Fault("PackYerBags: " .. tostring(why))
	end
	-- FullSend (built in, Libs/FullSend) the same way: its mail list, saved in ns.db.fullsend.
	started, why = pcall(ns.FullSend.StartBuiltIn, ns.db)
	if not started then
		ns.Fault("FullSend: " .. tostring(why))
	end
	for _, module in ipairs({ ns.Overlay, ns.Verdicts, ns.Welcome, ns.MapPins, ns.QuestClick, ns.Rolls,
		ns.LootKey }) do
		local ok, err = pcall(module.Setup)
		if not ok then
			ns.Fault("setup: " .. tostring(err))
		end
	end
	for _, event in ipairs(RESCAN_EVENTS) do
		ns.On(event, function(e)
			ns.RequestScan(e)
		end)
	end
	-- An item the client had not loaded yet has arrived. Rescan only for items the last scan
	-- was waiting on.
	ns.On("GET_ITEM_INFO_RECEIVED", function(_, itemID)
		local snap = ns.snapshot
		if snap and snap.waiting and itemID and snap.waiting[itemID] then
			ns.RequestScan("item data")
		end
	end)
	-- The bank can only be read while its window is open.
	ns.On("BANKFRAME_OPENED", function()
		ns.bankOpen = true
		ns.RequestScan("bank opened")
	end)
	ns.On("BANKFRAME_CLOSED", function()
		ns.bankOpen = false
	end)
	ns.On("PLAYER_REGEN_ENABLED", function()
		if scanState.waitingForCombat then
			scanState.waitingForCombat = false
			ns.RequestScan("after combat")
		end
	end)
	ns.Notify("LOGIN")
	ns.RequestScan("login")
end)
