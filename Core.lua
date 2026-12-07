-- BagsNasty: shared namespace, saved settings, events and the scan scheduler.
-- Nothing reads the game at file scope: setup waits for PLAYER_LOGIN.

local ADDON, ns = ...

ns.ADDON = ADDON
ns.TITLE = "BagsNasty"
ns.DB_VERSION = 1

-- -------------------------------------------------------------------- helpers

-- Midnight-era clients can hand addons "secret" values that may not be compared or used in
-- arithmetic. BagsNasty treats every secret value as unknown.
function ns.IsSecret(value)
	return type(issecretvalue) == "function" and issecretvalue(value) == true
end

-- The value, or nil when it is secret.
function ns.Known(value)
	if ns.IsSecret(value) then
		return nil
	end
	return value
end

-- A known number, or nil.
function ns.Number(value)
	value = ns.Known(value)
	if type(value) == "number" then
		return value
	end
	return nil
end

-- A known, non-empty string, or nil.
function ns.String(value)
	value = ns.Known(value)
	if type(value) == "string" and value ~= "" then
		return value
	end
	return nil
end

-- Escape "|" so text typed by a player or read from the game is shown as typed.
function ns.EscapeText(text)
	return (tostring(text):gsub("|", "||"))
end

-- True while the player is in combat. BagsNasty reads nothing and opens nothing then.
function ns.InCombat()
	return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

-- Where the addon's textures live: ns.MEDIA .. "keep" and so on.
ns.MEDIA = "Interface\\AddOns\\BagsNasty\\media\\"

-- "|cffrrggbb" for a color given as { r, g, b } (0 to 1).
function ns.ColorCode(c)
	return ("|cff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255)
end

-- A group's item name, or "item 12345" while the client has not loaded it.
function ns.GroupName(group)
	return (group.item and group.item.name) or ("item " .. group.itemID)
end

-- Text with the game's color codes taken out ("|cffff0000Red|r" -> "Red").
function ns.StripColors(text)
	return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", ""))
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

-- Seconds since the client started, or 0 where the game will not say.
function ns.Now()
	return type(GetTime) == "function" and GetTime() or 0
end

-- Saves where a window sits as ns.db[key] = { point, relativePoint, x, y }.
function ns.SavePoint(frame, key)
	local point, _, relativePoint, x, y = frame:GetPoint(1)
	if point and ns.db then
		ns.db[key] = { point, relativePoint, x, y }
	end
end

-- Puts a window back where ns.SavePoint left it. Returns true when there was a saved place.
function ns.RestorePoint(frame, key)
	local p = ns.db and ns.db[key]
	if type(p) ~= "table" or not p[1] then
		return false
	end
	frame:ClearAllPoints()
	frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	return true
end

-- The addon's version from the TOC, or "dev" in an unpackaged copy.
function ns.Version()
	local version
	local A = C_AddOns
	if type(A) == "table" and type(A.GetAddOnMetadata) == "function" then
		local ok, v = pcall(A.GetAddOnMetadata, ADDON, "Version")
		version = ok and ns.String(v) or nil
	end
	if not version or version:sub(1, 1) == "@" then
		return "dev"
	end
	return version
end

-- -------------------------------------------------------------------- chat

local PREFIX = "|cff9acd32BagsNasty:|r "

-- A chat line with the BagsNasty prefix.
function ns.Print(message)
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. message)
end

-- Plain text for the log: links become their [name], colors and icons go.
function ns.PlainText(text)
	text = tostring(text):gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", "")
	return ns.StripColors(text)
end

ns.LOG_MAX = 500

-- Adds a line to the log (/bn log), newest last, at most LOG_MAX lines, account-wide. Swaps,
-- sales and errors go here instead of chat. The same line twice in a row is kept once.
function ns.Log(message)
	local db = ns.db
	if not db then
		return
	end
	local text = ns.PlainText(message)
	if db.logLast == text then
		return
	end
	db.logLast = text
	local log = type(db.log) == "table" and db.log or {}
	db.log = log
	local stamp = type(date) == "function" and date("%Y-%m-%d %H:%M:%S") or "?"
	log[#log + 1] = stamp .. "  " .. text
	while #log > ns.LOG_MAX do
		table.remove(log, 1)
	end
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
	outleveledThreshold = 10, -- above 0: grey (low level) quests read REVIEW; 0 turns it off
	auction = true, -- "Sell on auction" from Auctionator's prices
	minimapHide = false,
	hideQuestieItems = true, -- leave out Questie's quest lines on item tooltips (ours cover them)
	bagIcons = true, -- coin / cross on the bag slot of Sell and Trash items
	zoneIcons = true, -- "?" on the bag slot when the item's turn-in NPC is in this zone
	openAtVendor = true, -- open the verdict list beside a vendor when there is something to sell
	wayKey = "ALT-BUTTON2", -- waypoint key: Alt + Right click on a hovered item; false = turned off
}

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
	for key, value in pairs(DEFAULTS) do
		-- A value of the wrong type (a damaged file) goes back to the default. wayKey may be false.
		if db[key] == nil or (type(db[key]) ~= type(value) and not (key == "wayKey" and db[key] == false)) then
			db[key] = value
		end
	end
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
	ns.db.chars[key] = ns.db.chars[key] or {}
	return ns.db.chars[key]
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

-- The PackYerBags that runs: the bundled copy (Libs/PackYerBags) or the standalone addon,
-- whichever started. nil before login.
function ns.PackYerBags()
	return _G.PackYerBags
end

-- What PackYerBags (either copy) asks BagsNasty: the verdict for an item from the last scan,
-- and whether the player marked it always keep.
BagsNastyAPI = {
	-- BagsNasty's result for an item ({ action = "DISCARD" | "VENDOR" | "KEEP" | ... }), or nil.
	Verdict = function(itemID)
		local a = ns.snapshot and ns.snapshot.assessment
		return a and a.byItem and a.byItem[itemID] or nil
	end,
	-- True when the player marked the item always keep.
	IsKept = function(itemID)
		return ns.Assess ~= nil and ns.Assess.Marked(itemID) == true
	end,
	-- Opens BagsNasty's settings on page key. Standalone PackYerBags uses it to show its pages
	-- here instead of adding a second minimap button and window.
	OpenSettings = function(key)
		ns.Settings.Open(key)
	end,
	-- True when the last scan looked at this item (verdict or not) and no newer scan is waiting
	-- (bag or quest change, combat, quest data still loading). PackYerBags never offers an item
	-- while this is false.
	Judged = function(itemID)
		local a = ns.snapshot and ns.snapshot.assessment
		local scan = ns.scanState
		if not a or not a.seen or (scan and (scan.queued or scan.waitingForCombat)) then
			return false
		end
		local quest = a.quest and a.quest.state
		if quest == "idle" or quest == "building" then
			return false
		end
		return a.seen[itemID] == true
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

local scanState = { queued = false, waitingForCombat = false, token = 0 }
ns.scanState = scanState

-- Runs a scan now, unless the player is in combat: then it waits for combat to end.
function ns.ScanNow(reason)
	if ns.InCombat() then
		scanState.waitingForCombat = true
		return nil
	end
	scanState.queued = false
	scanState.waitingForCombat = false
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
	-- An open PackYerBags swap window (either copy) redoes its choices with the new verdicts.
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
	-- PackYerBags (bundled in Libs/PackYerBags) starts here, unless the standalone addon runs it.
	local started, why = pcall(ns.PYB.StartBundled, ns.db)
	if not started then
		ns.Fault("PackYerBags: " .. tostring(why))
	end
	for _, module in ipairs({ ns.Overlay, ns.Verdicts, ns.Welcome }) do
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
