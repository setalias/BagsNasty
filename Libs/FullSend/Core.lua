-- FullSend: shared namespace, saved settings, events, and the host of the bag scan.
-- Nothing reads the game at file scope: setup waits for PLAYER_LOGIN.
--
-- The mail list (Mail.lua, MailBox.lua, MailPanel.lua) plans letters from a scan of the bags.
-- The scan and its keep-or-sell knowledge come from BagsNasty's engine:
--   * With BagsNasty installed and running, FullSend reads BagsNasty's own scan
--     (BagsNastyAPI.Snapshot), so both agree and the bags are scanned once.
--   * Without it, the copy in Libs/BagsNastyEngine runs here, unseen: no tooltips, no marks.
--     It is an exact copy, synced from the BagsNasty repository and never edited here. This file
--     gives it the helpers, saved table, events and scan scheduler BagsNasty's Core.lua gives it.
-- QuestieDB is read at runtime when installed; none of its data is bundled.
--
-- FullSend ships two ways: as its own addon (folder FullSend, saved in FullSendDB) and built
-- into BagsNasty (folder BagsNasty\Libs\FullSend, saved in BagsNastyDB.fullsend). Built in, it
-- keeps everything in a table of its own (BagsNasty's namespace .FullSend), so nothing of
-- BagsNasty's is overwritten; what it does not define itself (the engine, Compat) it reads from
-- BagsNasty's. Only one copy runs: the addon of its own wins, and the built-in copy stays asleep.
-- The built-in copy has no minimap button and no window of its own: its pages sit in
-- BagsNasty's menu under the FullSend heading, with the power button.

local ADDON, top = ...
local Kit = LibStub("ForeverKit-1")

local BUILT_IN = ADDON ~= "FullSend"
local ns = top
if BUILT_IN then
	ns = setmetatable({}, { __index = top })
	top.FullSend = ns
end
ns.builtIn = BUILT_IN
-- True when this copy has a minimap button of its own: the addon of its own, unless a BagsNasty
-- that lists FullSend in its menu runs too (2.9 or later: one button for the bag addons).
ns.ownButton = not BUILT_IN and not (type(_G.BagsNastyAPI) == "table" and _G.BagsNastyAPI.HostsMenus == true)

ns.ADDON = ADDON
ns.TITLE = "FullSend"
-- Translations: L[english] gives the client's language (Locales/*.lua fill it), or the
-- English text itself.
ns.L, ns.AddLocale = Kit.NewLocale()
local L = ns.L
ns.DB_VERSION = 1

-- -------------------------------------------------------------------- helpers

-- Shared with the kit (Libs/ForeverKit/Kit.lua), under the names the engine and the mail files
-- use. A "secret" value the client may hand an addon counts as unknown.
ns.IsSecret = Kit.IsSecret
ns.Known = Kit.Known
ns.Number = Kit.Number
ns.String = Kit.String
ns.EscapeText = Kit.EscapeText
ns.StripColors = Kit.StripColors
ns.PlainText = Kit.PlainText
ns.InCombat = Kit.InCombat
ns.Now = Kit.Now

-- Where the addon's textures live.
ns.MEDIA = BUILT_IN and ("Interface\\AddOns\\" .. ADDON .. "\\Libs\\FullSend\\media\\")
	or "Interface\\AddOns\\FullSend\\media\\"
-- The addon's painted icon where the kit has one, else the addon's own art.
ns.ICON = (Kit.BadgeIcon and Kit.BadgeIcon("FullSend")) or (ns.MEDIA .. "icon")

-- "|cffrrggbb" for a color given as { r, g, b } (0 to 1).
function ns.ColorCode(c)
	return ("|cff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255)
end

-- How many entries a table has (any keys).
function ns.Count(t)
	local n = 0
	for _ in pairs(t or {}) do
		n = n + 1
	end
	return n
end

-- Puts a window back where it was left (ns.db[key]). Returns true when there was a saved place.
function ns.RestorePoint(frame, key)
	return Kit.RestorePoint(ns.db, frame, key)
end

-- The addon's version from the TOC, or "dev" in an unpackaged copy.
function ns.Version()
	return Kit.Version(ADDON)
end

-- Coins as text ("12g 3s 4c"), for the log.
ns.Export = {}
function ns.Export.Money(copper)
	if type(copper) ~= "number" then
		return "?"
	end
	local g = math.floor(copper / 10000)
	local s = math.floor(copper / 100) % 100
	local c = copper % 100
	if g > 0 then
		return ("%dg %ds %dc"):format(g, s, c)
	elseif s > 0 then
		return ("%ds %dc"):format(s, c)
	end
	return ("%dc"):format(c)
end

-- -------------------------------------------------------------------- chat and log

local PREFIX = "|cffffd100FullSend:|r "

-- A chat line with the FullSend prefix.
function ns.Print(message)
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. message)
end

-- Adds a line to the log (/fullsend log), newest last, account-wide. What was mailed and why a
-- run stopped go here instead of chat.
function ns.Log(message)
	Kit.Log(ns.db, message)
end

-- Records an error in the log.
function ns.Fault(text)
	ns.lastError = text
	ns.Log("Error: " .. tostring(text))
end

-- The engine's debug lines: not shown here.
function ns.Debug() end

-- -------------------------------------------------------------------- saved settings

-- Every saved setting and its default. The last two are the engine's, at BagsNasty's defaults.
local DEFAULTS = {
	mailEnabled = true, -- the mail list as a whole (the power button in the settings menu)
	mailOpen = true, -- open the mail list at the mailbox when there is something to mail
	mailGoing = false, -- the "what's being sent" window beside the mail list, as it was left
	mailFont = 11, -- the mail list's text size in points (right-click the window's header)
	minimapHide = false,
	takeOver = true, -- turn off other addons' mail helpers that sit where the list opens (Others.lua)
	outleveledThreshold = 10,
	auction = true,
}
ns.DEFAULTS = DEFAULTS

-- A deep copy of a saved value.
local function Copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in pairs(value) do
		out[k] = Copy(v)
	end
	return out
end

-- What BagsNasty's built-in mail list (2.7.0 betas) saved, as a FullSend table: recipients,
-- ticks, routes, favorites, the window's place, and which characters are yours. nil when
-- BagsNasty saved nothing about mail.
function ns.FromBagsNasty(bn)
	if type(bn) ~= "table" or type(bn.mail) ~= "table" then
		return nil
	end
	local out = { mail = Copy(bn.mail), mailPoint = Copy(bn.mailPoint), mailSize = Copy(bn.mailSize) }
	if bn.mailOpen == false then
		out.mailOpen = false
	end
	for key, record in pairs(type(bn.chars) == "table" and bn.chars or {}) do
		if type(record) == "table" and type(record.who) == "table" then
			out.chars = out.chars or {}
			out.chars[key] = { who = Copy(record.who) }
		end
	end
	return out
end

-- True when a saved value holds nothing: nil, or a table of nothing but such tables.
local function Hollow(value)
	if value == nil then
		return true
	elseif type(value) ~= "table" then
		return false
	end
	for _, inner in pairs(value) do
		if not Hollow(inner) then
			return false
		end
	end
	return true
end

-- True when a saved mail table holds nothing the player set (no starred alt, ticks, routes...).
-- The empty tables the mail list makes for itself on a mailbox visit (this character's keep
-- numbers, this realm's routes) do not count.
local function MailEmpty(mail)
	return type(mail) ~= "table" or Hollow(mail)
end

-- Brings over what BagsNasty's mail list saved, once, and only while FullSend itself has nothing
-- saved about mail: on the very first run, or later when BagsNasty was off (its saved table is
-- only readable while it is enabled) the first time FullSend ran. Never overwrites the player's
-- own FullSend picks. Returns true when something came over.
function ns.ImportFromBagsNasty(db)
	if db.importedFromBagsNasty or not MailEmpty(db.mail) then
		return false
	end
	local theirs = ns.FromBagsNasty(BagsNastyDB)
	if not theirs or MailEmpty(theirs.mail) then
		return false
	end
	db.mail = theirs.mail
	for _, key in ipairs({ "mailPoint", "mailSize" }) do
		if db[key] == nil then
			db[key] = theirs[key]
		end
	end
	if theirs.mailOpen == false and db.mailOpen == nil then
		db.mailOpen = false
	end
	if type(db.chars) ~= "table" then
		db.chars = {}
	end
	for key, record in pairs(theirs.chars or {}) do
		if db.chars[key] == nil then
			db.chars[key] = record
		end
	end
	db.importedFromBagsNasty = true
	return true
end

-- Fills in missing settings. What BagsNasty's mail list saved is brought over once
-- (ns.ImportFromBagsNasty). A database from a newer or unknown format is set aside (kept under
-- `previous`), so a bad file can never break loading. The built-in copy saves inside
-- BagsNasty's settings (host.fullsend).
function ns.InitDB(host)
	local db = FullSendDB
	if BUILT_IN then
		db = type(host.fullsend) == "table" and host.fullsend or {}
	elseif type(db) ~= "table" then
		-- The addon's first name was GetSent. Its saved table can only be read while that old
		-- copy is still installed and enabled: everything in it comes over, once.
		local old = _G.GetSentDB
		-- Used built into BagsNasty before this addon was installed: those settings come over.
		local builtIn = type(BagsNastyDB) == "table" and BagsNastyDB.fullsend
		if type(old) == "table" then
			db = Copy(old)
			db.fromGetSent = true
		elseif type(builtIn) == "table" then
			db = Copy(builtIn)
			db.fromBuiltIn = true
		else
			db = {}
		end
	end
	if db.version ~= nil and db.version ~= ns.DB_VERSION then
		db = { previous = db }
	end
	db.version = ns.DB_VERSION
	if db.chars ~= nil and type(db.chars) ~= "table" then
		db.chars = nil
	end
	ns.ImportFromBagsNasty(db)
	for key, value in pairs(DEFAULTS) do
		if db[key] == nil or type(db[key]) ~= type(value) then
			db[key] = value
		end
	end
	if BUILT_IN then
		host.fullsend = db
	else
		FullSendDB = db
	end
	ns.db = db
	return db
end

-- This character's saved record (who it is, for the Alts tab; the engine's bank copy), or nil
-- before the first scan.
function ns.CharRecord(key)
	key = key or (ns.snapshot and ns.snapshot.characterKey)
	if not key or not ns.db then
		return nil
	end
	ns.db.chars = type(ns.db.chars) == "table" and ns.db.chars or {}
	local chars = ns.db.chars
	if chars[key] == nil then
		-- Saved before the key carried the surname ("Name-?"): the record moves to the full key.
		local old = (key:match("^([^%-]+)%-") or "") .. "-?"
		if old ~= key and chars[old] ~= nil then
			chars[key], chars[old] = chars[old], nil
		end
	end
	chars[key] = type(chars[key]) == "table" and chars[key] or {}
	return chars[key]
end

-- -------------------------------------------------------------------- events

-- Game events. Several modules may listen to one; each handler runs under pcall.
ns.On = Kit.NewEvents(function(text)
	ns.Fault(text)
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

-- -------------------------------------------------------------------- scans

local SCAN_DELAY = 0.5 -- seconds; bag and quest events come in bursts

local scanState = { queued = false, waitingForCombat = false, token = 0 }
ns.scanState = scanState

-- True when a running BagsNasty hands out its scan: FullSend then reads that one.
function ns.BagsNastyScans()
	local api = _G.BagsNastyAPI
	return type(api) == "table" and type(api.Snapshot) == "function"
end

-- Scans the bags now (or takes BagsNasty's scan), unless the player is in combat: then after
-- combat. Returns the snapshot.
function ns.ScanNow()
	if ns.InCombat() then
		scanState.waitingForCombat = true
		return nil
	end
	scanState.queued = false
	scanState.waitingForCombat = false
	local snapshot
	if ns.BagsNastyScans() then
		local ok, theirs = pcall(_G.BagsNastyAPI.Snapshot)
		snapshot = ok and type(theirs) == "table" and theirs or nil
		if not snapshot then
			return ns.snapshot
		end
	else
		snapshot = ns.Scanner.Build()
		local ok, err = pcall(ns.Assess.Run, snapshot)
		if not ok then
			ns.Fault("assessment: " .. tostring(err))
		end
	end
	ns.snapshot = snapshot
	ns.Notify("SNAPSHOT_UPDATED", snapshot)
	return snapshot
end

-- Asks for a scan soon. Many requests in a short burst become one scan.
function ns.RequestScan()
	if ns.InCombat() then
		scanState.waitingForCombat = true
		return
	end
	scanState.token = scanState.token + 1
	local token = scanState.token
	scanState.queued = true
	C_Timer.After(SCAN_DELAY, function()
		if token == scanState.token then
			ns.ScanNow()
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

-- -------------------------------------------------------------------- commands

-- The log as text, newest last.
local function LogText()
	local log = type(ns.db.log) == "table" and ns.db.log or {}
	if #log == 0 then
		return L["Nothing in the log yet."]
	end
	return table.concat(log, "\n")
end

local logWindow

-- Every command, one line each, in the client's language.
function ns.Help()
	return {
		L["/fs - open or close settings"],
		L["/fs mail - open or close the mail list"],
		L["/fs log - what was mailed, and why a run stopped"],
	}
end

local COMMANDS = {
	[""] = function()
		ns.Settings.Toggle()
	end,
	mail = function()
		if not ns.MailPanel.Enabled() then
			ns.Print(L["FullSend is off. Turn it on with the power button in its settings."])
			return
		end
		ns.MailPanel.Toggle()
	end,
	-- Not in the help: shows the first-time note again, to look at it.
	intro = function()
		ns.MailPanel.Intro(true)
	end,
	log = function()
		logWindow = logWindow or Kit.NewTextWindow("FullSendLog")
		logWindow:Show(L["FullSend log"], LogText())
	end,
	help = function()
		for _, line in ipairs(ns.Help()) do
			ns.Print(line)
		end
	end,
}
COMMANDS.options = COMMANDS[""]
COMMANDS.settings = COMMANDS[""]
COMMANDS.config = COMMANDS[""]
ns.COMMANDS = COMMANDS

-- True when the old copy under the addon's first name, GetSent, is loaded as well. FullSend
-- then takes its settings, switches it off for the next login and waits: two mail lists at one
-- mailbox would both try to send.
function ns.OldCopyRuns()
	local loaded = _G.C_AddOns and _G.C_AddOns.IsAddOnLoaded
	if type(loaded) ~= "function" then
		return false
	end
	local ok, yes = pcall(loaded, "GetSent")
	return ok and ns.Known(yes) == true
end

-- Tells the player how to finish the move from GetSent (one chat line, only in that case).
local function SayMoved()
	ns.Print(L["FullSend is the new name of GetSent. Your settings came over. Type /reload to finish, then delete the old GetSent folder."]) -- luacheck: no max line length
end

-- The slash commands, for the copy that runs.
local function Commands()
	SLASH_FULLSEND1 = "/fullsend"
	SLASH_FULLSEND2 = "/fs"
	SLASH_FULLSEND3 = "/gs" -- the commands of the addon's first name still work
	SLASH_FULLSEND4 = "/getsent"
	SlashCmdList.FULLSEND = function(text)
		if ns.waiting then
			SayMoved()
			return
		end
		local word = (type(text) == "string" and text or ""):lower():match("^%s*(%S*)")
		local run = COMMANDS[word] or COMMANDS.help
		local ok, err = pcall(run)
		if not ok then
			ns.Fault("command: " .. tostring(err))
		end
	end
end
if not BUILT_IN then
	Commands()
end

-- -------------------------------------------------------------------- login

-- Starts the copy that runs: the mail list, its settings pages, the scans.
local function Start()
	ns.running = true
	for _, module in ipairs({ ns.Settings, ns.MailBox, ns.Others, ns.MailPanel }) do
		local ok, err = pcall(module.Setup)
		if not ok then
			ns.Fault("setup: " .. tostring(err))
		end
	end
	for _, event in ipairs(RESCAN_EVENTS) do
		ns.On(event, function()
			ns.RequestScan()
		end)
	end
	-- An item the client had not loaded yet has arrived: rescan when the last scan waited on it.
	ns.On("GET_ITEM_INFO_RECEIVED", function(_, itemID)
		local snap = ns.snapshot
		if snap and snap.waiting and itemID and snap.waiting[itemID] then
			ns.RequestScan()
		end
	end)
	-- The bank can only be read while its window is open.
	ns.On("BANKFRAME_OPENED", function()
		ns.bankOpen = true
		ns.RequestScan()
	end)
	ns.On("BANKFRAME_CLOSED", function()
		ns.bankOpen = false
	end)
	ns.On("PLAYER_REGEN_ENABLED", function()
		if scanState.waitingForCombat then
			scanState.waitingForCombat = false
			ns.RequestScan()
		end
	end)
	if ns.BagsNastyScans() then
		-- BagsNasty scans: follow each of its scans instead of running the engine here.
		if type(_G.BagsNastyAPI.OnScan) == "function" then
			_G.BagsNastyAPI.OnScan(function()
				ns.ScanNow()
			end)
		end
	else
		ns.Notify("LOGIN") -- the engine's own modules start (quest data, what was learned)
	end
	ns.RequestScan()
end

-- The addon of its own starts at login.
if not BUILT_IN then
	ns.On("PLAYER_LOGIN", function()
		ns.InitDB()
		if ns.OldCopyRuns() then
			local disable = _G.C_AddOns and _G.C_AddOns.DisableAddOn
			if type(disable) == "function" then
				pcall(disable, "GetSent")
			end
			ns.waiting = true
			ns.Log("GetSent (the old name) is installed too: settings taken over, GetSent switched off for the next login.")
			SayMoved()
			return
		end
		Start()
	end)
end

-- BagsNasty calls this at login with its saved settings. The built-in copy starts only when
-- neither the FullSend addon nor its old GetSent copy is loaded. Returns true when it started.
function ns.StartBuiltIn(host)
	if not BUILT_IN or ns.running or type(host) ~= "table" or Kit.IsAddOnLoaded("FullSend") or ns.OldCopyRuns() then
		return false
	end
	ns.InitDB(host)
	Commands()
	Start()
	return true
end
