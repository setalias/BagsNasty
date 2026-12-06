-- BagsNasty test suite. Run from the repository root:  lua5.1 tests/run.lua
-- Exits non-zero when any test fails.

package.path = "./tests/?.lua;" .. package.path
local Mock = require("mock")
Mock.root = "./"

local passed, failed = 0, 0

local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed = passed + 1
	else
		failed = failed + 1
		print("FAIL " .. name .. "\n     " .. tostring(err))
	end
end

local function eq(actual, expected, what)
	if actual ~= expected then
		error(("%s: expected %s, got %s"):format(what or "value", tostring(expected), tostring(actual)), 2)
	end
end

local function ok(value, what)
	if not value then
		error((what or "expected a true value"), 2)
	end
end

local function has(text, part, what)
	if type(text) ~= "string" or not text:find(part, 1, true) then
		error(("%s: %q not found in:\n%s"):format(what or "text", part, tostring(text)), 2)
	end
end

local function hasnt(text, part, what)
	if type(text) == "string" and text:find(part, 1, true) then
		error(("%s: %q should not appear"):format(what or "text", part), 2)
	end
end

local function chatHas(part)
	for _, line in ipairs(Mock.chat) do
		if line:find(part, 1, true) then
			return true
		end
	end
	return false
end

-- True when a line of the BagsNasty log (/bn log) contains part.
local function logHas(ns, part)
	for _, line in ipairs(ns.db.log or {}) do
		if line:find(part, 1, true) then
			return true
		end
	end
	return false
end

local LINEN = { name = "Linen Cloth", quality = 1, sellPrice = 13, typeName = "Trade Goods", subtypeName = "Cloth", reagent = true }
local FANG = { name = "Broken Fang", quality = 0, sellPrice = 5, typeName = "Miscellaneous", subtypeName = "Junk" }
local SCROLL = { name = "Dusty Scroll", quality = 1, sellPrice = 0, classID = 12, typeName = "Quest", subtypeName = "Quest" }

-- ---------------------------------------------------------------- loading

test("every file in the TOC exists and loads", function()
	for _, file in ipairs(Mock.TocFiles()) do
		local f = io.open(file, "r")
		ok(f, "missing file " .. file)
		f:close()
	end
	local ns = Mock.Boot()
	ok(ns.Scanner and ns.Compat and ns.Export and ns.Diagnostics and ns.Window and ns.Commands, "modules loaded")
end)

test("TOC declares Forever's interface version and the saved variables", function()
	local toc = io.open("BagsNasty.toc"):read("*a")
	has(toc, "## Interface: 16001")
	has(toc, "## SavedVariables: BagsNastyDB")
end)

test("slash commands are registered", function()
	Mock.Boot()
	eq(SLASH_BAGSNASTY1, "/bn")
	eq(SLASH_BAGSNASTY2, "/bagsnasty")
	ok(type(SlashCmdList.BAGSNASTY) == "function", "handler")
end)

test("nothing is scanned before login", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 2589, 5, LINEN)
	local ns = Mock.Boot(state)
	Mock.RunTimers()
	eq(ns.snapshot, nil, "snapshot")
end)

-- ---------------------------------------------------------------- saved settings

test("saved settings get defaults on first login", function()
	local ns = Mock.Login()
	eq(BagsNastyDB.version, 1, "version")
	eq(BagsNastyDB.debug, false, "debug")
	ok(ns.db == BagsNastyDB, "ns.db")
end)

test("settings from an unknown format are set aside, not read", function()
	local state = Mock.DefaultState()
	state.savedDB = { version = 99, debug = "garbage" }
	Mock.Login(state)
	eq(BagsNastyDB.version, 1, "version")
	eq(BagsNastyDB.debug, false, "debug reset")
	eq(BagsNastyDB.previous.version, 99, "old data kept")
end)

test("existing settings are kept", function()
	local state = Mock.DefaultState()
	state.savedDB = { version = 1, debug = true }
	Mock.Login(state)
	eq(BagsNastyDB.debug, true, "debug kept")
end)

test("version reads dev until packaged", function()
	local ns = Mock.Boot()
	eq(ns.Version(), "dev")
	local state = Mock.DefaultState()
	state.metadataVersion = "v1.0.0"
	ns = Mock.Boot(state)
	eq(ns.Version(), "v1.0.0")
end)

-- ---------------------------------------------------------------- scanning

test("scan lists every carried stack with its facts", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 2589, 5, LINEN)
	Mock.Put(state, 0, 2, 3300, 3, FANG)
	Mock.Put(state, 1, 4, 2589, 20, nil)
	local ns = Mock.Login(state)
	local snap = ns.snapshot
	eq(#snap.stacks, 3, "stacks")
	eq(snap.capacity.total, 26, "capacity")
	eq(snap.capacity.used, 3, "used")
	eq(snap.capacity.free, 23, "free")
	eq(snap.pendingItems, 0, "pending")
	local s = snap.stacks[1]
	eq(s.bag, 0)
	eq(s.slot, 1)
	eq(s.itemID, 2589)
	eq(s.count, 5)
	eq(s.item.name, "Linen Cloth")
	eq(s.item.sellPrice, 13)
	eq(s.item.isCraftingReagent, true)
end)

test("reagent bag (bag 5) is scanned", function()
	local state = Mock.DefaultState()
	state.bags[5] = { size = 12, family = 0, slots = {} }
	Mock.Put(state, 5, 3, 2589, 7, LINEN)
	local ns = Mock.Login(state)
	eq(#ns.snapshot.stacks, 1)
	eq(ns.snapshot.stacks[1].bag, 5)
	eq(ns.snapshot.capacity.total, 38)
end)

test("specialty bags are counted apart", function()
	local state = Mock.DefaultState()
	state.bags[2] = { size = 12, family = 8, slots = {} }
	local ns = Mock.Login(state)
	eq(ns.snapshot.capacity.specialty, 12)
end)

test("missing bags are skipped, never counted as empty slots", function()
	local ns = Mock.Login()
	eq(#ns.snapshot.bags, 2, "only real bags")
end)

test("stacks of one item group together; different links stay apart", function()
	local state = Mock.DefaultState()
	state.items[4000] = { name = "Ring", quality = 2, sellPrice = 100 }
	Mock.Put(state, 0, 1, 2589, 5, LINEN)
	Mock.Put(state, 0, 2, 2589, 15, nil)
	Mock.Put(state, 0, 3, 4000, 1, nil, { link = "|Hitem:4000::::::1001|h" })
	Mock.Put(state, 0, 4, 4000, 1, nil, { link = "|Hitem:4000::::::1002|h" })
	local ns = Mock.Login(state)
	local groups = ns.snapshot.groups
	eq(#groups, 3, "groups")
	eq(groups[1].count, 20, "linen total")
	eq(#groups[1].stacks, 2, "linen stacks")
end)

test("an item the client has not loaded waits, then fills in", function()
	local state = Mock.DefaultState()
	state.items[5000] = { name = "Slow Item", quality = 1, sellPrice = 10, loaded = false }
	Mock.Put(state, 0, 1, 5000, 1, nil)
	local ns = Mock.Login(state)
	local s = ns.snapshot.stacks[1]
	eq(s.loaded, false, "loaded")
	eq(s.item, nil, "no guessed facts")
	eq(ns.snapshot.pendingItems, 1, "pending")
	ok(Mock.requested[5000], "load requested")
	state.items[5000].loaded = true
	Mock.Fire("GET_ITEM_INFO_RECEIVED", 5000, true)
	Mock.RunTimers()
	eq(ns.snapshot.stacks[1].loaded, true, "loaded after event")
	eq(ns.snapshot.stacks[1].item.name, "Slow Item")
	eq(ns.snapshot.pendingItems, 0)
end)

test("item data for an item we are not waiting on does not rescan", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 2589, 5, LINEN)
	local ns = Mock.Login(state)
	local gen = ns.snapshot.generation
	Mock.Fire("GET_ITEM_INFO_RECEIVED", 9999, true)
	Mock.RunTimers()
	eq(ns.snapshot.generation, gen, "generation unchanged")
end)

test("secret values are treated as unknown", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 2589, Mock.SECRET, LINEN)
	state.level = Mock.SECRET
	local ns = Mock.Login(state)
	eq(ns.snapshot.stacks[1].count, nil, "count unknown")
	eq(ns.snapshot.character.level, nil, "level unknown")
	ok(ns.snapshot.groups[1].countUnknown, "group knows a count is missing")
	local text = ns.Export.Full(ns.snapshot)
	has(text, "| x? |", "export marks unknown count")
end)

test("bursts of bag events become one scan", function()
	local ns = Mock.Login()
	local gen = ns.snapshot.generation
	for _ = 1, 10 do
		Mock.Fire("BAG_UPDATE_DELAYED")
	end
	Mock.RunTimers()
	eq(ns.snapshot.generation, gen + 1, "one scan")
end)

test("no scan in combat; it runs when combat ends", function()
	local state = Mock.DefaultState()
	local ns = Mock.Login(state)
	local gen = ns.snapshot.generation
	state.combat = true
	Mock.Fire("BAG_UPDATE_DELAYED")
	Mock.RunTimers()
	eq(ns.snapshot.generation, gen, "nothing in combat")
	eq(ns.ScanNow("test"), nil, "ScanNow refuses in combat")
	state.combat = false
	Mock.Fire("PLAYER_REGEN_ENABLED")
	Mock.RunTimers()
	eq(ns.snapshot.generation, gen + 1, "scanned after combat")
end)

test("quest and level events rescan", function()
	local ns = Mock.Login()
	for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "QUEST_REMOVED", "PLAYER_LEVEL_UP", "SKILL_LINES_CHANGED" }) do
		local gen = ns.snapshot.generation
		Mock.Fire(event)
		Mock.RunTimers()
		eq(ns.snapshot.generation, gen + 1, event)
	end
end)

test("legacy container functions are used when C_Container is missing", function()
	local state = Mock.DefaultState()
	state.apis["C_Container.GetContainerNumSlots"] = false
	state.apis["C_Container.GetContainerItemInfo"] = false
	state.legacyContainer = true
	Mock.Put(state, 0, 1, 2589, 5, LINEN)
	local ns = Mock.Login(state)
	eq(#ns.snapshot.stacks, 1)
	eq(ns.Compat.paths.NumSlots, "legacy")
	eq(ns.Compat.paths.SlotItem, "legacy")
end)

test("missing APIs leave an empty scan and a report, not an error", function()
	local state = Mock.DefaultState()
	state.apis["C_Container.GetContainerNumSlots"] = false
	state.apis["C_Container.GetContainerItemInfo"] = false
	state.apis["C_QuestLog.GetNumQuestLogEntries"] = false
	Mock.Put(state, 0, 1, 2589, 5, LINEN)
	local ns = Mock.Login(state)
	eq(#ns.snapshot.stacks, 0)
	eq(ns.Compat.paths.NumSlots, "missing")
	eq(ns.Compat.paths.QuestLog, "missing")
	local report = ns.Diagnostics.Report(ns.snapshot)
	has(report, "MISSING C_Container.GetContainerNumSlots")
	has(report, "NumSlots: missing")
end)

test("character facts and profession ranks are read", function()
	local state = Mock.DefaultState()
	state.skills = { [182] = 225, [2944] = 230, [185] = 1 }
	local ns = Mock.Login(state)
	local c = ns.snapshot.character
	eq(c.level, 50)
	eq(c.classFile, "SHAMAN")
	eq(c.raceID, 2)
	eq(c.faction, "Horde")
	eq(c.skills[182].rank, 225)
	eq(c.skills[2944].rank, 230)
end)

-- ---------------------------------------------------------------- quest log

test("objective text is read in both word orders", function()
	local ns = Mock.Boot()
	local P = ns.Compat.ParseObjective
	local name, have, need = P("Gnoll Paw: 3/8")
	eq(name, "Gnoll Paw")
	eq(have, 3)
	eq(need, 8)
	name, have, need = P("3/8 Gnoll Paw")
	eq(name, "Gnoll Paw")
	eq(have, 3)
	eq(need, 8)
	eq(P("Speak with Thrall"), nil, "no count")
	eq(P(nil), nil)
end)

test("quest log lists quests, skips headers, and maps item objectives", function()
	local state = Mock.DefaultState()
	state.quests = {
		{ isHeader = true, title = "The Barrens", questID = 0 },
		{ questID = 852, title = "Hezrul's Head", level = 25, objectives = {
			{ text = "Hezrul's Head: 0/1", type = "item", finished = false, numFulfilled = 0, numRequired = 1 },
		} },
		{ questID = 90012, title = "A Forever Quest", level = 48, complete = true, objectives = {
			{ text = "4/4 Riverglade Reed", type = "item", finished = true, numFulfilled = 4, numRequired = 4 },
			{ text = "Bristleback slain: 5/5", type = "monster", finished = true },
		} },
	}
	local ns = Mock.Login(state)
	local log = ns.snapshot.questLog
	eq(#log.quests, 2, "headers skipped")
	eq(log.quests[2].isComplete, true)
	eq(log.objectiveItems["hezrul's head"].questID, 852)
	eq(log.objectiveItems["riverglade reed"].need, 4)
	eq(log.objectiveItems["bristleback slain"], nil, "kill objectives are not items")
end)

test("quest starters are recorded from the client's slot flags", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 6000, 1, SCROLL, { startsQuest = 1234, questItem = true })
	local ns = Mock.Login(state)
	eq(ns.snapshot.stacks[1].quest.questID, 1234)
	eq(ns.snapshot.stacks[1].quest.isQuestItem, true)
end)

-- ---------------------------------------------------------------- export

test("export lists items and quests with client details, without name or realm", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 2589, 5, LINEN)
	Mock.Put(state, 0, 2, 6000, 1, SCROLL, { startsQuest = 1234, bound = true })
	state.quests = { { questID = 852, title = "Hezrul's Head", level = 25, objectives = {
		{ text = "Hezrul's Head: 0/1", type = "item" },
	} } }
	local ns = Mock.Login(state)
	local text = ns.Export.Full(ns.snapshot)
	has(text, "interface 16001")
	has(text, "build 71139")
	has(text, "level 50 Orc Shaman (Horde)")
	has(text, "0:1 | 2589 | x5 | common | Trade Goods/Cloth | unbound | - | 13c | Linen Cloth")
	has(text, "0:2 | 6000 | x1")
	has(text, "| bound | starts 1234 |")
	has(text, "[25] 852 Hezrul's Head")
	has(text, "[ ] Hezrul's Head: 0/1")
	hasnt(text, "GetRealmName")
end)

test("export tells quest-class items apart from items a current quest wants", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 17191, 1, { name = "Scepter of Celebras", quality = 3, classID = 12 }, { bound = true })
	Mock.Put(state, 0, 2, 3917, 1, { name = "Singing Blue Crystal", quality = 1, classID = 12 }, { questItem = true })
	local ns = Mock.Login(state)
	local text = ns.Export.Full(ns.snapshot)
	has(text, "| quest class | 0c | Scepter of Celebras")
	has(text, "| for a quest | 0c | Singing Blue Crystal")
end)

test("export escapes the | character", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 7000, 1, { name = "Odd|Name", quality = 1, sellPrice = 1 })
	local ns = Mock.Login(state)
	has(ns.Export.Full(ns.snapshot), "Odd||Name")
end)

test("money reads as gold, silver and copper", function()
	local ns = Mock.Boot()
	eq(ns.Export.Money(12345), "1g 23s 45c")
	eq(ns.Export.Money(205), "2s 5c")
	eq(ns.Export.Money(7), "7c")
	eq(ns.Export.Money(nil), "?")
end)

test("export notes items still loading", function()
	local state = Mock.DefaultState()
	state.items[5000] = { name = "Slow Item", loaded = false }
	Mock.Put(state, 0, 1, 5000, 1, nil)
	local ns = Mock.Login(state)
	local text = ns.Export.Full(ns.snapshot)
	has(text, "(loading)")
	has(text, "Still loading item data for 1 stacks")
end)

-- ---------------------------------------------------------------- diagnostics

test("diagnostics report with no optional addons", function()
	local ns = Mock.Login()
	local report = ns.Diagnostics.Report(ns.snapshot)
	has(report, "Forever detected: yes")
	has(report, "QuestieDB: not loaded")
	has(report, "Auctionator: not loaded")
	has(report, "OK      C_Container.GetContainerItemInfo")
	has(report, "Last error: none")
end)

test("diagnostics report optional addons when present", function()
	local state = Mock.DefaultState()
	state.questie = {
		contractVersion = 5,
		readMode = "baked",
		RequireContract = function(n)
			return n <= 5
		end,
	}
	state.auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() end } } }
	state.baganator = { API = { RegisterCornerWidget = function() end } }
	local ns = Mock.Login(state)
	local report = ns.Diagnostics.Report(ns.snapshot)
	has(report, "QuestieDB: loaded, contract 5, mode baked, needed contract 4: yes")
	has(report, "price by link yes, age by link no")
	has(report, "Baganator: loaded, corner widgets yes")
end)

test("diagnostics survive an addon whose API throws", function()
	local state = Mock.DefaultState()
	state.questie = { RequireContract = function()
		error("boom")
	end }
	local ns = Mock.Login(state)
	has(ns.Diagnostics.Report(ns.snapshot), "needed contract 4: no")
end)

-- ---------------------------------------------------------------- commands

test("/bn prints a summary", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 2589, 5, LINEN)
	Mock.Login(state)
	SlashCmdList.BAGSNASTY("")
	ok(chatHas("1 of 26 bag slots used, 25 free. 1 different items. 0 quests"), "summary line")
end)

test("/bn export opens the copy window with the text selected", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 2589, 5, LINEN)
	Mock.Login(state)
	SlashCmdList.BAGSNASTY("export")
	local window = _G.BagsNastyTextWindow
	ok(window and window.shown, "window shown")
	has(_G.BagsNastyTextWindowText.text, "Linen Cloth")
	ok(_G.BagsNastyTextWindowText.highlighted, "text selected for copying")
	local listed = false
	for _, name in ipairs(UISpecialFrames) do
		listed = listed or name == "BagsNastyTextWindow"
	end
	ok(listed, "Escape closes it")
end)

test("/bn diag opens diagnostics, even in combat", function()
	local state = Mock.DefaultState()
	Mock.Login(state)
	state.combat = true
	SlashCmdList.BAGSNASTY("diag")
	has(_G.BagsNastyTextWindowText.text, "diagnostics")
end)

test("/bn export in combat shows the last scan without reading the bags", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 2589, 5, LINEN)
	local ns = Mock.Login(state)
	local gen = ns.snapshot.generation
	state.combat = true
	Mock.Put(state, 0, 2, 3300, 3, FANG)
	SlashCmdList.BAGSNASTY("export")
	eq(ns.snapshot.generation, gen, "no scan in combat")
	has(_G.BagsNastyTextWindowText.text, "Linen Cloth")
	hasnt(_G.BagsNastyTextWindowText.text, "Broken Fang")
end)

test("/bn debug toggles debug messages", function()
	Mock.Login()
	SlashCmdList.BAGSNASTY("debug on")
	eq(BagsNastyDB.debug, true)
	SlashCmdList.BAGSNASTY("debug off")
	eq(BagsNastyDB.debug, false)
end)

test("unknown command shows help", function()
	Mock.Login()
	SlashCmdList.BAGSNASTY("frobnicate")
	ok(chatHas("Unknown command"), "unknown")
	ok(chatHas("/bn export"), "help")
end)


-- ---------------------------------------------------------------- keyring and bank

local function BankState()
	local state = Mock.DefaultState()
	state.bags[6] = { size = 28, family = 0, slots = {} }
	state.bags[12] = { size = 98, family = 0, slots = {} } -- warband tab: never read
	state.bags[-4] = { size = 7, family = 0, slots = {} } -- bank bag slots: never read
	state.purchasedTabs = { 6 }
	Mock.Put(state, 6, 3, 2589, 20, LINEN)
	Mock.Put(state, 12, 1, 3300, 1, FANG)
	Mock.Put(state, -4, 1, 3300, 1, FANG)
	return state
end

test("keyring is scanned and kept out of bag capacity", function()
	local state = Mock.DefaultState()
	state.bags[-1] = { size = 8, family = 0, slots = {} }
	Mock.Put(state, -1, 2, 5396, 1, { name = "Key to Searing Gorge", quality = 1, sellPrice = 0 })
	local ns = Mock.Login(state)
	local snap = ns.snapshot
	eq(#snap.stacks, 1)
	eq(snap.stacks[1].location, "keyring")
	eq(snap.capacity.total, 26, "keyring not counted as bag space")
	has(ns.Export.Full(snap), "key:2 | 5396")
end)

test("a bank never opened reads as not seen, never as empty", function()
	local ns = Mock.Login(BankState())
	eq(ns.snapshot.bank.status, "unseen")
	eq(#ns.snapshot.bank.stacks, 0)
	has(ns.Export.Full(ns.snapshot), "Bank: not seen yet")
	SlashCmdList.BAGSNASTY("")
	ok(chatHas("Bank: not seen yet"), "summary says so")
end)

test("opening the bank reads the character's bank tabs only", function()
	local ns = Mock.Login(BankState())
	Mock.Fire("BANKFRAME_OPENED")
	Mock.RunTimers()
	local bank = ns.snapshot.bank
	eq(bank.status, "live")
	eq(#bank.stacks, 1, "warband tab and bank bag slots are skipped")
	eq(bank.stacks[1].bag, 6)
	eq(bank.stacks[1].location, "bank")
	eq(bank.stacks[1].item.name, "Linen Cloth")
	eq(bank.capacity.total, 28)
	eq(ns.snapshot.capacity.total, 26, "bank not counted as bag space")
	eq(ns.Compat.paths.BankBags, "tabs")
	has(ns.Export.Full(ns.snapshot), "Bank: open now. 28 slots, 1 used, 27 free.")
end)

test("after the bank closes, the saved copy is shown with when it was seen", function()
	local ns = Mock.Login(BankState())
	Mock.Fire("BANKFRAME_OPENED")
	Mock.RunTimers()
	Mock.Fire("BANKFRAME_CLOSED")
	Mock.Fire("BAG_UPDATE_DELAYED")
	Mock.RunTimers()
	local bank = ns.snapshot.bank
	eq(bank.status, "saved")
	eq(#bank.stacks, 1)
	eq(bank.stacks[1].count, 20)
	eq(bank.stacks[1].item.name, "Linen Cloth", "facts filled in again")
	ok(type(bank.seenAt) == "number", "seen time kept")
	has(ns.Export.Full(ns.snapshot), "Bank: as last seen ")
	has(ns.Export.Full(ns.snapshot), "6:3 | 2589 | x20")
end)

test("the saved bank survives a reload and is kept per character", function()
	local state = BankState()
	Mock.Login(state)
	Mock.Fire("BANKFRAME_OPENED")
	Mock.RunTimers()
	local saved = BagsNastyDB
	ok(saved.chars["Thrallson-Testrealm"].bank, "saved under Name-Realm")
	local state2 = Mock.DefaultState()
	state2.savedDB = saved
	local ns = Mock.Login(state2)
	eq(ns.snapshot.bank.status, "saved")
	eq(#ns.snapshot.bank.stacks, 1)
	state2 = Mock.DefaultState()
	state2.savedDB = saved
	state2.name = "Altchar"
	ns = Mock.Login(state2)
	eq(ns.snapshot.bank.status, "unseen", "another character's bank is not shown")
end)

test("saved bank items the client has not loaded wait for their data", function()
	local state = BankState()
	Mock.Login(state)
	Mock.Fire("BANKFRAME_OPENED")
	Mock.RunTimers()
	local state2 = Mock.DefaultState()
	state2.savedDB = BagsNastyDB
	state2.items[2589] = { name = "Linen Cloth", quality = 1, sellPrice = 13, loaded = false }
	local ns = Mock.Login(state2)
	eq(ns.snapshot.bank.stacks[1].loaded, false)
	ok(ns.snapshot.waiting[2589], "waiting")
	state2.items[2589].loaded = true
	Mock.Fire("GET_ITEM_INFO_RECEIVED", 2589, true)
	Mock.RunTimers()
	eq(ns.snapshot.bank.stacks[1].item.name, "Linen Cloth")
end)

test("older bank layout (bank slots plus bank bags) is read when there are no tabs", function()
	local state = Mock.DefaultState()
	state.enum = { BagIndex = { Backpack = 0 } }
	state.bankContainer = -1
	state.numBankBagSlots = 2
	state.bags[-1] = { size = 24, family = 0, slots = {} }
	state.bags[6] = { size = 10, family = 0, slots = {} }
	Mock.Put(state, -1, 1, 2589, 3, LINEN)
	Mock.Put(state, 6, 1, 3300, 2, FANG)
	local ns = Mock.Login(state)
	Mock.Fire("BANKFRAME_OPENED")
	Mock.RunTimers()
	eq(ns.Compat.paths.BankBags, "legacy")
	eq(#ns.snapshot.bank.stacks, 2)
end)

test("no bank is saved when the character's name is not known yet", function()
	local state = BankState()
	state.name = "Unknown"
	local ns = Mock.Login(state)
	Mock.Fire("BANKFRAME_OPENED")
	Mock.RunTimers()
	eq(ns.snapshot.bank.status, "live")
	eq(BagsNastyDB.chars, nil, "nothing saved")
end)

test("bank slot changes rescan", function()
	local ns = Mock.Login(BankState())
	local gen = ns.snapshot.generation
	Mock.Fire("PLAYERBANKSLOTS_CHANGED")
	Mock.RunTimers()
	eq(ns.snapshot.generation, gen + 1)
end)

test("diagnostics list keyring and bank details", function()
	local ns = Mock.Login(BankState())
	local report = ns.Diagnostics.Report(ns.snapshot)
	has(report, "keyring: none found")
	has(report, "bank: unseen, 0 stacks")
	has(report, "bank bag ids the client offers: 6, 7, 8, 9, 10, 11")
end)

-- ---------------------------------------------------------------- quest assessment

local SEED = { name = "Seed of Life", quality = 1, sellPrice = 0, classID = 12, typeName = "Quest", subtypeName = "Quest" }
local BOOK = { name = "Arcanic Systems Manual", quality = 1, sellPrice = 0, classID = 5, typeName = "Reagent",
	subtypeName = "Reagent" }
local TOKEN = { name = "Dented Token", quality = 1, sellPrice = 0, classID = 12, typeName = "Quest", subtypeName = "Quest" }
local TROPHY = { name = "Tusk Trophy", quality = 1, sellPrice = 40, classID = 15, typeName = "Miscellaneous",
	subtypeName = "Other" }
local LETTER = { name = "Sealed Letter", quality = 1, sellPrice = 0, classID = 12, typeName = "Quest", subtypeName = "Quest" }

-- QuestieDB data for the quest tests. Field shapes follow QuestieDB's quest, item and NPC keys.
local function QuestWorld()
	local state = Mock.DefaultState()
	state.level = 49
	state.areas = { [1497] = "Undercity", [1519] = "Stormwind City", [17] = "The Barrens" }
	state.factions = { [68] = "Undercity" }
	state.questieData = {
		quests = {
			[7066] = { name = "Seed of Life", questLevel = 52, requiredLevel = 45, objectives = { nil, nil, { { 17760 } } },
				finishedBy = { { 3516 } } },
			[78145] = { name = "Arcanic Systems Manual", questLevel = 20, requiredLevel = 1,
				objectives = { nil, nil, { { 209847 } } }, finishedBy = { { 211022, 211033 } },
				reputationReward = { { 68, 250 } } },
			[1001] = { name = "Tokens of the Past", questLevel = 30, objectives = { nil, nil, { { 5001 } } } },
			[1002] = { name = "Old Trophies", questLevel = 30, objectives = { nil, nil, { { 5002 } } } },
			[1003] = { name = "Daily Tokens", questLevel = 45, objectives = { nil, nil, { { 5003 } } },
				questFlags = 4096 },
			[1004] = { name = "Alliance Only", questLevel = 45, requiredRaces = 1, objectives = { nil, nil, { { 5004 } } } },
			[1005] = { name = "Path A", questLevel = 45, exclusiveTo = { 1006 }, objectives = { nil, nil, { { 5005 } } } },
			[1006] = { name = "Path B", questLevel = 45, exclusiveTo = { 1005 } },
			[635] = { name = "Crystal in the Mountains", questLevel = 35, startedBy = { nil, nil, { 4614 } },
				sourceItemId = 4614 },
			[1008] = { name = "A Gift of Gear", questLevel = 30, startedBy = { nil, nil, { 5008 } } },
			[3517] = { name = "Stealing Knowledge", questLevel = 52, objectives = { nil, nil, { { 10538 } } } },
			[3518] = { name = "Delivery to Magatha", questLevel = 52, sourceItemId = 10538, preQuestSingle = { 3517 },
				finishedBy = { { 4046 } } },
			[1011] = { name = "Gahz'ridian", questLevel = 46, sourceItemId = 5011, objectives = { nil, nil, { { 8072 } } } },
			[7067] = { name = "The Pariah's Instructions", questLevel = 48, objectives = { nil, nil, { { 17758 } } },
				sourceItemId = 17781, requiredSourceItems = { 17757, 17761, 17762, 17763, 17764, 17765 } },
			[1020] = { name = "Cloth Turn-in", questLevel = 30, questFlags = 4096, objectives = { nil, nil, { { 4338 } } } },
			[1021] = { name = "Shredder Parts", questLevel = 40, objectives = { nil, nil, { { 3575 } } } },
			[1010] = { name = "Shaman Calling", questLevel = 30, requiredClasses = 64, objectives = { nil, nil, { { 5010 } } } },
			[1007] = { name = "A Sealed Letter", questLevel = 48, startedBy = { nil, nil, { 5007 } },
				finishedBy = { { 3000 } } },
		},
		items = {},
		npcs = {
			[3516] = { name = "Arch Druid Fandral Staghelm", zoneID = 1657, spawns = {}, friendlyToFaction = "A" },
			[211022] = { name = "Owen Thadd", subName = "Librarian", zoneID = 1497,
				spawns = { [1497] = { { 73.2, 33.6 } } }, friendlyToFaction = "H" },
			[211033] = { name = "Garion Wendell", subName = "Librarian", zoneID = 1519,
				spawns = { [1519] = { { 52.6, 72.4 } } }, friendlyToFaction = "A" },
			[4046] = { name = "Magatha Grimtotem", subName = "Elder Crone", zoneID = 1638,
				spawns = { [1638] = { { 70.2, 31.4 } } }, friendlyToFaction = "H" },
			[3000] = { name = "Gruff Courier", zoneID = 17, spawns = { [17] = { { 51.0, 30.2 } } }, friendlyToFaction = "AH" },
		},
	}
	return state
end

local function Verdict(ns, itemID)
	local a = ns.snapshot.assessment
	return a and a.byItem[itemID]
end

test("quest index builds in slices after login and triggers a fresh assessment", function()
	local state = QuestWorld()
	for id = 20000, 20600 do
		state.questieData.quests[id] = { name = "Filler " .. id, questLevel = 10 }
	end
	local ns = Mock.Login(state)
	eq(ns.QuestData.index.state, "ready")
	eq(ns.QuestData.index.position, ns.QuestData.index.total)
	ok(ns.QuestData.index.byItem[209847], "book linked to its quest")
	eq(ns.snapshot.assessment.quest.state, "ready", "assessment ran after the index was ready")
end)

test("an item in the bank for an active quest: keep it and take it out", function()
	local state = QuestWorld()
	state.bags[6] = { size = 28, family = 0, slots = {} }
	state.purchasedTabs = { 6 }
	Mock.Put(state, 6, 1, 17760, 1, SEED)
	state.quests = { { questID = 7066, title = "Seed of Life", level = 52, objectives = {
		{ text = "Seed of Life: 0/1", type = "item", finished = false },
	} } }
	local ns = Mock.Login(state)
	Mock.Fire("BANKFRAME_OPENED")
	Mock.RunTimers()
	local v = Verdict(ns, 17760)
	eq(v.action, "KEEP")
	eq(v.location, "bank")
	ok(v.takeFromBank, "take it from the bank")
	local info = ns.Assess.Explain(v)
	has(info.why, "Seed of Life")
	has(table.concat(info.lines, "\n"), "In bank")
	-- Seen later from the saved copy: still keep, still in the bank.
	Mock.Fire("BANKFRAME_CLOSED")
	ns.ScanNow("test")
	eq(ns.snapshot.bank.status, "saved")
	eq(Verdict(ns, 17760).action, "KEEP")
	ok(Verdict(ns, 17760).takeFromBank)
end)

test("an outleveled library book reads review and says who takes it, with the reward", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 209847, 1, BOOK, { bound = true })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 209847)
	eq(v.action, "REVIEW")
	eq(v.decidedBy, "QUEST_OUTLEVELED")
	local info = ns.Assess.Explain(v)
	has(info.why, "Used for low level quest:\n|cff808080[20] Arcanic Systems Manual|r")
	local extra = table.concat(info.lines, "\n")
	has(extra, "Owen Thadd\nUndercity 73.2, 33.6")
	has(extra, "+ 250 Undercity rep")
	hasnt(extra, "Garion Wendell", "Horde gets the Horde librarian")
end)

test("the same book is kept while its quest is still at your level, and Alliance gets Stormwind", function()
	local state = QuestWorld()
	state.level = 22
	state.faction = "Alliance"
	state.race = { "Human", "Human", 1 }
	Mock.Put(state, 0, 1, 209847, 1, BOOK, { bound = true })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 209847)
	eq(v.action, "KEEP")
	eq(v.decidedBy, "FUTURE_QUEST_REQUIRED")
	has(table.concat(ns.Assess.TurninLine(v), "\n"), "Garion Wendell\nStormwind City")
end)

test("outleveled means grey in the quest log, nothing else", function()
	local function At(questLevel)
		local state = QuestWorld()
		state.questieData.quests[78145].questLevel = questLevel
		Mock.Put(state, 0, 1, 209847, 1, BOOK, { bound = true })
		local ns = Mock.Login(state)
		local v = Verdict(ns, 209847)
		return v, ns.Assess.Explain(v)
	end
	-- The test character is 49: green down to 39, grey from 38.
	eq(At(39).decidedBy, "FUTURE_QUEST_REQUIRED", "level 39 is still green at 49")
	eq(At(38).decidedBy, "QUEST_OUTLEVELED", "level 38 is grey at 49")
	-- QuestieDB writes -1 for a quest at your own level: never outleveled, no "[-1]".
	local v, info = At(-1)
	eq(v.decidedBy, "FUTURE_QUEST_REQUIRED")
	hasnt(info.why, "[-1]")
	has(info.why, "\"Arcanic Systems Manual\"")
	v, info = At(0)
	eq(v.decidedBy, "FUTURE_QUEST_REQUIRED")
	hasnt(info.why, "[0]")
end)

test("outleveled can be turned off", function()
	local state = QuestWorld()
	state.savedDB = { version = 1, outleveledThreshold = 0 }
	Mock.Put(state, 0, 1, 209847, 1, BOOK, { bound = true })
	local ns = Mock.Login(state)
	eq(Verdict(ns, 209847).action, "KEEP")
end)

test("quest items are trash once their quest is done; other items are not", function()
	local state = QuestWorld()
	state.completed = { [1001] = true, [1002] = true }
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	Mock.Put(state, 0, 2, 5002, 1, TROPHY, { bound = true })
	state.items[5003] = nil
	local ns = Mock.Login(state)
	eq(Verdict(ns, 5001).action, "DISCARD")
	eq(Verdict(ns, 5001).confidence, "High")
	has(ns.Assess.Explain(Verdict(ns, 5001)).why, "Quest complete:\n|cff808080[30] Tokens of the Past|r\nThrow away.")
	has(ns.Assess.Explain(Verdict(ns, 5002)).why, "Vendor.")
	eq(Verdict(ns, 5002).action, "VENDOR", "bound, sells: vendor, not discard")
	eq(Verdict(ns, 5002).confidence, "Medium")
end)

test("a finished quest's soulbound item is trash even when not filed as a quest item", function()
	local state = QuestWorld()
	state.completed = { [635] = true, [1008] = true }
	Mock.Put(state, 0, 1, 4614, 1, { name = "Pendant of Myzrael", quality = 2, sellPrice = 0, classID = 4,
		equipLoc = "INVTYPE_NECK", reqLevel = 30 }, { bound = true })
	Mock.Put(state, 0, 2, 5008, 1, { name = "Gifted Ring", quality = 2, sellPrice = 0, classID = 4 },
		{ bound = true })
	state.items[5008].equipLoc = "INVTYPE_FINGER"
	state.items[5008].reqLevel = 44
	local ns = Mock.Login(state)
	local v = Verdict(ns, 4614)
	eq(v.action, "DISCARD")
	has(ns.Assess.Explain(v).why, "Quest complete:\n|cff808080[35] Crystal in the Mountains|r\nLevel 30 (low) gear. Throw away.")
	eq(Verdict(ns, 5008).action, "REVIEW", "gear near your level is your call")
	eq(ns.Assess.Explain(Verdict(ns, 5008)).why, "Quest complete:\n|cff808080[30] A Gift of Gear|r")
end)

local function AuctionatorWith(prices)
	local function Price(_, id)
		return prices[id] and prices[id][1]
	end
	local function Age(_, id)
		return prices[id] and prices[id][2]
	end
	return { API = { v1 = { GetAuctionPriceByItemID = Price, GetAuctionAgeByItemID = Age } } }
end

test("a tradable non-quest item whose quest is done reads sell, on auction when it pays", function()
	local state = QuestWorld()
	state.completed = { [1002] = true }
	Mock.Put(state, 0, 1, 5002, 1, TROPHY, { bound = false })
	local ns = Mock.Login(state)
	eq(Verdict(ns, 5002).action, "VENDOR")
	has(ns.Assess.Explain(Verdict(ns, 5002)).why, "Quest complete:\n|cff808080[30] Old Trophies|r\nVendor.")
	state.auctionator = AuctionatorWith({ [5002] = { 100000, 0 } })
	ns = Mock.Login(state)
	has(ns.Assess.Explain(Verdict(ns, 5002)).why, "Quest complete:\n|cff808080[30] Old Trophies|r\nAuction.")
end)

test("repeatable quests keep their items", function()
	local state = QuestWorld()
	state.completed = { [1003] = true }
	Mock.Put(state, 0, 1, 5003, 5, TOKEN)
	local ns = Mock.Login(state)
	eq(Verdict(ns, 5003).action, "KEEP")
	eq(Verdict(ns, 5003).decidedBy, "REPEATABLE_QUEST")
end)

test("a quest for another race reads review, never discard", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 5004, 1, TOKEN)
	local ns = Mock.Login(state)
	eq(Verdict(ns, 5004).action, "REVIEW")
	eq(Verdict(ns, 5004).decidedBy, "QUEST_NOT_FOR_YOU")
end)

test("a quest closed by the other path you took frees its item", function()
	local state = QuestWorld()
	state.completed = { [1006] = true }
	Mock.Put(state, 0, 1, 5005, 1, TOKEN)
	local ns = Mock.Login(state)
	local v = Verdict(ns, 5005)
	eq(v.action, "DISCARD")
	has(ns.Assess.Explain(v).why, "Cannot complete quest:\n|cff40c040[45] Path A|r\nYou took another quest that rules it out. Throw away.")
end)

test("an item that starts a quest says use it, and who to bring it to", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 5007, 1, LETTER, { startsQuest = 1007 })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 5007)
	eq(v.action, "USE")
	has(ns.Assess.Explain(v).why, "Starts quest:\n|cffffd100[48] A Sealed Letter|r\nRight-click it to begin.")
	has(table.concat(ns.Assess.TurninLine(v), "\n"), "Gruff Courier\nThe Barrens 51.0, 30.2")
end)

test("without QuestieDB quest items read review and nothing is discarded", function()
	local state = Mock.DefaultState()
	state.completed = { [1001] = true }
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	local ns = Mock.Login(state)
	eq(ns.QuestData.index.state, "unavailable")
	local v = Verdict(ns, 5001)
	eq(v.action, "REVIEW")
	eq(v.decidedBy, "QUEST_DATA_UNAVAILABLE")
	has(ns.Assess.Explain(v).why, "Unknown quest item")
end)

test("while the quest index is loading nothing is discarded", function()
	local state = QuestWorld()
	state.completed = { [1001] = true }
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	local ns = Mock.Boot(state)
	Mock.Fire("PLAYER_LOGIN")
	eq(ns.QuestData.index.state, "building")
	ns.ScanNow("test")
	eq(Verdict(ns, 5001).action, "REVIEW")
	eq(Verdict(ns, 5001).decidedBy, "QUEST_INDEX_PENDING")
	Mock.RunTimers()
	eq(Verdict(ns, 5001).action, "DISCARD", "decided once the index is ready")
end)

test("the quest log keeps a Forever quest item QuestieDB does not know", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 7001, 4, { name = "Riverglade Reed", quality = 1, sellPrice = 0, classID = 12 })
	state.quests = { { questID = 90012, title = "A Forever Quest", level = 48, objectives = {
		{ text = "4/4 Riverglade Reed", type = "item", finished = true },
	} } }
	local ns = Mock.Login(state)
	local v = Verdict(ns, 7001)
	eq(v.action, "KEEP")
	eq(v.decidedBy, "QUEST_LOG_OBJECTIVE")
	has(ns.Assess.Explain(v).why, "\"A Forever Quest\" (4/4)")
end)

test("grey junk reads vendor and plain items get no verdict", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 3300, 3, FANG)
	Mock.Put(state, 0, 2, 2589, 20, LINEN)
	local ns = Mock.Login(state)
	eq(Verdict(ns, 3300).action, "VENDOR")
	eq(Verdict(ns, 2589), nil)
	eq(ns.snapshot.assessment.counts.none, 1)
end)

test("sell says auction house only when Auctionator's recent price clearly beats the vendor", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 3300, 3, FANG) -- vendor 5c
	Mock.Put(state, 0, 2, 3301, 1, { name = "Head Rag", quality = 0, sellPrice = 228 })
	Mock.Put(state, 0, 3, 3302, 1, { name = "Old Rag", quality = 0, sellPrice = 100 })
	Mock.Put(state, 0, 4, 3303, 1, { name = "Thin Rag", quality = 0, sellPrice = 100 })
	state.auctionator = AuctionatorWith({
		[3300] = { 50, 10 }, -- worth more, but the price is 10 days old
		[3301] = { 467, 0 }, -- worth about twice the vendor price, seen today
		[3302] = { 140, 1 }, -- worth a little more, not enough after the cut
	})
	local ns = Mock.Login(state)
	has(ns.Assess.Explain(Verdict(ns, 3301)).why, "Grey item. Sell on auction.")
	eq(ns.Assess.Explain(Verdict(ns, 3301)).label, "Sell")
	has(ns.Assess.Explain(Verdict(ns, 3300)).why, "Grey item. Sell to vendor.")
	has(ns.Assess.Explain(Verdict(ns, 3302)).why, "Grey item. Sell to vendor.")
	has(ns.Assess.Explain(Verdict(ns, 3303)).why, "Grey item. Sell to vendor.")
end)

test("a quest reward no quest needs says which quest gave it, never unknown", function()
	local state = QuestWorld()
	state.questieData.quests[80000] = { name = "Sleep Tight", questLevel = 10 }
	state.questieData.quests[99267] = { name = "An Unfortunate End", questLevel = 30 }
	state.questieData.quests[2843] = { name = "Gnomer-gooooone!", questLevel = 35 }
	state.questieData.items[211527] = { name = "Cozy Sleeping Bag", questRewards = { 80000 } }
	state.questieData.items[280612] = { name = "Night Watchman's Torch", questRewards = { 99267 } }
	state.questieData.items[9173] = { name = "Goblin Transponder", questRewards = { 2843 } }
	state.questieData.items[7001] = { name = "Old Medal", questRewards = { 99267 } }
	Mock.Put(state, 0, 1, 211527, 1, { name = "Cozy Sleeping Bag", quality = 3, sellPrice = 1717, classID = 15,
		subclassID = 0, maxStack = 1, use = "Unfurl a sleeping bag." }, { bound = true })
	Mock.Put(state, 0, 2, 280612, 1, { name = "Night Watchman's Torch", quality = 2, sellPrice = 0, classID = 15,
		subclassID = 0, maxStack = 1, use = "Light the torch." }, { bound = true })
	Mock.Put(state, 0, 3, 9173, 1, { name = "Goblin Transponder", quality = 1, sellPrice = 0, classID = 12,
		maxStack = 1 }, { bound = true })
	Mock.Put(state, 0, 4, 7001, 1, { name = "Old Medal", quality = 1, sellPrice = 0, classID = 15, subclassID = 0,
		maxStack = 1 }, { bound = true })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 211527)
	eq(v.action, "KEEP", "a reward that does something is kept")
	local e = ns.Assess.Explain(v)
	has(e.why, "Reward from quest:\n|c")
	has(e.why, "[10] Sleep Tight")
	has(e.why, "No quest needs it. Keep it for its use.")
	hasnt(e.why, "Unfurl", "never repeats the game's text")
	eq(Verdict(ns, 280612).action, "KEEP")
	has(ns.Assess.Explain(Verdict(ns, 280612)).why, "An Unfortunate End")
	eq(Verdict(ns, 9173).action, "KEEP", "the transponder is a travel item")
	has(ns.Assess.Explain(Verdict(ns, 9173)).why, "travel item")
	eq(Verdict(ns, 7001).action, "REVIEW", "a reward that does nothing: your call")
	has(ns.Assess.Explain(Verdict(ns, 7001)).why, "No quest needs it.")
	eq(ns.Assess.Explain(Verdict(ns, 7001)).label, "Maybe")
end)

test("items no quest needs get the game's own answer: key, learn, open, class item, holiday", function()
	local state = QuestWorld()
	local put = function(slot, id, item, extra)
		item.quality = item.quality or 1
		item.sellPrice = item.sellPrice or 0
		item.maxStack = item.maxStack or 1
		Mock.Put(state, 0, slot, id, 1, item, extra)
	end
	put(1, 7101, { name = "Old Key", classID = 13, subclassID = 0 }, { bound = true })
	put(2, 7102, { name = "Rune of Lacerate", classID = 0, subclassID = 8,
		use = "Teaches you a new Engraving ability." }, { bound = true })
	put(3, 7103, { name = "Rune of Shadowbolts", classID = 0, subclassID = 8, tip = { "Already known" },
		use = "Teaches you a new Engraving ability." }, { bound = true })
	put(4, 7104, { name = "Mechanical Squirrel Box", classID = 15, subclassID = 2, sellPrice = 500,
		tip = { "Already known" }, use = "Teaches you how to summon this companion." })
	put(5, 7105, { name = "Battered Chest", classID = 15, subclassID = 0 }, { loot = true })
	put(6, 7106, { name = "Minor Soulstone", classID = 0, subclassID = 8, tip = { "Conjured Item" } },
		{ bound = true })
	put(7, 7107, { name = "Totem of Wrath", classID = 0, subclassID = 8, tip = { "Classes: Shaman" } },
		{ bound = true })
	put(8, 7108, { name = "Tasty Summer Treat", classID = 15, subclassID = 3 }, { bound = true })
	local ns = Mock.Login(state)
	local function check(id, action, words)
		local v = Verdict(ns, id)
		eq(v and v.action, action, "action for " .. id)
		has(ns.Assess.Explain(v).why, words)
	end
	check(7101, "KEEP", "Key. It may still open something.")
	check(7102, "USE", "Use it to learn.")
	check(7103, "DISCARD", "Already known. Throw away.")
	check(7104, "VENDOR", "Already known. Sell to vendor.")
	check(7105, "USE", "Open it.")
	check(7106, "KEEP", "Class item. Keep it to use.")
	check(7107, "KEEP", "Class item. Keep it to use.")
	check(7108, "KEEP", "Holiday item.")
end)

test("class items for another class: sell when tradable, never keep", function()
	local state = QuestWorld() -- a Shaman
	Mock.Put(state, 0, 1, 213545, 1, { name = "Scroll: PEATCHY ATTAX", quality = 1, sellPrice = 15, classID = 0,
		subclassID = 8, maxStack = 1, tip = { "Classes: Mage" } })
	Mock.Put(state, 0, 2, 7110, 1, { name = "Deadly Poison IV", quality = 1, sellPrice = 0, classID = 0,
		subclassID = 8, maxStack = 20, tip = { "Classes: Rogue, Warlock" } }, { bound = true })
	Mock.Put(state, 0, 3, 7111, 1, { name = "Shared Tome", quality = 1, sellPrice = 0, classID = 0,
		subclassID = 8, maxStack = 1, tip = { "Classes: Mage, Shaman" } }, { bound = true })
	state.auctionator = AuctionatorWith({ [213545] = { 425, 0 } })
	local ns = Mock.Login(state)
	local scroll = Verdict(ns, 213545)
	eq(scroll.action, "VENDOR", "a Mage scroll on a Shaman is for sale")
	eq(ns.Assess.Explain(scroll).why, "Mage item. Not for your class.\nSell on auction.")
	local poison = Verdict(ns, 7110)
	eq(poison.action, "REVIEW", "soulbound, cannot be sold: the player decides")
	eq(ns.Assess.Explain(poison).why, "Rogue, Warlock item. Not for your class.")
	eq(Verdict(ns, 7111).action, "KEEP", "a list that names Shaman is the player's")
end)

test("a Darkmoon card follows its deck to the Faire turn-in", function()
	local state = QuestWorld()
	state.questieData.quests[7929] = { name = "Elementals Deck", questLevel = 60, startedBy = { nil, nil, { 19267 } },
		objectives = { nil, nil, { { 19267 } } } }
	Mock.Put(state, 0, 1, 19270, 1, { name = "Three of Elementals", quality = 1, sellPrice = 0, classID = 12,
		maxStack = 1 })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 19270)
	ok(v.action ~= nil, "a verdict, not unknown")
	hasnt(ns.Assess.Explain(v).why, "Unknown quest item")
end)

test("a quest that names the item only in its text still counts", function()
	local state = QuestWorld()
	state.questieData.quests[582] = { name = "Headhunting", questLevel = 48,
		objectivesText = { "Bring 20 Shrunken Heads to Nimboya at the Grom'gol Base Camp." } }
	state.questieData.quests[594] = { name = "Message in a Bottle", questLevel = 30 }
	Mock.Put(state, 0, 1, 1532, 3, { name = "Shrunken Head", quality = 1, sellPrice = 0, classID = 12, maxStack = 20 },
		{ bound = true })
	Mock.Put(state, 0, 2, 6307, 1, { name = "Message in a Bottle", quality = 1, sellPrice = 0, classID = 15,
		subclassID = 0, maxStack = 1 })
	Mock.Put(state, 0, 3, 235517, 1, { name = "Torch", quality = 1, sellPrice = 0, classID = 15, subclassID = 0,
		maxStack = 1 })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 1532)
	eq(v.action, "KEEP", "not started yet: keep")
	has(ns.Assess.Explain(v).why, "Headhunting")
	has(ns.Assess.Explain(Verdict(ns, 6307)).why, "Message in a Bottle")
	has(ns.Assess.Explain(Verdict(ns, 235517)).why, "No quest needs it.", "short names and other items never match by text")
end)

test("supply crates follow the sealed crate to its delivery quest", function()
	local state = QuestWorld()
	state.questieData.quests[91900] = { name = "A Sealed Crate", questLevel = 60, questFlags = 4096,
		objectives = { nil, nil, { { 248766 } } } }
	Mock.Put(state, 0, 1, 248709, 1, { name = "Waylaid Crate: Expert Ingots", quality = 2, sellPrice = 0, classID = 0,
		subclassID = 8, maxStack = 5, use = "Fill the crate with any bundle from the following list." })
	Mock.Put(state, 0, 2, 248777, 1, { name = "Sealed Expert Crate", quality = 1, sellPrice = 0, classID = 15,
		subclassID = 0, maxStack = 5 }, { bound = true })
	local ns = Mock.Login(state)
	for _, id in ipairs({ 248709, 248777 }) do
		local v = Verdict(ns, id)
		eq(v and v.action, "KEEP", "crate " .. id .. " is kept for the delivery")
		has(ns.Assess.Explain(v).why, "A Sealed Crate")
	end
end)

test("sell says vendor without Auctionator", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 3301, 1, { name = "Head Rag", quality = 0, sellPrice = 228 })
	local ns = Mock.Login(state)
	has(ns.Assess.Explain(Verdict(ns, 3301)).why, "Grey item. Sell to vendor.")
end)

test("a retired quest item (objective removed by Blizzard) reads Sell", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 10450, 5, { name = "Undamaged Hippogryph Feather", quality = 1, sellPrice = 396,
		classID = 12 }, { bound = false })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 10450)
	eq(v.action, "VENDOR")
	eq(ns.Assess.Explain(v).why, "No quest uses it anymore.\nSell to vendor.")
	Mock.Put(state, 0, 2, 527, 1, { name = "Deprecated Gnoll War Beads", quality = 1, sellPrice = 0, classID = 12 },
		{ bound = true })
	ns.ScanNow("test")
	Mock.RunTimers()
	v = Verdict(ns, 527)
	eq(v.action, "DISCARD", "a placeholder with no price")
	eq(ns.Assess.Explain(v).why, "No quest uses it anymore.\nThrow away.")
end)

test("Season of Discovery mission papers link to their mission quest by name", function()
	local state = QuestWorld()
	state.questieData.quests[81733] = { name = "Duskwood Mission IV: Ogre Intelligence", questLevel = 27, requiredLevel = 23 }
	Mock.Put(state, 0, 1, 219968, 1, { name = "Nightmare Incursions: Duskwood Mission IV", quality = 1, sellPrice = 0,
		classID = 12, reqLevel = 23 }, { bound = true })
	Mock.Put(state, 0, 2, 219984, 1, { name = "Deputization Authorization: Duskwood Mission IV", quality = 2,
		sellPrice = 0, classID = 12 }, { bound = true })
	local ns = Mock.Login(state)
	local links = ns.QuestData.LinksFor(219968, nil, 0, "Nightmare Incursions: Duskwood Mission IV", true)
	eq(links[1][1], 81733)
	eq(links[1][2], "starts")
	eq(ns.QuestData.LinksFor(219984, nil, 0, "Deputization Authorization: Duskwood Mission IV", true)[1][2], "use")
	hasnt(ns.Assess.Explain(Verdict(ns, 219968)).why, "Unknown quest item")
	hasnt(ns.Assess.Explain(Verdict(ns, 219984)).why, "Unknown quest item")
end)

test("hand-checked quest items say what they are for", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 19939, 1, { name = "Gri'lek's Blood", quality = 2, sellPrice = 0, classID = 12 }, { bound = true })
	Mock.Put(state, 0, 2, 191550, 1, { name = "Book of Deathstones: Mask of Death", quality = 1, sellPrice = 0,
		classID = 12 }, { bound = true })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 19939)
	eq(v.action, "KEEP")
	eq(ns.Assess.Explain(v).why, "Piece of a Zul'Gurub class trinket.\nCombine with a Punctured Voodoo Doll.")
	v = Verdict(ns, 191550)
	eq(v.action, "DISCARD", "Season of Mastery book: no Forever quest")
	eq(ns.QuestData.LinksFor(13536)[1][1], 5321, "Horn of Awakening: The Sleeper Has Awakened")
end)

test("a hand-checked item to sell says so with the vendor line", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 20541, 3, { name = "Decoded Twilight Text", quality = 1, sellPrice = 500, classID = 12 },
		{ bound = false })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 20541)
	eq(v.action, "VENDOR")
	eq(ns.Assess.Explain(v).why, "Twilight's Hammer newsletter to read. No quest uses it.\nSell to vendor.")
end)

test("a Crest of Beckoning follows the Abyssal Crest quest of the Templar it summons", function()
	local ns = Mock.Login(QuestWorld())
	eq(ns.ItemData.summons[20418].drops, 20513, "Crest of Beckoning: Thunder -> Abyssal Crest")
	eq(ns.ItemData.makes[20526], 20418, "the Air scroll makes the Thunder crest")
end)

test("a quest item QuestieDB does not know keeps when it does something", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 9252, 1, { name = "Lower Map Fragment", quality = 1, sellPrice = 62, classID = 12,
		use = "Join together the Lower, Middle and Upper Map Fragments." }, { bound = false })
	Mock.Put(state, 0, 2, 9999, 1, { name = "Odd Trinket", quality = 1, sellPrice = 0, classID = 12 }, { bound = true })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 9252)
	eq(v.action, "KEEP")
	eq(ns.Assess.Explain(v).why, "Unknown quest item", "no repeat of the game's Use: line")
	eq(Verdict(ns, 9999).action, "REVIEW")
	has(ns.Assess.Explain(Verdict(ns, 9999)).why, "Unknown quest item")
end)

test("harvest collects the kinds of items quests hand out, and finishes", function()
	local state = QuestWorld()
	state.items[40] = { name = "Lower Map Fragment", quality = 1, sellPrice = 62, classID = 12, bindType = 0,
		use = "Join together the Lower, Middle and Upper Map Fragments.", spellName = "Create Map", spellID = 11487 }
	state.items[41] = { name = "Linen Cloth", quality = 1, sellPrice = 13, classID = 7 }
	state.items[42] = { name = "Lost Key", quality = 1, classID = 13, loaded = false }
	local ns = Mock.Login(state)
	ns.Harvest.MAX_ID = 50
	ns.Harvest.TIMEOUT = -1 -- the mock clock stands still
	ns.Commands.Run("harvest")
	Mock.RunTimers()
	local h = BagsNastyHarvest
	ok(h.done, "finished")
	eq(h.items[40].name, "Lower Map Fragment")
	eq(h.items[40].spellID, 11487)
	eq(h.items[40].lines[1], "Use: Join together the Lower, Middle and Upper Map Fragments.")
	eq(h.items[41], nil, "trade goods are skipped")
	eq(h.items[42], nil, "never loaded")
	eq(h.missing, 1)
	eq(h.build, "71139")
	ns.Commands.Run("harvest clear")
	eq(BagsNastyHarvest, nil)
end)

test("a piece QuestieDB does not know follows the quest of what it makes (our own list)", function()
	local state = QuestWorld()
	state.questieData.quests[2882] = { name = "Cuergo's Gold", questLevel = 45, startedBy = { nil, nil, { 9254 } },
		finishedBy = { { 3000 } } }
	local FRAGMENT = { name = "Lower Map Fragment", quality = 1, sellPrice = 62, classID = 12,
		use = "Join together the Lower, Middle and Upper Map Fragments." }
	Mock.Put(state, 0, 1, 9252, 1, FRAGMENT, { bound = false })
	local ns = Mock.Login(state)
	eq(ns.QuestData.Product(9252), 9254, "shipped list links the fragment to the map")
	local v = Verdict(ns, 9252)
	eq(v.action, "KEEP")
	local info = ns.Assess.Explain(v)
	has(info.why, "Cuergo's Gold")
	eq(info.lines[1], "Use it to make Cuergo's Treasure Map")
	eq(info.lines[2], nil, "no delivery line for a piece")

	state.completed = { [2882] = true }
	ns = Mock.Login(state)
	eq(Verdict(ns, 9252).action, "DISCARD", "map quest done: the fragments can go")
end)

local function MalletWorld(race)
	local state = QuestWorld()
	state.level = 32
	if race then
		state.race = race
	end
	state.areas[45] = "Arathi Highlands"
	state.questieData.quests[92707] = { name = "The Giant in the Den", questLevel = 33, requiredLevel = 30,
		requiredRaces = 2, startedBy = { nil, nil, { 253711 } }, objectives = { nil, nil, { { 253711 } } },
		finishedBy = { { 3000 } } }
	state.questieData.npcs[218032] = { name = "Witherbark Goliath", minLevel = 35, rank = 1, zoneID = 45,
		spawns = { [45] = { { 68.3, 80.7 } } } }
	Mock.Put(state, 0, 1, 216483, 1, { name = "Witherbark Mallet", quality = 1, sellPrice = 0, classID = 0,
		subclassID = 8, maxStack = 1, use = "Strike the gong inside the Witherbark's den." })
	return state
end

test("a summoning item follows the quest of what the summoned creature drops", function()
	local state = MalletWorld()
	local ns = Mock.Login(state)
	local v = Verdict(ns, 216483)
	eq(v.action, "KEEP")
	local info = ns.Assess.Explain(v)
	has(info.why, "The Giant in the Den")
	eq(info.lines[1], "Summons Witherbark Goliath (level 35 elite)")
	eq(info.lines[2], "Arathi Highlands 68.3, 80.7")
	eq(info.lines[3], nil, "no drops line and no delivery line for the mallet itself")

	state.completed = { [92707] = true }
	ns = Mock.Login(state)
	v = Verdict(ns, 216483)
	eq(v.action, "REVIEW", "quest done, but the Goliath still drops loot")
	has(ns.Assess.Explain(v).why, "Used for summon during completed quest:\n|cffffd100[33] The Giant in the Den|r\nKeep if you want to summon again.")

	ns = Mock.Login(MalletWorld({ "Human", "Human", 1 }))
	v = Verdict(ns, 216483)
	eq(v.action, "REVIEW", "Alliance: the quest is Horde only")
	has(ns.Assess.Explain(v).why, "Horde-only quest:")
end)

test("a piece of a summoning item says what the summon calls up, not what the game already says", function()
	local state = QuestWorld()
	state.level = 49
	state.areas[1176] = "Zul'Farrak"
	state.questieData.items[9241] = { name = "Sacred Mallet", npcDrops = { 7996 } }
	state.questieData.quests[2770] = { name = "Gahz'rilla", questLevel = 50, requiredLevel = 40,
		objectives = { nil, nil, { { 8707 } } }, finishedBy = { { 4453 } } }
	state.questieData.npcs[7273] = { name = "Gahz'rilla", minLevel = 46, rank = 1, zoneID = 1176,
		spawns = { [1176] = { { -1, -1 } } } }
	Mock.Put(state, 0, 1, 9241, 1, { name = "Sacred Mallet", quality = 1, sellPrice = 0, classID = 12,
		maxStack = 1, use = "Use at the Jintha'Alor Altar to create the Mallet of Zul'Farrak." }, { bound = true })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 9241)
	eq(v.action, "KEEP")
	local info = ns.Assess.Explain(v)
	has(info.why, "|cffffd100[50] Gahz'rilla|r")
	eq(info.lines[1], "Mallet of Zul'Farrak summons Gahz'rilla (level 46 elite)")
	eq(info.lines[2], "Zul'Farrak", "no -1, -1 coordinates inside an instance")
	eq(info.lines[3], nil, "no drops line")
	hasnt(ns.Assess.Explain(v, nil, true).why, "|c", "export has no color codes")

	state.completed = { [2770] = true }
	ns = Mock.Login(state)
	eq(Verdict(ns, 9241).action, "REVIEW", "quest done, but Gahz'rilla can be summoned again")
end)

test("a turn-in NPC that walks a path: point at the middle of the path and say it walks", function()
	local state = QuestWorld()
	state.areas[405] = "Desolace"
	-- QuestieDB's real data for the Centaur Pariah: the spawn is only where the walk starts.
	state.questieData.npcs[13717] = { name = "Centaur Pariah", zoneID = 405, friendlyToFaction = "AH",
		spawns = { [405] = { { 50.42, 86.65 } } },
		waypoints = { [405] = { { { 50.42, 86.65 }, { 50.83, 87.11 }, { 51.12, 87.59 }, { 49.75, 87.97 },
			{ 48.67, 88.06 }, { 47.86, 87.455 }, { 47.05, 86.85 }, { 45.72, 86.47 }, { 44.4, 86.09 },
			{ 46.66, 86.78 }, { 48.71, 88.04 }, { 50.9, 87.86 }, { 50.46, 86.58 } } } } }
	state.questieData.quests[7067].finishedBy = { { 13717 } }
	local ns = Mock.Login(state)
	local t = ns.QuestData.Turnin(7067, "Horde")
	eq(t.patrols, true)
	eq(t.x, 47.86, "the path point nearest the middle, not the spawn at the east end")
	eq(t.y, 87.455)
	eq(ns.Assess.TurninLine({ turnin = t, quests = {} })[2], "Desolace 47.9, 87.5 (walks around)")
	has(ns.Waypoint.Hint(t), "It walks a path")
	-- A short shuffle around the spawn is not a walk.
	state.questieData.npcs[13717].waypoints = { [405] = { { { 50.42, 86.65 }, { 50.9, 87.1 } } } }
	ns = Mock.Login(state)
	t = ns.QuestData.Turnin(7067, "Horde")
	eq(t.patrols, false)
	eq(t.x, 50.42)
end)

test("a turn-in NPC in several spots: no coordinates until you are in the zone, then the nearest", function()
	local state = QuestWorld()
	state.areas[10] = "Duskwood"
	state.questieData.uiMaps = { [10] = 1431 }
	state.questieData.npcs[3000].zoneID = 10
	state.questieData.npcs[3000].spawns = { [10] = { { 73.0, 46.0 }, { 20.0, 60.0 }, { 75.0, 70.0 } } }
	local ns = Mock.Login(state)
	local here = ns.QuestData.Here(ns.QuestData.Turnin(1007, "Horde"))
	eq(here.spotCount, 3)
	eq(here.nearest, nil)
	local result = { turnin = ns.QuestData.Turnin(1007, "Horde"), quests = {} }
	eq(ns.Assess.TurninLine(result)[2], "Duskwood (3 spots)", "no single point that would mislead")
	has(ns.Waypoint.Hint(here), "It stands in 3 spots: this is one. Set it again in Duskwood for the nearest.")
	state.position = { 1431, 0.22, 0.58 }
	state.zone = "Duskwood"
	here = ns.QuestData.Here(result.turnin)
	eq(here.x, 20.0, "the spot nearest the player")
	eq(here.nearest, true)
	eq(ns.Assess.TurninLine(result)[2], "Duskwood 20.0, 60.0 (nearest of 3 spots) (you are here)", "not ready: no green")
	eq(ns.Waypoint.Hint(here), "")
end)

test("a turn-in NPC in several zones: use the one you are in, else name the other", function()
	local state = QuestWorld()
	state.areas[12], state.areas[215] = "Elwynn Forest", "Mulgore"
	state.questieData.uiMaps = { [12] = 1429, [215] = 1412 }
	state.questieData.npcs[3000].zoneID = 12
	state.questieData.npcs[3000].spawns = { [12] = { { 41.0, 69.0 } }, [215] = { { 37.0, 38.0 } } }
	local ns = Mock.Login(state)
	local result = { turnin = ns.QuestData.Turnin(1007, "Horde"), quests = {} }
	eq(ns.Assess.TurninLine(result)[2], "Elwynn Forest 41.0, 69.0 (also in Mulgore)")
	state.position = { 1412, 0.4, 0.4 }
	state.zone = "Mulgore"
	local here = ns.QuestData.Here(result.turnin)
	eq(here.zone, "Mulgore")
	eq(here.x, 37.0)
	eq(ns.Assess.TurninLine(result)[2], "Mulgore 37.0, 38.0 (you are here)")
end)

test("export puts a multi-line sentence on one line", function()
	local ns = Mock.Login(QuestWorld())
	eq(ns.Assess.OneLine("Quest complete:\n[30] Old Trophies\nVendor."), "Quest complete: [30] Old Trophies. Vendor.")
	eq(ns.Assess.OneLine("Starts quest:\n[48] A Letter\nRight-click it to begin."),
		"Starts quest: [48] A Letter. Right-click it to begin.")
end)

test("other quests leave out the same quest for another race, and quests you cannot take", function()
	local ns = Mock.Login(QuestWorld())
	local result = { quests = {
		{ questID = 1, name = "Storm, Earth, and Fire", state = "ACTIVE", questLevel = 43 },
		{ questID = 2, name = "Storm, Earth, and Fire", state = "OPEN", questLevel = 43 },
		{ questID = 3, name = "Call of Water", state = "NOT_FOR_YOU", questLevel = 30 },
	} }
	eq(ns.Assess.OtherQuestLines(result, 1), nil)
	result.quests[4] = { questID = 4, name = "Errand", state = "COMPLETED", questLevel = 45 }
	local lines = ns.Assess.OtherQuestLines(result, 1)
	eq(#lines, 2)
	has(lines[2], "Errand")
end)

test("every faction a Forever quest rewards has a name, met or not", function()
	local ns = Mock.Login(QuestWorld())
	-- Every faction ID in QuestieDB's Forever quest rewards (data/Forever/foreverQuestDB.lua).
	for _, id in ipairs({ 21, 47, 54, 59, 67, 68, 69, 70, 72, 76, 81, 87, 92, 93, 169, 270, 349, 369,
		469, 470, 471, 509, 510, 529, 530, 576, 577, 589, 609, 729, 730, 749, 809, 889, 890, 909, 910 }) do
		eq(type(ns.QuestData.FACTION_NAMES[id]), "string", "faction " .. id)
	end
end)

test("a repeatable quest for the other faction is not yours", function()
	local state = QuestWorld()
	state.questieData.quests[2881] = { name = "Troll Necklace Bounty", questLevel = 45, requiredRaces = 4294967373,
		specialFlags = 1, objectives = { nil, nil, { { 9259 } } }, reputationReward = { { 471, 25 } } }
	Mock.Put(state, 0, 1, 9259, 5, { name = "Troll Tribal Necklace", quality = 1, sellPrice = 0, classID = 12 })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 9259)
	eq(v.decidedBy, "QUEST_NOT_FOR_YOU", "Alliance-only bounty, Horde character")
	eq(v.action, "REVIEW", "no vendor price in this test: the player decides")
	has(ns.Assess.Explain(v).why, "Alliance-only quest:")
	hasnt(table.concat(ns.Assess.Explain(v).lines, "\n"), "faction not met")
	-- With a vendor price, as in the game: sell it.
	state.items[9259] = nil
	Mock.Put(state, 0, 1, 9259, 8, { name = "Troll Tribal Necklace", quality = 1, sellPrice = 64, classID = 12 })
	ns = Mock.Login(state)
	v = Verdict(ns, 9259)
	eq(v.action, "VENDOR", "tradable, someone else's quest: sell it")
	has(ns.Assess.Explain(v).why, "Alliance-only quest:\n")
	has(ns.Assess.Explain(v).why, "Sell to vendor.")
end)

test("the settings window: every page builds, and the minimap, compartment and AddOns page open it", function()
	local ns = Mock.Login(QuestWorld())
	eq(ns.lastError, nil, "options and minimap built without errors")
	eq(#Mock.settings.categories, 1, "one entry under AddOns")
	eq(Mock.settings.subcategories, nil, "no Pack Yer Bags subpage any more")
	local category = Mock.settings.categories[1]
	eq(category.name, "BagsNasty")
	ns.Options.openButton.scripts.OnClick(ns.Options.openButton)
	ok(ns.Settings.IsShown(), "Open settings opens the window")
	eq(ns.db.settingsPage, "overview", "first page")
	local found = false
	for _, name in ipairs(UISpecialFrames) do
		found = found or name == "BagsNastySettings"
	end
	ok(found, "Escape closes it")
	for _, key in ipairs({ "overview", "tooltips", "verdicts", "keep", "waypoint", "commands", "swap", "offer",
		"never" }) do
		ns.Settings.Open(key)
		eq(ns.lastError, nil, key .. " builds without errors")
		eq(ns.Settings.pages[key].scroll.shown, true, key .. " shown")
	end
	Mock.RunTimers()
	eq(ns.db.settingsPage, "never", "remembers the last page")
	eq(ns.Settings.pages.offer.scroll.shown, false, "one page at a time")
	has(table.concat(ns.Options.StatusLines(), "\n"), "QuestieDB: ready")
	has(ns.Options.StatusLines()[1], "QuestieDB", "QuestieDB first")
	local status = ns.Options.StatusLines()
	has(status[#status], "Version", "version last")
	-- A setting that depends on another greys out with it.
	ns.Settings.Open("tooltips")
	local tooltips, hide = ns.Settings.pages.tooltips.items[2], ns.Settings.pages.tooltips.items[3]
	tooltips.check.scripts.OnClick(tooltips.check)
	eq(ns.db.tooltips, false, "tooltips off")
	eq(hide.check.enabled, false, "Questie line setting greyed out")
	ns.Settings.frame:Hide()
	local button = _G.BagsNastyMinimapButton
	eq(button.shown, true, "minimap button shown by default")
	button.scripts.OnClick(button, "LeftButton")
	ok(ns.Settings.IsShown(), "left-click opens the window")
	eq(ns.db.settingsPage, "tooltips", "on the last page")
	ns.Settings.frame:Hide()
	_G.BagsNasty_OnCompartmentClick()
	ok(ns.Settings.IsShown(), "the compartment opens it too")
	ns.Settings.frame:Hide()
	ns.Commands.Run("options")
	ok(ns.Settings.IsShown(), "/bn options opens it")
	button.scripts.OnClick(button, "RightButton")
	eq(_G.BagsNastyVerdicts and _G.BagsNastyVerdicts.shown, true, "right-click opens the verdict window")
	ns.Commands.Run("minimap")
	eq(button.shown, false, "/bn minimap hides it")
	eq(ns.db.minimapHide, true)
end)

test("turning off Sell on auction makes Sell say vendor", function()
	local state = QuestWorld()
	state.savedDB = { version = 1, auction = false }
	local ns = Mock.Login(state)
	local result = { action = "VENDOR" }
	ns.Assess.MarkAuction(result, { itemID = 1, sellPrice = 100 })
	eq(result.auction, nil)
end)

test("the verdict window lists the most urgent verdicts first, in plain words", function()
	local state = QuestWorld()
	state.completed = { [1001] = true }
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	Mock.Put(state, 0, 2, 209847, 1, BOOK, { bound = true })
	local ns = Mock.Login(state)
	local data = ns.Verdicts.Build(ns.ScanNow("test"))
	eq(data.sections[1].action, "DISCARD", "Trash first")
	eq(data.sections[2].action, "REVIEW", "then Maybe")
	local row = data.sections[1].rows[1]
	eq(row.itemID, 5001)
	eq(row.where, "Bags")
	hasnt(row.why, "|c", "no color codes in the table")
	hasnt(row.why, "\n", "one line per row")
	has(data.counts, "1 Trash")
	ns.Verdicts.Show() -- builds the frames; must not error
	eq(_G.BagsNastyVerdicts.shown, true)
	eq(ns.Verdicts.Collapsed().KEEP, true, "Keep starts folded")
	local shown = ns.Verdicts.Render(data)
	eq(shown, 4, "two headings and two items")
	ns.Verdicts.Toggle("DISCARD")
	eq(ns.Verdicts.Render(data), 3, "folded Trash shows only its heading")
	eq(ns.db.collapsed.DISCARD, true, "remembered between sessions")
	ns.Verdicts.Toggle("DISCARD")
	eq(ns.Verdicts.Render(data), 4)
end)

test("nothing takes the keyboard on login, or while hovering with a waypoint key set", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	local ns = Mock.Login(state)
	eq(#Mock.KeyboardTraps(), 0, "no frame swallows keys after login: " .. table.concat(Mock.KeyboardTraps(), ", "))
	ns.db.wayKey = "ALT"
	ns.Waypoint.Watch(_G.GameTooltip, 5001)
	local listener = _G.BagsNastyWaypointKey
	eq(rawget(listener, "keyboard"), true, "listens while hovering")
	listener.scripts.OnKeyDown(listener, "A")
	eq(rawget(listener, "propagate"), true, "any other key goes on to the game")
	eq(#Mock.KeyboardTraps(), 0)
	ns.Waypoint.Stop()
	eq(#Mock.KeyboardTraps(), 0)
end)

test("a modifier + mouse click can be the waypoint key, a bare click never", function()
	local state = QuestWorld()
	state.held = {}
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	local ns = Mock.Login(state)
	local W = ns.Waypoint
	eq(W.ClickCombo("LeftButton"), nil, "bare left click is not a key")
	state.held.alt = true
	eq(W.ClickCombo("LeftButton"), "ALT-BUTTON1")
	eq(W.ClickCombo("MiddleButton"), "ALT-BUTTON3")
	state.held.ctrl = true
	eq(W.ClickCombo("RightButton"), "ALT-CTRL-BUTTON2")
	eq(W.Label("ALT-CTRL-BUTTON2"), "Alt + Ctrl + Right click")
	state.held.ctrl = nil

	local hits = {}
	local real = W.ForItem
	W.ForItem = function(itemID)
		hits[#hits + 1] = itemID
	end
	ns.db.wayKey = "ALT-BUTTON1"
	W.Watch(_G.GameTooltip, 5001)
	local listener = _G.BagsNastyWaypointKey
	eq(rawget(listener, "keyboard"), false, "a click key does not take the keyboard")
	eq(listener.events.GLOBAL_MOUSE_DOWN, true, "hears clicks while hovering")
	Mock.Fire("GLOBAL_MOUSE_DOWN", "RightButton")
	eq(#hits, 0, "other clicks do nothing")
	Mock.Fire("GLOBAL_MOUSE_DOWN", "LeftButton")
	eq(hits[1], 5001, "Alt + Left click sets the waypoint")
	W.Stop()
	eq(listener.events.GLOBAL_MOUSE_DOWN, nil, "stops hearing clicks when the tooltip goes")

	-- A bag addon's own tooltip counts too, and the listener stops once it hides.
	local bagTip = CreateFrame("GameTooltip", "SomeBagAddonTooltip")
	bagTip.shown = true
	function bagTip:GetItem()
		return "Token", "|Hitem:5001|h", 5001
	end
	W.Watch(bagTip, 5001)
	eq(listener.events.GLOBAL_MOUSE_DOWN, true, "any item tooltip arms the key")
	W.Check()
	eq(listener.shown, true, "still up while the tooltip shows")
	bagTip.shown = false
	W.Check()
	eq(listener.events.GLOBAL_MOUSE_DOWN, nil, "tooltip gone, listener off")
	W.ForItem = real
end)

test("Questie's quest lines on item tooltips are left out by default, its NPC lines kept", function()
	local state = QuestWorld()
	local questieTooltips = {
		GetTooltip = function(key)
			return { "Questie line for " .. key }
		end,
	}
	state.questieLoader = {
		ImportModule = function(_, name)
			return name == "QuestieTooltips" and questieTooltips or {}
		end,
	}
	local ns = Mock.Login(state)
	ns.Tooltip.Setup()
	eq(ns.db.hideQuestieItems, true, "on by default")
	eq(questieTooltips.GetTooltip("i_3917"), nil, "item lines left out")
	eq(questieTooltips.GetTooltip("m_123")[1], "Questie line for m_123", "NPC lines kept")
	ns.db.hideQuestieItems = false
	eq(questieTooltips.GetTooltip("i_3917")[1], "Questie line for i_3917", "setting off: Questie's lines back")
	ns.db.hideQuestieItems = true
	ns.db.tooltips = false
	eq(questieTooltips.GetTooltip("i_3917")[1], "Questie line for i_3917", "our tooltips off: keep Questie's")
end)

test("quest levels take the quest log's colors", function()
	local ns = Mock.Login(QuestWorld())
	local colors = ns.Assess.QUEST_COLORS
	eq(ns.Assess.QuestColor(55, 49), colors.red)
	eq(ns.Assess.QuestColor(52, 49), colors.orange)
	eq(ns.Assess.QuestColor(47, 49), colors.yellow)
	eq(ns.Assess.QuestColor(40, 49), colors.green)
	eq(ns.Assess.QuestColor(43, 49), colors.green, "level 43 is green at 49, as in the quest log")
	eq(ns.Assess.QuestColor(39, 49), colors.green)
	eq(ns.Assess.QuestColor(38, 49), colors.grey)
	eq(ns.Assess.QuestColor(30, 49), colors.grey)
end)

test("our own list is only a fallback: QuestieDB links win", function()
	local state = QuestWorld()
	state.questieData.quests[1030] = { name = "Fragment Hunt", questLevel = 40, objectives = { nil, nil, { { 9252 } } } }
	Mock.Put(state, 0, 1, 9252, 1, { name = "Lower Map Fragment", quality = 1, sellPrice = 62, classID = 12 })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 9252)
	eq(v.quests[1].name, "Fragment Hunt")
	eq(#v.quests, 1)
	eq(ns.Assess.MakesLine(v), nil)
end)

test("protected items are kept whatever their quests say", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 6948, 1, { name = "Hearthstone", quality = 1, sellPrice = 0, classID = 15 })
	local ns = Mock.Login(state)
	eq(Verdict(ns, 6948).action, "KEEP")
end)

test("export lists verdicts first, most protective first", function()
	local state = QuestWorld()
	state.completed = { [1001] = true }
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	Mock.Put(state, 0, 2, 209847, 1, BOOK, { bound = true })
	Mock.Put(state, 0, 3, 3300, 3, FANG)
	local ns = Mock.Login(state)
	local text = ns.Export.Full(ns.snapshot)
	has(text, "== Assessment ==")
	local review = text:find("Maybe | Arcanic Systems Manual | x1 | bags | Low", 1, true)
	local vendor = text:find("Sell | Broken Fang", 1, true)
	local discard = text:find("Trash | Dented Token", 1, true)
	ok(review and vendor and discard, "all three listed")
	ok(review < vendor and vendor < discard, "ordered keep to discard")
	has(text, "Owen Thadd")
	SlashCmdList.BAGSNASTY("")
	ok(chatHas("Verdicts: 1 maybe, 1 sell, 1 trash"), "summary counts")
	local report = ns.Diagnostics.Report(ns.snapshot)
	has(report, "quest index: ready")
	has(report, "tooltips: TooltipDataProcessor")
end)

local function FakeTooltip()
	local t = { lines = {}, shown = true, hooks = {} }
	function t:IsShown()
		return self.shown
	end
	function t:Show()
		self.shown = true
		self.resized = (self.resized or 0) + 1
	end
	function t:HookScript(script, fn)
		self.hooks[script] = fn
	end
	function t:Clear()
		self.lines = {}
		if self.hooks.OnTooltipCleared then
			self.hooks.OnTooltipCleared(self)
		end
	end
	function t:AddLine(text, r, g, b, wrap)
		self.lines[#self.lines + 1] = { text = text, r = r, g = g, b = b, wrap = wrap }
	end
	function t:IsForbidden()
		return false
	end
	function t:Text()
		local out = {}
		for _, l in ipairs(self.lines) do
			if l.text ~= " " then
				out[#out + 1] = l.text
			end
		end
		return table.concat(out, "\n")
	end
	return t
end

test("item tooltips show the verdict, why and where to deliver", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 209847, 1, BOOK, { bound = true })
	local ns = Mock.Login(state)
	eq(#Mock.tooltipCalls, 1, "registered once, after login")
	local tip = FakeTooltip()
	Mock.tooltipCalls[1].fn(tip, { id = 209847 })
	eq(tip.lines[1].text, " ", "blank line first")
	eq(tip.resized, nil, "no re-layout: that made tooltips flicker")
	local text = tip:Text()
	has(text, "Maybe:|r Used for low level quest:\n    |cff808080[20] Arcanic Systems Manual|r", "indented")
	hasnt(text, "BagsNasty:")
	has(text, "media\\maybe", "the icon says the verdict")
	has(text, "    Owen Thadd\n    Undercity")
	for _, l in ipairs(tip.lines) do
		if l.text:find("Owen Thadd", 1, true) or l.text:find("Undercity 73", 1, true) then
			eq(l.wrap, false, "short details stay whole: " .. l.text)
		end
	end
	eq(tip.lines[2].wrap, true, "the verdict sentence wraps")
	eq(ns.Tooltip.Short("Chief Engineer Bilgewhizzle (Gadgetzan Water Co.)"), true)
	eq(ns.Tooltip.Short("Class quest items often cannot be replaced, keep unless certain."), false)
	eq(ns.Tooltip.Short("|cff40c040[46] Tanaris Field Sampling|r (1/1)"), true)
	-- Not carried, but QuestieDB knows it: worked out on hover, out of combat.
	state.items[5001] = TOKEN
	state.completed = { [1001] = true }
	ns.ScanNow("test")
	tip = FakeTooltip()
	Mock.tooltipCalls[1].fn(tip, { id = 5001 })
	Mock.RunTimers()
	has(tip:Text(), "Trash:|r")
	-- Plain items add nothing; turned off adds nothing.
	tip = FakeTooltip()
	Mock.tooltipCalls[1].fn(tip, { id = 2589 })
	Mock.RunTimers()
	eq(#tip.lines, 0)
	SlashCmdList.BAGSNASTY("tooltip off")
	tip = FakeTooltip()
	Mock.tooltipCalls[1].fn(tip, { id = 209847 })
	Mock.RunTimers()
	eq(#tip.lines, 0)
end)

test("the tooltip hook registers after addons that hook at login, so its lines come last", function()
	local ns = Mock.Boot(QuestWorld())
	Mock.Fire("PLAYER_LOGIN")
	eq(#Mock.tooltipCalls, 0, "not yet")
	TooltipDataProcessor.AddTooltipPostCall(0, function() end) -- another addon, at login
	Mock.RunTimers()
	eq(#Mock.tooltipCalls, 2)
	eq(ns.Tooltip.path, "TooltipDataProcessor")
end)

test("tooltips read no new items in combat", function()
	local state = QuestWorld()
	state.items[5001] = TOKEN
	local ns = Mock.Login(state)
	state.combat = true
	local tip = FakeTooltip()
	Mock.tooltipCalls[1].fn(tip, { id = 5001 })
	Mock.RunTimers()
	eq(#tip.lines, 0)
	ok(ns, "loaded")
end)

test("a secret item id on a tooltip is ignored", function()
	Mock.Login(QuestWorld())
	local tip = FakeTooltip()
	Mock.tooltipCalls[1].fn(tip, { id = Mock.SECRET })
	Mock.RunTimers()
	eq(#tip.lines, 0)
end)

test("a tablet kept for a later delivery quest is not trash after the quest that found it", function()
	local state = QuestWorld()
	state.areas[1638] = "Thunder Bluff"
	state.completed = { [3517] = true }
	Mock.Put(state, 0, 1, 10538, 1, { name = "Tablet of Beth'Amara", quality = 1, sellPrice = 0, classID = 12 })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 10538)
	eq(v.action, "KEEP")
	eq(v.decidedBy, "FUTURE_QUEST_REQUIRED")
	has(table.concat(ns.Assess.TurninLine(v), "\n"), "Magatha Grimtotem\nThunder Bluff")
	-- The quest that found it is listed too, as other addons do.
	local extra = table.concat(ns.Assess.Explain(v).lines, "\n")
	has(extra, "Also used for:\n|cffff8040[52] Stealing Knowledge|r (quest complete)")
	hasnt(extra, "Delivery to Magatha", "the quest the sentence names is not repeated")
	local plain = table.concat(ns.Assess.Explain(v, nil, true).lines, "\n")
	has(plain, "[52] Stealing Knowledge (quest complete)")
end)

test("an item the quest handed you is kept while the quest is in your log", function()
	local state = QuestWorld()
	state.quests = { { questID = 1011, title = "Gahz'ridian", level = 46, objectives = {
		{ text = "Gahz'ridian Ornament: 3/30", type = "item", finished = false },
	} } }
	Mock.Put(state, 0, 1, 5011, 1, { name = "Gahz'ridian Detector", quality = 1, sellPrice = 0, classID = 15 })
	local ns = Mock.Login(state)
	eq(Verdict(ns, 5011).action, "KEEP")
	eq(Verdict(ns, 5011).decidedBy, "ACTIVE_QUEST_REQUIRED")
	state.quests = {}
	state.completed = { [1011] = true }
	ns.ScanNow("test")
	eq(Verdict(ns, 5011).action, "DISCARD", "done with it once the quest is turned in")
end)

test("every piece of The Pariah's Instructions is kept while the quest is open, and trash after", function()
	local state = QuestWorld()
	state.level = 46
	state.quests = { { questID = 7067, title = "The Pariah's Instructions", level = 48, objectives = {
		{ text = "Amulet of Union: 0/1", type = "item", finished = false },
	} } }
	local pieces = { 17757, 17761, 17762, 17763, 17764, 17765, 17781 }
	for slot, id in ipairs(pieces) do
		Mock.Put(state, 0, slot, id, 1, { name = "Piece " .. id, quality = 1, sellPrice = 0, classID = 12 })
	end
	local ns = Mock.Login(state)
	for _, id in ipairs(pieces) do
		eq(Verdict(ns, id).action, "KEEP", "piece " .. id)
	end
	state.quests = {}
	state.completed = { [7067] = true }
	ns.ScanNow("test")
	for _, id in ipairs(pieces) do
		eq(Verdict(ns, id).action, "DISCARD", "piece " .. id .. " after turn-in")
	end
end)

test("materials get a quest note only while that quest is in your log", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 4338, 20, { name = "Mageweave Cloth", quality = 1, sellPrice = 250, classID = 7 })
	Mock.Put(state, 0, 2, 3575, 1, { name = "Iron Bar", quality = 1, sellPrice = 200, classID = 7, reagent = true })
	local ns = Mock.Login(state)
	eq(Verdict(ns, 4338), nil, "repeatable cloth turn-in: quiet")
	eq(Verdict(ns, 3575), nil, "future quest: quiet")
	state.quests = { { questID = 1021, title = "Shredder Parts", level = 40, objectives = {
		{ text = "Iron Bar: 1/4", type = "item", finished = false },
	} } }
	ns.ScanNow("test")
	eq(Verdict(ns, 3575).action, "KEEP", "quest in the log: keep")
end)

test("an item from a finished class quest is never trash", function()
	local state = QuestWorld()
	state.completed = { [1010] = true }
	Mock.Put(state, 0, 1, 5010, 1, { name = "Totem of the Calling", quality = 1, sellPrice = 0, classID = 12 },
		{ bound = true })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 5010)
	eq(v.action, "REVIEW")
	eq(v.decidedBy, "CLASS_QUEST_ITEM")
	has(ns.Assess.Explain(v).why, "Class quest items often cannot be replaced")
end)

-- ---------------------------------------------------------------- items no quest explains

local MALLET = { name = "Witherbark Mallet", quality = 1, sellPrice = 0, classID = 0, subclassID = 8, maxStack = 1,
	use = "Strike the gong inside the Witherbark's den." }
local TRINKETISH = { name = "Odd Little Figurine", quality = 1, sellPrice = 0, classID = 15, subclassID = 0,
	maxStack = 1 }
local CAMPFIRE = { name = "Basic Campfire Kit", quality = 1, sellPrice = 0, classID = 0, subclassID = 8, maxStack = 20,
	use = "Builds a basic campfire." }
local TORCH = { name = "Night Watchman's Torch", quality = 2, sellPrice = 0, classID = 15, subclassID = 0, maxStack = 20,
	use = "Light the Night Watchman's Torch. (30 |4Sec:Sec; Cooldown)" }
local POTION = { name = "Healing Potion", quality = 1, sellPrice = 100, classID = 0, subclassID = 1,
	use = "Restores 455 to 585 health." }

test("a one-off item no quest needs says so, and whether it does something", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 216483, 1, MALLET)
	local ns = Mock.Login(state)
	local v = Verdict(ns, 216483)
	eq(v.action, "REVIEW")
	eq(ns.Assess.Explain(v).why, "No quest needs it.\nVendors pay nothing.\nIt has a use. Keep it if you want that.")
	hasnt(ns.Assess.Explain(v).why, "Unknown quest item")
end)

test("a soulbound one-off nothing explains gets a plain explanation, in the tooltip and the export", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 7777, 1, TRINKETISH, { bound = true })
	Mock.Put(state, 0, 2, 118, 2, POTION)
	local ns = Mock.Login(state)
	local v = Verdict(ns, 7777)
	eq(v.action, "REVIEW")
	eq(ns.Assess.Explain(v).why, "No quest needs it.\nSoulbound, vendors pay nothing.\nNothing else to keep it for.")
	eq(Verdict(ns, 118), nil, "everyday consumables are not flagged")
	local tip = FakeTooltip()
	Mock.tooltipCalls[1].fn(tip, { id = 7777 })
	has(tip:Text(), "No quest needs it.")
	tip = FakeTooltip()
	Mock.tooltipCalls[1].fn(tip, { id = 118 })
	eq(#tip.lines, 0)
	local text = ns.Export.Full(ns.snapshot)
	has(text, "Maybe | Odd Little Figurine | x1 | bags")
end)

test("shaman totems are kept as class tools; fish oil and campfire kits stay quiet", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 5175, 1, { name = "Earth Totem", quality = 1, sellPrice = 0, classID = 15, subclassID = 1 },
		{ bound = true })
	Mock.Put(state, 0, 2, 17058, 18, { name = "Fish Oil", quality = 1, sellPrice = 7, classID = 15, subclassID = 1 })
	Mock.Put(state, 0, 3, 279981, 20, CAMPFIRE)
	Mock.Put(state, 0, 4, 280612, 1, TORCH, { bound = true })
	local ns = Mock.Login(state)
	eq(Verdict(ns, 5175).action, "KEEP")
	eq(Verdict(ns, 5175).decidedBy, "CLASS_TOOL")
	eq(Verdict(ns, 17058), nil, "fish oil: ordinary")
	eq(Verdict(ns, 279981), nil, "campfire kit: everyday consumable")
	local torch = Verdict(ns, 280612)
	eq(torch.action, "REVIEW", "soulbound and worthless, no quest: explained")
	has(ns.Assess.Explain(torch).why, "No quest needs it.")
end)

test("export lines never end with a doubled period, and unmet factions are not shown by id", function()
	local state = QuestWorld()
	state.factions = {}
	state.bags[6] = { size = 28, family = 0, slots = {} }
	state.purchasedTabs = { 6 }
	state.level = 22
	Mock.Put(state, 6, 1, 209847, 1, BOOK, { bound = true })
	local ns = Mock.Login(state)
	Mock.Fire("BANKFRAME_OPENED")
	Mock.RunTimers()
	local text = ns.Export.Full(ns.snapshot)
	hasnt(text, "..")
	has(text, "+ 250 Undercity rep")
	hasnt(text, "faction 68")
end)

-- ---------------------------------------------------------------- learning from the quest log

local CUSTOM_TOKEN = { name = "Forever Token", quality = 1, sellPrice = 0, classID = 12 }

test("without QuestieDB: a logged notice, and a learned item whose quest is done reads your call", function()
	local state = Mock.DefaultState()
	state.quests = { { questID = 90050, title = "A Forever Errand", level = 48, objectives = {
		{ text = "Forever Token: 0/1", type = "item", finished = false },
	} } }
	Mock.Put(state, 0, 1, 90501, 1, CUSTOM_TOKEN)
	local ns = Mock.Login(state)
	ok(logHas(ns, "QuestieDB is not installed."), "logged notice")
	ok(not chatHas("QuestieDB is not installed."), "not in chat")
	eq(Verdict(ns, 90501).action, "KEEP", "in the log: keep")
	eq(ns.db.learned.items[90501][90050], "objective", "learned")
	eq(ns.db.learned.quests[90050], "A Forever Errand")
	-- Turned in.
	state.quests = {}
	state.completed = { [90050] = true }
	ns.ScanNow("test")
	local v = Verdict(ns, 90501)
	eq(v.action, "REVIEW")
	has(ns.Assess.Explain(v).why, "Unknown quest item")
	has(ns.Diagnostics.Report(ns.snapshot), "learned from your quest log: 1 items across 1 quests")
end)

test("with QuestieDB, a learned Forever quest it does not know frees its item after turn-in", function()
	local state = QuestWorld()
	state.quests = { { questID = 90050, title = "A Forever Errand", level = 48, objectives = {
		{ text = "Forever Token: 0/1", type = "item", finished = false },
	} } }
	Mock.Put(state, 0, 1, 90501, 1, CUSTOM_TOKEN)
	local ns = Mock.Login(state)
	state.quests = {}
	state.completed = { [90050] = true }
	ns.ScanNow("test")
	local v = Verdict(ns, 90501)
	eq(v.action, "DISCARD")
	has(ns.Assess.Explain(v).why, "\"A Forever Errand\"")
end)

test("items handed out right after accepting a quest are learned; ordinary loot is not", function()
	local state = QuestWorld()
	local ns = Mock.Login(state)
	state.now = 200
	Mock.Fire("QUEST_ACCEPTED", 90060)
	state.quests = { { questID = 90060, title = "Carry This", level = 48, objectives = {} } }
	Mock.Put(state, 0, 1, 90601, 1, { name = "Strange Parcel", quality = 1, sellPrice = 0, classID = 15 }, { bound = true })
	Mock.Put(state, 0, 2, 90602, 1, { name = "Nice Ring", quality = 2, sellPrice = 900, classID = 4 })
	state.now = 203
	Mock.RunTimers()
	eq(ns.db.learned.items[90601][90060], "provided")
	eq(ns.db.learned.items[90602], nil, "loot is never tied to the quest")
	-- Too late: nothing more is learned.
	state.now = 250
	Mock.Put(state, 0, 3, 90603, 1, { name = "Later Thing", quality = 1, sellPrice = 0, classID = 12 })
	ns.ScanNow("test")
	eq(ns.db.learned.items[90603], nil)
end)

test("what was learned is kept between sessions", function()
	local state = QuestWorld()
	state.savedDB = { version = 1, learned = { items = { [90501] = { [90050] = "objective" } },
		quests = { [90050] = "A Forever Errand" } } }
	state.completed = { [90050] = true }
	Mock.Put(state, 0, 1, 90501, 1, CUSTOM_TOKEN)
	local ns = Mock.Login(state)
	eq(Verdict(ns, 90501).action, "DISCARD")
end)

-- ---------------------------------------------------------------- spec slots

test("both spec slots are read from talents and can be named by hand", function()
	local state = QuestWorld()
	state.specGroup = 1
	state.talents = {
		{ { "Elemental", 0 }, { "Enhancement", 11 }, { "Restoration", 31 } },
		{ { "Elemental", 5 }, { "Enhancement", 37 }, { "Restoration", 0 } },
	}
	local ns = Mock.Login(state)
	local report = ns.Diagnostics.Report(ns.snapshot)
	has(report, "active spec slot: 1")
	has(report, "spec slot 1: Restoration; talent trees read: Elemental 0, Enhancement 11, Restoration 31")
	has(report, "spec slot 2: Enhancement")
	SlashCmdList.BAGSNASTY("spec 2 elemental")
	eq(ns.SpecName(2), "Elemental")
	has(ns.Diagnostics.Report(ns.snapshot), "spec slot 2: Elemental (set with /bn spec)")
	SlashCmdList.BAGSNASTY("spec 2 clear")
	eq(ns.SpecName(2), "Enhancement")
	SlashCmdList.BAGSNASTY("spec")
	ok(chatHas("Spec 1 (active): Restoration (from your talents)"), "listed")
end)

test("no talent API: spec slots read unknown until named", function()
	local ns = Mock.Login(QuestWorld())
	has(ns.Diagnostics.Report(ns.snapshot), "spec slot 1: unknown; talent trees read: none")
	SlashCmdList.BAGSNASTY("spec 1 resto")
	eq(ns.SpecName(1), "Resto")
end)

-- ---------------------------------------------------------------- robustness

test("one failing event handler does not stop the others", function()
	local ns = Mock.Login()
	local ran = false
	ns.On("TEST_EVENT", function()
		error("broken")
	end)
	ns.On("TEST_EVENT", function()
		ran = true
	end)
	Mock.Fire("TEST_EVENT")
	ok(ran, "second handler ran")
	has(ns.lastError, "broken")
end)

-- ------------------------------------------------------------------ next version: UX

test("always keep: a Trash item reads Keep, says what BagsNasty said, and undoes", function()
	local state = QuestWorld()
	state.completed = { [1001] = true }
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	local ns = Mock.Login(state)
	eq(Verdict(ns, 5001).action, "DISCARD")
	ns.Tooltip.lastItemID = 5001
	SlashCmdList.BAGSNASTY("keep")
	ok(chatHas("Always keeping Dented Token."), "chat says so")
	local v = Verdict(ns, 5001)
	eq(v.action, "KEEP", "marked: Keep")
	eq(ns.Assess.Explain(v).why, "You marked it to always keep.\nBagsNasty said: Trash.")
	eq(ns.db.keep[5001].was, "DISCARD", "remembers what it said")
	eq(ns.db.keep[5001].why, "QUEST_COMPLETED")
	local report = ns.Report.Build(5001)
	has(report, "Item: Dented Token (5001)")
	has(report, "You marked it to always keep. BagsNasty said Trash (QUEST_COMPLETED).")
	has(report, "Dented Token (5001): BagsNasty said Trash (QUEST_COMPLETED)")
	has(report, "https://github.com/setalias/BagsNasty/issues/new")
	SlashCmdList.BAGSNASTY("keep")
	eq(Verdict(ns, 5001).action, "DISCARD", "undone")
	eq(ns.db.keep[5001], nil)
end)

test("the verdict list shows the payoff: slots to free and vendor money", function()
	local state = QuestWorld()
	state.completed = { [1001] = true, [1002] = true }
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	Mock.Put(state, 0, 2, 5002, 3, TROPHY, { bound = false })
	local ns = Mock.Login(state)
	eq(ns.Assess.PayoffText(ns.snapshot), "2 slots to free, 1s 20c from vendors")
	local data = ns.Verdicts.Build(ns.snapshot)
	eq(data.payoff, "2 slots to free, 1s 20c from vendors")
	eq(data.sellable, 1)
end)

test("bag slot icons only for Sell and Trash, through EllesmereUI Bags' overlay API", function()
	local state = QuestWorld()
	state.completed = { [1001] = true, [1002] = true }
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	Mock.Put(state, 0, 2, 5002, 1, TROPHY, { bound = false })
	Mock.Put(state, 0, 3, 209847, 1, { name = "Arcanic Systems Manual", quality = 1, sellPrice = 0, classID = 12,
		maxStack = 1 })
	local painters = {}
	_G.EUI_Bags = { RegisterItemOverlayIcon = function(name, fn)
		painters[name] = fn
	end }
	local ns = Mock.Login(state)
	_G.EUI_Bags = nil
	local paint = painters.BagsNasty
	ok(paint, "registered with EllesmereUI Bags")
	local function Icon(itemID)
		local button = CreateFrame("Button")
		button._textOverlay = CreateFrame("Frame")
		paint(button, { bag = 0, slot = 1, info = { itemID = itemID } })
		return button
	end
	eq(ns.Overlay.TextureFor(5001), ns.Overlay.TEXTURES.DISCARD, "Trash: cross")
	eq(ns.Overlay.TextureFor(5002), ns.Overlay.TEXTURES.VENDOR, "Sell: coin")
	eq(ns.Overlay.TextureFor(209847), nil, "Maybe: no icon")
	Icon(5001)
	ns.db.bagIcons = false
	eq(ns.Overlay.TextureFor(5001), nil, "setting off: no icons")
end)

test("the verdict list opens beside a vendor when there is something to sell, and closes with it", function()
	local state = QuestWorld()
	state.completed = { [1002] = true }
	Mock.Put(state, 0, 1, 5002, 1, TROPHY, { bound = false })
	local ns = Mock.Login(state)
	ns.db.collapsed = { VENDOR = true }
	Mock.Fire("MERCHANT_SHOW")
	ok(_G.BagsNastyVerdicts and _G.BagsNastyVerdicts.shown, "opened at the vendor")
	local collapsed = ns.Verdicts.Collapsed()
	ok(not collapsed.VENDOR and collapsed.KEEP and collapsed.REVIEW, "Sell open, Keep and Maybe folded")
	Mock.Fire("MERCHANT_CLOSED")
	ok(not _G.BagsNastyVerdicts.shown, "closed with the vendor")
end)

test("right-click Sell at a vendor sells every carried stack of a Sell item, nothing else", function()
	local state = QuestWorld()
	state.completed = { [1002] = true }
	Mock.Put(state, 0, 1, 5002, 1, TROPHY, { bound = false })
	Mock.Put(state, 0, 2, 5002, 1, TROPHY, { bound = false })
	local ns = Mock.Login(state)
	local sold = {}
	_G.C_Container.UseContainerItem = function(bag, slot)
		sold[#sold + 1] = bag .. ":" .. slot
	end
	local price = TROPHY.sellPrice
	eq(ns.Verdicts.SellOffer(5002, price), nil, "no vendor open: no Sell")
	Mock.Fire("MERCHANT_SHOW")
	local offer = ns.Verdicts.SellOffer(5002, price)
	ok(offer, "Sell offered at the vendor")
	eq(offer.count, 2)
	eq(offer.price, 2 * price)
	ok(ns.Verdicts.Sell(5002, price, "Trophy"))
	Mock.RunTimers()
	eq(table.concat(sold, ","), "0:1,0:2")
	-- Marked to always keep: never offered.
	ns.Assess.ToggleMark(5002, ns.Assess.ForItem(5002), "Trophy")
	ns.ScanNow("test")
	eq(ns.Verdicts.SellOffer(5002, price), nil, "always keep: no Sell")
	Mock.Fire("MERCHANT_CLOSED")
	ns.Assess.ToggleMark(5002, ns.Assess.ForItem(5002), "Trophy")
	ns.ScanNow("test")
	eq(ns.Verdicts.SellOffer(5002, price), nil, "vendor closed: no Sell")
end)

test("at a vendor the verdict list shows only what you carry, not the bank", function()
	local state = QuestWorld()
	state.completed = { [1002] = true }
	state.bags[6] = { size = 28, family = 0, slots = {} }
	state.purchasedTabs = { 6 }
	Mock.Put(state, 0, 1, 5002, 1, TROPHY, { bound = false })
	Mock.Put(state, 6, 1, 5001, 1, TOKEN)
	local ns = Mock.Login(state)
	Mock.Fire("BANKFRAME_OPENED")
	Mock.RunTimers()
	Mock.Fire("BANKFRAME_CLOSED")
	local snap = ns.ScanNow("test")
	local function Ids(data)
		local ids = {}
		for _, section in ipairs(data.sections) do
			for _, row in ipairs(section.rows) do
				ids[#ids + 1] = row.itemID
			end
		end
		table.sort(ids)
		return table.concat(ids, ",")
	end
	eq(Ids(ns.Verdicts.Build(snap)), "5001,5002", "anywhere else: bank too")
	local carried = ns.Verdicts.Build(snap, true)
	eq(Ids(carried), "5002", "at a vendor: only what you carry")
	ns.Assess.ToggleMark(5002, ns.Assess.ForItem(5002), "Tusk Trophy")
	snap = ns.ScanNow("test")
	eq(Ids(ns.Verdicts.Build(snap, true)), "", "at a vendor: always-keep items are hidden")
	eq(Ids(ns.Verdicts.Build(snap)), "5001", "and everywhere else too")
end)

test("the verdict list opens where it was dragged, at a vendor too, across sessions", function()
	local state = QuestWorld()
	state.completed = { [1002] = true }
	Mock.Put(state, 0, 1, 5002, 1, TROPHY, { bound = false })
	local ns = Mock.Login(state)
	ns.Verdicts.Show()
	local f = _G.BagsNastyVerdicts
	f.GetPoint = function()
		return "TOPLEFT", UIParent, "BOTTOMLEFT", 120, 640
	end
	f.scripts.OnDragStop(f)
	eq(ns.db.verdictsPoint[3], 120)
	f:Hide()
	state.savedDB = ns.db
	Mock.Login(state)
	local placed
	_G.BagsNastyVerdicts = nil
	Mock.Fire("MERCHANT_SHOW")
	f = _G.BagsNastyVerdicts
	ok(f and f.shown, "opened at the vendor")
	for _, p in ipairs(rawget(f, "anchors") or {}) do
		if p[1] == "TOPLEFT" and p[4] == 120 and p[5] == 640 then
			placed = true
		end
	end
	ok(placed, "at the saved place, not the center")
end)

test("the verdict list can be sized with its grip, within limits, and keeps the size", function()
	local state = QuestWorld()
	state.completed = { [1002] = true }
	Mock.Put(state, 0, 1, 5002, 1, TROPHY, { bound = false })
	local ns = Mock.Login(state)
	ns.Verdicts.Show()
	local f = _G.BagsNastyVerdicts
	f.GetWidth = function()
		return 520
	end
	f.GetHeight = function()
		return 300
	end
	ns.Verdicts.SaveSize()
	eq(ns.db.verdictsSize[1], 520)
	eq(ns.db.verdictsSize[2], 300)
	eq(ns.Verdicts.Render(f.data) > 0, true, "renders at the new size")
end)

test("the verdict list stays shut at a vendor when nothing sells", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 209847, 1, { name = "Arcanic Systems Manual", quality = 1, sellPrice = 0, classID = 12,
		maxStack = 1 })
	Mock.Login(state)
	if _G.BagsNastyVerdicts then
		_G.BagsNastyVerdicts.shown = false
	end
	Mock.Fire("MERCHANT_SHOW")
	ok(not (_G.BagsNastyVerdicts and _G.BagsNastyVerdicts.shown), "not opened")
end)

test("the welcome tour shows once, then only on /bn welcome", function()
	local state = Mock.DefaultState()
	local ns = Mock.Login(state)
	ok(_G.BagsNastyWelcome and _G.BagsNastyWelcome.shown, "shown on first login")
	eq(ns.db.welcomed, ns.Welcome.VERSION)
	_G.BagsNastyWelcome.shown = false
	state.savedDB = ns.db
	Mock.Login(state)
	ok(not _G.BagsNastyWelcome.shown, "not again")
	SlashCmdList.BAGSNASTY("welcome")
	ok(_G.BagsNastyWelcome.shown, "/bn welcome shows it")
end)

test("/bn report on the last hovered item opens a copyable report", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 213545, 1, { name = "Scroll: PEATCHY ATTAX", quality = 1, sellPrice = 15, classID = 0,
		subclassID = 8, maxStack = 1, tip = { "Classes: Mage" } })
	local ns = Mock.Login(state)
	ns.Tooltip.lastItemID = 213545
	SlashCmdList.BAGSNASTY("report")
	local text = _G.BagsNastyTextWindowText.text
	has(text, "Item: Scroll: PEATCHY ATTAX (213545)")
	has(text, "Verdict: Sell (OTHER_CLASS)")
	has(text, "classes Mage")
	has(text, "What should it say instead?")
end)

test("Settings lists always-keep items with Remove and Clear all", function()
	local state = QuestWorld()
	state.completed = { [1001] = true, [1002] = true }
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	Mock.Put(state, 0, 2, 5002, 1, TROPHY, { bound = false })
	local ns = Mock.Login(state)
	ns.Verdicts.ToggleMark(5001, Verdict(ns, 5001), "Dented Token")
	ns.Verdicts.ToggleMark(5002, Verdict(ns, 5002), "Tusk Trophy")
	ns.Settings.Open("keep")
	local rows = ns.Settings.markRows
	eq(rows[1].itemID, 5001, "sorted by name")
	eq(rows[2].itemID, 5002)
	has(rows[1].was.text, "BagsNasty said Trash")
	rows[1].remove.scripts.OnClick(rows[1].remove)
	eq(ns.db.keep[5001], nil, "removed")
	eq(Verdict(ns, 5001).action, "DISCARD", "judged again")
	eq(rows[1].itemID, 5002, "list redrawn")
	eq(rawget(rows[2], "itemID"), nil, "second row emptied")
end)

test("a yellow ? on the slot when a library book can be handed in here, and (you are here)", function()
	local state = QuestWorld()
	state.zone = "The Barrens"
	-- As in QuestieDB's Forever data: the librarian gives and takes the book quest.
	state.questieData.quests[78145].startedBy = { { 211022 }, { 409700 } }
	Mock.Put(state, 0, 1, 209847, 1, BOOK, { bound = true })
	state.items[209847].maxStack = 1
	local ns = Mock.Login(state)
	local v = Verdict(ns, 209847)
	eq(v.action, "REVIEW")
	eq(ns.Overlay.TextureFor(209847), nil, "elsewhere: no icon")
	hasnt(table.concat(ns.Assess.Explain(v).lines, "\n"), "you are here")
	state.zone = "Undercity"
	Mock.Fire("ZONE_CHANGED_NEW_AREA")
	eq(ns.Overlay.TextureFor(209847), ns.Overlay.TEXTURES.HERE, "in Undercity: turn-in icon")
	has(table.concat(ns.Assess.Explain(v, nil, true).lines, "\n"), "Undercity 73.2, 33.6 (you are here)")
	ns.db.zoneIcons = false
	eq(ns.Overlay.TextureFor(209847), nil, "setting off")
end)

test("no ? when the delivery quest is not certain: other giver, stacks, prerequisite, level", function()
	local function Book(change)
		local state = QuestWorld()
		state.zone = "Undercity"
		state.questieData.quests[78145].startedBy = { { 211022 } }
		Mock.Put(state, 0, 1, 209847, 1, BOOK, { bound = true })
		state.items[209847].maxStack = 1
		change(state)
		local ns = Mock.Login(state)
		return ns.Overlay.TextureFor(209847)
	end
	ok(Book(function() end), "the plain case gets a mark")
	eq(Book(function(st)
		st.questieData.quests[78145].startedBy = { { 4046 } }
	end), nil, "someone else gives the quest")
	eq(Book(function(st)
		st.items[209847].maxStack = 20
	end), nil, "a stacking item: the count is not known")
	eq(Book(function(st)
		st.questieData.quests[78145].preQuestSingle = { 1001 }
	end), nil, "a prerequisite not done")
	eq(Book(function(st)
		st.questieData.quests[78145].requiredLevel = 60
	end), nil, "too low to take it")
	eq(Book(function(st)
		st.questieData.quests[78145].objectives = { { { 1234 } }, nil, { { 209847 } } }
	end), nil, "the quest also wants a kill")
end)

test("a ? for an item whose quest in the log is complete, none while it is not", function()
	local state = QuestWorld()
	state.zone = "Undercity"
	state.questieData.quests[1001].finishedBy = { { 211022 } }
	state.quests = { { questID = 1001, title = "Tokens of the Past", level = 30, objectives = {
		{ text = "Dented Token: 0/1", type = "item", finished = false, numFulfilled = 0, numRequired = 1 } } } }
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	local ns = Mock.Login(state)
	eq(Verdict(ns, 5001).action, "KEEP")
	eq(ns.Overlay.TextureFor(5001), nil, "not complete: no mark")
	state.quests[1].complete = true
	ns.ScanNow("test")
	eq(ns.Overlay.TextureFor(5001), nil, "the game says complete but the objective still reads 0/1: no mark")
	local info = ns.Assess.Explain(Verdict(ns, 5001))
	has(table.concat(info.lines, "\n"), "(you are here)")
	eq(info.ready, nil, "not ready: the turn-in lines stay grey")
	state.quests[1].objectives[1] = { text = "Dented Token: 1/1", type = "item", finished = true,
		numFulfilled = 1, numRequired = 1 }
	ns.ScanNow("test")
	eq(ns.Overlay.TextureFor(5001), ns.Overlay.TEXTURES.HERE, "complete and every objective done: mark")
	info = ns.Assess.Explain(Verdict(ns, 5001))
	eq(info.lines[1], "Owen Thadd")
	ok(info.ready and info.ready[1] and info.ready[2], "ready: the NPC and place lines are green")
	local tip = ns.Tooltip.LinesFor(5001)
	local green = 0
	for _, line in ipairs(tip) do
		if line[2] == 0.4 and line[3] == 0.85 then
			green = green + 1
		end
	end
	eq(green, 2, "two green lines on the tooltip")
end)


-- ---------------------------------------------------------------- Pack Yer Bags

local BILL = { name = "Curved Yellow Bill", quality = 0, sellPrice = 300, classID = 15 }
local SCALE = { name = "Shiny Fish Scales", quality = 0, sellPrice = 7, classID = 15 }
local CLAW = { name = "Chipped Claw", quality = 0, sellPrice = 20, classID = 15 }
local FUR = { name = "Torn Fur", quality = 0, sellPrice = 40, classID = 15 }
local HIDE = { name = "Ruined Hide", quality = 0, sellPrice = 90, classID = 15 }
local RUSTY = { name = "Rusty Sword", quality = 0, sellPrice = 50, classID = 2, equipLoc = "INVTYPE_WEAPON" }
local CLOAK = { name = "Plain Cloak", quality = 1, sellPrice = 10, classID = 4, equipLoc = "INVTYPE_CLOAK" }
local GEM = { name = "Tigerseye", quality = 0, sellPrice = 1, classID = 3 }
local PEACEBLOOM = { name = "Peacebloom", quality = 1, sellPrice = 5, classID = 7, family = 32 }
local LINEN7 = { name = "Linen Cloth", quality = 1, sellPrice = 13, classID = 7 }

-- Bags full, a loot window open with `loot` in slot 1, and the game saying inventory is full.
local function FullBags(state, lootItemID, lootItem)
	state.items[lootItemID] = lootItem
	state.loot = { { itemID = lootItemID, count = 1 } }
	local ns = Mock.Login(state)
	Mock.Fire("LOOT_OPENED")
	Mock.Fire("UI_ERROR_MESSAGE", 3, ERR_INV_FULL)
	return ns
end

local function ChoiceIDs(ns)
	local ids = {}
	for _, c in ipairs(ns.Pack.state.choices) do
		ids[#ids + 1] = c.itemID
	end
	return table.concat(ids, ",")
end

test("Pack Yer Bags offers the three cheapest junk items worth less than the loot, cheapest picked", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 801, 1, HIDE)
	Mock.Put(state, 0, 2, 802, 1, SCALE)
	Mock.Put(state, 0, 3, 803, 1, FUR)
	Mock.Put(state, 0, 4, 804, 1, CLAW)
	Mock.Put(state, 0, 5, 805, 9, SCALE) -- 9 x 7c = 63c: a stack counts whole
	local ns = FullBags(state, 900, BILL)
	ok(ns.Pack.IsShown(), "window open")
	eq(ChoiceIDs(ns), "802,804,803", "cheapest three")
	eq(ns.Pack.state.selected, 1, "cheapest preselected")
	eq(ns.Pack.state.loot.value, 300)
	local swap = _G.BagsNastyPackYerBags.swap
	eq(rawget(swap, "pick").itemID, 802, "the swap line shows the picked bag item")
	eq(rawget(swap, "loot").itemID, 900, "and the loot")
	has(rawget(swap["in"].value, "text"), "3", "loot value under its icon")
	eq(rawget(_G.BagsNastyPackYerBags.note, "text"), "", "no text line when an item is picked")
end)

test("Pack Yer Bags offers by category: grey and white gear and trade goods by default, never gems or always keep", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 811, 1, CLOAK)
	Mock.Put(state, 0, 2, 812, 1, GEM)
	Mock.Put(state, 0, 3, 813, 1, LINEN7)
	Mock.Put(state, 0, 4, 814, 1, CLAW)
	Mock.Put(state, 0, 5, 815, 1, RUSTY)
	state.savedDB = { version = 1, keep = { [814] = { name = "Chipped Claw" } } }
	local ns = FullBags(state, 900, BILL)
	eq(ChoiceIDs(ns), "811,813,815", "white cloak, linen, grey sword")
	ns.db.packGear1, ns.db.packTradeGoods = false, false
	ns.Pack.Refresh()
	eq(ChoiceIDs(ns), "815", "white gear and trade goods turned off")
	ns.db.packGear0 = false
	ns.Pack.Refresh()
	eq(ChoiceIDs(ns), "", "grey gear turned off too")
	local all = ns.Pack.Categories({ gear = { [0] = true, [1] = true }, tradeGoods = true })
	local slot = ns.Compat.SlotItem(0, 5)
	slot.isLocked = true
	ok(not ns.Pack.Eligible(slot, ns.Compat.ItemFacts(815), nil, all), "locked never")
	ok(not ns.Pack.Eligible(ns.Compat.SlotItem(0, 4), ns.Compat.ItemFacts(814), nil, all), "always keep never")
	state.items[816] = { name = "Odd Token", quality = 0, sellPrice = 0, classID = 15 }
	Mock.Put(state, 0, 6, 816, 1)
	ok(not ns.Pack.Eligible(ns.Compat.SlotItem(0, 6), ns.Compat.ItemFacts(816), nil, all), "no vendor price never")
end)

test("Pack Yer Bags gear: green and blue only when turned on, epic never, the dungeon-only option", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 840, 1, { name = "Green Boots", quality = 2, sellPrice = 30, classID = 4, equipLoc = "INVTYPE_FEET" })
	Mock.Put(state, 0, 2, 841, 1, { name = "Blue Ring", quality = 3, sellPrice = 40, classID = 4, equipLoc = "INVTYPE_FINGER" })
	Mock.Put(state, 0, 3, 842, 1, { name = "Epic Axe", quality = 4, sellPrice = 50, classID = 2, equipLoc = "INVTYPE_WEAPON" })
	Mock.Put(state, 0, 4, 815, 1, RUSTY)
	local ns = FullBags(state, 900, BILL)
	eq(ChoiceIDs(ns), "815", "green and blue off by default")
	ns.db.packGear2, ns.db.packGear3 = true, true
	ns.Pack.Refresh()
	eq(ChoiceIDs(ns), "840,841,815", "green and blue on; never the epic")
	local _, why = ns.Pack.Eligible(ns.Compat.SlotItem(0, 3), ns.Compat.ItemFacts(842), nil,
		ns.Pack.Categories({ gear = { [4] = true } }))
	eq(why, "epic or better")
	ns.db.packGearDungeon = true
	ns.Pack.Refresh()
	eq(ChoiceIDs(ns), "", "dungeon-only: no gear out in the world")
	_G.IsInInstance = function() return true, "party" end
	ns.Pack.Refresh()
	eq(ChoiceIDs(ns), "840,841,815", "gear inside a dungeon")
	_G.IsInInstance = nil
end)

test("Pack Yer Bags gear: never equipment set pieces, Pawn upgrades or uncollected looks", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 811, 1, CLOAK)
	Mock.Put(state, 0, 2, 815, 1, RUSTY)
	Mock.Put(state, 0, 3, 802, 1, SCALE)
	local ns = FullBags(state, 900, BILL)
	eq(ChoiceIDs(ns), "802,811,815")
	C_Container.GetContainerItemEquipmentSetInfo = function(bag, slot)
		return bag == 0 and slot == 1, "Resto"
	end
	ns.Pack.Refresh()
	eq(ChoiceIDs(ns), "802,815", "the cloak is in an equipment set")
	C_Container.GetContainerItemEquipmentSetInfo = nil
	local upgrade = ns.Pack.UpgradeFor
	ns.Pack.UpgradeFor = function(link)
		return link and link:find("item:815") and { scale = "Default", percent = 0.1 } or nil
	end
	ns.Pack.Refresh()
	eq(ChoiceIDs(ns), "802,811", "the sword is a Pawn upgrade")
	ns.Pack.UpgradeFor = upgrade
	_G.C_TransmogCollection = {
		GetItemInfo = function(link) return 100, link:find("item:811") and 7 or 8 end,
		PlayerHasTransmogByItemInfo = function(link) return not link:find("item:811") end,
		PlayerCanCollectSource = function() return true, true end,
	}
	ns.Pack.Refresh()
	eq(ChoiceIDs(ns), "802,815", "the cloak's look is not collected yet")
	_G.C_TransmogCollection.PlayerCanCollectSource = function() return true, false end
	ns.Pack.Refresh()
	eq(ChoiceIDs(ns), "802,811,815", "a look this character can't collect does not protect it")
	_G.C_TransmogCollection = nil
end)

test("Settings: the gear quality row saves each quality", function()
	local state = Mock.DefaultState()
	local ns = Mock.Login(state)
	ns.Settings.Open("offer")
	local row
	for _, it in ipairs(ns.Settings.pages.offer.items) do
		row = row or rawget(it, "checks")
	end
	ok(row and #row == 4, "grey, white, green, blue")
	eq(row[1].check.get(), true, "grey on")
	eq(row[3].check.get(), false, "green off")
	row[3].check.scripts.OnClick(row[3].check)
	eq(ns.db.packGear2, true, "green turned on")
end)

test("Pack Yer Bags: consumables (white only) and junk follow their settings", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 831, 1, { name = "Healing Draught", quality = 1, sellPrice = 50, classID = 0 })
	Mock.Put(state, 0, 2, 832, 1, { name = "Green Elixir", quality = 2, sellPrice = 60, classID = 0 })
	Mock.Put(state, 0, 3, 802, 1, SCALE)
	local ns = FullBags(state, 900, BILL)
	eq(ChoiceIDs(ns), "802,831", "white potion and grey junk; never the green elixir")
	ns.db.packConsumables = false
	ns.Pack.Refresh()
	eq(ChoiceIDs(ns), "802", "consumables off")
	ns.db.packDump = false
	ns.Pack.Refresh()
	eq(ChoiceIDs(ns), "", "junk off")
end)

test("Pack Yer Bags offers materials and consumables BagsNasty says to Sell only by their own settings", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 830, 4, { name = "Firefin Snapper", quality = 1, sellPrice = 62, classID = 7 })
	Mock.Put(state, 0, 2, 831, 1, { name = "Healing Draught", quality = 1, sellPrice = 50, classID = 0 })
	local ns = FullBags(state, 900, BILL)
	local sell = { action = "VENDOR" }
	local off = ns.Pack.Categories({ tradeGoods = false, consumables = false })
	local on = ns.Pack.Categories({ tradeGoods = true, consumables = false })
	ok(not ns.Pack.Eligible(ns.Compat.SlotItem(0, 1), ns.Compat.ItemFacts(830), sell, off), "fish: no")
	ok(ns.Pack.Eligible(ns.Compat.SlotItem(0, 1), ns.Compat.ItemFacts(830), sell, on), "fish: with trade goods on")
	ok(not ns.Pack.Eligible(ns.Compat.SlotItem(0, 2), ns.Compat.ItemFacts(831), sell, on), "potion: not with consumables off")
end)

test("Pack Yer Bags shows the price per item for stacks", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 802, 4, SCALE)
	local ns = FullBags(state, 900, BILL)
	has(ns.Pack.Money(28), "28")
	local row = _G.BagsNastyPackYerBags.rows[1]
	has(row.value.text, "each)")
end)

test("Pack Yer Bags offers a finished quest leftover BagsNasty says to Trash", function()
	local state = QuestWorld()
	state.completed = { [1001] = true }
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	Mock.Put(state, 0, 2, 804, 1, CLAW)
	local ns = FullBags(state, 900, BILL)
	eq(Verdict(ns, 5001).action, "DISCARD")
	eq(ChoiceIDs(ns), "5001,804", "the dead quest item first (no vendor value)")
end)

test("Pack Yer Bags: Delete & Loot deletes exactly the picked item, then loots", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 802, 1, SCALE)
	Mock.Put(state, 0, 2, 804, 1, CLAW)
	local ns = FullBags(state, 900, BILL)
	ns.Pack.state.selected = 2 -- the player picks the claw instead
	ns.Pack.Confirm()
	eq(#Mock.deleted, 1)
	eq(Mock.deleted[1], "guid:0:2:804", "the claw, by its id")
	eq(#Mock.looted, 0, "loots only after the game confirms")
	Mock.Fire("BAG_UPDATE_DELAYED")
	eq(Mock.looted[1], 1, "looted slot 1")
	ok(not ns.Pack.IsShown(), "closed")
	ok(state.bags[0].slots[1], "the scales are untouched")
	ok(logHas(ns, "deleted [Chipped Claw]"), "logged, link as plain [name]")
	ok(not chatHas("deleted"), "nothing in chat")
end)

test("Pack Yer Bags: no delete when the bag slot changed or the loot is gone", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 802, 1, SCALE)
	local ns = FullBags(state, 900, BILL)
	Mock.Put(state, 0, 1, 804, 1, CLAW) -- something else now sits in that slot
	ns.Pack.Confirm()
	eq(#Mock.deleted, 0, "slot changed")
	ns.Pack.Refresh()
	state.loot = {}
	ns.Pack.Confirm()
	eq(#Mock.deleted, 0, "loot gone")
	ok(not ns.Pack.IsShown())
end)

test("Pack Yer Bags: a delete the game ignores is reported and nothing is looted", function()
	local state = Mock.DefaultState()
	state.blockDelete = true
	Mock.Put(state, 0, 1, 802, 1, SCALE)
	local ns = FullBags(state, 900, BILL)
	ns.Pack.Confirm()
	Mock.Fire("BAG_UPDATE_DELAYED")
	eq(#Mock.looted, 0, "still in bags: no loot")
	Mock.RunTimers()
	ok(logHas(ns, "did not delete"), "logged")
	ok(not chatHas("did not delete"), "not in chat")
	eq(ns.Pack.state.pending, nil)
	ok(state.bags[0].slots[1], "item still there")
end)

test("Pack Yer Bags: right-click Never offer swaps in the next cheapest", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 802, 1, SCALE)
	Mock.Put(state, 0, 2, 804, 1, CLAW)
	Mock.Put(state, 0, 3, 803, 1, FUR)
	Mock.Put(state, 0, 4, 801, 1, HIDE)
	local ns = FullBags(state, 900, BILL)
	eq(ChoiceIDs(ns), "802,804,803")
	ns.Pack.NeverOffer(802, "Shiny Fish Scales")
	eq(ChoiceIDs(ns), "804,803,801", "next one in")
	eq(ns.db.packNever[802], "Shiny Fish Scales", "saved")
	ns.Settings.Open("never")
	eq(ns.Settings.neverRows[1].itemID, 802, "listed in Settings")
	ns.Settings.neverRows[1].remove.scripts.OnClick(ns.Settings.neverRows[1].remove)
	eq(ns.db.packNever[802], nil, "removed from Settings")
end)

test("Pack Yer Bags: herb bags only help herbs", function()
	local state = Mock.DefaultState()
	state.bags[1] = { size = 10, family = 32, slots = {} } -- an herb bag
	Mock.Put(state, 1, 1, 820, 1, PEACEBLOOM)
	Mock.Put(state, 0, 1, 804, 1, CLAW)
	state.savedDB = { version = 1, packTradeGoods = true }
	local ns = FullBags(state, 900, BILL)
	eq(ChoiceIDs(ns), "804", "a herb slot cannot take the bill")
	ns.Pack.Close()
	state.items[821] = { name = "Silverleaf", quality = 1, sellPrice = 25, classID = 7, family = 32 }
	state.loot = { { itemID = 821, count = 1 } }
	Mock.Fire("UI_ERROR_MESSAGE", 3, ERR_INV_FULL)
	eq(ChoiceIDs(ns), "820,804", "an herb can go in either bag")
end)

test("Pack Yer Bags: when everything is worth more, the window says so and picks nothing", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 801, 1, HIDE)
	local ns = FullBags(state, 902, CLAW)
	ok(ns.Pack.IsShown(), "window open")
	eq(ChoiceIDs(ns), "801")
	eq(ns.Pack.state.selected, nil, "nothing picked")
	local f = _G.BagsNastyPackYerBags
	has(f.warn.text, "worth more than the loot")
	has(f.note.text, "Click an item")
	ns.Pack.Confirm()
	eq(#Mock.deleted, 0, "no pick, no delete")
	ns.Pack.state.selected = 1 -- the player clicks it anyway
	ns.Pack.Confirm()
	eq(#Mock.deleted, 1, "their choice")
end)

test("Pack Yer Bags: nothing to offer shows an empty window; turned off does nothing", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 812, 1, GEM)
	local ns = FullBags(state, 900, BILL)
	ok(ns.Pack.IsShown(), "window open")
	eq(ChoiceIDs(ns), "")
	ok(_G.BagsNastyPackYerBags.empty.shown, "says nothing can be offered")
	ns.Pack.Close()
	SlashCmdList.BAGSNASTY("pack off")
	Mock.Fire("UI_ERROR_MESSAGE", 3, ERR_INV_FULL)
	ok(not ns.Pack.IsShown(), "off")
end)

test("Pack Yer Bags values with recent auction prices only", function()
	local state = Mock.DefaultState()
	state.auctionator = AuctionatorWith({ [804] = { 1000, 1 }, [803] = { 5000, 30 } })
	Mock.Put(state, 0, 1, 804, 1, CLAW)
	Mock.Put(state, 0, 2, 803, 1, FUR)
	local ns = FullBags(state, 900, BILL)
	eq(ChoiceIDs(ns), "803,804", "the claw sells for 9s 50c on auction now; the old fur price is ignored")
end)

test("Settings: checkboxes and the Pack Yer Bags window size slider", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 801, 1, HIDE)
	Mock.Put(state, 0, 2, 802, 1, SCALE)
	local ns = Mock.Login(state)
	eq(ns.db.pack, true, "on by default")
	eq(ns.db.packTradeGoods, true, "trade goods on by default")
	eq(ns.db.packGear2, false, "green gear off by default")
	ns.Settings.Open("swap")
	local page = ns.Settings.pages.swap
	local switch, slider
	for _, it in ipairs(page.items) do
		switch = switch or rawget(it, "check")
		slider = slider or rawget(it, "slider")
	end
	ok(switch and slider, "a checkbox and a slider")
	eq(switch.get(), true, "shows on")
	switch.scripts.OnClick(switch)
	eq(ns.db.packMakeRoom, false, "turned off")
	-- The power button on the PackYerBags heading turns it all off and greys out its pages.
	local group = ns.Settings.groupLabels[2]
	eq(group.def.group, "PackYerBags", "named like the addon")
	eq(ns.Settings.groupLabels[1].button, nil, "no power button for BagsNasty itself")
	group.button.scripts.OnClick(group.button)
	eq(ns.db.pack, false, "Pack Yer Bags off")
	eq(group.button.on, false, "power shows off")
	eq(page.blocker.shown, true, "its page takes no clicks")
	eq(ns.Settings.frame.preview.enabled, false, "no preview while off")
	has(ns.Settings.frame.subtitle.text, "PackYerBags is off")
	ns.Settings.Open("overview")
	eq(ns.Settings.pages.overview.blocker.shown, false, "BagsNasty pages untouched")
	ns.Settings.Open("swap")
	group.button.scripts.OnClick(group.button)
	eq(ns.db.pack, true, "on again")
	eq(page.blocker.shown, false, "clickable again")
	slider.scripts.OnValueChanged(slider, 102)
	eq(ns.db.packScale, 1, "snapped to 100%")
	ns.Pack.Preview()
	ok(ns.Pack.IsShown(), "preview open")
	eq(ns.Pack.state.loot.itemID, 801, "most valuable item stands in for the loot")
	has(_G.BagsNastyPackYerBags.warn.text, "Preview")
	ns.Pack.state.selected = 1
	ns.Pack.Confirm()
	eq(#Mock.deleted, 0, "preview never deletes")
	eq(_G.BagsNastyPackYerBags.scripts.OnMouseWheel, nil, "no mouse wheel resize (it would steal camera zoom)")
end)

test("Pack Yer Bags: the corner grip scales the window, keeps its top-left corner, remembers both", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 802, 1, SCALE)
	local ns = FullBags(state, 900, BILL)
	local f = _G.BagsNastyPackYerBags
	ok(f.grip, "has a grip")
	f.GetEffectiveScale = function() return 1 end
	f.GetLeft = function() return 100 end
	f.GetTop = function() return 500 end
	f.GetRight = function() return 430 end
	f.GetBottom = function() return 300 end
	f.GetPoint = function()
		local a = rawget(f, "anchors")[1]
		return a[1], a[2], a[3], a[4], a[5]
	end
	local real = _G.GetCursorPosition
	_G.GetCursorPosition = function() return 595, 300 end -- 1.5x as wide
	f.grip.scripts.OnMouseDown(f.grip)
	f.grip.scripts.OnUpdate(f.grip)
	f.grip.scripts.OnMouseUp(f.grip)
	_G.GetCursorPosition = real
	eq(ns.db.packScale, 1.5, "dragged to 150%")
	eq(f.grip.scripts.OnUpdate, nil, "stops following the cursor on release")
	eq(ns.db.packPoint[1], "TOPLEFT", "pinned by its top-left corner")
	eq(ns.db.packPoint[3], 100)
	eq(ns.db.packPoint[4], 500)
end)

test("Pack Yer Bags: clicking the loot row switches to the next item in the loot window", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 802, 1, SCALE)
	state.items[901] = HIDE
	local ns = FullBags(state, 900, BILL)
	table.insert(state.loot, { itemID = 901, count = 1 })
	ns.Pack.Refresh()
	has(_G.BagsNastyPackYerBags.lootWhy.text, "Item 1 of 2, click to switch")
	_G.BagsNastyPackYerBags.lootButton.scripts.OnClick(_G.BagsNastyPackYerBags.lootButton)
	eq(ns.Pack.state.loot.itemID, 901, "now weighs the second item")
	has(_G.BagsNastyPackYerBags.lootWhy.text, "Item 2 of 2")
	_G.BagsNastyPackYerBags.lootButton.scripts.OnClick(_G.BagsNastyPackYerBags.lootButton)
	eq(ns.Pack.state.loot.itemID, 900, "wraps around")
	local b = _G.BagsNastyPackYerBags.lootButton
	b.scripts.OnDragStart(b)
	b.scripts.OnDragStop(b)
	b.scripts.OnClick(b)
	eq(ns.Pack.state.loot.itemID, 900, "dragging the window by the loot row is not a click")
end)

test("Pack Yer Bags: white stackable Miscellaneous items (Forever's cooking meats) count as materials", function()
	local state = Mock.DefaultState()
	local MEAT = { name = "Stringy Wolf Meat", quality = 1, sellPrice = 4, classID = 15, subclassID = 0, maxStack = 10 }
	Mock.Put(state, 0, 1, 2672, 6, MEAT)
	local ns = Mock.Login(state)
	local slot, facts = ns.Compat.SlotItem(0, 1), ns.Compat.ItemFacts(2672)
	local ok1, why = ns.Pack.Eligible(slot, facts, { action = "VENDOR" }, ns.Pack.Categories({ tradeGoods = false }))
	ok(not ok1, "not offered while trade goods are off")
	eq(why, "trade goods")
	ok(ns.Pack.Eligible(slot, facts, { action = "VENDOR" }, ns.Pack.Categories({ tradeGoods = true })),
		"offered with trade goods on")
end)

test("the quest rewards, mail and purchases option is switched back on once after test builds", function()
	local state = Mock.DefaultState()
	state.savedDB = { version = 1, packMakeRoom = false }
	local ns = Mock.Login(state)
	eq(ns.db.packMakeRoom, true, "back on")
	ns.db.packMakeRoom = false
	ns.InitDB()
	eq(ns.db.packMakeRoom, false, "only once: a later choice sticks")
end)

test("the game's loot window can be dragged and opens where it was left", function()
	local state = Mock.DefaultState()
	local hooks = {}
	_G.hooksecurefunc = function(t, name, fn)
		hooks[name] = fn
	end
	local ns = Mock.Login(state)
	local lf = CreateFrame("Frame", "LootFrame")
	rawset(lf, "Open", function() end)
	rawset(lf, "HookScript", function(self, script, fn)
		self.scripts[script] = fn
	end)
	_G.LootFrame = lf
	ns.Pack.SetupLootWindow()
	ok(hooks.Open, "follows the window's Open")
	lf.GetPoint = function()
		return "TOPLEFT", UIParent, "BOTTOMLEFT", 300, 700
	end
	lf.scripts.OnDragStop(lf)
	eq(ns.db.lootPoint[3], 300, "saved where it was dropped")
	rawset(lf, "anchors", {})
	hooks.Open(lf)
	eq(rawget(lf, "anchors")[1][4], 300, "opens there")
	ns.db.lootMove = false
	rawset(lf, "anchors", {})
	hooks.Open(lf)
	eq(#rawget(lf, "anchors"), 0, "turned off: the game places it")
	_G.LootFrame, _G.hooksecurefunc = nil, nil
end)

test("Pack Yer Bags: Cancel also closes the game's loot window", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 802, 1, SCALE)
	local closed = 0
	_G.CloseLoot = function()
		closed = closed + 1
	end
	local ns = FullBags(state, 900, BILL)
	ns.Pack.Cancel()
	ok(not ns.Pack.IsShown(), "window closed")
	eq(closed, 1, "loot window closed too")
	ns.Pack.Preview()
	ns.Pack.Cancel()
	eq(closed, 1, "a preview leaves the loot window alone")
	_G.CloseLoot = nil
end)

test("Pack Yer Bags: the window is a plain panel with no title bar or close button", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 802, 1, SCALE)
	FullBags(state, 900, BILL)
	local f = _G.BagsNastyPackYerBags
	eq(rawget(f, "template"), "BackdropTemplate", "no ButtonFrameTemplate (title, portrait, X)")
	eq(rawget(f, "lootLabel"), nil, "no 'Trying to loot' label")
	has(f.lootName.text, "Curved Yellow Bill")
	has(f.lootValue.text, "3")
	eq(f.ok.text, "Delete & Loot")
end)

test("Pack Yer Bags: loot a quest needs gets a pick even when everything is worth more", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 801, 1, HIDE)
	state.items[903] = { name = "Gnoll Paw", quality = 1, sellPrice = 0, classID = 12 }
	state.loot = { { itemID = 903, count = 1, quest = 4242 } }
	local ns = Mock.Login(state)
	_G.C_QuestLog.GetTitleForQuestID = function(id)
		return id == 4242 and "Paws for Thought" or nil
	end
	Mock.Fire("LOOT_OPENED")
	Mock.Fire("UI_ERROR_MESSAGE", 3, ERR_INV_FULL)
	ok(ns.Pack.IsShown(), "window open")
	has(ns.Pack.state.loot.priority, "Needed for")
	has(ns.Pack.state.loot.priority, "Paws for Thought")
	eq(ns.Pack.state.selected, 1, "picked although the hide is worth more")
	eq(_G.BagsNastyPackYerBags.warn.text, "", "no worth-more warning for quest loot")
end)

test("Pack Yer Bags: Pawn upgrades on the chosen scales get a pick; the scale list fills the dropdowns", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 801, 1, HIDE)
	local HELM = { name = "Sturdy Helm", quality = 2, sellPrice = 40, classID = 4, equipLoc = "INVTYPE_HEAD" }
	_G.PawnIsReady = function() return true end
	_G.PawnGetAllScalesEx = function()
		return {
			{ Name = "Pawn default", LocalizedName = "Default", IsVisible = true },
			{ Name = "\"Robot\":RESTO", LocalizedName = "Robot Resto", IsVisible = false },
		}
	end
	_G.PawnGetItemData = function(link)
		return { Link = link, InvType = link:find("item:904") and "INVTYPE_HEAD" or "INVTYPE_CLOAK" }
	end
	_G.PawnGetItemDataForInventorySlot = function(slot)
		return slot == 1 and { worn = true } or nil
	end
	_G.PawnGetSingleValueFromItem = function(item, scale)
		if item.worn then
			return 100
		end
		return scale == "\"Robot\":RESTO" and 125 or 90
	end
	local ns = FullBags(state, 904, HELM)
	eq(ns.Pack.state.loot.priority, nil, "Pawn's visible default scale says no upgrade")
	ns.db.packPawn1 = "\"Robot\":RESTO"
	ns.Pack.Refresh()
	has(ns.Pack.state.loot.priority, "Upgrade: +25% Robot Resto")
	eq(ns.Pack.state.selected, 1, "picked for an upgrade")
	ns.db.packUpgrades = false
	ns.Pack.Refresh()
	eq(ns.Pack.state.loot.priority, nil, "switched off")
	-- Settings dropdowns list Pawn's scales, hidden ones too.
	ns.Settings.Open("never")
	local lists = {}
	for _, it in ipairs(ns.Settings.pages.never.items) do
		if rawget(it, "list") then
			lists[#lists + 1] = it
		end
	end
	eq(#lists, 2, "two scale dropdowns")
	local entries = lists[2].list()
	eq(entries[1][2], "None", "the second is optional")
	eq(entries[3][2], "Robot Resto")
	lists[2].set("")
	eq(ns.db.packPawn2, nil, "None clears it")
	for _, name in ipairs({ "PawnIsReady", "PawnGetAllScalesEx", "PawnGetItemData",
		"PawnGetItemDataForInventorySlot", "PawnGetSingleValueFromItem" }) do
		_G[name] = nil
	end
end)

test("Pack Yer Bags keeps materials that still give skill-ups, even with trade goods on", function()
	local state = Mock.DefaultState()
	state.skills = { [197] = 120 } -- Tailoring
	local WOOL = { name = "Wool Cloth", quality = 1, sellPrice = 33, classID = 7, subclassID = 5 }
	local COPPER = { name = "Copper Ore", quality = 1, sellPrice = 5, classID = 7, subclassID = 7 }
	Mock.Put(state, 0, 1, 840, 1, WOOL)
	Mock.Put(state, 0, 2, 841, 1, COPPER)
	local ns = FullBags(state, 900, BILL)
	ns.db.packTradeGoods = true
	ns.Pack.Refresh()
	eq(ChoiceIDs(ns), "841", "cloth kept for a tailor before the profession window was read")
	-- Opening the profession window: wool is only used by grey recipes now.
	_G.C_TradeSkillUI = {
		GetBaseProfessionInfo = function() return { professionID = 197 } end,
		GetAllRecipeIDs = function() return { 1, 2 } end,
		GetRecipeInfo = function(id)
			return { learned = true, relativeDifficulty = id == 1 and 3 or 1 }
		end,
		GetRecipeSchematic = function(id)
			return { reagentSlotSchematics = { { reagents = { { itemID = id == 1 and 840 or 2996 } } } } }
		end,
	}
	Mock.Fire("TRADE_SKILL_SHOW")
	ns.Pack.Refresh()
	eq(ChoiceIDs(ns), "841,840", "wool offered: no recipe that still gives points uses it")
	ok(ns.Pack.SkillMaterial(2996, ns.Compat.ItemFacts(2996)), "bolts still give points")
	_G.C_TradeSkillUI = nil
end)

test("Pack Yer Bags: bags full outside looting offers to free a slot; nothing is looted after", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 802, 1, SCALE)
	Mock.Put(state, 0, 2, 804, 1, CLAW)
	local ns = Mock.Login(state)
	Mock.Fire("UI_ERROR_MESSAGE", 3, ERR_INV_FULL)
	ok(ns.Pack.IsShown(), "window open without a loot window")
	ok(ns.Pack.state.loot.makeRoom, "make-room mode")
	eq(ns.Pack.state.selected, 1, "cheapest picked")
	local f = _G.BagsNastyPackYerBags
	eq(f.ok.text, "Delete")
	eq(rawget(f.swap["in"].value, "text"), "Free slot", "swap line ends in a free slot")
	ns.Pack.Confirm()
	eq(#Mock.deleted, 1, "deleted")
	Mock.Fire("BAG_UPDATE_DELAYED")
	eq(#Mock.looted, 0, "nothing looted")
	ok(not ns.Pack.IsShown(), "closed")
	ns.db.packMakeRoom = false
	Mock.Fire("UI_ERROR_MESSAGE", 3, ERR_INV_FULL)
	ok(not ns.Pack.IsShown(), "turned off")
end)

test("Pack Yer Bags: the Delete & Loot key binding presses the button", function()
	local f = io.open("Bindings.xml")
	ok(f, "Bindings.xml ships")
	local xml = f:read("*a")
	f:close()
	has(xml, "BAGSNASTY_PACKCONFIRM")
	has(xml, "BagsNasty_PackConfirm()")
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 802, 1, SCALE)
	local ns = FullBags(state, 900, BILL)
	ok(_G.BINDING_NAME_BAGSNASTY_PACKCONFIRM, "named in Key Bindings")
	_G.BagsNasty_PackConfirm()
	eq(#Mock.deleted, 1, "deleted the picked item")
	ok(ns.Pack.IsShown())
end)

test("the log keeps the last 500 lines, once per repeat, and /bn log shows it", function()
	local ns = Mock.Login(Mock.DefaultState())
	for i = 1, 520 do
		ns.Log("line " .. i)
	end
	ns.Log("line 520")
	eq(#ns.db.log, 500, "capped")
	ok(ns.db.log[1]:find("line 21", 1, true), "oldest dropped first")
	ok(ns.db.log[500]:find("line 520", 1, true), "a repeat is kept once")
	ns.Log("|cffffffff|Hitem:1:0|h[Thing]|h|r for |cffffd100x|r")
	ok(ns.db.log[500]:find("[Thing] for x", 1, true), "plain text")
	ns.Commands.Run("log")
	ok(ns.Window.IsShown(), "log window open")
	ns.Commands.Run("log clear")
	eq(#ns.db.log, 0, "cleared")
end)

print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then
	os.exit(1)
end

