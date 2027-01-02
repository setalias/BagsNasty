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
		local f = io.open((file:gsub("\\", "/")), "r")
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

test("a /reload in combat says the bags are checked when combat ends", function()
	local state = Mock.DefaultState()
	state.combat = true
	local ns = Mock.Login(state)
	eq(ns.snapshot, nil, "no scan in combat")
	has(ns.Verdicts.Build(ns.snapshot).empty, "when combat ends")
	state.combat = false
	Mock.Fire("PLAYER_REGEN_ENABLED")
	Mock.RunTimers()
	ok(ns.snapshot and ns.snapshot.assessment, "judged after combat")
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
	SlashCmdList.BAGSNASTY("summary")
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
	SlashCmdList.BAGSNASTY("summary")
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
	state.faction = "Alliance" -- the test world's turn-in NPC is Alliance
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
	-- Taking it out finishes the quest, so it is marked like any item ready to hand in.
	ok(v.readyTurnin and v.readyTurnin.fromBank, "ready once it is out of the bank")
	eq(info.label, "Turn in")
	has(info.why, "Take it out of your bank")
	eq((ns.Overlay.TextureFor(17760)), ns.Overlay.TEXTURES.QUEST)
	-- Seen later from the saved copy: still keep, still in the bank.
	Mock.Fire("BANKFRAME_CLOSED")
	ns.ScanNow("test")
	eq(ns.snapshot.bank.status, "saved")
	eq(Verdict(ns, 17760).action, "KEEP")
	ok(Verdict(ns, 17760).takeFromBank)
end)

test("Luffa is kept, with one line saying why", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 19141, 1, { name = "Luffa", quality = 2, sellPrice = 6146, classID = 4, subclassID = 0,
		maxStack = 1, equipLoc = "INVTYPE_TRINKET", reqLevel = 47 }, { bound = true })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 19141)
	eq(v.action, "KEEP")
	local info = ns.Assess.Explain(v)
	eq(info.why, "Removes bleeds. Worth holding on to.")
	eq(#info.lines, 0)
end)

test("Student Fodder is kept after the quests that hand it out are done", function()
	local state = QuestWorld()
	state.questieData.quests[79980] = { name = "Wet Job", questLevel = 32, requiredLevel = 25, sourceItemId = 216619 }
	state.completed = { [79980] = true }
	Mock.Put(state, 0, 1, 216619, 5, { name = "Student Fodder", quality = 2, sellPrice = 0, classID = 12,
		maxStack = 20 }, { bound = true })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 216619)
	eq(v.action, "KEEP")
	eq(ns.Assess.Explain(v).why, "Heals about 1,550 over 12 sec, plus 900 mana.\nSave it for an elite or an ambush.")
	-- A class without mana reads its own resource.
	for class, gives in pairs({ WARRIOR = "plus rage", ROGUE = "plus energy" }) do
		state.class = { class, class }
		ns = Mock.Login(state)
		has(ns.Assess.Explain(Verdict(ns, 216619)).why, gives)
	end
end)

-- Logs in with one bound item and one finished quest in the log that has a turn-in NPC.
local function ReadyWorld(itemID, item, quest, learned)
	local state = QuestWorld()
	state.faction = "Alliance" -- the test world's turn-in NPC is Alliance
	quest.questLevel, quest.requiredLevel, quest.finishedBy = 48, 40, state.questieData.quests[7066].finishedBy
	state.questieData.quests[79974] = quest
	state.quests = { { questID = 79974, title = quest.name, level = 48, objectives = {}, complete = true } }
	Mock.Put(state, 0, 1, itemID, 1, item, { bound = true })
	if learned then
		state.savedDB = { version = 1, learned = { items = { [itemID] = { [79974] = "provided" } }, quests = {} } }
	end
	return state
end

test("a kept item its quest only hands out is never something to turn in", function()
	for itemID, name in pairs({ [11020] = "Evergreen Pouch", [5462] = "Dartol's Rod of Transformation",
		[277507] = "Dalaran Sewer Key" }) do
		local ns = Mock.Login(ReadyWorld(itemID, { name = name, quality = 1, sellPrice = 0, classID = 12, maxStack = 1 },
			{ name = "Handed Out", sourceItemId = itemID }))
		local v = Verdict(ns, itemID)
		local info = ns.Assess.Explain(v)
		eq(info.label, "Keep", name)
		eq(v.turnin, nil, name)
		eq(v.readyTurnin, nil, name)
		eq(ns.Overlay.QuestState(v), nil, name)
		eq(table.concat(info.lines, "/"), "Used for:/[48] Handed Out (in your log)", name)
	end
end)

test("a kept item its quest does ask for names the quest when it is ready", function()
	local ns = Mock.Login(ReadyWorld(17690, { name = "Frostwolf Insignia Rank 1", quality = 2, sellPrice = 0, classID = 4,
		maxStack = 1 }, { name = "Rise and Be Recognized", objectives = { [3] = { { 17690 } } } }))
	local v = Verdict(ns, 17690)
	local info = ns.Assess.Explain(v)
	eq(v.action, "KEEP")
	eq(info.label, "Turn in")
	eq(info.why, "Quest ready:\n[48] Rise and Be Recognized")
end)

test("a reward learned as handed out by the next quest is not tied to it", function()
	for _, classID in ipairs({ 0, 12 }) do
		local state = ReadyWorld(216619, { name = "Student Fodder", quality = 2, sellPrice = 0, classID = classID,
			maxStack = 20 }, { name = "Wet Job" }, true)
		state.questieData.items[216619] = { name = "Student Fodder", questRewards = { 79980 } }
		local ns = Mock.Login(state)
		local v = Verdict(ns, 216619)
		local info = ns.Assess.Explain(v)
		eq(info.label, "Keep")
		has(info.why, "Heals about 1,550")
		eq(#info.lines, 0)
		eq(ns.Overlay.QuestState(v), nil)
	end
end)

test("one-of-a-kind items are kept even after the quest they came with is done", function()
	local state = QuestWorld()
	state.questieData.quests[4321] = { name = "Morrowgrain Research", questLevel = 50, requiredLevel = 45,
		sourceItemId = 11020 }
	state.completed = { [4321] = true }
	Mock.Put(state, 0, 1, 11020, 1, { name = "Evergreen Pouch", quality = 1, sellPrice = 0, classID = 12,
		maxStack = 1 }, { bound = true })
	Mock.Put(state, 0, 2, 12382, 1, { name = "Key to the City", quality = 2, sellPrice = 0, classID = 13, maxStack = 1 })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 11020)
	eq(v.action, "KEEP")
	eq(ns.Assess.Explain(v).why, "Grows Morrowgrain, again and again.")
	eq(Verdict(ns, 12382).action, "KEEP")
	has(ns.Assess.Explain(Verdict(ns, 12382)).why, "A key, attunement or travel item")
	-- Every entry is protected and has a line of its own.
	for itemID, why in pairs(ns.Engine.KEPT_FOR) do
		ok(ns.Engine.PROTECTED[itemID], "protected " .. itemID)
		for line in why:gmatch("[^\n]+") do
			ok(#line < 60, "short line " .. itemID)
		end
	end
end)

test("profession tools read Tool, and the swap window and vendor selling leave them alone", function()
	local TOOLS = { [2901] = "Mining Pick", [5956] = "Blacksmith Hammer", [6256] = "Fishing Pole", [7005] = "Skinning Knife" }
	local state = QuestWorld()
	local slot = 0
	for itemID, name in pairs(TOOLS) do
		slot = slot + 1
		Mock.Put(state, 0, slot, itemID, 1, { name = name, quality = 1, sellPrice = 3, classID = 2, subclassID = 14,
			maxStack = 1, equipLoc = "INVTYPE_WEAPONMAINHAND" })
	end
	Mock.Put(state, 0, slot + 1, 90700, 1, { name = "Plain Mace", quality = 1, sellPrice = 900, classID = 2,
		subclassID = 4, maxStack = 1, equipLoc = "INVTYPE_WEAPONMAINHAND" })
	local ns = Mock.Login(state)
	ns.Verdicts.merchantOpen = true
	for itemID, name in pairs(TOOLS) do
		local v = Verdict(ns, itemID)
		eq(v.action, "TOOL", name)
		eq(v.decidedBy, "PROFESSION_TOOL", name)
		ok(not ns.Verdicts.SellOffer(itemID, 3), name .. " not for sale")
		eq(ns.Overlay.TextureFor(itemID), nil, name .. " wears no bag mark")
		eq(ns.Overlay.QuestState(v), nil, name .. " is no quest item")
	end
	eq(ns.Assess.Explain(Verdict(ns, 2901)).why, "Miners need it to mine.")
	has(ns.Tooltip.LinesFor(2901)[1][1], "Tool:")
	local offered = {}
	for _, c in ipairs(ns.PYB.Choices({ makeRoom = true, value = 0, family = 0 })) do
		offered[#offered + 1] = c.itemID
	end
	eq(table.concat(offered, ","), "90700", "only the plain mace is offered")
	local facts = { name = "Mining Pick", quality = 1, sellPrice = 3, classID = 2, subclassID = 0 }
	local _, why = ns.PYB.Eligible({ itemID = 2901, count = 1 }, facts, Verdict(ns, 2901), ns.PYB.Categories())
	eq(why, "HOLD_TOOL")
end)

test("tools have a section of their own in the list, after Keep", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 2901, 1, { name = "Mining Pick", quality = 1, sellPrice = 3, classID = 2, subclassID = 0,
		maxStack = 1, equipLoc = "INVTYPE_WEAPONMAINHAND" })
	Mock.Put(state, 0, 2, 12382, 1, { name = "Key to the City", quality = 2, sellPrice = 0, classID = 13, maxStack = 1 })
	local ns = Mock.Login(state)
	local sections = ns.Verdicts.Build(ns.snapshot).sections
	local last = sections[#sections]
	eq(last.action, "TOOL")
	eq(last.label, "Tool")
	eq(last.rows[1].itemID, 2901)
	eq(sections[#sections - 1].action, "KEEP")
	has(ns.Assess.CountsText(ns.snapshot), "1 tool")
end)

test("every fishing pole is a tool, a grey one too, and a listed tool never reads Sell as junk", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 90701, 1, { name = "Some New Pole", quality = 2, sellPrice = 500, classID = 2,
		subclassID = 20, maxStack = 1, equipLoc = "INVTYPE_2HWEAPON" })
	Mock.Put(state, 0, 2, 90702, 1, { name = "Worn Pole", quality = 0, sellPrice = 5, classID = 2,
		subclassID = 20, maxStack = 1, equipLoc = "INVTYPE_2HWEAPON" })
	Mock.Put(state, 0, 3, 19970, 1, { name = "Arcanite Fishing Pole", quality = 3, sellPrice = 0, classID = 2,
		subclassID = 20, maxStack = 1, equipLoc = "INVTYPE_2HWEAPON" })
	local ns = Mock.Login(state)
	eq(Verdict(ns, 90701).action, "TOOL")
	eq(ns.Assess.Explain(Verdict(ns, 90701)).why, "You need a pole to fish.")
	eq(Verdict(ns, 90702).action, "TOOL", "grey, but not junk")
	eq(Verdict(ns, 19970).action, "TOOL", "a prize pole is a tool too")
	eq(ns.Assess.Explain(Verdict(ns, 19970)).why, "A fishing prize you can't buy.", "with its own line")
	-- Every entry has a short line of its own and is not also on the Keep list.
	for itemID, why in pairs(ns.Engine.TOOLS) do
		ok(not ns.Engine.PROTECTED[itemID], "not protected too " .. itemID)
		ok(#why < 60, "short line " .. itemID)
	end
end)

test("tool variants and campfire goods are tools, and a tool you marked to keep stays Keep", function()
	local state = QuestWorld()
	local GOODS = {
		{ 19022, "Nat Pagle's Extreme Angler FC-5000", { quality = 2, sellPrice = 28580, classID = 2, subclassID = 20 } },
		{ 12709, "Finkle's Skinner", { quality = 3, sellPrice = 40000, classID = 2, subclassID = 15 } },
		{ 4471, "Flint and Tinder", { quality = 1, sellPrice = 33, classID = 15, subclassID = 0 } },
		{ 4470, "Simple Wood", { quality = 1, sellPrice = 9, classID = 7, subclassID = 0, maxStack = 20 } },
		{ 271965, "Jewelcrafting Chisel", { quality = 0, sellPrice = 5, classID = 15, subclassID = 0 } },
	}
	for i, g in ipairs(GOODS) do
		g[3].name = g[2]
		Mock.Put(state, 0, i, g[1], 1, g[3])
	end
	local ns = Mock.Login(state)
	for _, g in ipairs(GOODS) do
		eq(Verdict(ns, g[1]).action, "TOOL", g[2])
	end
	ns.Tooltip.lastItemID = 19022
	SlashCmdList.BAGSNASTY("keep")
	eq(Verdict(ns, 19022).action, "KEEP", "your own mark wins")
end)

test("a tool you mark to always sell sells, and says what BagsNasty called it", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 2901, 1, { name = "Mining Pick", quality = 1, sellPrice = 3, classID = 2, subclassID = 0,
		maxStack = 1, equipLoc = "INVTYPE_WEAPONMAINHAND" })
	local ns = Mock.Login(state)
	ns.Tooltip.lastItemID = 2901
	SlashCmdList.BAGSNASTY("sell")
	local v = Verdict(ns, 2901)
	eq(v.action, "VENDOR")
	has(ns.Assess.Explain(v).why, "BagsNasty said: Tool.")
end)

test("a banked item is ready when the log lists nothing else open, in either objective wording", function()
	for _, objectives in ipairs({ {}, { { text = "0/1 Seed of Life", type = "item", finished = false } } }) do
		local state = QuestWorld()
		state.faction = "Alliance"
		state.bags[6] = { size = 28, family = 0, slots = {} }
		state.purchasedTabs = { 6 }
		Mock.Put(state, 6, 1, 17760, 1, SEED)
		state.quests = { { questID = 7066, title = "Seed of Life", level = 52, objectives = objectives } }
		local ns = Mock.Login(state)
		Mock.Fire("BANKFRAME_OPENED")
		Mock.RunTimers()
		ok(Verdict(ns, 17760).readyTurnin, "ready")
	end
end)

test("a banked item gets a yellow ? while the quest still needs something else", function()
	local state = QuestWorld()
	state.faction = "Alliance" -- the test world's turn-in NPC is Alliance
	state.bags[6] = { size = 28, family = 0, slots = {} }
	state.purchasedTabs = { 6 }
	Mock.Put(state, 6, 1, 17760, 1, SEED)
	state.quests = { { questID = 7066, title = "Seed of Life", level = 52, objectives = {
		{ text = "Seed of Life: 0/1", type = "item", finished = false },
		{ text = "Ancient Petal: 0/1", type = "item", finished = false },
	} } }
	local ns = Mock.Login(state)
	Mock.Fire("BANKFRAME_OPENED")
	Mock.RunTimers()
	local v = Verdict(ns, 17760)
	eq(v.readyTurnin, nil)
	eq(ns.Assess.Explain(v).label, "Keep")
	has(table.concat(ns.Assess.Explain(v).lines, "\n"), "In bank")
	eq(select(2, ns.Overlay.TextureFor(17760)), "ACTIVE", "in the log, not done: yellow")
end)

test("an outleveled library book reads review and says who takes it, with the reward", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 209847, 1, BOOK, { bound = true })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 209847)
	eq(v.action, "REVIEW")
	eq(v.decidedBy, "QUEST_OUTLEVELED")
	local info = ns.Assess.Explain(v)
	has(info.why, "Used for low level quest:\n[20] Arcanic Systems Manual")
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
	has(info.why, "Needed for unstarted quest:\nArcanic Systems Manual", "no level: the name alone, no quotes")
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
	has(ns.Assess.Explain(Verdict(ns, 5001)).why, "Quest complete:\n[30] Tokens of the Past\nThrow away.")
	has(ns.Assess.Explain(Verdict(ns, 5002)).why, "Sell to vendor.")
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
	has(ns.Assess.Explain(v).why, "Quest complete:\n[35] Crystal in the Mountains\nLevel 30 (low) gear. Throw away.")
	eq(Verdict(ns, 5008).action, "REVIEW", "gear near your level is your call")
	eq(ns.Assess.Explain(Verdict(ns, 5008)).why, "Quest complete:\n[30] A Gift of Gear\nWear it or throw it away.")
end)

test("Weapons of Choice gear sells once the quest is done, and stays while it is not", function()
	local function Bags(done)
		local state = QuestWorld()
		state.level = 26
		state.questieData.quests[893] = { name = "Weapons of Choice", questLevel = 24, requiredLevel = 17,
			objectives = { nil, nil, { { 5093 }, { 5092 }, { 5094 } } } }
		state.completed = { [893] = done or nil }
		local function Gear(name, req, class, loc)
			return { name = name, quality = 2, sellPrice = 247, classID = class, equipLoc = loc, reqLevel = req }
		end
		Mock.Put(state, 0, 1, 5092, 1, Gear("Charred Razormane Wand", 18, 2, "INVTYPE_RANGEDRIGHT"), { bound = true })
		Mock.Put(state, 0, 2, 5093, 1, Gear("Razormane Backstabber", 16, 2, "INVTYPE_WEAPON"), { bound = true })
		Mock.Put(state, 0, 3, 5094, 1, Gear("Razormane War Shield", 19, 4, "INVTYPE_SHIELD"), { bound = true })
		return Mock.Login(state)
	end
	local ns = Bags(true)
	for _, id in ipairs({ 5092, 5093, 5094 }) do
		eq(Verdict(ns, id).action, "VENDOR", id)
		eq(ns.Assess.Explain(Verdict(ns, id)).why, "Quest complete:\n[24] Weapons of Choice\nSell to vendor.")
	end
	ns = Bags(false)
	for _, id in ipairs({ 5092, 5093, 5094 }) do
		assert(Verdict(ns, id).action ~= "VENDOR" and Verdict(ns, id).action ~= "DISCARD", id)
	end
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
	has(ns.Assess.Explain(Verdict(ns, 5002)).why, "Quest complete:\n[30] Old Trophies\nSell to vendor.")
	state.auctionator = AuctionatorWith({ [5002] = { 100000, 0 } })
	ns = Mock.Login(state)
	has(ns.Assess.Explain(Verdict(ns, 5002)).why, "Quest complete:\n[30] Old Trophies\nSell on auction.")
end)

test("repeatable quests keep their items", function()
	local state = QuestWorld()
	state.completed = { [1003] = true }
	Mock.Put(state, 0, 1, 5003, 5, TOKEN)
	local ns = Mock.Login(state)
	eq(Verdict(ns, 5003).action, "KEEP")
	eq(Verdict(ns, 5003).decidedBy, "REPEATABLE_QUEST")
end)

test("gear a later quest takes gets no grey ? (writs and crates take all sorts); a quest item does", function()
	local state = QuestWorld()
	state.level = 60
	state.questieData.quests[4802] = { name = "Craftsman's Writ: Herbalist's Gloves", questLevel = 60,
		objectives = { nil, nil, { { 7349, 1 } } }, startedBy = { { 9836 } }, finishedBy = { { 9836 } } }
	state.questieData.npcs[9836] = { name = "Murache", zoneID = 46,
		spawns = { [46] = { { 65.0, 23.6 } } }, friendlyToFaction = "AH" }
	Mock.Put(state, 0, 1, 7349, 1, { name = "Herbalist's Gloves", quality = 2, sellPrice = 840, classID = 4,
		maxStack = 1, equipLoc = "INVTYPE_HAND" })
	local ns = Mock.Login(state)
	eq(Verdict(ns, 7349).quests[1].state, "OPEN")
	ok(Verdict(ns, 7349).readyTurnin, "the writ could be handed in now")
	eq(ns.Overlay.TextureFor(7349), nil, "gear: no mark, not even for a ready writ")
	state.items[7349].classID = 12
	ns = Mock.Login(state)
	ok(select(2, ns.Overlay.TextureFor(7349)) ~= nil, "a quest item: marked")
	state.questieData.quests[4802].objectives = { nil, nil, { { 7349, 1 }, { 7350, 1 } } }
	ns = Mock.Login(state)
	eq(select(2, ns.Overlay.TextureFor(7349)), "WANTED", "a quest item not ready: grey ?")
end)

test("a repeatable turn-in item gets a grey ? until every item it asks for is carried, then a ?", function()
	local state = QuestWorld()
	state.level = 60
	state.questieData.quests[4801] = { name = "Libram of Resilience", questLevel = 55, questFlags = 4096,
		objectives = { nil, nil, { { 11736, 1 }, { 11754, 1 }, { 4338, 4 } } },
		startedBy = { { 9836 } }, finishedBy = { { 9836 } } }
	state.questieData.npcs[9836] = { name = "Mathredis Firestar", zoneID = 46,
		spawns = { [46] = { { 65.0, 23.6 } } }, friendlyToFaction = "AH" }
	-- The game files the librams under Recipe (class 9).
	local LIBRAM = { name = "Libram of Resilience", quality = 2, sellPrice = 0, classID = 9, maxStack = 1 }
	local GEM = { name = "Black Diamond", quality = 2, sellPrice = 0, classID = 7, maxStack = 20 }
	local CLOTH = { name = "Mageweave Cloth", quality = 1, sellPrice = 100, classID = 7, maxStack = 20 }
	Mock.Put(state, 0, 1, 11736, 1, LIBRAM)
	Mock.Put(state, 0, 2, 11754, 1, GEM)
	Mock.Put(state, 0, 3, 4338, 2, CLOTH)
	local ns = Mock.Login(state)
	eq(Verdict(ns, 11736).action, "KEEP")
	eq(Verdict(ns, 11736).readyTurnin, nil, "two cloth short")
	eq(select(2, ns.Overlay.TextureFor(11736)), "WANTED", "still needed: grey ?")
	Mock.Put(state, 0, 4, 4338, 2, CLOTH)
	ns = Mock.Login(state)
	ok(Verdict(ns, 11736).readyTurnin, "everything carried")
	eq((ns.Overlay.TextureFor(11736)), ns.Overlay.TEXTURES.QUEST)
	eq(select(2, ns.Overlay.TextureFor(11736)), "AWAY", "ready, the NPC is elsewhere: light green")
end)

test("Libram of Resilience: the ? needs the 4 Crystal Spires and 30 gold QuestieDB leaves out", function()
	local state = QuestWorld()
	state.level = 60
	state.questieData.quests[4483] = { name = "Libram of Resilience", questLevel = 55, specialFlags = 1,
		objectives = { nil, nil, { { 11754 }, { 11567 }, { 11751 }, { 11736 } } },
		startedBy = { { 9836 } }, finishedBy = { { 9836 } } }
	state.questieData.npcs[9836] = { name = "Mathredis Firestar", zoneID = 46,
		spawns = { [46] = { { 65.0, 23.6 } } }, friendlyToFaction = "AH" }
	local function Thing(name, stack)
		return { name = name, quality = 2, sellPrice = 0, classID = 12, maxStack = stack or 1 }
	end
	Mock.Put(state, 0, 1, 11736, 1, Thing("Libram of Resilience"))
	Mock.Put(state, 0, 2, 11754, 1, Thing("Black Diamond", 20))
	Mock.Put(state, 0, 3, 11751, 1, Thing("Burning Essence", 20))
	Mock.Put(state, 0, 4, 11567, 1, Thing("Crystal Spire", 20))
	state.money = 400000
	local ns = Mock.Login(state)
	eq(Verdict(ns, 11736).readyTurnin, nil, "one Crystal Spire of four")
	Mock.Put(state, 0, 4, 11567, 4, Thing("Crystal Spire", 20))
	state.money = 290000
	ns = Mock.Login(state)
	eq(Verdict(ns, 11736).readyTurnin, nil, "29 gold of 30")
	state.money = 300000
	ns = Mock.Login(state)
	ok(Verdict(ns, 11736).readyTurnin, "all of it")
	local reward = table.concat(ns.Assess.RewardLine(Verdict(ns, 11736)) or {}, "\n")
	has(reward, "A head or leg enchant: +20 fire resistance.", "says what the Lesser Arcanum does")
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
	has(ns.Assess.Explain(v).why, "Cannot complete quest:\n[45] Path A\nYou took another quest that rules it out. Throw away.")
end)

test("an item that starts a quest says use it, and who to bring it to", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 5007, 1, LETTER, { startsQuest = 1007 })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 5007)
	eq(v.action, "USE")
	has(ns.Assess.Explain(v).why, "Starts quest:\n[48] A Sealed Letter\nRight-click it to begin.")
	eq(select(2, ns.Overlay.TextureFor(v.itemID)), "WANTED", "a grey ?: the quest is not in the log")
	has(ns.Tooltip.LinesFor(v.itemID)[1][1], ns.Tooltip.ICONS.WANTED, "the same grey ? in the tooltip")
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

test("the Cenarion Beacon reads Maybe and says what it does", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 11511, 1, { name = "Cenarion Beacon", quality = 1, sellPrice = 0, classID = 12, maxStack = 1 })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 11511)
	eq(v.action, "REVIEW")
	has(ns.Assess.Explain(v).why, "Maybess Riverbreeze")
end)

test("Scarlet Banner Echoes, the Rune of Opening and the Rusted Cage Key say what they are for", function()
	for class, name in pairs({ MAGE = "Mage", PRIEST = "Priest" }) do
		local state = QuestWorld()
		state.class = { name, class }
		for i, itemID in ipairs({ 215425, 215427, 215428, 215426 }) do
			Mock.Put(state, 0, i, itemID, 1, { name = "Echo " .. i, quality = 1, sellPrice = 0, classID = 15,
				subclassID = 0, maxStack = 1, tip = { "Use: Honor the archivists." } }, { bound = true })
		end
		Mock.Put(state, 0, 5, 3745, 1, { name = "Rune of Opening", quality = 1, sellPrice = 0, classID = 12,
			maxStack = 20, tip = { "Use: Opens certain Dalaran-sealed containers." } })
		Mock.Put(state, 0, 6, 216523, 1, { name = "Rusted Cage Key", quality = 1, sellPrice = 0, classID = 15,
			subclassID = 0, maxStack = 1, tip = { "Classes: Mage", "Use: Opens Rusted Cage" } }, { bound = true })
		local ns = Mock.Login(state)
		for i, itemID in ipairs({ 215425, 215427, 215428, 215426 }) do
			local v = Verdict(ns, itemID)
			eq(v.action, "KEEP")
			has(ns.Assess.Explain(v).why, ({ "1st", "2nd", "3rd", "4th" })[i])
		end
		eq(Verdict(ns, 3745).action, "REVIEW")
		has(ns.Assess.Explain(Verdict(ns, 3745)).why, "Hidden Strongboxes")
		local key = Verdict(ns, 216523)
		eq(key.action, class == "MAGE" and "REVIEW" or "DISCARD", class)
		local why = ns.Assess.Explain(key).why
		has(why, class == "MAGE" and "Opens the cage" or "Only Mages can use it")
	end
end)

test("the tooltip shows Keep with the grey ? of the bag slot until the item can be handed in", function()
	local state = QuestWorld()
	state.level = 60
	state.questieData.quests[4801] = { name = "Libram of Resilience", questLevel = 55, questFlags = 4096,
		objectives = { nil, nil, { { 11736, 1 }, { 11754, 1 } } },
		startedBy = { { 9836 } }, finishedBy = { { 9836 } } }
	state.questieData.npcs[9836] = { name = "Mathredis Firestar", zoneID = 46,
		spawns = { [46] = { { 65.0, 23.6 } } }, friendlyToFaction = "AH" }
	Mock.Put(state, 0, 1, 11736, 1,
		{ name = "Libram of Resilience", quality = 2, sellPrice = 0, classID = 9, maxStack = 1 })
	local ns = Mock.Login(state)
	eq(select(2, ns.Overlay.TextureFor(11736)), "WANTED")
	local first = ns.Tooltip.LinesFor(11736)[1][1]
	has(first, ns.Tooltip.ICONS.WANTED .. "|cffbfbfbfKeep:")
	-- Everything carried: ready to hand in, no longer grey.
	Mock.Put(state, 0, 2, 11754, 1, { name = "Black Diamond", quality = 2, sellPrice = 0, classID = 7, maxStack = 20 })
	ns = Mock.Login(state)
	has(ns.Tooltip.LinesFor(11736)[1][1], ns.Tooltip.ICONS.AWAY)
	-- Kept with no quest behind it: the green check stays.
	eq(ns.Overlay.QuestState({ action = "KEEP", quests = {} }), nil, "no quest: green check")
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
	has(ns.Assess.Explain(v).why, "Needed for quest: A Forever Quest (4/4)")
	eq(select(2, ns.Overlay.TextureFor(7001)), "ACTIVE", "a yellow ? on the bag slot")
	has(ns.Tooltip.LinesFor(7001)[1][1], ns.Tooltip.ICONS.ACTIVE .. "|cffffe533Keep:", "and in the tooltip")
end)

test("a Plague Records drop names the weekly and lists the bosses still needed", function()
	local function World(carried, banked)
		local state = QuestWorld()
		state.level = 60
		state.areas[33], state.areas[2017], state.areas[2057] = "Stranglethorn Vale", "Stratholme", "Scholomance"
		local names = { [272023] = "Headmaster's Records", [272024] = "Grain Shipment Records",
			[272025] = "Dathrohan's Correspondence" }
		local function Item(id)
			return { name = names[id], quality = 1, sellPrice = 0, classID = 12 }
		end
		local held = {}
		for slot, id in ipairs(carried) do
			Mock.Put(state, 0, slot, id, 1, Item(id))
			held[id] = true
		end
		if banked then
			state.bags[6] = { size = 28, family = 0, slots = {} }
			state.purchasedTabs = { 6 }
			Mock.Put(state, 6, 1, banked, 1, Item(banked))
		end
		local objectives = {}
		for _, id in ipairs({ 272023, 272024, 272025 }) do
			objectives[#objectives + 1] = { text = (held[id] and "1/1 " or "0/1 ") .. names[id], type = "item",
				finished = held[id] or false }
		end
		state.quests = { { questID = 96087, title = "In Demand - Plague Records", level = 60,
			complete = #carried == 3, objectives = objectives } }
		return Mock.Login(state)
	end
	local ns = World({ 272023 })
	local info = ns.Assess.Explain(Verdict(ns, 272023))
	eq(info.label, "Keep")
	eq(info.why, "Needed for weekly quest: [60] In Demand - Plague Records (1/1)")
	eq(table.concat(info.lines, "\n"), table.concat({
		"Still needed from:",
		"Stratholme (undead side): Baron Rivendare",
		"Stratholme (Scarlet side): Grand Crusader Dathrohan",
		"Then bring all 3 to:",
		"Pix Xizzix, Booty Bay",
		"Stranglethorn Vale 28.4, 75.8",
	}, "\n"))
	ns = World({ 272024, 272025 })
	for _, id in ipairs({ 272024, 272025 }) do
		info = ns.Assess.Explain(Verdict(ns, id))
		eq(info.lines[2], "Scholomance: Darkmaster Gandling")
		eq(info.lines[3], "Then bring all 3 to:")
	end
	ns = World({ 272023, 272024 }, 272025)
	Mock.Fire("BANKFRAME_OPENED")
	Mock.RunTimers()
	info = ns.Assess.Explain(Verdict(ns, 272023))
	eq(info.lines[1], "In your bank: the one from Stratholme (Scarlet side)")
	ns = World({ 272023, 272024, 272025 })
	info = ns.Assess.Explain(Verdict(ns, 272023))
	eq(info.label, "Turn in")
	eq(info.why, "Quest ready:\n[60] In Demand - Plague Records (1/1)")
	eq(info.lines[1], "Pix Xizzix, Booty Bay")
end)

test("each In Demand weekly has its own items, and only the one in the log lists bosses", function()
	local HD = Mock.Login(QuestWorld()).HandData
	local owner, quests = {}, 0
	for questID, quest in pairs(HD.QUESTS) do
		quests = quests + 1
		eq(#quest.pieces, 3)
		for _, piece in ipairs(quest.pieces) do
			eq(owner[piece.item], nil, "one item, one quest")
			owner[piece.item] = questID
		end
	end
	eq(quests, 4)
	for questID, quest in pairs(HD.QUESTS) do
		for i, piece in ipairs(quest.pieces) do
			for _, taken in ipairs({ true, false }) do
				local state = QuestWorld()
				state.level = 60
				Mock.Put(state, 0, 1, piece.item, 1, { name = "Piece", quality = 1, sellPrice = 0, classID = 12 })
				-- Not taken: another week's quest is in the log instead.
				local logged = taken and questID or (questID == 96075 and 96076 or 96075)
				state.quests = { { questID = logged, title = HD.QUESTS[logged].facts.name, level = 60, objectives = {
					{ text = (taken and "1/1 Piece" or "0/1 Other"), type = "item", finished = taken },
				} } }
				local ns = Mock.Login(state)
				local v = Verdict(ns, piece.item)
				eq(v.action, "KEEP")
				local info = ns.Assess.Explain(v)
				has(info.why, quest.facts.name)
				if taken then
					has(info.why, "Needed for weekly quest: ")
					eq(info.lines[1], "Still needed from:")
					has(info.lines[2], quest.pieces[i == 1 and 2 or 1].boss)
					has(info.lines[3], quest.pieces[i == 3 and 2 or 3].boss)
				else
					has(info.why, "Weekly quest, not in your log:")
					eq(info.label, "Keep")
					eq(info.lines[1], "Pix Xizzix, Booty Bay")
				end
			end
		end
	end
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
	eq(v.action, "REVIEW", "a reward that does something: Maybe, it is just a reward")
	local e = ns.Assess.Explain(v)
	has(e.why, "Reward from quest:\n[10] Sleep Tight")
	has(e.why, "No quest needs it. Keep it if you use it.")
	hasnt(e.why, "Unfurl", "never repeats the game's text")
	eq(Verdict(ns, 280612).action, "REVIEW")
	has(ns.Assess.Explain(Verdict(ns, 280612)).why, "An Unfortunate End")
	has(ns.Assess.Explain(Verdict(ns, 280612)).why, "Forever secrets", "the torch says why it might matter")
	hasnt(ns.Assess.Explain(Verdict(ns, 280612)).why, "Keep it if you use it.")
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
	eq(ns.QuestData.LinksFor(235256)[1][1], 86747, "Severed Legashi Horn: Legashi Horns")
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

test("fishing bait is never a quest item, even when another faction's quest uses it", function()
	local state = QuestWorld()
	state.questieData.quests[1030] = { name = "Fishin' Time", questLevel = 10, requiredRaces = 1,
		objectives = { nil, nil, { { 6530 }, { 6531 } } } }
	state.questieData.items = state.questieData.items or {}
	state.questieData.items[6530] = { vendors = { 1234 } }
	Mock.Put(state, 0, 1, 6530, 20, { name = "Nightcrawlers", quality = 1, sellPrice = 1, classID = 0,
		subclassID = 8, maxStack = 20, use = "When applied to your fishing pole, increases fishing skill by 50." },
		{ bound = false })
	-- Bait no vendor sells and no tooltip says so: still everyday when the use text names fishing.
	Mock.Put(state, 0, 2, 6531, 5, { name = "Odd Lure", quality = 1, sellPrice = 1, classID = 0,
		subclassID = 8, maxStack = 20, use = "Attach to your fishing pole." }, { bound = false })
	local ns = Mock.Login(state)
	eq(Verdict(ns, 6530), nil, "no verdict for bait")
	eq(Verdict(ns, 6531), nil, "no verdict for a lure")
end)

test("a readable quest item no quest uses says so, as a Maybe (Forever may add its quest)", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 250001, 1, { name = "Mystery Letter", quality = 1, sellPrice = 0, classID = 12,
		tip = { "<Right Click to Read>" } }, { bound = true })
	Mock.Put(state, 0, 2, 250002, 1, { name = "Mystery Thing", quality = 1, sellPrice = 0, classID = 12 },
		{ bound = true })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 250001)
	eq(v.action, "REVIEW")
	eq(ns.Assess.Explain(v).why:match("^[^\n]*"), "Something to read. No known quest uses it.")
	eq(ns.Assess.Explain(Verdict(ns, 250002)).why:match("^[^\n]*"), "Unknown quest item", "not readable: unchanged")
end)

test("hand-checked lore and unshipped quest items get clear verdicts", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 11108, 1, { name = "Faded Photograph", quality = 1, sellPrice = 0, classID = 12,
		tip = { "<Right Click to Read>" } }, { bound = false })
	Mock.Put(state, 0, 2, 7333, 1, { name = "Overseer's Whistle", quality = 1, sellPrice = 0, classID = 12 },
		{ bound = true })
	Mock.Put(state, 0, 3, 10818, 1, { name = "Yeh'kinya's Scroll", quality = 1, sellPrice = 0, classID = 12,
		use = "Use within the Sanctum of the Fallen God." }, { bound = true })
	local ns = Mock.Login(state)
	eq(Verdict(ns, 11108).action, "DISCARD", "keepsake")
	eq(Verdict(ns, 7333).action, "DISCARD", "quest never shipped")
	eq(Verdict(ns, 10818).action, "KEEP", "summons the Avatar of Hakkar")
end)

test("Belamoore's Research Journal is a book to read, not an unknown quest item", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 3711, 1, { name = "Belamoore's Research Journal", quality = 1, sellPrice = 0, classID = 12 },
		{ bound = false })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 3711)
	eq(v.action, "DISCARD", "no vendor price: throw away")
	eq(ns.Assess.Explain(v).why, "A journal to read. Its quest never made it into the game.\nThrow away.")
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
	eq(Verdict(ns, 9252).action, "VENDOR", "map quest done: the fragments can go, and a vendor pays for them")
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
	has(ns.Assess.Explain(v).why, "Used for summon during completed quest:\n[33] The Giant in the Den\nKeep if you want to summon again.")

	state = MalletWorld({ "Human", "Human", 1 })
	state.faction = "Alliance"
	ns = Mock.Login(state)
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
	has(info.why, "[50] Gahz'rilla")
	eq(info.lines[1], "Mallet of Zul'Farrak summons Gahz'rilla (level 46 elite)")
	eq(info.lines[2], "Zul'Farrak", "no -1, -1 coordinates inside an instance")
	eq(info.lines[3], nil, "no drops line")
	hasnt(ns.Assess.Explain(v).why, "|c", "export has no color codes")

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
	local world = QuestWorld()
	Mock.Put(world, 0, 1, 5001, 1, { name = "Old Token", quality = 1, classID = 12, sellPrice = 0 })
	local ns = Mock.Login(world)
	eq(ns.lastError, nil, "options and minimap built without errors")
	eq(#Mock.settings.categories, 1, "one entry under AddOns")
	eq(Mock.settings.subcategories, nil, "no Pack Yer Bags subpage any more")
	local category = Mock.settings.categories[1]
	eq(category.name, "BagsNasty")
	ns.Options.openButton.scripts.OnClick(ns.Options.openButton)
	ok(ns.Settings.IsShown(), "Open settings opens the window")
	eq(ns.db.settingsPage, "display", "first page")
	local found = false
	for _, name in ipairs(UISpecialFrames) do
		found = found or name == "BagsNastySettings"
	end
	ok(found, "Escape closes it")
	for _, key in ipairs({ "display", "turnins", "verdicts", "keep", "sell", "help" }) do
		ns.Settings.Open(key)
		eq(ns.lastError, nil, key .. " builds without errors")
		eq(ns.Settings.pages[key].scroll.shown, true, key .. " shown")
	end
	Mock.RunTimers()
	eq(ns.db.settingsPage, "help", "remembers the last page")
	eq(ns.Settings.pages.keep.scroll.shown, false, "one page at a time")
	has(table.concat(ns.Options.StatusLines(), "\n"), "QuestieDB: ready")
	has(ns.Options.StatusLines()[1], "QuestieDB", "QuestieDB first")
	local status = ns.Options.StatusLines()
	has(status[#status], "Version", "version last")
	-- A setting that depends on another greys out with it.
	ns.Settings.Open("display")
	local tooltips, hide = ns.Settings.pages.display.items[4], ns.Settings.pages.display.items[5]
	-- The preview strip shows an item from the bags as its tooltip and bag slot show it.
	local preview = ns.Settings.preview
	ok(preview.frame and preview.name.text ~= "", "the preview names an item")
	has(preview.lines[1].text, ":|r ", "its verdict line")
	eq(preview.slots[1].itemID, preview.itemID, "the first slot is picked")
	eq(preview.slots[1].ring.shown, true, "and lit")
	-- The kit's page pictures and boxed sections.
	local boxes = ns.Settings.pages.display.boxes
	eq(boxes and #boxes, 5, "every section sits in a box")
	tooltips.check.scripts.OnClick(tooltips.check)
	eq(ns.db.tooltips, false, "tooltips off")
	eq(preview.lines[1].text, "Tooltip lines are off.", "the preview follows the switch")
	eq(hide.check.enabled, false, "Questie line setting greyed out")
	-- Reset page: the display page's settings go back, other pages' stay; Undo returns them.
	ns.db.minimapHide, ns.db.wayKey, ns.db.mapPins = true, "ALT-W", false
	local win = ns.Settings.Window()
	local reset = win.resetButton
	reset.scripts.OnClick(reset)
	eq(ns.db.tooltips, true, "tooltips back on")
	eq(ns.db.minimapHide, false, "minimap button back")
	eq(ns.db.wayKey, "ALT-W", "the Turn-ins page is untouched")
	eq(ns.db.mapPins, false)
	eq(preview.lines[1].text ~= "Tooltip lines are off.", true, "the preview follows the reset")
	reset.scripts.OnClick(reset)
	eq(ns.db.tooltips, false, "undo")
	eq(ns.db.minimapHide, true)
	ns.Settings.Open("turnins")
	reset.scripts.OnClick(reset)
	eq(ns.db.wayKey, "ALT-BUTTON2", "the key picker resets too")
	eq(ns.db.mapPins, true)
	eq(win.resetSaid.text, "2 settings are back to their defaults.")
	ns.db.minimapHide, ns.db.tooltips = false, false
	ns.Options.UpdateMinimap()
	ns.Settings.Open("display")
	ns.Settings.frame:Hide()
	local button = _G.BagsNastyMinimapButton
	eq(button.shown, true, "minimap button shown by default")
	button.scripts.OnClick(button, "LeftButton")
	ok(ns.Settings.IsShown(), "left-click opens the window")
	eq(ns.db.settingsPage, "display", "on the last page")
	ns.Settings.frame:Hide()
	_G.BagsNasty_OnCompartmentClick(nil, "LeftButton")
	ok(ns.Settings.IsShown(), "the compartment opens it too")
	ns.Settings.frame:Hide()
	ns.Commands.Run("options")
	ok(ns.Settings.IsShown(), "/bn options opens it")
	button.scripts.OnClick(button, "RightButton")
	eq(_G.BagsNastyVerdicts and _G.BagsNastyVerdicts.shown, true, "right-click opens the verdict window")
	-- The same click again closes what it opened.
	button.scripts.OnClick(button, "RightButton")
	eq(_G.BagsNastyVerdicts.shown, false, "right-click again closes the verdict list")
	button.scripts.OnClick(button, "RightButton")
	eq(_G.BagsNastyVerdicts.shown, true, "and once more opens it")
	ok(ns.Settings.IsShown(), "settings still open from /bn options")
	button.scripts.OnClick(button, "LeftButton")
	ok(not ns.Settings.IsShown(), "left-click closes the open settings")
	button.scripts.OnClick(button, "LeftButton")
	ok(ns.Settings.IsShown(), "and once more opens them")
	-- The swap setting turns the clicks around.
	ns.Settings.frame:Hide()
	_G.BagsNastyVerdicts.shown = false
	ns.db.minimapListLeft = true
	button.scripts.OnClick(button, "RightButton")
	ok(ns.Settings.IsShown(), "swapped: right-click opens settings")
	button.scripts.OnClick(button, "LeftButton")
	eq(_G.BagsNastyVerdicts.shown, true, "swapped: left-click opens the verdict list")
	ns.db.minimapListLeft = false
	ns.Commands.Run("minimap")
	eq(button.shown, false, "/bn minimap hides it")
	eq(ns.db.minimapHide, true)
end)

test("settings are on the minimap button's left click, also for players from before 2.18", function()
	for _, old in ipairs({ "none", true, false }) do
		local state = QuestWorld()
		if old ~= "none" then
			state.savedDB = { version = 1, minimapSwap = old, tooltips = false }
		end
		local ns = Mock.Login(state)
		eq(ns.db.minimapListLeft, false)
		eq(ns.db.minimapSwap, nil, "the old key is gone")
		if old ~= "none" then
			eq(ns.db.tooltips, false, "other settings stay")
		end
	end
end)

test("the waypoint key is Alt + Right click by default; turning it off sticks", function()
	local state = QuestWorld()
	local ns = Mock.Login(state)
	eq(ns.db.wayKey, "ALT-BUTTON2", "on out of the box")
	eq(ns.Waypoint.Label(ns.db.wayKey), "Alt + Right click")
	ns.Settings.Open("waypoint") -- the old key: the Waypoint page is part of Turn-ins now
	eq(ns.db.settingsPage, "turnins")
	local picker
	for _, it in ipairs(ns.Settings.pages.turnins.items) do
		local c = rawget(it, "control")
		picker = picker or (c and rawget(c, "label") and c)
	end
	ok(picker, "the key button")
	eq(picker.label.text, "Alt + Right click", "shows the key")
	picker.scripts.OnClick(picker, "RightButton")
	eq(ns.db.wayKey, false, "turned off, not forgotten")
	eq(picker.label.text, "Off")
	state.savedDB = ns.db
	ns = Mock.Login(state)
	eq(ns.db.wayKey, false, "stays off after a reload")
	state.savedDB = { version = ns.DB_VERSION, wayKey = "ALT-W" }
	ns = Mock.Login(state)
	eq(ns.db.wayKey, "ALT-W", "a key picked before stays")
end)

test("settings search looks through BagsNasty's pages; the menu shows the version", function()
	local ns = Mock.Login(QuestWorld())
	ns.Settings.Open("display")
	local S = ns.Settings.Window()
	local box = S.searchBox
	box:SetText("waypoint key")
	box.scripts.OnTextChanged(box)
	ok(S.searching, "searching")
	eq(S.hits[1].key, "turnins", "the waypoint key is on Turn-ins")
	box.scripts.OnEnterPressed(box)
	eq(ns.db.settingsPage, "turnins", "Enter opens it")
	box.scripts.OnEscapePressed(box)
	eq(ns.lastError, nil, "every page built for the search")
	eq(S.version, "dev", "version at the foot of the menu")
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

test("a header count filters the verdict list to its section", function()
	local state = QuestWorld()
	state.completed = { [1001] = true }
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	Mock.Put(state, 0, 2, 209847, 1, BOOK, { bound = true })
	local ns = Mock.Login(state)
	local data = ns.Verdicts.Show()
	eq(ns.Verdicts.PaintCounts(data), 2, "one count per section")
	ns.Verdicts.Filter("REVIEW")
	eq(ns.Verdicts.Render(data), 2, "only Maybe: its heading and item")
	ns.Verdicts.Toggle("REVIEW")
	eq(ns.Verdicts.filter, nil, "its heading goes back to all")
	eq(ns.Verdicts.Render(data), 4)
	ns.Verdicts.Filter("DISCARD")
	ns.Verdicts.Filter("DISCARD")
	eq(ns.Verdicts.filter, nil, "a second click shows all")
	ns.Verdicts.Filter("USE")
	eq(ns.Verdicts.Render(data), 4, "a section that is gone shows all")
	eq(ns.Verdicts.filter, nil)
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

test("quest names carry no difficulty color, next to the ? colors it read as progress", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 209847, 1, BOOK, { bound = true })
	local ns = Mock.Login(state)
	local info = ns.Assess.Explain(Verdict(ns, 209847))
	hasnt(info.why .. table.concat(info.lines, "\n"), "|c")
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
	SlashCmdList.BAGSNASTY("summary")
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

test("material tooltips list the account's recipes that use them, without naming who knows them", function()
	local state = QuestWorld()
	local ns = Mock.Login(state)
	local wasT = _G.C_TradeSkillUI
	local recipes = {
		[1] = { name = "Major Mana Potion", reagents = { { 13463, 3 }, { 13467, 2 } } },
		[2] = { name = "Flask of Distilled Wisdom", reagents = { { 13463, 7 }, { 13468, 1 } } },
		[3] = { name = "Unlearned Brew", learned = false, reagents = { { 13463, 1 } } },
	}
	_G.C_TradeSkillUI = {
		GetBaseProfessionInfo = function() return { professionID = 171 } end,
		GetAllRecipeIDs = function() return { 1, 2, 3 } end,
		GetRecipeInfo = function(id) return { name = recipes[id].name, learned = recipes[id].learned ~= false } end,
		GetRecipeSchematic = function(id)
			local slots = {}
			for _, r in ipairs(recipes[id].reagents) do
				slots[#slots + 1] = { quantityRequired = r[2], reagents = { { itemID = r[1] } } }
			end
			return { reagentSlotSchematics = slots }
		end,
	}
	Mock.Fire("TRADE_SKILL_SHOW")
	Mock.RunTimers()
	-- A second character knows the same potion: it is listed once.
	ns.Recipes.Record("Other-Alt", 171, { [9] = { name = "Major Mana Potion", reagents = { [13463] = 3 } } })
	local tip = FakeTooltip()
	Mock.tooltipCalls[1].fn(tip, { id = 13463 })
	local text = tip:Text()
	has(text, "Craftable:", "header")
	has(text, "Flask of Distilled Wisdom\n    Major Mana Potion", "both learned recipes, sorted, once each, a line each")
	hasnt(text, "Unlearned Brew", "recipes not learned are left out")
	hasnt(text, "Other", "no character names")
	local plain = FakeTooltip()
	Mock.tooltipCalls[1].fn(plain, { id = 99999 })
	eq(#plain.lines, 0, "an item no recipe uses gets nothing")
	ns.db.recipeTooltips = false
	local off = FakeTooltip()
	Mock.tooltipCalls[1].fn(off, { id = 13463 })
	hasnt(off:Text(), "Craftable", "the setting turns it off")
	ns.db.recipeTooltips = true
	_G.C_TradeSkillUI = wasT
end)

test("dropped professions lose their recipes, gathering ones may show under either skill line", function()
	local ns = Mock.Login(QuestWorld())
	for _, line in ipairs({ 171, 182, 185, 9999 }) do
		ns.Recipes.Record("Main-X", line, { [line] = { name = "Recipe " .. line, reagents = { [line] = 1 } } })
	end
	ns.Recipes.Forget("Main-X", { [2944] = { rank = 300 }, [185] = { rank = 300 } })
	eq(ns.Recipes.UsesFor(171), nil, "Alchemy was dropped")
	eq(#ns.Recipes.UsesFor(182), 1, "Herbalism is still there as 2944")
	eq(#ns.Recipes.UsesFor(185), 1, "Cooking is kept")
	eq(#ns.Recipes.UsesFor(9999), 1, "an unknown skill line is never dropped")
end)

test("more than twelve recipes read 'and N more'", function()
	local ns = Mock.Login(QuestWorld())
	local list = {}
	for i = 1, 15 do
		list[i] = { name = ("Recipe %02d"):format(i), reagents = { [2447] = 1 } }
	end
	ns.Recipes.Record("Main-X", 185, list)
	local lines = ns.Recipes.LinesFor(2447)
	eq(#lines, 14, "heading, twelve names, and the rest")
	has(lines[13][1], "Recipe 12", "twelfth name")
	has(lines[14][1], "and 3 more", "capped at twelve names")
end)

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
	has(text, "Maybe:|r Used for low level quest:\n    [20] Arcanic Systems Manual", "indented")
	hasnt(text, "BagsNasty:")
	hasnt(text, "|T", "Maybe has no icon: a ? always means a quest, by its color")
	has(text, "    Little XP at your level. Still gives:\n    + 250 Undercity rep")
	has(text, "    Owen Thadd\n    Undercity")
	for _, l in ipairs(tip.lines) do
		if l.text:find("Owen Thadd", 1, true) or l.text:find("Undercity 73", 1, true) then
			eq(l.wrap, false, "short details stay whole: " .. l.text)
		end
	end
	eq(tip.lines[2].wrap, true, "the verdict sentence wraps")
	eq(ns.Tooltip.Short("Chief Engineer Bilgewhizzle (Gadgetzan Water Co.)"), true)
	eq(ns.Tooltip.Short("Class quest items often cannot be replaced, keep unless certain."), false)
	eq(ns.Tooltip.Short("[46] Tanaris Field Sampling (1/1)"), true)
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
	has(extra, "Also used for:\n[52] Stealing Knowledge (quest complete)")
	hasnt(extra, "Delivery to Magatha", "the quest the sentence names is not repeated")
	local plain = table.concat(ns.Assess.Explain(v).lines, "\n")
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

-- ---------------------------------------------------------------- 2026-12 sweep fixes (real item and quest shapes)

-- The plain sentence for an item: from the bags when carried, else worked out as on hover.
local function PlainWhy(ns, itemID)
	local v = Verdict(ns, itemID) or ns.Assess.ForItem(itemID)
	return v and ns.Assess.Explain(v).why, v
end

test("Forever's \"<This item can be read>\" line marks a readable item: Maybe, something to read", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 227658, 1, { name = "Shadowsworn Note", quality = 1, sellPrice = 0, classID = 12,
		maxStack = 1, tip = { "Binds when picked up", "<This item can be read>" } }, { bound = true })
	Mock.Put(state, 0, 2, 21130, 1, { name = "Diary of Weavil", quality = 1, sellPrice = 0, classID = 15,
		subclassID = 0, maxStack = 1, tip = { "Binds when picked up", "<This item can be read>" } }, { bound = true })
	local ns = Mock.Login(state)
	for _, id in ipairs({ 227658, 21130 }) do
		local why, v = PlainWhy(ns, id)
		eq(v.action, "REVIEW", "readable " .. id)
		eq(v.decidedBy, "QUEST_READ_ONLY", "readable " .. id)
		eq(why, "Something to read. No known quest uses it.")
	end
end)

test("a summoning quest item reads Maybe after its quest, a quest disguise is Trash", function()
	local state = QuestWorld()
	local quests = state.questieData.quests
	quests[881] = { name = "Echeyakee", questLevel = 16, sourceItemId = 10327 }
	quests[656] = { name = "Summoning the Princess", questLevel = 50, sourceItemId = 4472 }
	quests[6570] = { name = "Emberstrife", questLevel = 60, sourceItemId = 16787 }
	state.completed = { [881] = true, [656] = true, [6570] = true, [1001] = true }
	Mock.Put(state, 0, 1, 10327, 1, { name = "Horn of Echeyakee", quality = 1, sellPrice = 0, classID = 12, maxStack = 1,
		tip = { "Quest Item", "Unique" }, use = "Blow near Echeyakee's Lair. (30 Sec Cooldown)", spellID = 12189,
		spellName = "Summon Echeyakee" })
	-- No Use: line at all, only the spell it casts.
	Mock.Put(state, 0, 2, 4472, 1, { name = "Scroll of Myzrael", quality = 1, sellPrice = 0, classID = 12, maxStack = 1,
		tip = { "Quest Item", "Unique" }, spellID = 4954, spellName = "Summon Myzrael" })
	Mock.Put(state, 0, 3, 16787, 1, { name = "Amulet of Draconic Subversion", quality = 1, sellPrice = 0, classID = 12,
		maxStack = 1, equipLoc = "INVTYPE_NECK", tip = { "Quest Item", "Unique" },
		use = "Use to disguise yourself as a member of the Black Dragonflight.", spellID = 16739,
		spellName = "Illusion: Black Dragonkin" })
	Mock.Put(state, 0, 4, 5001, 1, TOKEN)
	local ns = Mock.Login(state)
	local why, v = PlainWhy(ns, 10327)
	eq(v.action, "REVIEW")
	eq(why, "Used for summon during completed quest:\n[16] Echeyakee\nKeep if you want to summon again.")
	why, v = PlainWhy(ns, 4472)
	eq(v.action, "REVIEW", "the spell name alone says it summons")
	has(why, "Keep if you want to summon again.")
	why, v = PlainWhy(ns, 16787)
	eq(v.action, "DISCARD", "a quest disguise has no use once its quest is done")
	hasnt(why, "It has a use.")
	eq(Verdict(ns, 5001).action, "DISCARD", "a plain finished quest item is still Trash")
end)

test("a quest tool whose use only has a cooldown is Trash once its quest is done", function()
	local state = QuestWorld()
	local quests = state.questieData.quests
	quests[56] = { name = "All Along the Watchtowers", questLevel = 56, sourceItemId = 12815 }
	state.completed = { [56] = true }
	Mock.Put(state, 0, 1, 12815, 1, { name = "Beacon Torch", quality = 1, sellPrice = 0, classID = 12, maxStack = 1,
		tip = { "Quest Item", "Unique" }, spellID = 17045, spellName = "Beacon Torch",
		use = "Place in the doorway at one of Andorhal's ruined towers as a magical marker for future troop movement. (2 Min Cooldown)" })
	local ns = Mock.Login(state)
	local why, v = PlainWhy(ns, 12815)
	eq(v.action, "DISCARD")
	hasnt(why, "It has a use.")
	state.completed = {}
	ns = Mock.Login(state)
	eq(Verdict(ns, 12815).action ~= "DISCARD", true, "kept while the quest is ahead")
end)

test("a quest item with something inside is never Trash after its quest", function()
	local state = QuestWorld()
	state.questieData.quests[1520] = { name = "Lockbox Run", questLevel = 30, sourceItemId = 7870 }
	state.completed = { [1520] = true }
	Mock.Put(state, 0, 1, 7870, 1, { name = "Thaumaturgy Vessel Lockbox", quality = 1, sellPrice = 0, classID = 12,
		maxStack = 1, tip = { "Quest Item", "<Right Click to Open>" } }, { loot = true })
	local ns = Mock.Login(state)
	local v = Verdict(ns, 7870)
	eq(v.action, "USE")
	eq(v.decidedBy, "OPEN_IT")
end)

test("a quest key the game files as a quest item reads Maybe after its quest, never Trash", function()
	local state = QuestWorld()
	state.questieData.quests[3845] = { name = "It's a Secret to Everybody", questLevel = 52,
		objectives = { nil, nil, { { 11106 } } } }
	state.questieData.quests[5216] = { name = "Target: Felstone Field", questLevel = 53,
		objectives = { nil, nil, { { 13194 } } } }
	state.questieData.quests[90200] = { name = "Leg Day", questLevel = 30, objectives = { nil, nil, { { 90201 } } } }
	state.completed = { [3845] = true, [5216] = true, [90200] = true }
	Mock.Put(state, 0, 1, 11106, 1, { name = "Lion-headed Key", quality = 1, sellPrice = 0, classID = 12, maxStack = 1,
		tip = { "Quest Item", "Unique" } })
	Mock.Put(state, 0, 2, 13194, 1, { name = "Felstone Field Cauldron Key", quality = 1, sellPrice = 0, classID = 12,
		maxStack = 1, tip = { "Quest Item", "Unique" } })
	Mock.Put(state, 0, 3, 90201, 1, { name = "Turkey Leg", quality = 1, sellPrice = 0, classID = 12, maxStack = 1 })
	local ns = Mock.Login(state)
	for _, id in ipairs({ 11106, 13194 }) do
		local why, v = PlainWhy(ns, id)
		eq(v.action, "REVIEW", "key " .. id)
		eq(v.decidedBy, "QUEST_KEY")
		eq(why, "Key, quest complete but may still open something.")
	end
	eq(Verdict(ns, 90201).action, "DISCARD", "\"Turkey\" is not a key")
end)

test("on hover, the game's Quest Item and Begins a Quest lines give a verdict QuestieDB cannot", function()
	local state = QuestWorld()
	state.items[241655] = { name = "Mishandled Healing Potion", quality = 1, sellPrice = 25, classID = 0, subclassID = 8,
		maxStack = 5, reqLevel = 60, tip = { "This Item Begins a Quest", "Requires Level 60", "\"A truly disgusting potion.\"" } }
	state.items[6852] = { name = "Eternal Eye", quality = 1, sellPrice = 0, classID = 0, subclassID = 8, maxStack = 20,
		tip = { "Quest Item" } }
	state.items[19911] = { name = "Whipweed Heart", quality = 1, sellPrice = 0, classID = 15, subclassID = 0, maxStack = 5,
		tip = { "Quest Item" } }
	state.items[11085] = { name = "Customer of the Month Coffer Key", quality = 1, sellPrice = 0, classID = 13,
		subclassID = 0, maxStack = 1, tip = { "Quest Item", "Unique" } }
	local ns = Mock.Login(state)
	local why, v = PlainWhy(ns, 241655)
	eq(v.action, "USE")
	eq(why, "Starts a quest. Right-click it to see if you can take it.")
	for _, id in ipairs({ 6852, 19911 }) do
		why, v = PlainWhy(ns, id)
		eq(v and v.action, "REVIEW", "quest item " .. id)
		eq(why, "Unknown quest item")
	end
	why, v = PlainWhy(ns, 11085)
	eq(v.action, "KEEP", "a key keeps its own answer")
	eq(why, "Key. It may still open something.")
end)

test("a quest for one race of your own side is not called Horde-only", function()
	local state = QuestWorld() -- an Orc Shaman, Horde
	state.questieData.raceMaskById = { [1] = 1, [2] = 2, [5] = 16, [6] = 32 }
	state.questieData.classKeys = { SHAMAN = 64, WARRIOR = 1, MAGE = 128, ROGUE = 8 }
	local quests = state.questieData.quests
	quests[748] = { name = "Poison Water", questLevel = 5, requiredRaces = 32, objectives = { nil, nil, { { 4758 } } } }
	quests[1999] = { name = "Tools of the Trade", questLevel = 20, requiredRaces = 16, requiredClasses = 8,
		objectives = { nil, nil, { { 5060 } } } }
	quests[1004].requiredRaces = 77
	Mock.Put(state, 0, 1, 4758, 1, { name = "Prairie Wolf Paw", quality = 1, sellPrice = 0, classID = 12, maxStack = 1 })
	Mock.Put(state, 0, 2, 5060, 1, { name = "Thieves' Tools", quality = 1, sellPrice = 0, classID = 12, maxStack = 1 })
	Mock.Put(state, 0, 3, 5004, 1, TOKEN)
	local ns = Mock.Login(state)
	eq(PlainWhy(ns, 4758), "Tauren-only quest:\n[5] Poison Water")
	eq(PlainWhy(ns, 5060), "Quest for another race and class:\n[20] Tools of the Trade")
	eq(PlainWhy(ns, 5004), "Alliance-only quest:\n[45] Alliance Only", "the other side's quest still says so")
end)

test("a turn-in NPC of the other side is never shown", function()
	local function Line(faction, race)
		local state = QuestWorld()
		state.faction, state.race = faction, race
		state.areas[616] = "Mount Hyjal"
		state.questieData.quests[92335] = { name = "Ashes of the Legion Ascent", questLevel = 59, requiredLevel = 54,
			objectives = { nil, nil, { { 253239 } } }, finishedBy = { { 256222 } } }
		state.questieData.npcs[256222] = { name = "Ketharas", zoneID = 616, spawns = { [616] = { { 73.3, 81.9 } } },
			friendlyToFaction = "A" }
		Mock.Put(state, 0, 1, 253239, 1, { name = "Azgalor's Ashes", quality = 1, sellPrice = 0, classID = 12, maxStack = 1 })
		local ns = Mock.Login(state)
		return ns.Assess.TurninLine(Verdict(ns, 253239))
	end
	eq(Line("Horde", { "Orc", "Orc", 2 }), nil, "Horde: no Alliance NPC")
	eq(table.concat(Line("Alliance", { "Human", "Human", 1 }), "\n"), "Ketharas\nMount Hyjal 73.3, 81.9")
end)

test("a quest handed in at a game object says which object and where", function()
	local state = QuestWorld()
	state.areas[40] = "Westfall"
	state.questieData.quests[136] = { name = "Captain Sander's Hidden Treasure", questLevel = 16, requiredLevel = 10,
		startedBy = { nil, nil, { 1357 } }, finishedBy = { nil, { 35 } } }
	state.questieData.objects = { [35] = { name = "Captain's Footlocker", zoneID = 40,
		spawns = { [40] = { { 25.91, 47.75 } } } } }
	Mock.Put(state, 0, 1, 1357, 1, { name = "Captain Sander's Treasure Map", quality = 1, sellPrice = 0, classID = 12,
		maxStack = 1 })
	local ns = Mock.Login(state)
	eq(table.concat(ns.Assess.TurninLine(Verdict(ns, 1357)), "\n"), "Captain's Footlocker\nWestfall 25.9, 47.8")
end)

test("another class's item that an open quest asks for reads Maybe, not Sell", function()
	local state = QuestWorld() -- a Shaman
	state.level = 20
	state.questieData.quests[97291] = { name = "Unending Torment", questLevel = 21, requiredLevel = 15,
		requiredRaces = 178, objectives = { nil, nil, { { 8923, 1 } } } }
	state.questieData.items[8923] = { name = "Essence of Agony", vendors = { 3090 } }
	Mock.Put(state, 0, 1, 8923, 5, { name = "Essence of Agony", quality = 1, sellPrice = 50, classID = 15, subclassID = 1,
		maxStack = 20, tip = { "Classes: Rogue", "\"Used by rogues to brew poison.\"" } }, { bound = false })
	local ns = Mock.Login(state)
	local why, v = PlainWhy(ns, 8923)
	eq(v.action, "REVIEW")
	eq(why, "Rogue item. Not for your class.\nA quest you can take asks for it:\n[21] Unending Torment")
	state.completed = { [97291] = true }
	ns = Mock.Login(state)
	eq(Verdict(ns, 8923).action, "VENDOR", "quest done: sell it as before")
end)

test("usable goods are never Sell or Trash because of a quest; mission goods read Maybe", function()
	local state = QuestWorld()
	local quests = state.questieData.quests
	quests[96026] = { name = "Step Two: More Rock", questLevel = 41, objectives = { nil, nil, { { 3241 } } } }
	quests[81833] = { name = "Hinterlands Mission X: Star Lotus", questLevel = 52, objectives = { nil, nil, { { 219454 } } } }
	quests[862] = { name = "Dig Rat Stew", questLevel = 23, objectives = { nil, nil, { { 5051 } } } }
	local STONE = { name = "Heavy Weightstone", quality = 1, sellPrice = 40, classID = 0, subclassID = 8, maxStack = 20,
		use = "Increase the damage of a blunt weapon by 4 for 30 minutes. (1 Sec Cooldown)" }
	Mock.Put(state, 0, 1, 3241, 5, STONE, { bound = false })
	Mock.Put(state, 0, 2, 219454, 5, { name = "Star Lotus", quality = 1, sellPrice = 300, classID = 15, subclassID = 0,
		maxStack = 20, tip = { "\"Ephemeral and unstable.\"" } }, { bound = false })
	Mock.Put(state, 0, 3, 5051, 5, { name = "Dig Rat", quality = 1, sellPrice = 1, classID = 12, maxStack = 20,
		tip = { "Crafting Reagent" } }, { bound = false })
	local ns = Mock.Login(state)
	eq(Verdict(ns, 3241).decidedBy, "FUTURE_QUEST_REQUIRED", "still kept while its quest is ahead")
	state.completed = { [96026] = true, [81833] = true, [862] = true }
	ns = Mock.Login(state)
	eq(Verdict(ns, 3241), nil, "quest done: a weightstone is a weightstone")
	local why, v = PlainWhy(ns, 219454)
	eq(v.action, "REVIEW")
	eq(why, "Quest complete:\n[52] Hinterlands Mission X: Star Lotus\nRepeat missions may ask for more. Keep it if you want that.")
	eq(Verdict(ns, 5051).decidedBy, "CRAFTING_REAGENT", "the tooltip's Crafting Reagent line counts")
	-- A quest only the other side takes: never Sell.
	state.completed = {}
	quests[96026].requiredRaces = 77
	ns = Mock.Login(state)
	eq(Verdict(ns, 3241).action, "REVIEW")
	eq(PlainWhy(ns, 3241), "Alliance-only quest:\n[41] Step Two: More Rock")
end)

test("a finished quest's leftover a vendor pays for reads Sell, soulbound or not", function()
	local state = QuestWorld()
	state.questieData.quests[8928] = { name = "A Shifty Merchant", questLevel = 60, objectives = { nil, nil, { { 21939 } } } }
	state.questieData.quests[8961] = { name = "Three Kings of Flame", questLevel = 60,
		objectives = { nil, nil, { { 22014 } } } }
	state.completed = { [8928] = true, [8961] = true }
	Mock.Put(state, 0, 1, 21939, 1, { name = "Fel Elemental Rod", quality = 1, sellPrice = 100000, classID = 12,
		maxStack = 1, tip = { "Unique" } }, { bound = false })
	Mock.Put(state, 0, 2, 22014, 1, { name = "Hallowed Brazier", quality = 1, sellPrice = 333333, classID = 12,
		maxStack = 1, tip = { "Binds when picked up", "Unique" } }, { bound = true })
	Mock.Put(state, 0, 3, 10450, 2, { name = "Undamaged Hippogryph Feather", quality = 1, sellPrice = 396,
		classID = 12 }, { bound = true })
	local ns = Mock.Login(state)
	local why, v = PlainWhy(ns, 21939)
	eq(v.action, "VENDOR")
	eq(why, "Quest complete:\n[60] A Shifty Merchant\nSell to vendor.")
	why, v = PlainWhy(ns, 22014)
	eq(v.action, "VENDOR", "soulbound items sell to vendors too")
	eq(why, "Quest complete:\n[60] Three Kings of Flame\nSell to vendor.")
	eq(Verdict(ns, 10450).action, "VENDOR", "a retired soulbound item with a price sells")
end)

test("a link by name only never makes an item Sell or Trash", function()
	local state = QuestWorld()
	state.questieData.quests[594] = { name = "Message in a Bottle", questLevel = 45 }
	state.questieData.quests[9318] = { name = "Blessed Charm", questLevel = 60, requiredRaces = 77 }
	state.completed = { [594] = true }
	Mock.Put(state, 0, 1, 6307, 1, { name = "Message in a Bottle", quality = 1, sellPrice = 0, classID = 15,
		subclassID = 0, maxStack = 1 })
	Mock.Put(state, 0, 2, 9319, 1, { name = "Blessed Charm", quality = 1, sellPrice = 40, classID = 15,
		subclassID = 0, maxStack = 1 }, { bound = false })
	local ns = Mock.Login(state)
	local why, v = PlainWhy(ns, 6307)
	eq(v.action, "REVIEW")
	eq(why, "Quest complete:\n[45] Message in a Bottle\nLinked to it by name only. Your call.")
	why, v = PlainWhy(ns, 9319)
	eq(v.action, "REVIEW", "another side's quest by name only: no Sell")
	eq(why, "Alliance-only quest:\n[60] Blessed Charm")
end)

test("Children's Week whistles are holiday items, Library books under the same sort are not", function()
	local state = QuestWorld()
	state.questieData.quests[172] = { name = "Children's Week", questLevel = 60, zoneOrSort = -284,
		requiredRaces = 178, sourceItemId = 18597 }
	state.questieData.quests[90100] = { name = "Friend of the Library", questLevel = 30, zoneOrSort = -284,
		objectives = { nil, nil, { { 90101 } } } }
	state.completed = { [172] = true, [90100] = true }
	Mock.Put(state, 0, 1, 18597, 1, { name = "Orcish Orphan Whistle", quality = 1, sellPrice = 0, classID = 15,
		subclassID = 0, maxStack = 1, spellID = 23012, spellName = "Summon Orphan",
		tip = { "Binds when picked up", "Unique", "Duration: 2 days" } }, { bound = true })
	Mock.Put(state, 0, 2, 90101, 1, { name = "Old Library Book", quality = 1, sellPrice = 0, classID = 12, maxStack = 1 },
		{ bound = true })
	local ns = Mock.Login(state)
	local why, v = PlainWhy(ns, 18597)
	eq(v.action, "KEEP")
	eq(why, "Children's Week quest:\n[60] Children's Week")
	eq(Verdict(ns, 90101).action, "DISCARD", "a one-time Library quest is not a holiday")
end)

test("Darkmoon Faire: ticket turn-ins (even materials) say so, fortunes are judged by hand", function()
	local state = QuestWorld() -- level 49
	local quests = state.questieData.quests
	quests[7899] = { name = "Small Furry Paws", questLevel = 60, zoneOrSort = -364, specialFlags = 1,
		objectives = { nil, nil, { { 5134 } } } }
	quests[7889] = { name = "Coarse Weightstone", questLevel = 60, zoneOrSort = -364, specialFlags = 1,
		objectives = { nil, nil, { { 3240 } } } }
	Mock.Put(state, 0, 1, 5134, 5, { name = "Small Furry Paw", quality = 0, sellPrice = 26, classID = 15,
		subclassID = 0, maxStack = 10 })
	Mock.Put(state, 0, 2, 3240, 10, { name = "Coarse Weightstone", quality = 1, sellPrice = 30, classID = 0,
		subclassID = 6, maxStack = 20, use = "Increase the damage of a blunt weapon by 2 for 30 minutes." })
	Mock.Put(state, 0, 3, 19229, 1, { name = "Sayge's Fortune #1", quality = 1, sellPrice = 0, classID = 15,
		maxStack = 1, tip = { "<This item can be read>" } })
	Mock.Put(state, 0, 4, 19462, 1, { name = "Unhatched Jubling Egg", quality = 1, sellPrice = 0, classID = 15,
		maxStack = 1 }, { bound = true })
	local ns = Mock.Login(state)
	local why, v = PlainWhy(ns, 5134)
	eq(v.action, "KEEP", "grey paws are faire tickets, not vendor junk")
	eq(why, "Darkmoon Faire turn-in:\n[60] Small Furry Paws")
	why, v = PlainWhy(ns, 3240)
	eq(v.action, "KEEP", "a material the faire takes")
	eq(why, "Darkmoon Faire turn-in:\n[60] Coarse Weightstone")
	eq(Verdict(ns, 19229).action, "DISCARD", "a fortune that starts no quest")
	eq(Verdict(ns, 19462).action, "KEEP", "the egg hatches")
end)

test("small wording: no quest ids, no quotes, gear says what to do, starters say when they open", function()
	local state = QuestWorld() -- level 49
	local quests = state.questieData.quests
	quests[8856] = { name = "Desert Survival Kits", requiredLevel = 60, sourceItemId = 20807 }
	quests[6607] = { name = "Nat Pagle, Angler Extreme", questLevel = 45, objectives = { nil, nil, { { 16967 } } } }
	quests[4903] = { name = "Warlord's Command", questLevel = 60, requiredLevel = 55, startedBy = { nil, nil, { 12563 } } }
	quests[379] = { name = "Slake That Thirst", questLevel = 46, requiredLevel = 38 }
	quests[654] = { name = "Tanaris Field Sampling", questLevel = 46, requiredLevel = 38, preQuestSingle = { 379 },
		startedBy = { nil, nil, { 8524 } } }
	state.questieData.items[23224] = { name = "Summer Gift Package", questRewards = { 9353 } }
	state.completed = { [6607] = true }
	Mock.Put(state, 0, 1, 23224, 1, { name = "Summer Gift Package", quality = 1, sellPrice = 0, classID = 0, subclassID = 8,
		maxStack = 1 }, { bound = true })
	Mock.Put(state, 0, 2, 20807, 1, { name = "Logistics Task Briefing I", quality = 2, sellPrice = 0, classID = 12,
		maxStack = 1 }, { bound = true })
	Mock.Put(state, 0, 3, 16967, 1, { name = "Feralas Ahi", quality = 1, sellPrice = 0, classID = 15, subclassID = 0,
		maxStack = 1, equipLoc = "INVTYPE_HOLDABLE", tip = { "Quest Item", "Unique", "Held In Off-hand" } })
	Mock.Put(state, 0, 4, 12563, 1, { name = "Warlord Goretooth's Command", quality = 1, sellPrice = 0, classID = 12,
		maxStack = 1 }, { bound = true })
	Mock.Put(state, 0, 5, 8524, 1, { name = "Model 4711-FTZ Power Source", quality = 2, sellPrice = 0, classID = 12,
		maxStack = 1 }, { bound = true })
	local ns = Mock.Login(state)
	eq(PlainWhy(ns, 23224), "Reward from a quest.\nNo quest needs it.")
	eq(PlainWhy(ns, 20807), "Needed for unstarted quest:\nDesert Survival Kits")
	eq(PlainWhy(ns, 16967), "Quest complete:\n[45] Nat Pagle, Angler Extreme\nWear it or throw it away.")
	eq(PlainWhy(ns, 12563), "Starts quest:\n[60] Warlord's Command\nYou can start it at level 55.")
	eq(PlainWhy(ns, 8524), "Starts quest:\n[46] Tanaris Field Sampling\nFinish an earlier quest first.")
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

test("a reward from the quest just turned in is not learned as the next quest's item", function()
	local state = QuestWorld()
	local ns = Mock.Login(state)
	state.now = 200
	Mock.Fire("QUEST_TURNED_IN", 90059)
	Mock.Fire("QUEST_ACCEPTED", 90060)
	state.quests = { { questID = 90060, title = "Carry This", level = 48, objectives = {} } }
	Mock.Put(state, 0, 1, 90601, 1, { name = "Tasty Reward", quality = 1, sellPrice = 0, classID = 0 }, { bound = true })
	Mock.Put(state, 0, 2, 90602, 1, { name = "Sealed Letter", quality = 1, sellPrice = 0, classID = 12 })
	state.now = 203
	Mock.RunTimers()
	eq(ns.db.learned.items[90601], nil)
	eq(ns.db.learned.items[90602][90060], "provided", "quest items still count")
end)

test("with QuestieDB, a learned Forever quest's item reads Maybe after turn-in: only its name tied it", function()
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
	eq(v.action, "REVIEW", "learned by name only: never Trash")
	eq(ns.Assess.Explain(v).why, "Quest complete:\nA Forever Errand\nLinked to it by name only. Your call.")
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
	eq(Verdict(ns, 90501).action, "REVIEW")
	eq(Verdict(ns, 90501).decidedBy, "QUEST_COMPLETED")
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
	SlashCmdList.BAGSNASTY("keep")
	eq(Verdict(ns, 5001).action, "DISCARD", "undone")
	eq(ns.db.keep[5001], nil)
end)

test("always sell: a Keep item reads Sell, sells at a vendor, leaves Always keep, and undoes", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 2, 5002, 2, TROPHY, { bound = false })
	local ns = Mock.Login(state)
	local before = Verdict(ns, 5002).action
	ok(before ~= "VENDOR", "not Sell on its own")
	ns.Tooltip.lastItemID = 5002
	SlashCmdList.BAGSNASTY("keep")
	eq(Verdict(ns, 5002).action, "KEEP")
	SlashCmdList.BAGSNASTY("sell")
	ok(chatHas("Always selling"), "chat says so")
	eq(ns.db.keep[5002], nil, "off Always keep: one list at a time")
	local v = Verdict(ns, 5002)
	eq(v.action, "VENDOR", "marked: Sell")
	eq(v.auction, nil, "to a vendor")
	has(ns.Assess.Explain(v).why, "You marked it to always sell.")
	eq(ns.db.sell[5002].was, before, "remembers what BagsNasty said, not the keep mark")
	ok(BagsNastyAPI.IsSold(5002), "PackYerBags can ask")
	-- Shown in the Sell section, and sold at a vendor.
	local rows = {}
	for _, section in ipairs(ns.Verdicts.Build(ns.snapshot).sections) do
		for _, row in ipairs(section.rows) do
			rows[row.itemID] = section.action
		end
	end
	eq(rows[5002], "VENDOR", "listed under Sell")
	Mock.Fire("MERCHANT_SHOW")
	ok(ns.Verdicts.SellOffer(5002, TROPHY.sellPrice), "sold at a vendor")
	Mock.Fire("MERCHANT_CLOSED")
	-- Always keep again takes it off Always sell.
	SlashCmdList.BAGSNASTY("keep")
	eq(ns.db.sell[5002], nil)
	eq(Verdict(ns, 5002).action, "KEEP")
	SlashCmdList.BAGSNASTY("keep")
	SlashCmdList.BAGSNASTY("sell")
	SlashCmdList.BAGSNASTY("sell")
	eq(Verdict(ns, 5002).action, before, "undone")
	ok(not BagsNastyAPI.IsSold(5002))
end)

test("the item picker: a click adds, moves between the lists and takes off; Always sell lists only what sells", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	Mock.Put(state, 0, 2, 5002, 2, TROPHY)
	Mock.Put(state, 0, 3, 5002, 3, TROPHY)
	local ns = Mock.Login(state)
	-- The slot showing an item, or nil.
	local function Slot(id)
		for _, s in ipairs(ns.Picker.slots) do
			if s.itemID == id then
				return s
			end
		end
	end
	ns.Settings.Open("keep")
	ns.Picker.Toggle("keep")
	ok(ns.Picker.IsShown(), "opens")
	ok(Slot(5001) and Slot(5002), "every item in the bags")
	local sections = ns.Picker.Sections(ns.snapshot, "keep")
	eq(#sections, 1, "no bank seen, no bank section")
	eq(#sections[1].items, 2, "two stacks are one item")
	eq(sections[1].items[2].count, 5, "counted together")
	Slot(5002).scripts.OnClick()
	ok(ns.db.keep[5002], "a click adds")
	ok(Slot(5002).on, "and shows it")
	ns.Picker.Toggle("sell")
	ok(ns.Picker.IsShown(), "the other list's button switches the window")
	eq(Slot(5001), nil, "no vendor pays for it: not offered")
	ok(Slot(5002).away, "on the other list")
	Mock.state.combat = true
	Slot(5002).scripts.OnClick()
	ok(ns.db.sell[5002] and not ns.db.keep[5002], "a click moves it over")
	ok(Slot(5002).on and not Slot(5002).away, "painted at once, also in combat")
	Slot(5002).scripts.OnClick()
	eq(ns.db.sell[5002], nil, "a second click takes it off")
	Mock.state.combat = false
	ns.snapshot.bank.groups = ns.snapshot.groups
	eq(ns.Picker.Sections(ns.snapshot, "keep")[2].label, "Bank", "the bank has its own section")
	ns.Picker.Toggle("sell")
	ok(not ns.Picker.IsShown(), "the same button closes it")
	ns.Picker.Open("keep")
	ns.Settings.Toggle()
	ok(not ns.Picker.IsShown(), "closes with the settings")
	eq(ns.lastError, nil)
end)

test("always sell: refused for an item vendors pay nothing for", function()
	local state = QuestWorld()
	state.completed = { [1001] = true }
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	local ns = Mock.Login(state)
	ns.Tooltip.lastItemID = 5001
	SlashCmdList.BAGSNASTY("sell")
	ok(chatHas("Vendors pay nothing for"), "says why")
	eq(ns.db.sell and ns.db.sell[5001], nil)
end)

test("destroy: deletes every carried stack of the item, nothing else", function()
	local state = QuestWorld()
	state.completed = { [1001] = true }
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	Mock.Put(state, 0, 2, 5001, 1, TOKEN)
	Mock.Put(state, 0, 3, 5002, 1, TROPHY, { bound = false })
	local ns = Mock.Login(state)
	eq(ns.Verdicts.DestroyOffer(5002).count, 1, "any item, priced too")
	eq(ns.Verdicts.DestroyLabel(1), "Destroy", "one item: no number")
	eq(ns.Verdicts.DestroyLabel(5), "Destroy all |cff9e9180x5|r", "a stack: the amount, dim, with an x")
	local offer = ns.Verdicts.DestroyOffer(5001)
	eq(offer.count, 2)
	eq(ns.Verdicts.Destroy(5001, "Dented Token"), 2)
	eq(ns.Compat.SlotItem(0, 1), nil, "gone")
	eq(ns.Compat.SlotItem(0, 2), nil, "gone")
	eq(ns.Compat.SlotItem(0, 3).itemID, 5002, "the rest stays")
	eq(ns.Verdicts.DestroyOffer(5001), nil, "nothing left")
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

-- A world with a Trash item (5001), a Sell item (5002) and a Maybe (209847) in the bags.
local function MarksWorld()
	local state = QuestWorld()
	state.completed = { [1001] = true, [1002] = true }
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	Mock.Put(state, 0, 2, 5002, 1, TROPHY, { bound = false })
	Mock.Put(state, 0, 3, 209847, 1, { name = "Arcanic Systems Manual", quality = 1, sellPrice = 0, classID = 12,
		maxStack = 1 })
	return state
end

test("EllesmereUI Bags: items with a quest ? are filed under Quest Items", function()
	local MANUAL, TRASH = 209847, 5001
	local state = MarksWorld()
	state.completed = {}
	local QUEST, MISC, CUSTOM, JUNK, REAGENT = 1, 2, 3, 4, 5
	local cats = {
		{ _defaultName = "Quest Items", name = "Questgegenstände" },
		{ _defaultName = "Miscellaneous", isCatchAll = true },
		{ _defaultName = "Custom_1", name = "Vendor", isUserCreated = true },
		{ _defaultName = "Junk", isJunk = true },
		{ _defaultName = "Reagent Bag", isReagentBag = true },
	}
	local filed, chosen, off, refreshes, profile = {}, MISC, false, 0, {}
	_G.EUI_CategoryManager = {
		ClassifyItem = function()
			return chosen
		end,
		GetCategories = function()
			return cats
		end,
		GetAssignment = function(_, itemID)
			return filed[itemID]
		end,
		IsCategoryOff = function(_, cat)
			return off and cat._defaultName == "Quest Items"
		end,
	}
	_G.EllesmereUI = { _bagsDB = { profile = profile } }
	_G.EUI_Bags = { RegisterItemOverlayIcon = function() end, RefreshInventory = function()
		refreshes = refreshes + 1
	end }
	local ns = Mock.Login(state)
	local cm = _G.EUI_CategoryManager
	local function Filed(itemID, bag)
		return cm:ClassifyItem("link", itemID, bag, 1, 1)
	end
	local marked = ns.Overlay.QuestMarked
	local marks = { [MANUAL] = true }
	ns.Overlay.QuestMarked = function(itemID)
		return marks[itemID] == true
	end
	eq(Filed(MANUAL, 0), QUEST, "marked: Quest Items")
	eq(Filed(TRASH, 0), MISC, "not marked: where EllesmereUI put it")
	eq(Filed(MANUAL, nil), MISC, "another character's item: untouched")
	for _, index in ipairs({ CUSTOM, JUNK, REAGENT }) do
		chosen = index
		eq(Filed(MANUAL, 0), index, cats[index]._defaultName .. " wins")
	end
	chosen = MISC
	filed[MANUAL] = "Miscellaneous"
	eq(Filed(MANUAL, 0), MISC, "filed by hand: stays")
	filed[MANUAL] = nil
	profile.bagCategoryBlock = { ["Quest Items"] = { [MANUAL] = true } }
	eq(Filed(MANUAL, 0), MISC, "on the Quest Items blacklist: stays")
	profile.bagCategoryBlock = nil
	off = true
	eq(Filed(MANUAL, 0), MISC, "Quest Items turned off: stays")
	cats[CUSTOM].name = "Quest items"
	eq(Filed(MANUAL, 0), CUSTOM, "...unless the player made their own Quest Items")
	eq(Filed(TRASH, 0), MISC, "not marked: not in there either")
	cats[CUSTOM].name = "Questgegenstände"
	eq(Filed(MANUAL, 0), CUSTOM, "...named in the player's language too")
	cats[CUSTOM].name = "Vendor"
	off = false
	ns.db.questCategory = false
	eq(Filed(MANUAL, 0), MISC, "setting off: stays")
	ns.db.questCategory = true
	-- An open window sorts again only when the marked items change.
	ns.Overlay.SortEllesmere()
	local before = refreshes
	ns.Overlay.SortEllesmere()
	eq(refreshes, before, "same marks: no refresh")
	marks[MANUAL] = nil
	ns.Overlay.SortEllesmere()
	eq(refreshes, before + 1, "a mark went away: sorted again")
	-- The real mark: any "?" color counts, a Trash cross does not.
	ns.Overlay.QuestMarked = marked
	local textureFor = ns.Overlay.TextureFor
	ns.Overlay.TextureFor = function(itemID)
		return "icon", itemID == MANUAL and "WANTED" or nil
	end
	eq(Filed(MANUAL, 0), QUEST, "grey ?: Quest Items")
	eq(Filed(TRASH, 0), MISC, "cross: not a quest mark")
	ns.Overlay.TextureFor = textureFor
	_G.EUI_CategoryManager, _G.EllesmereUI, _G.EUI_Bags = nil, nil, nil
end)

-- hooksecurefunc as the game has it: runs the hook after the original.
local function WithHooks()
	_G.hooksecurefunc = function(t, name, hook)
		if type(t) == "string" then
			t, name, hook = _G, t, name
		end
		local original = t[name]
		t[name] = function(...)
			local r = { original(...) }
			hook(...)
			return unpack(r)
		end
	end
end

-- True when BagsNasty's icon on a button is showing.
local function Marked(ns, button)
	local texture = ns.Overlay.TextureOf(button)
	return texture ~= nil and texture.shown == true
end

test("bag slot marks in Bagnon and Combuctor through their item class", function()
	WithHooks()
	local Item = { UpdateBorder = function() end }
	_G.Bagnon = { Item = Item }
	_G.Combuctor = { Item = { UpdateBorder = function() end } }
	local ns = Mock.Login(MarksWorld())
	ok(ns.Overlay.hooks.bagbrother, "hooked")
	local function Slot(itemID, class)
		local button = CreateFrame("Button")
		button.info = { itemID = itemID }
		;(class or Item).UpdateBorder(button)
		return button
	end
	ok(Marked(ns, Slot(5001)), "Trash marked in Bagnon")
	ok(Marked(ns, Slot(5002, _G.Combuctor.Item)), "Sell marked in Combuctor")
	ok(not Marked(ns, Slot(209847)), "Maybe: no mark")
	ok(not Marked(ns, Slot(nil)), "empty slot: no mark")
	_G.Bagnon, _G.Combuctor, _G.hooksecurefunc = nil, nil, nil
end)

test("bag slot marks in BetterBags through its item messages", function()
	local ns = Mock.Boot(MarksWorld())
	local handlers = {}
	local events = { RegisterMessage = function(_, name, fn) handlers[name] = fn end }
	local ace = LibStub:NewLibrary("AceAddon-3.0", 1)
	function ace:GetAddon(name)
		return name == "BetterBags" and { GetModule = function(_, m) return m == "Events" and events or nil end } or nil
	end
	Mock.Fire("PLAYER_LOGIN")
	Mock.RunTimers()
	ok(ns.Overlay.hooks.betterbags, "hooked")
	local function Draw(itemID, free)
		local item = { isFreeSlot = free, GetItemData = function()
			return { itemInfo = { itemID = itemID } }
		end }
		local decoration = CreateFrame("Button")
		handlers["item/Updated"](nil, item, decoration)
		return item, decoration
	end
	local item, button = Draw(5001)
	ok(Marked(ns, button), "Trash marked")
	handlers["item/Clearing"](nil, item, button)
	ok(not Marked(ns, button), "cleared")
	local _, sell = Draw(5002)
	ok(Marked(ns, sell), "Sell marked")
	local _, free = Draw(5001, true)
	ok(not Marked(ns, free), "free slot: no mark")
end)

test("bag slot marks in ArkInventory through its item frame hook", function()
	WithHooks()
	local links = {}
	_G.ArkInventory = { API = {
		ItemFrameUpdated = function() end,
		ItemFrameItemTableGet = function(frame) return { h = links[frame] } end,
	} }
	local ns = Mock.Login(MarksWorld())
	ok(ns.Overlay.hooks.arkinventory, "hooked")
	local function Frame(itemID)
		local frame = CreateFrame("Button")
		links[frame] = itemID and ("|Hitem:" .. itemID .. "::::|h[x]|h") or nil
		_G.ArkInventory.API.ItemFrameUpdated(frame, 1, 1, 1)
		return frame
	end
	ok(Marked(ns, Frame(5001)), "Trash marked")
	ok(not Marked(ns, Frame(209847)), "Maybe: no mark")
	ok(not Marked(ns, Frame(nil)), "empty: no mark")
	_G.ArkInventory, _G.hooksecurefunc = nil, nil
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

test("the verdict list opens at every vendor, or only with something to sell when set", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 209847, 1, BOOK, { bound = true })
	local ns = Mock.Login(state)
	Mock.Fire("MERCHANT_SHOW")
	ok(_G.BagsNastyVerdicts and _G.BagsNastyVerdicts.shown, "opens with nothing to sell")
	Mock.Fire("MERCHANT_CLOSED")
	ns.db.vendorSellOnly = true
	Mock.Fire("MERCHANT_SHOW")
	ok(not _G.BagsNastyVerdicts.shown, "stays shut with nothing to sell")
end)

test("every row of the verdict list wears the ? of its bag slot", function()
	local ns = Mock.Login(QuestWorld())
	local states = { "ACTIVE", "WANTED", "HERE", "AWAY" }
	local real = ns.Overlay.QuestState
	for _, state in ipairs(states) do
		ns.Overlay.QuestState = function()
			return state
		end
		for _, place in ipairs({ "bags", "bank" }) do
			local e = { location = place, group = { itemID = 7, stacks = {} }, result = { action = "KEEP", quests = {}, reasons = {} } }
			local data = ns.Verdicts.Build({ assessment = { entries = { e } } })
			local want = state == "HERE" and place == "bank" and "AWAY" or state
			eq(data.sections[1].rows[1].mark, want, state .. " in " .. place)
		end
	end
	ns.Overlay.QuestState = real
end)

test("the verdict list's rows show their worth, their ? and a dimmer repeated reason", function()
	local ns = Mock.Login(Mock.DefaultState())
	local function Row(name, why, extra)
		local row = { itemID = 1, name = name, count = "1", where = "Bags", why = why, quality = 0, value = 0 }
		for k, v in pairs(extra or {}) do
			row[k] = v
		end
		return row
	end
	local white = { 1, 1, 1 }
	ns.Verdicts.Build = function()
		return { sections = {
			{ action = ns.Verdicts.TURNIN, label = "Turn in", color = white,
				rows = { Row("Book", "Owen", { here = true, mark = "HERE" }), Row("Horn", "Hemet", { mark = "AWAY" }) } },
			{ action = "VENDOR", label = "Sell", color = white,
				rows = { Row("Foot", "Grey item.", { value = 120 }), Row("Fang", "Grey item."), Row("Tusk", "Done.") } },
		} }
	end
	local drawn, draw = {}, ns.Overlay.Draw
	ns.Overlay.Draw = function(texture, path, state, ...)
		drawn[texture] = path .. " " .. state
		return draw(texture, path, state, ...)
	end
	ns.Verdicts.Show()
	local rows = _G.BagsNastyVerdicts.rows
	eq(rows[1].mark.shown, false, "a heading has no ?")
	eq(rows[2].mark.shown, true, "a Turn in row has its ?")
	eq(drawn[rows[2].mark], ns.Overlay.TEXTURES.READY .. " HERE", "the glowing one in this zone")
	eq(drawn[rows[3].mark], ns.Overlay.TEXTURES.QUEST .. " AWAY", "the light green one elsewhere")
	eq(rows[2].value.text, "", "and no price")
	eq(drawn[rows[1].badge], ns.Overlay.TEXTURES.READY .. " HERE", "the heading glows with a row that does")
	eq(rows[5].value.text, "1s 20c", "a Sell row says what the stack sells for")
	eq(rows[6].value.text, "", "nothing when the price is unknown")
	eq(rows[5].mark.shown, false)
	eq(rows[5].why.alpha, 1, "a reason in full the first time")
	eq(rows[6].why.alpha < 1, true, "dimmer when it repeats")
	eq(rows[7].why.alpha, 1, "a different one in full again")
	-- Folding turns item rows into headings and back.
	ns.Verdicts.Toggle(ns.Verdicts.TURNIN)
	eq(rows[2].heading.shown, true)
	eq(rows[2].icon.shown, false, "a heading shows no item icon")
end)

test("the Turn in heading and tab do not glow for an item that is in the bank", function()
	local ns = Mock.Login(Mock.DefaultState())
	ns.Verdicts.Build = function()
		return { sections = { { action = ns.Verdicts.TURNIN, label = "Turn in", color = { 1, 1, 1 }, rows = {
			{ itemID = 1, name = "Book", count = "1", where = "Bank", why = "Owen", quality = 0, value = 0,
				here = true, mark = "AWAY" },
		} } } }
	end
	local drawn, draw = {}, ns.Overlay.Draw
	ns.Overlay.Draw = function(texture, path, state, ...)
		drawn[texture] = state
		return draw(texture, path, state, ...)
	end
	ns.Verdicts.Show()
	local frame = _G.BagsNastyVerdicts
	eq(drawn[frame.rows[1].badge], "AWAY", "the heading wears the light green ?")
	eq(drawn[frame.segs[1].icon], "AWAY", "and so does the tab")
	ns.Overlay.Draw = draw
end)

test("an empty verdict list says why in the middle of the window", function()
	local ns = Mock.Login(Mock.DefaultState())
	ns.Verdicts.Build = function()
		return { sections = {}, counts = "No quest items or junk found." }
	end
	ns.Verdicts.Show()
	local f = _G.BagsNastyVerdicts
	eq(f.empty.shown, true)
	eq(f.counts.text, "No quest items or junk found.")
	eq(f.payoff.text, "Nothing to clear")
end)

test("the verdict list's text size steps from a header right-click and redraws", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 209847, 1, BOOK, { bound = true })
	local ns = Mock.Login(state)
	ns.Verdicts.Show()
	eq(ns.db.listFont, 0, "normal to start")
	ns.Verdicts.HeaderMenu(_G.BagsNastyVerdicts) -- no menus in the mock: steps to the next size
	eq(ns.db.listFont, 2, "Large")
	ns.Verdicts.SetFontSize(4)
	ns.Verdicts.HeaderMenu(_G.BagsNastyVerdicts)
	eq(ns.db.listFont, -1, "wraps round to Small")
end)

test("Don't show this again on the vendor-opened list turns off opening at vendors", function()
	local state = QuestWorld()
	state.completed = { [1002] = true }
	Mock.Put(state, 0, 1, 5002, 1, TROPHY, { bound = false })
	local ns = Mock.Login(state)
	Mock.Fire("MERCHANT_SHOW")
	ok(_G.BagsNastyVerdicts.shown, "opened at the vendor")
	ns.Verdicts.NeverAtVendor()
	eq(ns.db.openAtVendor, false, "the setting is off")
	ok(not _G.BagsNastyVerdicts.shown, "closed")
	Mock.Fire("MERCHANT_CLOSED")
	Mock.Fire("MERCHANT_SHOW")
	ok(not _G.BagsNastyVerdicts.shown, "no longer opens at vendors")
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

test("selling stops when the verdict changes between stacks", function()
	local state = QuestWorld()
	state.completed = { [1002] = true }
	for slot = 1, 3 do
		Mock.Put(state, 0, slot, 5002, 1, TROPHY, { bound = false })
	end
	local ns = Mock.Login(state)
	local sold = {}
	_G.C_Container.UseContainerItem = function(bag, slot)
		sold[#sold + 1] = bag .. ":" .. slot
		if #sold == 1 then -- a quest now wants it (here: the player marks it always keep)
			ns.Assess.ToggleMark(5002, ns.Assess.ForItem(5002), "Trophy")
			ns.RequestScan("test")
		end
	end
	Mock.Fire("MERCHANT_SHOW")
	ok(ns.Verdicts.Sell(5002, TROPHY.sellPrice, "Trophy"))
	Mock.RunTimers()
	eq(table.concat(sold, ","), "0:1", "only the stack sold before the change")
	has(table.concat(ns.db.log or {}, "\n"), "Stopped selling Trophy")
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

test("BagsNastyAPI.Keep puts an item on Always keep at once, and Judged comes from Assess", function()
	local state = QuestWorld()
	state.completed = { [1002] = true }
	Mock.Put(state, 0, 1, 5002, 1, TROPHY, { bound = false })
	local ns = Mock.Login(state)
	eq(BagsNastyAPI.Judged(5002), ns.Assess.Judged(5002))
	eq(BagsNastyAPI.Judged(5002), true)
	eq(BagsNastyAPI.IsKept(5002), false)
	eq(BagsNastyAPI.Keep(5002, "Tusk Trophy"), true)
	eq(BagsNastyAPI.IsKept(5002), true, "kept at once")
	eq(BagsNastyAPI.Verdict(5002).action, "KEEP", "and the verdict follows")
	eq(BagsNastyAPI.Keep(5002, "Tusk Trophy"), true, "again: still kept, not toggled off")
	eq(BagsNastyAPI.IsKept(5002), true)
	eq(BagsNastyAPI.Keep(nil), false)
end)

test("the verdict list leads with Turn in, and a left-click on a row sets its waypoint", function()
	local state = QuestWorld()
	state.zone = "Undercity"
	state.questieData.quests[78145].startedBy = { { 211022 }, { 409700 } }
	Mock.Put(state, 0, 1, 209847, 1, BOOK, { bound = true })
	state.items[209847].maxStack = 1
	state.completed = { [1002] = true }
	Mock.Put(state, 0, 2, 5002, 1, TROPHY, { bound = false })
	local ns = Mock.Login(state)
	local data = ns.Verdicts.Show()
	local first = data.sections[1]
	eq(first.action, ns.Verdicts.TURNIN, "Turn in comes first")
	eq(first.label, "Turn in")
	eq(first.rows[1].itemID, 209847)
	has(first.rows[1].why, "Owen Thadd, |cfff2ebddUndercity|r 73.2, 33.6")
	has(data.counts, "1 Turn in")
	for i = 2, #data.sections do
		for _, row in ipairs(data.sections[i].rows) do
			ok(row.itemID ~= 209847, "listed once, not again under its verdict")
		end
	end
	-- Left-click: a waypoint when the item has a place, nothing otherwise.
	local asked = {}
	local real = ns.Waypoint.ForItem
	ns.Waypoint.ForItem = function(id)
		asked[#asked + 1] = id
	end
	ns.Verdicts.RowClick({ itemID = 209847 }, "LeftButton")
	ns.Verdicts.RowClick({ itemID = 5002 }, "LeftButton")
	eq(table.concat(asked, ","), "209847", "only the item with a turn-in place")
	-- The hint over a row names the waypoint click, and that click marks the place (no menu).
	eq(ns.Verdicts.HintText(209847), "Alt + Right click to mark location")
	eq(ns.Verdicts.HintText(5002), nil, "no hint without a place")
	-- It shows beside the mouse while such a row is hovered, and goes when the mouse leaves.
	ns.Verdicts.ShowHint({ itemID = 209847 })
	eq(ns.Verdicts.HintShown(), "Alt + Right click to mark location")
	ns.Verdicts.ShowHint({ itemID = 5002 })
	eq(ns.Verdicts.HintShown(), nil, "a row without a place clears it")
	ns.Verdicts.ShowHint({ itemID = 209847 })
	ns.Verdicts.HideHint()
	eq(ns.Verdicts.HintShown(), nil)
	local alt = _G.IsAltKeyDown
	_G.IsAltKeyDown = function()
		return true
	end
	ns.Verdicts.RowClick({ itemID = 209847 }, "RightButton")
	_G.IsAltKeyDown = alt
	eq(table.concat(asked, ","), "209847,209847", "Alt + Right click on the row sets the waypoint")
	ns.db.wayKey = false
	eq(ns.Verdicts.HintText(209847), "Left click to mark location", "the left click when the key is off")
	ns.Waypoint.ForItem = real
end)

test("Sell rows sort by value; at a vendor right-click sells and Sell all takes two clicks", function()
	local state = QuestWorld()
	state.completed = { [1002] = true }
	Mock.Put(state, 0, 1, 5002, 1, TROPHY, { bound = false }) -- 40c
	Mock.Put(state, 0, 2, 9001, 1, FANG) -- grey, 5c
	Mock.Put(state, 0, 3, 9002, 2, { name = "Aged Bill", quality = 0, sellPrice = 300, classID = 15 })
	local ns = Mock.Login(state)
	local sold = {}
	_G.C_Container.UseContainerItem = function(bag, slot)
		sold[#sold + 1] = bag .. ":" .. slot
	end
	Mock.Fire("MERCHANT_SHOW")
	local f = _G.BagsNastyVerdicts
	local names = {}
	for _, section in ipairs(f.data.sections) do
		if section.action == "VENDOR" then
			for _, row in ipairs(section.rows) do
				names[#names + 1] = row.name
			end
		end
	end
	eq(table.concat(names, ","), "Aged Bill,Tusk Trophy,Broken Fang", "most valuable stack first")
	eq(f.data.sellable, 3)
	eq(f.data.sellValue, 645)
	eq(f.sellAll.shown, true, "Sell all offered")
	has(f.sellAll.label.text, "Sell all 3")
	-- Shift + right-click is the menu, never a sale.
	ns.Verdicts.RowClick({ itemID = 9001, sellPrice = 5, itemName = "Broken Fang" }, "RightButton", true)
	Mock.RunTimers()
	eq(#sold, 0, "Shift + right-click sells nothing")
	if ns.Assess.Marked(9001) then -- the mock has no menus, so the menu fell back to marking
		ns.Assess.ToggleMark(9001)
		ns.ScanNow("test")
	end
	-- A plain right-click sells that row.
	ns.Verdicts.RowClick({ itemID = 9001, sellPrice = 5, itemName = "Broken Fang" }, "RightButton", false)
	Mock.RunTimers()
	eq(table.concat(sold, ","), "0:2", "right-click sold the row")
	-- Sell all: the first click only arms it.
	sold = {}
	ns.Verdicts.SellAllClick()
	eq(#sold, 0, "first click sells nothing")
	has(f.sellAll.label.text, "Click again")
	ns.Verdicts.SellAllClick()
	Mock.RunTimers()
	-- The mock's sale removes nothing from the bags, so all three rows are still there to sell.
	eq(table.concat(sold, ","), "0:3,0:1,0:2", "second click sold every Sell row, most valuable first")
end)

test("grey junk sells by itself at a vendor only when asked, never with Shift held", function()
	local state = QuestWorld()
	state.completed = { [1002] = true }
	Mock.Put(state, 0, 1, 5002, 1, TROPHY, { bound = false }) -- Sell, but not grey
	Mock.Put(state, 0, 2, 9001, 1, FANG) -- grey
	local ns = Mock.Login(state)
	local sold = {}
	_G.C_Container.UseContainerItem = function(bag, slot)
		sold[#sold + 1] = bag .. ":" .. slot
	end
	Mock.Fire("MERCHANT_SHOW")
	Mock.RunTimers()
	eq(#sold, 0, "off to start: nothing sells")
	Mock.Fire("MERCHANT_CLOSED")
	ns.db.sellGreys = true
	local shift = _G.IsShiftKeyDown
	_G.IsShiftKeyDown = function() return true end
	Mock.Fire("MERCHANT_SHOW")
	Mock.RunTimers()
	_G.IsShiftKeyDown = shift
	eq(#sold, 0, "Shift held: skipped")
	Mock.Fire("MERCHANT_CLOSED")
	Mock.Fire("MERCHANT_SHOW")
	Mock.RunTimers()
	eq(table.concat(sold, ","), "0:2", "only the grey one sold")
	sold = {}
	Mock.Fire("MERCHANT_CLOSED")
	ns.Assess.ToggleMark(9001) -- Always keep
	ns.ScanNow("test")
	Mock.Fire("MERCHANT_SHOW")
	Mock.RunTimers()
	eq(#sold, 0, "an Always keep item never sells")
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

test("with Only when there's something to sell, the list stays shut when nothing sells", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 209847, 1, { name = "Arcanic Systems Manual", quality = 1, sellPrice = 0, classID = 12,
		maxStack = 1 })
	local ns = Mock.Login(state)
	ns.db.vendorSellOnly = true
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
	eq(ns.db.welcomed, true)
	_G.BagsNastyWelcome.shown = false
	state.savedDB = ns.db
	Mock.Login(state)
	ok(not _G.BagsNastyWelcome.shown, "not again")
	SlashCmdList.BAGSNASTY("welcome")
	ok(_G.BagsNastyWelcome.shown, "/bn welcome shows it")
end)

-- Logs in with patch notes raised to one version above what ships.
local function LoginWithNotes(state)
	local ns = Mock.Boot(state)
	local notes = ns.Welcome.NOTES
	notes.version, notes.points, notes.addons = notes.version + 1, { "A new thing." }, nil
	Mock.Fire("PLAYER_LOGIN")
	Mock.RunTimers()
	return ns
end

test("an update never brings the tour back; patch notes show once when raised", function()
	local state = Mock.DefaultState()
	-- Seen with an older build, and already up to date with the notes that ship.
	state.savedDB = { version = 1, welcomed = 1, notesSeen = 99 }
	_G.BagsNastyWelcome, _G.BagsNastyNotes = nil, nil
	local ns = Mock.Login(state)
	ok(not (_G.BagsNastyWelcome and _G.BagsNastyWelcome.shown), "no tour after an update")
	ok(not (_G.BagsNastyNotes and _G.BagsNastyNotes.shown), "no notes when they were seen")
	ns.db.notesSeen = ns.Welcome.NOTES.version
	state.savedDB = ns.db
	ns = LoginWithNotes(state)
	ok(not _G.BagsNastyWelcome, "still no tour")
	ok(_G.BagsNastyNotes and _G.BagsNastyNotes.shown, "notes shown once")
	eq(ns.db.notesSeen, ns.Welcome.NOTES.version)
	_G.BagsNastyNotes.shown = false
	state.savedDB = ns.db
	LoginWithNotes(state)
	ok(not _G.BagsNastyNotes.shown, "not again")
	SlashCmdList.BAGSNASTY("notes")
	ok(_G.BagsNastyNotes.shown, "/bn notes shows them")
end)

test("a new player gets the tour, not the patch notes", function()
	_G.BagsNastyWelcome, _G.BagsNastyNotes = nil, nil
	local ns = LoginWithNotes(Mock.DefaultState())
	ok(_G.BagsNastyWelcome and _G.BagsNastyWelcome.shown, "tour")
	ok(not _G.BagsNastyNotes, "no notes")
	eq(ns.db.notesSeen, ns.Welcome.NOTES.version)
end)

test("the Craftable card: recipes on material tooltips, three lines, no addon links", function()
	local state = Mock.DefaultState()
	state.savedDB = { version = 1, welcomed = true, notesSeen = 5 }
	_G.BagsNastyWelcome, _G.BagsNastyNotes = nil, nil
	local ns = Mock.Login(state)
	Mock.RunTimers()
	ok(_G.BagsNastyNotes and _G.BagsNastyNotes.shown, "shown once after the update")
	eq(ns.db.notesSeen, ns.Welcome.NOTES.version)
	local lines = ns.Welcome.NoteLines(true)
	eq(#lines, 3)
	ok(lines[1].text:find("Craftable", 1, true))
	for _, line in ipairs(lines) do
		ok(not line.url and not line.sub, "plain points only")
	end
end)

test("PackYerBags hears when an item has been judged and when verdicts change", function()
	local state = QuestWorld()
	state.completed = { [1002] = true }
	Mock.Put(state, 0, 1, 5002, 1, TROPHY, { bound = false })
	local ns = Mock.Login(state)
	ok(BagsNastyAPI.Judged(5002), "judged by the last scan")
	ok(not BagsNastyAPI.Judged(5003), "never seen: not judged")
	ns.RequestScan("test")
	ok(not BagsNastyAPI.Judged(5002), "a scan is waiting: hold")
	local heard = 0
	_G.PackYerBags = { OnVerdictsChanged = function() heard = heard + 1 end }
	Mock.RunTimers()
	ok(BagsNastyAPI.Judged(5002), "judged again")
	eq(heard, 1, "told once per scan")
	_G.PackYerBags = nil
end)

test("A bag change keeps what BagsNasty already judged; a quest taken holds it, and ScanNow settles it", function()
	local state = QuestWorld()
	state.completed = { [1002] = true }
	Mock.Put(state, 0, 1, 5002, 1, TROPHY, { bound = false })
	local ns = Mock.Login(state)
	ns.RequestScan("BAG_UPDATE_DELAYED")
	ok(BagsNastyAPI.Judged(5002), "bags changed: the verdict still holds")
	ok(not BagsNastyAPI.Judged(5003), "a new item waits for the scan")
	ns.RequestScan("QUEST_LOG_UPDATE")
	ok(BagsNastyAPI.Judged(5002), "quest progress: still holds")
	ns.RequestScan("quest accepted")
	ok(not BagsNastyAPI.Judged(5002), "a quest taken: hold")
	ns.RequestScan("BAG_UPDATE_DELAYED")
	ok(not BagsNastyAPI.Judged(5002), "a later bag change does not undo the hold")
	ok(BagsNastyAPI.ScanNow(), "scans at once")
	ok(BagsNastyAPI.Judged(5002), "judged again")
	Mock.RunTimers()
end)

test("a damaged saved file loads with sane settings", function()
	local state = Mock.DefaultState()
	state.savedDB = { version = 1, welcomed = true, chars = "oops", verdictsSize = { 300 }, tooltips = "yes",
		wayKey = false }
	local ns = Mock.Login(state)
	eq(ns.db.tooltips, true, "wrong type back to the default")
	eq(ns.db.wayKey, false, "waypoint key turned off stays off")
	eq(ns.db.verdictsSize, nil, "half a size dropped")
	eq(type(ns.db.chars), "table", "character records rebuilt")
	SlashCmdList.BAGSNASTY("list")
	ok(_G.BagsNastyVerdicts and _G.BagsNastyVerdicts.shown, "the verdict list opens")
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

test("a repeatable step of another quest is needed only until that quest is done", function()
	local function World(done)
		local state = QuestWorld()
		state.questieData.quests[348] = { name = "Stranglethorn Fever", questLevel = 45, requiredLevel = 40,
			objectives = { nil, nil, { { 2797 } } } }
		state.questieData.quests[349] = { name = "Stranglethorn Fever", questLevel = 45, requiredLevel = 32,
			objectives = { nil, nil, { { 2799 } } }, specialFlags = 1, parentQuest = 348 }
		state.completed = done and { [348] = true } or {}
		Mock.Put(state, 0, 1, 2799, 2, { name = "Gorilla Fang", quality = 1, sellPrice = 162, classID = 15,
			subclassID = 0, maxStack = 10 })
		return Mock.Login(state)
	end
	local ns = World(false)
	local v = Verdict(ns, 2799)
	eq(v.action, "KEEP")
	eq(ns.Assess.Explain(v).why, "Needed until you finish:\n[45] Stranglethorn Fever")
	ns = World(true)
	eq(Verdict(ns, 2799).action, "VENDOR", "the quest it was a step of is done")
end)

test("the tooltip names what a quest hands out, above its reputation", function()
	local state = QuestWorld()
	state.questieData.items = {
		[8484] = { name = "Gadgetzan Water Co. Care Package", questRewards = { 78145 } },
		[8485] = { name = "Something Else", questRewards = { 1001 } },
	}
	Mock.Put(state, 0, 1, 209847, 1, BOOK, { bound = true })
	local ns = Mock.Login(state)
	Mock.RunTimers()
	eq(ns.QuestData.rewards.state, "ready")
	local lines = table.concat(ns.Assess.Explain(Verdict(ns, 209847)).lines, "\n")
	has(lines, "Reward: Gadgetzan Water Co. Care Package\n+ 250 Undercity rep")
	eq(ns.QuestData.RewardItems(1002), nil, "no reward listed: nothing said")
end)

test("a quest in the log: the game's own rewards (items, coin, experience) when QuestieDB lists none", function()
	local ns = Mock.Login(QuestWorld())
	local C = ns.Compat
	eq(C.QuestRewards(1001), nil, "no quest log reward calls on this client: nothing")
	eq(C.CoinText(12345), "1g 23s 45c")
	eq(C.CoinText(8500), "85s")
	local active = C.QuestActive
	C.QuestActive = function(id) return id == 1001 end
	_G.GetNumQuestLogRewards = function() return 1 end
	_G.GetQuestLogRewardInfo = function(i, id) return id == 1001 and i == 1 and "Torwa's Pouch" or nil end
	_G.GetNumQuestLogChoices = function() return 2 end
	_G.GetQuestLogChoiceInfo = function(i) return i == 1 and "Ape Hide Belt" or nil end -- second not loaded yet
	_G.GetQuestLogRewardMoney = function() return 8500 end
	_G.GetQuestLogRewardXP = function() return 6500 end
	local paid = C.QuestRewards(1001)
	eq(table.concat(paid.items, ", "), "Torwa's Pouch, Ape Hide Belt")
	eq(paid.money, 8500)
	eq(C.QuestRewards(1002), nil, "not in the log: nothing")
	local lines = table.concat(ns.Assess.RewardLine({ turnin = { questID = 1001 }, quests = {} }), "\n")
	eq(lines, "Reward: Torwa's Pouch, Ape Hide Belt\n+ 85s\n+ 6500 XP")
	C.QuestActive = active
	for _, name in ipairs({ "GetNumQuestLogRewards", "GetQuestLogRewardInfo", "GetNumQuestLogChoices",
		"GetQuestLogChoiceInfo", "GetQuestLogRewardMoney", "GetQuestLogRewardXP" }) do
		_G[name] = nil
	end
end)

test("world map pins: one per NPC who takes something carried now, never for the bank", function()
	local state = QuestWorld()
	state.questieData.quests[78145].startedBy = { { 211022 }, { 409700 } }
	Mock.Put(state, 0, 1, 209847, 1, BOOK, { bound = true })
	state.items[209847].maxStack = 1
	-- A banked item that only needs taking out: marked in the bank, but no pin yet.
	state.faction = "Alliance"
	state.bags[6] = { size = 28, family = 0, slots = {} }
	state.purchasedTabs = { 6 }
	Mock.Put(state, 6, 1, 17760, 1, SEED)
	state.quests = { { questID = 7066, title = "Seed of Life", level = 52, objectives = {
		{ text = "Seed of Life: 0/1", type = "item", finished = false },
	} } }
	local ns = Mock.Login(state)
	Mock.Fire("BANKFRAME_OPENED")
	Mock.RunTimers()
	ok(Verdict(ns, 17760).readyTurnin, "the banked one is ready once taken out")
	local pins = ns.MapPins.List()
	eq(#pins, 1)
	eq(pins[1].itemID, 209847)
	eq(pins[1].zone, "Stormwind City")
	eq(#pins[1].items, 1)
	ok(ns.MapPins.Enabled())
	ns.db.mapPins = false
	ok(not ns.MapPins.Enabled(), "setting off")
	-- Same map: the spot as it is. No map there: drawing does nothing.
	local x, y = ns.MapPins.Project(1, 0.25, 0.5, 1)
	eq(x, 0.25)
	eq(y, 0.5)
	ns.MapPins.Refresh()
end)

test("a ? on the slot when a library book can be handed in, light green elsewhere, bright green here, and (you are here)", function()
	local state = QuestWorld()
	state.zone = "The Barrens"
	-- As in QuestieDB's Forever data: the librarian gives and takes the book quest.
	state.questieData.quests[78145].startedBy = { { 211022 }, { 409700 } }
	Mock.Put(state, 0, 1, 209847, 1, BOOK, { bound = true })
	state.items[209847].maxStack = 1
	local ns = Mock.Login(state)
	local v = Verdict(ns, 209847)
	eq(v.action, "REVIEW")
	local path, away = ns.Overlay.TextureFor(209847)
	eq(path, ns.Overlay.TEXTURES.QUEST, "elsewhere: the turn-in icon")
	eq(away, "AWAY", "light green: the NPC is in another zone")
	hasnt(table.concat(ns.Assess.Explain(v).lines, "\n"), "you are here")
	-- The tooltip says what to do, with the turn-in icon, whatever the zone.
	local tip = ns.Tooltip.LinesFor(209847)
	has(tip[1][1], "Turn in:")
	has(tip[1][1], ns.Tooltip.ICONS.AWAY .. "|cff99e599Turn in:", "the same light ?")
	-- Not "Needed for unstarted quest": there is nothing to start first.
	has(ns.Assess.Explain(v).why, "Hand it in now for:")
	hasnt(ns.Assess.Explain(v).why, "unstarted")
	state.zone = "Undercity"
	Mock.Fire("ZONE_CHANGED_NEW_AREA")
	path, away = ns.Overlay.TextureFor(209847)
	eq(path, ns.Overlay.TEXTURES.READY, "in Undercity: the glowing icon")
	eq(away, "HERE", "green")
	has(ns.Tooltip.LinesFor(209847)[1][1], ns.Tooltip.ICONS.HERE, "green in the tooltip too")
	has(table.concat(ns.Assess.Explain(v).lines, "\n"), "Undercity 73.2, 33.6 (you are here)")
	ns.db.zoneIcons = false
	eq(ns.Overlay.TextureFor(209847), nil, "setting off")
end)

test("the glowing ? is drawn bigger, so the ? itself keeps its size and place", function()
	local ns = Mock.Login(QuestWorld())
	local texture, button = _G.CreateFrame("Frame"), _G.CreateFrame("Frame")
	local size
	texture.SetSize = function(_, w)
		size = w
	end
	ns.Overlay.Draw(texture, "ready", "HERE", 12, button, -1, -1)
	eq(size, 24)
	eq(texture.anchors[1][4], 5)
	ns.Overlay.Draw(texture, "turnin", "AWAY", 12, button, -1, -1)
	eq(size, 12, "back to the plain size")
	eq(#texture.anchors, 1)
	eq(texture.anchors[1][4], -1)
end)

test("the opacity slider fades the quest ? marks and nothing else", function()
	local ns = Mock.Login(QuestWorld())
	local texture = _G.CreateFrame("Frame")
	eq(ns.db.zoneIconsOpacity, 100, "solid to start")
	ns.Settings.Open("turnins")
	local slider
	for _, item in ipairs(ns.Settings.pages.turnins.items) do
		slider = slider or rawget(item, "slider")
	end
	ok(slider, "on the Turn-ins page")
	slider.scripts.OnValueChanged(slider, 60)
	eq(ns.db.zoneIconsOpacity, 60)
	for _, state in ipairs({ "HERE", "AWAY", "ACTIVE", "WANTED" }) do
		ns.Overlay.Draw(texture, "mark", state, 12)
		eq(texture.alpha, 0.6, state)
	end
	ns.Overlay.Draw(texture, "coin", nil, 12)
	eq(texture.alpha, 1, "the coin and the red X stay solid")
	ns.db.zoneIconsOpacity = 10
	eq(ns.Overlay.Opacity(), 50, "never below 50")
end)

test("the waypoint tip shows once, on the first hover of an item to hand in here", function()
	local state = QuestWorld()
	state.zone = "The Barrens"
	state.savedDB = { version = 1, welcomed = true, notesSeen = 99 }
	state.questieData.quests[78145].startedBy = { { 211022 }, { 409700 } }
	state.questieData.uiMaps = { [1497] = 1458 }
	Mock.Put(state, 0, 1, 209847, 1, BOOK, { bound = true })
	Mock.Put(state, 0, 2, 5001, 1, TOKEN)
	state.items[209847].maxStack = 1
	_G.BagsNastyWaypointTip, _G.BagsNastyWelcome, _G.BagsNastyNotes = nil, nil, nil
	local ns = Mock.Login(state)
	local W = ns.Waypoint
	-- Hovers an item and lets the short wait run out.
	local function Hover(itemID)
		W.Watch(_G.GameTooltip, itemID)
		Mock.RunTimers()
	end
	local function Up()
		return _G.BagsNastyWaypointTip ~= nil and _G.BagsNastyWaypointTip.shown == true
	end
	ok(not Up(), "not at login")
	Hover(209847)
	ok(not Up(), "the NPC is in another zone")
	state.zone = "Undercity"
	Mock.Fire("ZONE_CHANGED_NEW_AREA")
	Hover(5001)
	ok(not Up(), "not ready to hand in")
	ns.db.wayKey = false
	Hover(209847)
	ok(not Up(), "the key is turned off: nothing to teach")
	ns.db.wayKey = "ALT-BUTTON2"
	state.combat = true
	Hover(209847)
	ok(not Up(), "not in combat")
	state.combat = false
	W.Watch(_G.GameTooltip, 209847)
	W.Stop()
	Mock.RunTimers()
	ok(not Up(), "the mouse only passed over it")
	eq(ns.db.wayTipSeen, nil, "none of those used it up")
	ns.Welcome.Show()
	Hover(209847)
	ok(not Up(), "waits while the tour is up")
	_G.BagsNastyWelcome:Hide()

	Hover(209847)
	ok(Up(), "shown")
	eq(ns.db.wayTipSeen, true)
	has(_G.BagsNastyWaypointTip.lines[2].text, "Alt + Right click|r it to mark the spot")
	_G.BagsNastyWaypointTip:Hide()
	Hover(209847)
	ok(not Up(), "only once")
	state.savedDB = ns.db
	ns = Mock.Login(state)
	W = ns.Waypoint
	Hover(209847)
	ok(not Up(), "not after a reload either")

	ns.db.wayKey = "ALT-W"
	SlashCmdList.BAGSNASTY("tip")
	ok(Up(), "/bn tip shows it again")
	has(_G.BagsNastyWaypointTip.lines[2].text, "Press |cfff2c259Alt + W|r while", "names the player's own key")
	_G.TomTom = { AddWaypoint = function() end }
	W.ForItem(209847)
	_G.TomTom = nil
	ok(not Up(), "setting a waypoint closes it")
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

test("a green ? when the quest in the log is complete and the NPC is here, pale elsewhere, yellow until then", function()
	local state = QuestWorld()
	state.zone = "Undercity"
	state.questieData.quests[1001].finishedBy = { { 211022 } }
	state.quests = { { questID = 1001, title = "Tokens of the Past", level = 30, objectives = {
		{ text = "Dented Token: 0/1", type = "item", finished = false, numFulfilled = 0, numRequired = 1 } } } }
	Mock.Put(state, 0, 1, 5001, 1, TOKEN)
	local ns = Mock.Login(state)
	eq(Verdict(ns, 5001).action, "KEEP")
	eq(select(2, ns.Overlay.TextureFor(5001)), "ACTIVE", "not complete: yellow")
	state.quests[1].complete = true
	ns.ScanNow("test")
	eq(select(2, ns.Overlay.TextureFor(5001)), "ACTIVE", "the game says complete but the objective still reads 0/1: yellow")
	local info = ns.Assess.Explain(Verdict(ns, 5001))
	has(table.concat(info.lines, "\n"), "(you are here)")
	eq(info.ready, nil, "not ready: the turn-in lines stay grey")
	state.quests[1].objectives[1] = { text = "Dented Token: 1/1", type = "item", finished = true,
		numFulfilled = 1, numRequired = 1 }
	ns.ScanNow("test")
	eq(ns.Overlay.TextureFor(5001), ns.Overlay.TEXTURES.READY, "complete and every objective done: mark")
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
	has(tip[1][1], "Turn in:")
	has(tip[1][1], "Quest ready:")
	eq(Verdict(ns, 5001).action, "KEEP", "the verdict itself is still Keep")
	eq(select(2, ns.Overlay.TextureFor(5001)), "HERE", "ready here: green")
	-- In another zone the same item turns light green, on the slot and in the tooltip.
	state.zone = "The Barrens"
	Mock.Fire("ZONE_CHANGED_NEW_AREA")
	local path, away = ns.Overlay.TextureFor(5001)
	eq(path, ns.Overlay.TEXTURES.QUEST)
	eq(away, "AWAY", "ready, the NPC is elsewhere: light green")
	tip = ns.Tooltip.LinesFor(5001)
	has(tip[1][1], ns.Tooltip.ICONS.AWAY .. "|cff99e599Turn in:")
	local pale = 0
	for _, line in ipairs(tip) do
		if line[2] == 0.6 and line[4] == 0.6 then
			pale = pale + 1
		end
	end
	eq(pale, 2, "the NPC and place lines are light green too")
end)


-- ---------------------------------------------------------------- PackYerBags and FullSend (built in)
-- Both are built in again (2.9.0): Libs/PackYerBags and Libs/FullSend are exact copies from their
-- repositories. Each runs under its own name, shows its pages in BagsNasty's menu under its own
-- heading with a power button, and has no minimap button of its own. The addons of their own
-- still exist: when one is installed it runs and the built-in copy stays asleep.

-- The nav item (heading) of a group in the settings window.
local function NavGroup(win, name)
	for _, it in ipairs(win.navItems) do
		if it.group and it.group.group == name then
			return it
		end
	end
end

test("PackYerBags and FullSend are built in: they start at login and save inside BagsNasty's settings", function()
	local state = Mock.DefaultState()
	state.savedDB = { version = 1, pyb = { enabled = true, gear2 = true, never = { [802] = "Shiny Fish Scales" } } }
	_G.PackYerBagsMinimapButton, _G.FullSendMinimapButton = nil, nil
	local ns = Mock.Login(state)
	ok(_G.PackYerBags == ns.PYB and ns.PYB.running, "PackYerBags runs")
	ok(BagsNastyDB.pyb == ns.PYB.db, "saved in BagsNastyDB.pyb")
	eq(ns.PYB.db.never[802], "Shiny Fish Scales", "the old Never list is still there")
	local FS = ns.FullSend
	ok(FS and FS.running, "FullSend runs")
	ok(BagsNastyDB.fullsend == FS.db, "saved in BagsNastyDB.fullsend")
	eq(FS.db.mailEnabled, true)
	ok(rawget(FS, "Settings") and rawget(FS, "L") and FS.Settings ~= ns.Settings and FS.L ~= ns.L,
		"FullSend keeps its own names apart from BagsNasty's")
	ok(FS.Assess == ns.Assess and FS.Compat == ns.Compat, "and reads BagsNasty's engine")
	eq(_G.PackYerBagsMinimapButton, nil, "no PackYerBags minimap button")
	eq(_G.FullSendMinimapButton, nil, "no FullSend minimap button")
	ok(_G.BagsNastyMinimapButton, "BagsNasty's own")
	eq(type(SlashCmdList.FULLSEND), "function", "/fs")
	eq(type(SlashCmdList.PACKYERBAGS), "function", "/pyb")
	eq(ns.lastError, nil, "no errors")
	eq(rawget(FS, "lastError"), nil, "none in FullSend")
	eq(BagsNastyAPI.OpenSettings, nil, "an older PackYerBags addon keeps its own button")
end)

test("built in: one menu, each addon its own item with a power button that turns it off", function()
	local ns = Mock.Login(Mock.DefaultState())
	local FS = ns.FullSend
	ns.Settings.Open("display")
	local win = ns.Settings.Window()
	ok(NavGroup(win, "BagsNasty") and NavGroup(win, "PackYerBags") and NavGroup(win, "FullSend"), "three items")
	eq(NavGroup(win, "BagsNasty").power, nil, "BagsNasty itself has no off switch")
	local pyb, fs = NavGroup(win, "PackYerBags"), NavGroup(win, "FullSend")
	pyb.head.button.scripts.OnClick(pyb.head.button)
	eq(win.current, "PackYerBags:swap", "PackYerBags opens on its Swap window page")
	ok(ns.Settings.pages["PackYerBags:swap"], "built")
	pyb.power.scripts.OnClick(pyb.power)
	eq(ns.PYB.Enabled(), false, "its power button turns PackYerBags off")
	pyb.power.scripts.OnClick(pyb.power)
	eq(ns.PYB.Enabled(), true)
	fs.head.button.scripts.OnClick(fs.head.button)
	eq(win.current, "FullSend:mail", "FullSend opens on its Mail list page")
	fs.power.scripts.OnClick(fs.power)
	eq(FS.db.mailEnabled, false, "its power button turns FullSend off")
	ok(not FS.MailPanel.Enabled())
	fs.power.scripts.OnClick(fs.power)
	for _, key in ipairs({ "PackYerBags:offer", "PackYerBags:never", "PackYerBags:general", "FullSend:help" }) do
		ns.Settings.Open(key)
		eq(win.current, key, key .. " opens")
	end
	ns.Settings.Open("FullSend:mail")
	win:Close()
	SlashCmdList.FULLSEND("")
	ok(win:IsShown(), "/fs opens BagsNasty's window")
	eq(win.current, "FullSend:mail", "on FullSend's page")
	SlashCmdList.FULLSEND("")
	ok(not win:IsShown(), "and closes it again")
	SlashCmdList.PACKYERBAGS("")
	eq(win.current, "PackYerBags:swap", "/pyb opens PackYerBags' first page")
	eq(#(win.suiteButtons or {}), 0, "neither is an icon at the foot of the menu")
	eq(ns.lastError, nil, "no errors")
	eq(rawget(FS, "lastError"), nil)
end)

test("built in: the mail list opens and plans from BagsNasty's scan", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 2589, 20, { name = "Linen Cloth", quality = 1, sellPrice = 13, classID = 7, maxStack = 20 })
	local ns = Mock.Login(state)
	local FS = ns.FullSend
	ok(FS.snapshot == ns.snapshot and FS.snapshot ~= nil, "FullSend reads BagsNasty's scan")
	SlashCmdList.FULLSEND("mail")
	ok(FS.MailPanel.IsShown(), "/fs mail opens the list")
	SlashCmdList.FULLSEND("mail")
	ok(not FS.MailPanel.IsShown(), "and closes it")
	eq(rawget(FS, "lastError"), nil, "no errors")
end)

test("built in: the first Send Mail tab shows FullSend's one-time card; its button turns the mail list off", function()
	local state = Mock.DefaultState()
	Mock.Put(state, 0, 1, 2589, 20, { name = "Linen Cloth", quality = 1, sellPrice = 13, classID = 7, maxStack = 20 })
	local ns = Mock.Login(state)
	local P = ns.FullSend.MailPanel
	Mock.Fire("MAIL_SHOW")
	eq(P.IntroShown(), nil, "nothing at the mailbox itself")
	P.OnSendTab(true)
	local intro = P.IntroShown()
	ok(intro, "the card, at the first Send Mail tab")
	ok(type(intro.frame.lines) == "table" and #intro.frame.links == 2, "BagsNasty's own card look (Welcome.Card)")
	ok(intro.text:GetText():find("included with BagsNasty", 1, true), "sandy's line")
	eq(ns.db.fullsend.introSeen, true, "saved in BagsNasty's settings: once per account")
	intro.buttons[1]:GetScript("OnClick")(intro.buttons[1])
	eq(ns.db.fullsend.mailEnabled, false, "Turn off is the power button")
	eq(P.IntroShown(), nil, "and the card closes")
	ok(not P.IntroDue(), "never again")
	eq(rawget(ns.FullSend, "lastError"), nil, "no errors")
end)

test("built in: asleep when the addon of its own is installed too", function()
	local state = Mock.DefaultState()
	state.loadedAddons = { PackYerBags = true, FullSend = true }
	SlashCmdList.FULLSEND = nil
	local ns = Mock.Login(state)
	eq(ns.PYB.running, nil, "PackYerBags' built-in copy sleeps")
	eq(rawget(ns.FullSend, "running"), nil, "FullSend's built-in copy sleeps")
	eq(BagsNastyDB.fullsend, nil, "and saves nothing")
	eq(SlashCmdList.FULLSEND, nil, "/fs is left to the addon")
	ns.Settings.Open("display")
	eq(NavGroup(ns.Settings.Window(), "FullSend"), nil, "no FullSend item from the sleeping copy")
	eq(ns.lastError, nil, "no errors")
end)

test("built in: Delete & Loot from BagsNasty's key binding; the copies name their commits", function()
	local ns = Mock.Login(Mock.DefaultState())
	BagsNasty_PackConfirm() -- no swap window open: nothing happens
	eq(ns.lastError, nil)
	ok(io.open("Bindings.xml"), "the key binding file")
	for _, lib in ipairs({ "PackYerBags", "FullSend" }) do
		local f = io.open("Libs/" .. lib .. "/SOURCE")
		ok(f and f:read("*l"):match("^%x+$"), lib .. " names the commit it was copied from")
	end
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

test("/bn quests lists completed quests by zone, then level and name, unnamed ids last", function()
	local state = QuestWorld()
	state.questieData.quests[1001].zoneOrSort = 17
	state.questieData.quests[1002].zoneOrSort = 17
	state.questieData.quests[1002].questLevel = 25
	state.questieData.quests[1010].zoneOrSort = -82
	state.questieData.quests[7069] = { name = "<UNUSED>", questLevel = 1 }
	state.completed = { [1001] = true, [1002] = true, [1010] = true, [635] = true, [99999] = true, [7069] = true }
	local ns = Mock.Login(state)
	local list = ns.QuestData.Completed()
	eq(#list, 6, "every completed id")
	local text = ns.Export.Completed(ns.snapshot, list)
	ok(text:find("4 completed quests with a name, plus 2 unnamed ids.", 1, true), "counts, placeholder names count as unnamed")
	local barrens = text:find("== The Barrens (2) ==", 1, true)
	local shaman = text:find("== Shaman (1) ==", 1, true)
	local unknown = text:find("== Zone not known (1) ==", 1, true)
	local unnamed = text:find("== No name: hidden flags the game sets (2) ==", 1, true)
	ok(shaman and barrens and unknown and unnamed, "headings")
	ok(shaman < barrens and barrens < unknown and unknown < unnamed, "A to Z, zone not known and unnamed last")
	local old, tokens = text:find("[25] Old Trophies (1002)", 1, true), text:find("[30] Tokens of the Past (1001)", 1, true)
	ok(old and tokens and old < tokens, "by level inside a zone")
	ok(text:find("[30] Shaman Calling (1010)", 1, true), "category heading")
	ok(text:find("\n7069, 99999$"), "unnamed ids listed")
	ns.Commands.Run("quests")
	ok(ns.Window.IsShown(), "window open")
end)

test("/bn quests says so when the game gives no completed list", function()
	local ns = Mock.Login(Mock.DefaultState())
	C_QuestLog.GetAllCompletedQuestIDs = nil
	eq(ns.QuestData.Completed(), nil, "no list")
	ok(ns.Export.Completed(ns.snapshot, nil):find("did not give the list", 1, true), "plain notice")
end)

test("/bn gear lists equipped gear first, then bag and bank gear, with SimulationCraft lines", function()
	local state = BankState()
	state.name = "Thrallson"
	state.items[16947] = { name = "Helmet of Ten Storms", quality = 4, itemLevel = 76, equipLoc = "INVTYPE_HEAD" }
	state.items[19019] = { name = "Thunderfury", quality = 5, itemLevel = 80, realLevel = 82, equipLoc = "INVTYPE_WEAPONMAINHAND" }
	state.items[23094] = { name = "Teardrop Ruby", quality = 3 }
	state.equipped = {
		[1] = "|cffa335ee|Hitem:16947:2588:23094:0:0:0:0:0:60:0:0:0:0|h[Helmet of Ten Storms]|h|r",
		[16] = "|cffff8000|Hitem:19019:0:0:0:0:0:0:0:60:0:0:0:2:101:102|h[Thunderfury]|h|r",
	}
	Mock.Put(state, 0, 1, 22234, 1, { name = "Mantle of Lost Hope", quality = 3, itemLevel = 65, equipLoc = "INVTYPE_SHOULDER" })
	Mock.Put(state, 0, 2, 3300, 1, { name = "Tattered Boots", quality = 0, equipLoc = "INVTYPE_FEET" })
	Mock.Put(state, 0, 3, 4500, 1, { name = "Traveler's Backpack", quality = 1, equipLoc = "INVTYPE_BAG" })
	Mock.Put(state, 6, 4, 19376, 1, { name = "Archimtiros' Ring of Reckoning", quality = 4, itemLevel = 75, equipLoc = "INVTYPE_FINGER" })
	local ns = Mock.Login(state)
	Mock.Fire("BANKFRAME_OPENED")
	Mock.RunTimers()
	ns.Commands.Run("gear")
	ok(ns.Window.IsShown(), "window open")
	local snap = ns.snapshot
	local gear = { name = "Thrallson", equipped = ns.Compat.EquippedGear() }
	for _, piece in ipairs(gear.equipped) do
		piece.item = ns.Compat.ItemFacts(piece.link)
		piece.ilvl = ns.Compat.ItemLevel(piece.link)
	end
	local text = ns.Export.Gear(snap, gear, { Level = ns.Compat.ItemLevel, Gem = ns.Compat.GemName })
	has(text, "Thrallson, level")
	has(text, "== Equipped (2) ==")
	has(text, "[equipped] head: Helmet of Ten Storms | id 16947 | ilvl 76 | enchant 2588 | gems Teardrop Ruby")
	has(text, "[equipped] main_hand: Thunderfury | id 19019 | ilvl 82")
	has(text, "[bags] shoulder: Mantle of Lost Hope | id 22234 | ilvl 65")
	has(text, "[bank] finger1: Archimtiros' Ring of Reckoning")
	hasnt(text, "Tattered Boots", "greys left out")
	has(text, "Grey gear left out: 1.")
	hasnt(text, "Backpack", "bags are not gear")
	has(text, 'shaman="Thrallson"')
	has(text, "race=orc")
	has(text, "head=,id=16947,enchant_id=2588,gem_id=23094")
	has(text, "main_hand=,id=19019,bonus_id=101/102")
	has(text, "# shoulder=,id=22234")
	ok(text:find("== Equipped", 1, true) < text:find("== In bags", 1, true), "equipped first")
end)

test("the gear export says when the bank was never seen", function()
	local ns = Mock.Login(Mock.DefaultState())
	local text = ns.Export.Gear(ns.snapshot, { equipped = {} })
	has(text, "== Equipped (0) ==")
	has(text, "In bank: not seen yet")
end)

test("BagsNastyAPI.Snapshot hands out the last scan, and OnScan hears every new one", function()
	local ns = Mock.Login(QuestWorld())
	eq(BagsNastyAPI.Snapshot(), ns.snapshot)
	ok(BagsNastyAPI.Snapshot().assessment, "with its verdicts")
	local heard
	BagsNastyAPI.OnScan(function(snap)
		heard = snap
	end)
	ns.ScanNow("test")
	eq(heard, ns.snapshot)
end)

-- ---------------------------------------------------------------- right-click opens the quest

-- Logs in with the game's item use hooked, as BagsNasty sees it in game. Returns ns, the bag
-- right-click and the list of quests the quest log opened on.
local function QuestClickWorld(state)
	local ns = Mock.Boot(state)
	WithHooks()
	_G.C_Container.UseContainerItem = function() end
	local opened = {}
	_G.QuestMapFrame_OpenToQuestDetails = function(questID)
		opened[#opened + 1] = questID
	end
	Mock.Fire("PLAYER_LOGIN")
	Mock.RunTimers()
	local function Click(bag, slot)
		_G.C_Container.UseContainerItem(bag, slot)
		Mock.RunTimers()
	end
	return ns, Click, opened
end

test("right-click a quest starter you already used: the quest log opens on its quest", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 4614, 1, { name = "Pendant of Myzrael", quality = 2, sellPrice = 0, classID = 12 },
		{ bound = true })
	state.quests = { { questID = 635, title = "Crystal in the Mountains", level = 35, objectives = {} } }
	local _, Click, opened = QuestClickWorld(state)
	Click(0, 1)
	eq(#opened, 1)
	eq(opened[1], 635)
	_G.hooksecurefunc, _G.QuestMapFrame_OpenToQuestDetails = nil, nil
end)

test("right-click a quest starter you have not taken: the game offers it, the log stays shut", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 4614, 1, { name = "Pendant of Myzrael", quality = 2, sellPrice = 0, classID = 12 },
		{ bound = true })
	local _, Click, opened = QuestClickWorld(state)
	Click(0, 1)
	eq(#opened, 0)
	_G.hooksecurefunc, _G.QuestMapFrame_OpenToQuestDetails = nil, nil
end)

test("right-click an item a quest in your log asks for (repeatable too): its quest opens", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 5001, 3, { name = "Old Token", quality = 1, sellPrice = 0, classID = 12 })
	Mock.Put(state, 0, 2, 5003, 3, { name = "Daily Token", quality = 1, sellPrice = 0, classID = 12 })
	state.quests = {
		{ questID = 1001, title = "Tokens of the Past", level = 30, objectives = {} },
		{ questID = 1003, title = "Daily Tokens", level = 45, objectives = {} },
	}
	local _, Click, opened = QuestClickWorld(state)
	Click(0, 1)
	Click(0, 2)
	eq(#opened, 2)
	eq(opened[1], 1001)
	eq(opened[2], 1003, "repeatable in the log")
	_G.hooksecurefunc, _G.QuestMapFrame_OpenToQuestDetails = nil, nil
end)

test("right-click does nothing extra at a vendor, for items you use, or when the quest is not in the log", function()
	local state = QuestWorld()
	Mock.Put(state, 0, 1, 5001, 3, { name = "Old Token", quality = 1, sellPrice = 0, classID = 12 })
	Mock.Put(state, 0, 2, 5003, 3, { name = "Daily Token", quality = 1, sellPrice = 0, classID = 12,
		spellID = 99, spellName = "Shine" })
	Mock.Put(state, 0, 3, 5002, 1, { name = "Old Trophy", quality = 1, sellPrice = 0, classID = 12 })
	state.quests = {
		{ questID = 1001, title = "Tokens of the Past", level = 30, objectives = {} },
		{ questID = 1003, title = "Daily Tokens", level = 45, objectives = {} },
	}
	local _, Click, opened = QuestClickWorld(state)
	Click(0, 2) -- it has a Use: spell: the click used it
	Click(0, 3) -- its quest is not in the log
	Mock.Fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 5)
	Click(0, 1) -- right-click sells here
	eq(#opened, 0)
	Mock.Fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", 5)
	Click(0, 1)
	eq(#opened, 1, "vendor closed")
	_G.hooksecurefunc, _G.QuestMapFrame_OpenToQuestDetails = nil, nil
end)

test("a quest done in a dungeon names the dungeon after the quest", function()
	local state = QuestWorld()
	state.questieData.dungeons = {
		[1584] = { "Blackrock Depths", { 1585 }, 51, {} },
		[2257] = { "Deeprun Tram", nil, 1519, {} },
	}
	state.questieData.quests[1001].zoneOrSort = 1585 -- an alternative id of the dungeon
	state.questieData.quests[1002].zoneOrSort = 2257
	Mock.Put(state, 0, 1, 5001, 1, { name = "Old Token", quality = 1, sellPrice = 0, classID = 12 })
	Mock.Put(state, 0, 2, 5002, 1, { name = "Old Trophy", quality = 1, sellPrice = 0, classID = 12 })
	state.quests = {
		{ questID = 1001, title = "Tokens of the Past", level = 30, objectives = {} },
		{ questID = 1002, title = "Old Trophies", level = 30, objectives = {} },
	}
	local ns = Mock.Login(state)
	has(ns.Assess.Explain(Verdict(ns, 5001)).why, "[30] Tokens of the Past - Blackrock Depths")
	local trophy = ns.Assess.Explain(Verdict(ns, 5002)).why
	has(trophy, "[30] Old Trophies")
	hasnt(trophy, "Deeprun", "the tram is no dungeon")
end)

test("right-click a repeatable hand-in for a quest in your log: that quest opens (Gorilla Fang)", function()
	local state = QuestWorld()
	state.questieData.quests[348] = { name = "Stranglethorn Fever", questLevel = 45, requiredLevel = 40,
		objectives = { nil, nil, { { 2797 } } } }
	state.questieData.quests[349] = { name = "Stranglethorn Fever", questLevel = 45, requiredLevel = 32,
		objectives = { nil, nil, { { 2799 } } }, specialFlags = 1, parentQuest = 348 }
	Mock.Put(state, 0, 1, 2799, 2, { name = "Gorilla Fang", quality = 1, sellPrice = 162, classID = 15,
		subclassID = 0, maxStack = 10 })
	state.quests = { { questID = 348, title = "Stranglethorn Fever", level = 45, objectives = {} } }
	local _, Click, opened = QuestClickWorld(state)
	Click(0, 1)
	eq(#opened, 1)
	eq(opened[1], 348)
	_G.hooksecurefunc, _G.QuestMapFrame_OpenToQuestDetails = nil, nil
end)

-- ---------------------------------------------------------------- loot rolls

-- A roll in the mock's loot history. states: 0 need, 3 greed, 4 not picked, 5 pass.
local function RollDrop(key, rows, extra)
	local drop = { lootListKey = key, itemHyperlink = "|cffa335ee|Hitem:2244::::|h[Krol Blade]|h|r", startTime = 100,
		duration = 60, rollInfos = {} }
	for i, r in ipairs(rows) do
		drop.rollInfos[i] = { playerName = r[1], playerClass = r[4] or "MAGE", state = r[2], roll = r[3],
			isWinner = r[5] or false, isSelf = false }
	end
	for k, v in pairs(extra or {}) do
		drop[k] = v
	end
	return drop
end

test("loot rolls: lines go winner, Need, Greed, not picked, Pass, higher rolls first", function()
	local ns = Mock.Login()
	local drop = { rows = {
		{ name = "Pat", state = "pass" },
		{ name = "Wim", state = "wait" },
		{ name = "Gus", state = "greed", roll = 99 },
		{ name = "Ned", state = "need", roll = 12 },
		{ name = "Nia", state = "need", roll = 80, winner = true },
		{ name = "Nob", state = "need", roll = 40 },
	} }
	local names = {}
	for i, row in ipairs(ns.Rolls.Lines(drop, 8, true)) do
		names[i] = row.name
	end
	eq(table.concat(names, " "), "Nia Nob Ned Gus Wim Pat")
	eq(#ns.Rolls.Lines(drop, 8, false), 5, "passes left out")
	local short = ns.Rolls.Lines(drop, 4, true)
	eq(#short, 4, "capped")
	eq(short[4].more, 3, "the rest are counted")
	eq(ns.Rolls.ShortName("Mira-Stone"), "Mira")
end)

test("loot rolls: a roll shows, updates, and leaves 10 seconds after it ends", function()
	local state = Mock.DefaultState()
	local ns = Mock.Login(state)
	state.now = 500
	state.loot = { time = 105, [7] = { RollDrop(1, { { "Ann-Lee", 0 }, { "Bo", 4 } }) } }
	Mock.Fire("LOOT_HISTORY_UPDATE_DROP", 7, 1)
	eq(#ns.Rolls.active, 1, "on show")
	eq(_G.BagsNastyRolls.shown, true, "popup up")
	eq(ns.Rolls.active[1].drop.rows[2].state, "wait", "Bo has not picked")
	eq(ns.Rolls.active[1].doneAt, nil, "still rolling")
	state.loot[7][1] = RollDrop(1, { { "Ann-Lee", 0, 77, "MAGE", true }, { "Bo", 3, 31 } },
		{ winner = { playerName = "Ann-Lee" } })
	Mock.Fire("LOOT_HISTORY_UPDATE_DROP", 7, 1)
	eq(#ns.Rolls.active, 1, "same item, not a second one")
	eq(ns.Rolls.active[1].doneAt, 500, "over")
	eq(ns.Rolls.active[1].drop.rows[1].roll, 77, "roll number")
	state.now = 509
	ns.Rolls.Tick()
	eq(#ns.Rolls.active, 1, "still there at 9 s")
	state.now = 510
	ns.Rolls.Tick()
	eq(#ns.Rolls.active, 0, "gone at 10 s")
	Mock.Fire("LOOT_HISTORY_UPDATE_DROP", 7, 1)
	eq(#ns.Rolls.active, 0, "a late update does not bring it back")
	eq(_G.BagsNastyRolls.shown, false, "popup hidden")
end)

test("loot rolls: the X closes it and it stays closed", function()
	local state = Mock.DefaultState()
	local ns = Mock.Login(state)
	state.loot = { time = 105, [7] = { RollDrop(1, { { "Ann", 4 } }) } }
	Mock.Fire("LOOT_HISTORY_UPDATE_DROP", 7, 1)
	_G.BagsNastyRolls.close.scripts.OnClick()
	eq(#ns.Rolls.active, 0)
	Mock.Fire("LOOT_HISTORY_UPDATE_DROP", 7, 1)
	eq(#ns.Rolls.active, 0, "does not come back")
	state.loot[7][2] = RollDrop(2, { { "Ann", 4 } })
	Mock.Fire("LOOT_HISTORY_UPDATE_DROP", 7, 2)
	eq(#ns.Rolls.active, 1, "the next item still shows")
end)

test("loot rolls: old history, the setting turned off and secret names show nothing", function()
	local state = Mock.DefaultState()
	local ns = Mock.Login(state)
	-- Finished long ago: in the history, never on show.
	state.loot = { time = 5000, [7] = { RollDrop(1, { { "Ann", 0, 50, "MAGE", true } },
		{ winner = { playerName = "Ann" } }) } }
	Mock.Fire("START_LOOT_ROLL", 1, 60)
	Mock.RunTimers()
	Mock.Fire("LOOT_HISTORY_UPDATE_DROP", 7, 1)
	eq(#ns.Rolls.active, 0, "old roll")
	-- A secret name is left out, the others stay.
	state.loot = { time = 105, [8] = { RollDrop(1, { { Mock.SECRET, 0 }, { "Bo", 3 } }) } }
	Mock.Fire("START_LOOT_ROLL", 2, 60)
	Mock.RunTimers()
	eq(#ns.Rolls.active, 1, "found by the scan")
	eq(#ns.Rolls.active[1].drop.rows, 2, "a hidden name still has a line")
	eq(ns.Rolls.active[1].drop.rows[1].hiddenName, Mock.SECRET, "kept as it is")
	eq(_G.BagsNastyRolls.blocks[1].lines[1].name.text, Mock.SECRET, "shown untouched")
	state.loot[8][1] = RollDrop(1, { { Mock.SECRET, 0, 77, "MAGE", true }, { Mock.SECRET, 0, 12 } },
		{ winner = { playerName = Mock.SECRET } })
	Mock.Fire("LOOT_HISTORY_UPDATE_DROP", 8, 1)
	ok(ns.Rolls.active[1].doneAt, "a hidden winner ends the roll")
	ns.db.rolls = false
	ns.Rolls.Apply()
	eq(#ns.Rolls.active, 0, "turned off")
	Mock.Fire("LOOT_HISTORY_UPDATE_DROP", 8, 1)
	eq(#ns.Rolls.active, 0, "stays off")
end)

test("loot rolls: a roll with no result ends by itself after its timer", function()
	local state = Mock.DefaultState()
	local ns = Mock.Login(state)
	state.now = 500
	state.loot = { time = 105, [7] = { RollDrop(1, { { "Ann", 4 } }) } }
	Mock.Fire("LOOT_HISTORY_UPDATE_DROP", 7, 1)
	state.loot.time = 171
	ns.Rolls.Tick()
	eq(ns.Rolls.active[1].doneAt, 500, "timer ran out")
end)

test("loot rolls: unlock shows a made-up roll, a fight locks it, Preview plays through", function()
	local state = Mock.DefaultState()
	local ns = Mock.Login(state)
	state.now = 500
	ns.Rolls.SetUnlocked(true)
	eq(#ns.Rolls.active, 2, "samples")
	state.now = 900
	ns.Rolls.Tick()
	eq(#ns.Rolls.active, 2, "samples stay while unlocked")
	Mock.Fire("PLAYER_REGEN_DISABLED")
	eq(ns.Rolls.IsUnlocked(), false, "locked by the fight")
	eq(#ns.Rolls.active, 0)
	ns.Rolls.Preview()
	eq(#ns.Rolls.active, 1)
	state.now = 905
	ns.Rolls.Tick()
	ok(ns.Rolls.active[1].doneAt, "preview roll ended")
	state.now = 916
	ns.Rolls.Tick()
	eq(#ns.Rolls.active, 0, "preview gone")
end)

test("loot rolls: the popup drags while it is up, locked and in a fight, and keeps its spot", function()
	local state = Mock.DefaultState()
	local ns = Mock.Login(state)
	local f = _G.BagsNastyRolls
	eq(f.shown, false, "built at login, hidden")
	state.combat = true
	state.loot = { time = 105, [7] = { RollDrop(1, { { "Ann", 4 } }) } }
	Mock.Fire("LOOT_HISTORY_UPDATE_DROP", 7, 1)
	eq(f.shown, true)
	local going, stops = false, 0
	f.StartMoving = function()
		going = true
	end
	f.StopMovingOrSizing = function()
		going, stops = false, stops + 1
	end
	f.GetLeft = function()
		return 403
	end
	f.GetTop = function()
		return 299
	end
	f.GetPoint = function()
		return "TOPLEFT", nil, "BOTTOMLEFT", 400, 296
	end
	for _, part in ipairs({ f, f.blocks[1].hit }) do
		ns.db.rollsPoint = nil
		part.scripts.OnDragStart(part)
		eq(going, true, "follows the mouse")
		part.scripts.OnDragStop(part)
		eq(going, false, "let go")
		ok(ns.db.rollsPoint, "spot saved")
	end
	f.scripts.OnDragStart(f)
	f.scripts.OnHide(f)
	eq(stops, 3, "gone while held: the drag ends")
	f.scripts.OnHide(f)
	eq(stops, 3, "nothing to end")
end)

test("loot rolls: clicking an item brings back its window until you picked", function()
	local state = Mock.DefaultState()
	Mock.Login(state)
	local link = RollDrop(1, {}).itemHyperlink
	_G.GetActiveLootRollIDs = function()
		return { 41, 42 }
	end
	_G.GetLootRollItemLink = function()
		return link
	end
	_G.GetLootRollTimeLeft = function()
		return 30000
	end
	_G.GetLootRollItemInfo = function()
		return 135274
	end
	_G.GroupLootHistoryFrame = CreateFrame("Frame")
	_G.GroupLootHistoryFrame.OpenToEncounter = function()
		error("the game's loot history must stay untouched")
	end
	local real, made = _G.CreateFrame, {}
	_G.CreateFrame = function(kind, name, parent, template)
		local frame = real(kind, name, parent, template)
		if template == "MKBGroupLootFrameTemplate" then
			frame.Timer = real("StatusBar")
			frame:Hide()
			made[#made + 1] = frame
		end
		return frame
	end
	-- The game's own window still shows roll 41: only 42 is missing.
	_G.GroupLootFrame1 = real("Frame")
	_G.GroupLootFrame1.rollID = 41
	_G.GroupLootFrame1:Show()
	state.loot = { time = 105, [7] = { RollDrop(1, {}, { playerRollState = 4 }) } }
	Mock.Fire("LOOT_HISTORY_UPDATE_DROP", 7, 1)
	local hit = _G.BagsNastyRolls.blocks[1].hit
	hit.scripts.OnClick()
	eq(#made, 1, "one window")
	eq(made[1].rollID, 42, "the roll without a window")
	eq(made[1].shown, true, "up")
	hit.scripts.OnClick()
	eq(#made, 1, "not opened twice")
	made[1].scripts.OnEvent(made[1], "CANCEL_LOOT_ROLL", 41)
	eq(made[1].shown, true, "another roll ended")
	made[1].scripts.OnEvent(made[1], "CANCEL_LOOT_ROLL", 42)
	eq(made[1].shown, false, "its roll ended")
	state.loot[7][1].playerRollState = 0
	Mock.Fire("LOOT_HISTORY_UPDATE_DROP", 7, 1)
	hit.scripts.OnClick()
	eq(made[1].shown, false, "already picked: no window")
	_G.CreateFrame = real
	_G.GetActiveLootRollIDs, _G.GetLootRollItemLink, _G.GroupLootHistoryFrame, _G.GroupLootFrame1 = nil, nil, nil, nil
	_G.GetLootRollTimeLeft, _G.GetLootRollItemInfo = nil, nil
end)

test("loot rolls: settings page and command", function()
	local ns = Mock.Login()
	SlashCmdList.BAGSNASTY("rolls")
	ok(ns.Settings.pages.rolls, "page")
	eq(ns.db.rollsHold, 10, "10 second default")
	ns.db.rollsPoint = "broken"
	ns.CleanDB(ns.db)
	eq(ns.db.rollsPoint, nil, "a damaged spot is dropped")
end)

-- ---------------------------------------------------------------- loot key

-- A corpse with loot beside you.
local function Corpse(extra)
	local u = { dead = true, loot = true, near = true, hostile = true, name = "Gnoll" }
	for k, v in pairs(extra or {}) do
		u[k] = v
	end
	return u
end

-- One of the loot key's pages in the menu, where they are a guest's (LootScooper) or, in LootScooper's own, not.
local function LootTab(ns, page)
	return ns.Settings.pages["LootScooper:" .. page] or ns.Settings.pages[page]
end

-- Logged in with the loot key on. state is the mock's state.
local function LootKeyOn(state)
	local ns = Mock.Login(state)
	ns.db.lootKey = true
	ns.db.lootKeyCombat, ns.db.lootKeyWait = "on", "off"
	ns.LootKey.Apply()
	return ns
end

-- Into a fight: the event first, then the lockdown, then the secure side wakes up.
local function Fight(state, ns)
	Mock.Fire("PLAYER_REGEN_DISABLED")
	state.combat = true
	Mock.Drive()
	ns.LootKey.Poll()
end

test("loot key: turned off, touches no key and no game setting", function()
	local state = Mock.DefaultState()
	state.units = { softinteract = Corpse() }
	state.savedDB = { version = 1, lootKey = false }
	local ns = Mock.Login(state)
	ns.LootKey.Poll()
	Fight(state, ns)
	eq(next(Mock.keys), nil, "no key")
	eq(state.cvars.SoftTargetInteract, "1", "Interact Key option untouched")
	eq(state.cvars.autoInteract, "0", "click-to-move untouched")
end)

test("loot key: lent beside a corpse with loot, given back after", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	eq(state.cvars.SoftTargetInteract, "3", "Interact Key option on")
	state.now = 100
	state.units.softinteract = Corpse()
	ns.LootKey.Poll()
	state.now = 101
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET")
	eq(state.cvars.autoInteract, "1", "walks")
	eq(state.cvars.autoLootDefault, "1", "auto loot")
	eq(_G.BagsNastyLootKey.shown, true, "popup")
	state.units.softinteract.loot = false
	ns.LootKey.Poll()
	eq(Mock.keys.F, nil, "looted: the key is the player's")
	eq(state.cvars.autoInteract, "0", "click-to-move back")
	eq(state.cvars.autoLootDefault, "0", "auto loot back")
	ns.db.lootKey = false
	ns.LootKey.Apply()
	eq(state.cvars.SoftTargetInteract, "1", "Interact Key option back")
end)

test("loot key: quest objects and chests, only when turned on", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local quest = { object = true, near = true, name = "Crate", cursor = "Cursor Crosshair_questinteract_64" }
	local function F(wanted, what)
		ns.LootKey.Poll()
		eq(Mock.keys.F, wanted, what)
	end
	state.units.softinteract = quest
	F(nil, "off by default")
	ns.db.lootKeyObjects = true
	F("INTERACTTARGET", "a quest object")
	eq(state.cvars.autoInteract, "1", "walks")
	state.units.target = { hostile = true, name = "Ogre" }
	F(nil, "the game would go to the target")
	state.units.anyinteract = quest
	F("INTERACTTARGET", "the game would go to the object")
	state.units.target, state.units.anyinteract = nil, nil
	state.channel = "Fishing"
	F(nil, "a fishing bobber may be one")
	state.channel = nil

	for cursor, wanted in pairs({ ["cursor_lootall_32"] = "INTERACTTARGET", ["cursor_unablelootall_32"] = false,
		["cursor_gatherherbs_32"] = false, ["cursor_mine_32"] = false, ["cursor_mail_32"] = false,
		["cursor_interact_32"] = false }) do
		state.units.softinteract = { object = true, near = true, cursor = cursor }
		F(wanted or nil, cursor)
	end
	-- HarvestMate, with its key on chests but not on corpses.
	local loaded = ns.Compat.IsAddOnLoaded
	ns.Compat.IsAddOnLoaded = function(name)
		return name == "HarvestMate"
	end
	_G.HarvestMateDB = { opt = { enabled = true, nearby = true, gatherKey = true, chests = true } }
	state.units.softinteract = { object = true, near = true, cursor = "cursor_lootall_32" }
	F(nil, "HarvestMate has the chests")
	state.units.softinteract = quest
	F("INTERACTTARGET", "but not quest objects")
	_G.HarvestMateDB, ns.Compat.IsAddOnLoaded = nil, loaded
	state.units.softinteract = { object = true, near = false, cursor = "cursor_unablequestinteract_32" }
	F("INTERACTTARGET", "out of reach: it walks up")
	state.units.softinteract = { object = true, near = true, cursor = Mock.SECRET }
	F(nil, "hidden by the game")
	eq(ns.db.lootKeyCount, 0, "no corpse counted")
	state.units.softinteract = quest
	F("INTERACTTARGET", "again")
	Fight(state, ns)
	F(nil, "not in combat")
end)

test("loot key: a side mouse button or the wheel as the key", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	local WP = ns.Waypoint
	eq(WP.MouseCombo("Button4"), "BUTTON4")
	eq(WP.MouseCombo("MiddleButton"), "BUTTON3")
	eq(WP.MouseCombo("LeftButton"), nil, "never the left button")
	eq(WP.MouseCombo("RightButton"), nil, "nor the right one")
	eq(WP.MouseCombo(1), "MOUSEWHEELUP")
	eq(WP.MouseCombo(-1), "MOUSEWHEELDOWN")
	eq(WP.ClickCombo("Button4"), nil, "the waypoint key stays as it was")
	eq(WP.Label("SHIFT-BUTTON4"), "Shift + Mouse 4")
	eq(WP.Label("MOUSEWHEELUP"), "Wheel up")
	eq(ns.LootKey.Spare("MOUSEWHEELUP", function(key)
		return key == "MOUSEWHEELUP" and "CAMERAZOOMIN" or ""
	end), nil, "zooming is not moved")
	-- The picker on the page: each button and the wheel only count after a click on it.
	SlashCmdList.BAGSNASTY("loot")
	local picker
	for _, f in ipairs(Mock.Frames()) do
		if f.scripts.OnMouseWheel and f.scripts.OnKeyDown and f.scripts.OnClick then
			picker = f
		end
	end
	ok(picker, "the picker")
	picker.scripts.OnMouseWheel(picker, -1)
	eq(ns.db.lootKeyBind, "F", "scrolling past it changes nothing")
	picker.scripts.OnClick(picker, "LeftButton")
	picker.scripts.OnMouseWheel(picker, -1)
	eq(ns.db.lootKeyBind, "MOUSEWHEELDOWN")
	picker.scripts.OnClick(picker, "LeftButton")
	picker.scripts.OnClick(picker, "Button4")
	eq(ns.db.lootKeyBind, "BUTTON4")
	state.units.softinteract = Corpse()
	ns.LootKey.Poll()
	eq(Mock.keys.BUTTON4, "INTERACTTARGET")
	eq(Mock.keys.F, nil)
end)

test("loot key: which bodies count", function()
	local secret = Mock.SECRET
	for name, case in pairs({
		["straight ahead"] = { Corpse(), "INTERACTTARGET" },
		["a little to the side"] = { Corpse({ aside = true }), "INTERACTTARGET" },
		["too far to loot from here: it walks up"] = { Corpse({ near = false }), "INTERACTTARGET" },
		["only the second question says there is loot"] = { Corpse({ loot = false, canLoot = true }), "INTERACTTARGET" },
		["the first answer is hidden, the second is not"] = { Corpse({ loot = secret, canLoot = true }), "INTERACTTARGET" },
		["a friendly creature that died"] = { Corpse({ hostile = false }), "INTERACTTARGET" },
		["a name the game hides"] = { Corpse({ name = secret }), "INTERACTTARGET" },
		["empty"] = { Corpse({ loot = false }) },
		["whether it is dead is hidden"] = { Corpse({ dead = secret }) },
		["alive"] = { Corpse({ dead = false }) },
		["a player's body"] = { Corpse({ player = true }) },
	}) do
		local state = Mock.DefaultState()
		LootKeyOn(state)
		state.units.softinteract = case[1]
		_G.BagsNastyLootKey = nil
		local ns = Mock.Login(state)
		ns.LootKey.Poll()
		eq(Mock.keys.F, case[2], name)
	end
end)

test("loot key: a body beside another target, and after the first one is looted", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	local function F(target, soft, wanted, what)
		state.units.target, state.units.softinteract = target, soft
		ns.LootKey.Poll()
		eq(Mock.keys.F, wanted, what)
	end
	F(Corpse(), nil, "INTERACTTARGET", "the body you have targeted, not the one the game picks")
	F(Corpse({ loot = false }), Corpse(), "INTERACTTARGET", "an empty body targeted, a full one beside it")
	F(Corpse({ near = false }), Corpse(), "INTERACTTARGET", "a far body targeted, a near one beside it")
	F({ name = "Ann" }, Corpse(), "INTERACTTARGET", "a friend targeted")
	F({ hostile = true, name = "Ogre" }, Corpse(), "CLICK BagsNastyLootPick", "a living enemy targeted: the body first")
	F(nil, Corpse({ loot = false }), nil, "looted")
	F(nil, Corpse({ name = "Second" }), "INTERACTTARGET", "the next body")
end)

test("loot key: the game's wide look around is borrowed, given back, and taken again after a fight", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	eq(state.cvars.SoftTargetInteractArc, "2")
	eq(ns.db.lootKeyKept.SoftTargetInteractArc, "0", "remembered")
	eq(state.cvars.SoftTargetInteractRange, "30", "farther than the game's 10 yards")
	Fight(state, ns)
	state.cvars.SoftTargetInteractArc = "1" -- a fishing addon put back what it remembered
	state.combat = false
	Mock.Drive()
	Mock.Fire("PLAYER_REGEN_ENABLED")
	eq(state.cvars.SoftTargetInteractArc, "2")
	eq(ns.db.lootKeyKept.SoftTargetInteractArc, "0", "still the player's own")
	ns.LootKey.Choose(false)
	eq(state.cvars.SoftTargetInteractArc, "0", "given back")
	ns.LootKey.Choose(true)
	Mock.Fire("PLAYER_LOGOUT")
	eq(state.cvars.SoftTargetInteractArc, "0")
	eq(state.cvars.SoftTargetInteractRange, "10.000000")
	state = Mock.DefaultState()
	state.cvars = { SoftTargetInteract = "3", SoftTargetInteractArc = "2", SoftTargetInteractRange = "60" }
	ns = LootKeyOn(state)
	eq(next(ns.db.lootKeyKept), nil, "already so: nothing to give back")
	ns.LootKey.Choose(false)
	eq(state.cvars.SoftTargetInteractArc, "2")
end)

test("loot key: a full body beside you while the game has targeted the next enemy", function()
	-- From the log of 2026-12-29: the enemy died, the game targeted another one, the fight ended.
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	ns.LootKey.ChooseWants("lootKeyTwice", false)
	local body, ogre = Corpse(), { hostile = true, name = "Ogre" }
	local function F(wanted, what)
		Mock.Drive()
		ns.LootKey.Poll()
		eq(Mock.keys.F, wanted, what)
	end
	for _, fight in ipairs({ false, true }) do
		local where = fight and " in combat" or " out of combat"
		state.units = { target = ogre, softinteract = body, anyinteract = ogre }
		if fight then
			Fight(state, ns)
		end
		F("CLICK BagsNastyLootPick", "the game's own key would go to the enemy" .. where)
		state.units.anyinteract = body
		F("INTERACTTARGET", "it would go to the body: one press" .. where)
		eq(state.cvars.autoInteract, "1")
		state.units.anyinteract, state.units.mouseover = ogre, body
		F("INTERACTMOUSEOVER", "the mouse is on the body: one press" .. where)
		eq(state.cvars.autoInteract, "1")
		state.units.softinteract = nil
		F("INTERACTMOUSEOVER", "even if the game does not point at it" .. where)
		state.units.target = nil
		F("INTERACTMOUSEOVER", "nor anything targeted" .. where)
		state.units.mouseover = nil
		F(nil, "nothing there" .. where)
	end
	state.combat = false
	Mock.Drive()
	Mock.Fire("PLAYER_REGEN_ENABLED")
	state.units = { target = ogre, softinteract = body, anyinteract = ogre }
	F("CLICK BagsNastyLootPick")
	Mock.Click("BagsNastyLootPick")
	F("INTERACTTARGET", "the second press")
	state.units = {}
	F(nil, "the ogre is gone: no offer to bring it back")
end)

test("loot key: out of combat one press loots the body, whoever is targeted, then offers the target back", function()
	local state = Mock.DefaultState()
	state.now, state.padBar = 100, "safe"
	local ns = LootKeyOn(state)
	ns.LootKey.ChooseWants("lootKeyTwice", false)
	local function F(wanted, what)
		state.now = state.now + 0.05
		Mock.Drive()
		ns.LootKey.Poll()
		eq(Mock.keys.F, wanted, what)
	end
	local ogre = { hostile = true, name = "Ogre", id = "Creature-ogre" }
	local body, second = Corpse({ near = false, id = "Creature-1" }), Corpse({ id = "Creature-2" })
	state.lastEnemy = ogre
	state.units = { target = ogre, softinteract = body, anyinteract = ogre, nameplate3 = ogre }
	F("CLICK BagsNastyLootSwap")
	eq(state.cvars.autoInteract, "1", "runs there")
	Mock.Click("BagsNastyLootSwap")
	eq(state.units.target, body, "targeted")
	eq(Mock.interacted, body, "and looted by the same press")
	F("INTERACTTARGET", "a second press does the same")
	Mock.Fire("LOOT_OPENED")
	F("INTERACTTARGET")
	state.units = { softinteract = second, nameplate3 = ogre }
	Mock.Fire("LOOT_CLOSED")
	F("INTERACTTARGET", "the next body goes first")
	state.units.target = second
	F("INTERACTTARGET")
	Mock.Fire("LOOT_OPENED")
	state.units = { nameplate3 = ogre }
	Mock.Fire("LOOT_CLOSED")
	F("CLICK BagsNastyLootBack", "then the target from before")
	Mock.Click("BagsNastyLootBack")
	eq(state.units.target, ogre)
	state.now = state.now + 3
	F(nil, "the player's key again")
	-- The game points at something alive by the time of the press.
	state.units.softinteract = body
	F("CLICK BagsNastyLootSwap")
	state.units.softinteract = { name = "Vendor" }
	Mock.Click("BagsNastyLootSwap")
	eq(Mock.interacted, nil, "nothing happens")
	eq(state.units.target, ogre)
	state.units.softinteract = body
	Fight(state, ns)
	F("CLICK BagsNastyLootSwap", "in combat too, with press twice off")
	state.combat = false
	Mock.Drive()
	Mock.Fire("PLAYER_REGEN_ENABLED")
	F("CLICK BagsNastyLootSwap")
	state.binds = { F = "ACTIONBUTTON1" }
	ns.LootKey.Apply()
	Mock.keys = {}
	F(nil, "a spell on the key stays the player's")
	state.binds = nil
	ns.LootKey.Apply()
	F("CLICK BagsNastyLootSwap")
	ns.db.lootKeyPast = false
	F(nil, "turned off")
	ns.db.lootKeyPast = true
	Mock.Fire("ADDON_ACTION_BLOCKED", "Other", "InteractUnit()")
	F("CLICK BagsNastyLootSwap", "another addon's trouble")
	Mock.Fire("ADDON_ACTION_BLOCKED", "BagsNasty", "InteractUnit()")
	F("CLICK BagsNastyLootPick", "the game refused it: two presses")
end)

test("loot key: two presses where the game's button was changed by an addon", function()
	local state = Mock.DefaultState()
	state.padBar = "changed"
	local ns = LootKeyOn(state)
	state.units = { target = { hostile = true, name = "Ogre" }, softinteract = Corpse() }
	ns.LootKey.Poll()
	eq(Mock.keys.F, "CLICK BagsNastyLootPick")
end)

test("loot key: the last kill behind you, one press, also with the next enemy targeted", function()
	for _, next in ipairs({ false, { hostile = true, name = "Ogre", id = "Creature-ogre" } }) do
		local state = Mock.DefaultState()
		state.now, state.padBar, state.spot = 100, "safe", { 0, 0 }
		local ns = LootKeyOn(state)
		local where = next and " (enemy)" or " (nothing targeted)"
		local function F(wanted, what)
			ns.LootKey.Poll()
			eq(Mock.keys.F, wanted, what .. where)
		end
		state.units.target = { hostile = true, name = "Boar", id = "Creature-9" }
		F(nil, "alive")
		state.units.target, state.fallen = next or nil, { ["Creature-9"] = true }
		F(nil, "just died")
		state.now, state.spot = 101, { 25, 0 }
		F("CLICK BagsNastyLootFetch", "25 yards off")
		ns.db.lootKeyRange = 20
		F(nil, "farther than the player's range")
		state.spot = { 12, 12 }
		F("CLICK BagsNastyLootFetch", "within it")
		state.units.softinteract = { name = "Vendor", near = true }
		F("CLICK BagsNastyLootFetch", "someone beside you")
		state.lastEnemy = Corpse({ id = "Creature-9" })
		Mock.Click("BagsNastyLootFetch")
		eq(Mock.interacted, nil, "the button would go to them: two presses" .. where)
		state.units.softinteract, state.units.target = nil, next or nil
		F("CLICK BagsNastyLootFetch", "alone")
		Mock.Click("BagsNastyLootFetch")
		eq(Mock.interacted, state.lastEnemy, "one press" .. where)
	end
end)

test("loot key: how far away a body may be", function()
	local state = Mock.DefaultState()
	state.cvars = { SoftTargetInteract = "1", SoftTargetInteractArc = "0", SoftTargetInteractRange = "60.000000" }
	local ns = LootKeyOn(state)
	local function Range(yards, wanted, what)
		ns.db.lootKeyRange = yards
		ns.LootKey.Apply()
		eq(tonumber(state.cvars.SoftTargetInteractRange), wanted, what)
	end
	Range(30, 60, "a larger one from elsewhere stays")
	Range(12, 12, "the player's choice")
	Range(3, 10, "never under 10")
	Range(30, 60, "back")
	Range(15, 15)
	Mock.Fire("PLAYER_LOGOUT")
	eq(tonumber(state.cvars.SoftTargetInteractRange), 60, "given back")
end)

test("loot key: a kill the game can't point at (behind you): press once to target it, again to loot it", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local function F(wanted, what)
		ns.LootKey.Poll()
		eq(Mock.keys.F, wanted, what)
	end
	local ogre = { hostile = true, name = "Ogre", id = "Creature-9" }
	state.units.target = ogre
	F(nil, "alive")
	state.units.target, state.fallen = nil, { ["Creature-9"] = true }
	F(nil, "it just died: the game may still find it")
	state.now = 101
	F("CLICK BagsNastyLootFetch", "nothing found: offered")
	state.units.softinteract = Corpse()
	F("INTERACTTARGET", "a body the game does point at goes first")
	state.units.softinteract = nil
	state.units.target = { name = "Ann", id = "Player-1" }
	F(nil, "a friend targeted")
	state.units.target = nil
	F(nil, "the game's last target is no longer that kill")
	state.units.target = ogre
	F(nil)
	state.units.target, state.now = nil, 102
	F("CLICK BagsNastyLootFetch")
	state.lastEnemy = Corpse({ near = false, id = "Creature-9" })
	Mock.Click("BagsNastyLootFetch")
	F("INTERACTTARGET", "targeted now, however far: the next press walks up and loots")
	eq(state.cvars.autoInteract, "1", "walks")
	state.units.target.loot, state.fallen = false, {}
	F(nil, "looted")
	state.units.target = nil
	F(nil, "done")
	state.units.target, state.fallen = ogre, { ["Creature-9"] = true }
	F(nil)
	state.units.target, state.now = nil, 104
	Fight(state, ns)
	eq(Mock.keys.F, nil, "not in a fight")
	state.combat = false
	Mock.Drive()
	Mock.Fire("PLAYER_REGEN_ENABLED")
	F("CLICK BagsNastyLootFetch", "after it")
	state.now = 140
	F(nil, "given up")
end)

test("loot key: the popup stands on the corpse's nameplate, or at its own spot without one", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local plate = CreateFrame("Frame")
	plate:Show()
	plate.IsVisible = function()
		return true
	end
	state.units.softinteract = Corpse()
	ns.LootKey.Poll()
	eq(state.cvars.SoftTargetNameplateInteract, "1", "nameplate asked for")
	eq(_G.BagsNastyLootKey.shown, false, "waits for it")
	eq(Mock.keys.F, "INTERACTTARGET", "the key does not wait")
	state.plates = { softinteract = plate }
	ns.LootKey.Poll()
	eq(_G.BagsNastyLootKey.shown, true)
	eq(_G.BagsNastyLootKey.anchors[1][2], plate, "on the corpse")
	Fight(state, ns)
	eq(state.cvars.SoftTargetNameplateInteract, "1", "stays on for the fight")
	ns.LootKey.Poll()
	eq(_G.BagsNastyLootKey.anchors[1][2], plate, "in the fight too")
	state.plates = nil
	ns.LootKey.Poll()
	state.now = 101
	ns.LootKey.Poll()
	eq(_G.BagsNastyLootKey.anchors[1][2], _G.UIParent, "no nameplate: its own spot")
	state.combat = false
	Mock.Drive()
	state.units.softinteract = nil
	Mock.Fire("PLAYER_REGEN_ENABLED")
	eq(state.cvars.SoftTargetNameplateInteract, "1", "stays a moment for the last kill")
	state.now = 105
	ns.LootKey.Poll()
	eq(state.cvars.SoftTargetNameplateInteract, "0", "put back")
end)

test("loot key: moving the marker or the popup never stretches the marker", function()
	local ns = Mock.Login(Mock.DefaultState())
	local p = ns.LootPopup.New(_G.UIParent)
	local function Mark(style, reach)
		ns.db.lootKeyMark = style
		ns.LootPopup.Paint(p, "Gnoll", "Loot", "", reach, 1)
		return p.mark.high, p.mark.anchors[1][5]
	end
	for _, style in ipairs({ "fireflies", "snow", "aurora", "beam" }) do
		local high, foot = Mark(style, 60)
		local other, lower = Mark(style, 280)
		eq(high, other, style .. ": same height")
		eq(foot, -60, style)
		eq(lower, -280, style .. ": moved down")
	end
	local short, long = Mark("line", 60), Mark("line", 280)
	eq(long - short, 220, "the line goes up to the popup")
end)

test("loot key: each marker keeps its own height", function()
	local ns = Mock.Login(Mock.DefaultState())
	ns.db.lootKeySeason = false
	for mark, drop in pairs({ snow = 55, beam = 160, aurora = 0, fireflies = 110 }) do
		ns.db.lootKeyMark = mark
		eq(ns.LootKey.Drop(), drop, mark)
	end
	for _, def in ipairs(ns.LootPopup.MARKS) do
		eq(type(ns.DEFAULTS["lootKey_" .. def[1] .. "_Drop"]), def[1] == "none" and "nil" or "number", def[1])
	end
	ns.db.lootKey_snow_Drop, ns.db.lootKeyMark = 80, "snow"
	eq(ns.LootKey.Drop(), 80)
	ns.db.lootKeyMark = "none"
	eq(ns.LootKey.Drop(), 0)
end)

test("loot key: the marker's height on the page goes up as it goes up on the corpse", function()
	local ns = Mock.Login(Mock.DefaultState())
	ns.db.lootKeySeason, ns.db.lootKeyMark = false, "snow"
	ns.Options.Open("marker")
	local slider
	for _, item in ipairs(LootTab(ns, "marker").items) do
		local label = rawget(item, "slider") and item.frame.label
		if label and label:GetText() == "Adjust marker height" then
			slider = item.slider
		end
	end
	ok(slider, "on the page")
	slider.scripts.OnValueChanged(slider, 105)
	eq(ns.LootKey.Drop(), 55, "snow as it comes")
	slider.scripts.OnValueChanged(slider, 0)
	eq(ns.LootKey.Drop(), ns.LootKey.GROUND, "on the ground")
	eq(ns.db.lootKey_beam_Drop, ns.DEFAULTS.lootKey_beam_Drop, "the others stay")
end)

test("loot key: a corpse the first question says nothing about still counts", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	state.units.softinteract = Corpse({ loot = false, canLoot = true })
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET")
end)

test("loot key: works in a fight through the secure side", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	ns.LootKey.ChooseWants("lootKeyTwice", true)
	Fight(state, ns)
	eq(Mock.keys.F, nil, "nothing near")
	state.units.softinteract = Corpse()
	Mock.Drive()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "CLICK BagsNastyLootPick", "press twice")
	eq(state.cvars.autoInteract, "0", "stays put")
	Mock.Click("BagsNastyLootPick")
	Mock.Drive()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET", "the second press loots")
	eq(state.cvars.autoInteract, "1", "walks in combat")
	state.units.target = { hostile = true, name = "Ogre" }
	Mock.Drive()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "CLICK BagsNastyLootPick", "a living enemy targeted: press twice")
	eq(state.cvars.autoInteract, "0", "click-to-move back")
	state.units.target = Corpse()
	state.units.softinteract = nil
	Mock.Drive()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "CLICK BagsNastyLootWait", "the target just killed: the first press only counts")
	Mock.Click("BagsNastyLootWait")
	Mock.Drive()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET", "the second loots it")
	state.combat = false
	Mock.Drive()
	Mock.Fire("PLAYER_REGEN_ENABLED")
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET", "carries on after the fight")
end)

test("loot key: no wait between the kill and the key", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	local manager = _G.SecureStateDriverManager
	eq(manager:GetAttribute("updatetime"), 0.05, "the game looks more often")
	eq(Mock.driverEvents.UNIT_HEALTH, "target", "and at once when the target dies")
	eq(Mock.driverEvents.PLAYER_SOFT_INTERACT_CHANGED, true, "or a corpse is closest")
	-- Out of a fight: the very next frame. The nameplate comes a frame after it is asked for.
	local plate = CreateFrame("Frame")
	plate.IsVisible = function()
		return true
	end
	state.plates = { softinteract = plate }
	state.units.softinteract = Corpse()
	ns.LootKey.Tick(0.01)
	eq(Mock.keys.F, "INTERACTTARGET", "next frame")
	ns.LootKey.Tick(0.01)
	eq(_G.BagsNastyLootKey.shown, true, "popup with its nameplate")
	state.units.softinteract = nil
	ns.LootKey.Tick(0.01)
	-- The kill that ends the fight: the key is there with the event, before any frame.
	Fight(state, ns)
	state.units.softinteract = Corpse()
	state.combat = false
	Mock.Fire("PLAYER_REGEN_ENABLED")
	eq(Mock.keys.F, "INTERACTTARGET", "with the event")
	ns.db.lootKeyCombat = "off"
	ns.LootKey.Apply()
	eq(manager:GetAttribute("updatetime"), 0.2, "back to the game's own pace")
	eq(next(Mock.driverEvents), nil, "nothing left behind")
end)

test("loot key: walks to the corpse in combat too, and combat can be turned off", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	ns.LootKey.ChooseWants("lootKeyTwice", false)
	state.units.softinteract = Corpse()
	Fight(state, ns)
	eq(Mock.keys.F, "INTERACTTARGET")
	eq(state.cvars.autoInteract, "1", "walks there")
	state.combat = false
	Mock.Drive()
	ns.db.lootKeyCombat = "off"
	Mock.Fire("PLAYER_REGEN_ENABLED")
	Fight(state, ns)
	eq(Mock.keys.F, nil, "not in combat")
end)

test("loot key: press twice with a living enemy targeted, unless turned off", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	eq(ns.LootKey.Wants("lootKeyTwice"), false, "off by default")
	state.units = { softinteract = Corpse(), target = { hostile = true, name = "Ogre" } }
	ns.LootKey.Poll()
	eq(Mock.keys.F, "CLICK BagsNastyLootPick", "out of combat always")
	Fight(state, ns)
	eq(Mock.keys.F, "CLICK BagsNastyLootPick", "off, but the game's button can't be used")
	state.combat = false
	Mock.Drive()
	Mock.Fire("PLAYER_REGEN_ENABLED")
	ns.db.lootKeyTwice = "on"
	ns.LootKey.Apply()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "CLICK BagsNastyLootPick", "out of combat")
	Fight(state, ns)
	eq(Mock.keys.F, "CLICK BagsNastyLootPick", "in combat")
	eq(_G.BagsNastyLootPick:GetAttribute("unit"), "softinteract")
	Mock.Click("BagsNastyLootPick")
	Mock.Drive()
	eq(Mock.keys.F, "INTERACTTARGET", "the second press loots")
end)

-- A living enemy, a corpse beside it: press, press, and the target is the corpse, then looted.
-- another: one more corpse is near.
local function PressTwice(state, Step, another)
	local ogre = { hostile = true, name = "Ogre", id = "Creature-ogre" }
	state.lastEnemy = ogre
	state.units = { softinteract = Corpse(), target = ogre, nameplate3 = ogre }
	Step()
	eq(Mock.keys.F, "CLICK BagsNastyLootPick")
	Mock.Click("BagsNastyLootPick")
	Step()
	eq(Mock.keys.F, "INTERACTTARGET", "the second press loots")
	Mock.Fire("LOOT_OPENED")
	Step()
	state.units = { softinteract = another and Corpse() or nil, nameplate3 = ogre } -- looted: the game lets go of the corpse
	Step()
	eq(Mock.keys.F, another and not state.combat and "INTERACTTARGET" or "CLICK BagsNastyLootBack",
		"the third brings the enemy back, out of a fight after the other corpse")
	return ogre
end

test("/bn loot last (test builds): shows Target last for five seconds, not the settings", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local hint, opened, NewHint = nil, 0, ns.LootPopup.NewHint
	ns.LootPopup.NewHint = function(parent)
		hint = NewHint(parent)
		return hint
	end
	ns.Options.Open = function()
		opened = opened + 1
	end
	SlashCmdList.BAGSNASTY("loot last")
	ns.LootKey.Poll()
	eq(opened, 0, "the settings stay closed")
	ok(hint and hint:IsShown(), "the popup is up")
	state.now = 106
	ns.LootKey.Poll()
	ok(not hint:IsShown(), "and gone after five seconds")
end)

test("loot key: a third press brings the last target back, for a moment, in a fight and out of one", function()
	for _, fight in ipairs({ true, false }) do
		local state = Mock.DefaultState()
		state.now = 100
		local ns = LootKeyOn(state)
		local where = fight and " (fight)" or " (no fight)"
		ns.LootKey.ChooseWants("lootKeyTwice", true)
		ns.db.lootKeyLook = "none" -- it shows without the F Loot popup too
		local hint, NewHint = nil, ns.LootPopup.NewHint
		ns.LootPopup.NewHint = function(parent)
			hint = NewHint(parent)
			return hint
		end
		local function Step(times)
			for _ = 1, times or 1 do
				state.now = state.now + 0.05
				if fight then
					Mock.Drive()
				end
				ns.LootKey.Poll()
			end
		end
		if fight then
			Fight(state, ns)
		end
		local ogre = PressTwice(state, Step)
		Step(20)
		eq(hint, nil, "not while the loot window is up" .. where)
		Mock.Fire("LOOT_CLOSED")
		Step()
		eq(hint.shown, true, "the time starts now" .. where)
		Step(46)
		eq(hint.shown, true, "more than two seconds later" .. where)
		Mock.Click("BagsNastyLootBack")
		eq(state.units.target, ogre)
		Step()
		eq(hint.shown, false, "the enemy is back" .. where)
		eq(Mock.keys.F ~= "CLICK BagsNastyLootPick", true)
		state.units.softinteract = Corpse()
		Step()
		eq(Mock.keys.F, "CLICK BagsNastyLootPick", "and it starts over" .. where)
		-- Not pressed, and another corpse is near: the key is that one's after two and a half.
		PressTwice(state, Step, true)
		Mock.Fire("LOOT_CLOSED")
		Step(20)
		eq(Mock.keys.F, fight and "CLICK BagsNastyLootBack" or "INTERACTTARGET", "a second" .. where)
		Step(70)
		eq(Mock.keys.F, fight and "CLICK BagsNastyLootPick" or "INTERACTTARGET", "the next corpse" .. where)
		eq(hint.shown, false)
		-- The game targets the attacker by itself: a third press must not be Assist Target.
		PressTwice(state, Step)
		Mock.Fire("LOOT_CLOSED")
		state.units.target = { hostile = true, name = "Other ogre", id = "Creature-other" }
		Step(4)
		eq(Mock.keys.F, "CLICK BagsNastyLootBack", "held" .. where)
		eq(hint.shown, true, "not the enemy from before" .. where)
		Mock.Click("BagsNastyLootBack")
		eq(state.units.target.name, "Other ogre", "and it does nothing" .. where)
		Step(90)
		eq(Mock.keys.F, nil, "the player's again" .. where)
		eq(hint.shown, false)
	end
end)

test("loot key: pressing it quickly never offers a last target when no enemy is there", function()
	for _, fight in ipairs({ true, false }) do
		local state = Mock.DefaultState()
		state.now = 100
		local ns = LootKeyOn(state)
		ns.LootKey.ChooseWants("lootKeyTwice", true)
		local hint, NewHint = nil, ns.LootPopup.NewHint
		ns.LootPopup.NewHint = function(parent)
			hint = NewHint(parent)
			return hint
		end
		local where = fight and "fight" or "no fight"
		local function Step(times)
			for _ = 1, times or 1 do
				state.now = state.now + 0.05
				if fight then
					Mock.Drive()
				end
				ns.LootKey.Poll()
				eq(hint and hint.shown or false, false, where)
			end
		end
		if fight then
			Fight(state, ns)
		end
		-- Nothing was targeted.
		state.units = { softinteract = Corpse() }
		Step()
		state.units.target = state.units.softinteract
		Step()
		Mock.Fire("LOOT_OPENED")
		Step()
		state.units = {}
		Mock.Fire("LOOT_CLOSED")
		Step(110)
		-- In a fight: the enemy from before is gone when the loot window closes.
		local ogre = { hostile = true, name = "Ogre", id = "Creature-ogre" }
		if fight then
			state.units = { softinteract = Corpse(), target = ogre, nameplate3 = ogre }
			Step()
			Mock.Click("BagsNastyLootPick")
			Mock.Click("BagsNastyLootPick") -- again before the key changed
			Step()
			Mock.Fire("LOOT_OPENED")
			Step()
			state.units = {}
			Mock.Fire("LOOT_CLOSED")
			Step(4)
			eq(state.units.target, nil)
			Step(110)
		end
		-- The first press did not reach the corpse. Later the enemy dies and is looted: no first press then.
		state.units = { softinteract = Corpse(), target = ogre, nameplate3 = ogre }
		Step()
		Mock.Click("BagsNastyLootPick")
		state.units.target = ogre
		Step(110)
		state.units = { target = Corpse({ id = ogre.id }), softinteract = Corpse({ id = ogre.id }), nameplate4 = { hostile = true, id = "Creature-other" } }
		Step()
		Mock.Fire("LOOT_OPENED")
		Step()
		state.units = { nameplate4 = state.units.nameplate4 }
		Mock.Fire("LOOT_CLOSED")
		Step(4)
		eq(Mock.keys.F, nil)
	end
end)

test("loot key: Target last can be dragged somewhere while unlocked, apart from the popup", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	local hint, NewHint = nil, ns.LootPopup.NewHint
	ns.LootPopup.NewHint = function(parent)
		hint = NewHint(parent)
		return hint
	end
	ns.LootKey.SetUnlocked(true)
	eq(hint.shown, true, "up while unlocked")
	ns.LootKey.Poll()
	eq(hint.shown, true, "and stays")
	eq(hint.anchors[1][5], 130, "over the character")
	hint.GetCenter = function()
		return 700, 300
	end
	hint.GetScale = function()
		return 1
	end
	_G.UIParent.GetCenter = function()
		return 500, 400
	end
	hint.GetPoint = function(self)
		local p = self.anchors[1]
		return p[1], p[2], p[3], p[4], p[5]
	end
	hint.scripts.OnDragStop(hint)
	eq(type(ns.db.lootKeyBackPoint), "table", "saved")
	eq(ns.db.lootKeyPoint, nil, "the popup's own spot is untouched")
	ns.LootKey.SetUnlocked(false)
	eq(hint.shown, false, "gone when locked")
	ns.LootKey.ResetSpot()
	eq(ns.db.lootKeyBackPoint, nil, "reset")
	eq(hint.anchors[1][5], 130)
end)

test("loot key: the size of Target last is a setting, 12 unless changed, and shows while it is set", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local hint, height, strata, NewHint = nil, nil, nil, ns.LootPopup.NewHint
	ns.LootPopup.NewHint = function(parent)
		hint = NewHint(parent)
		hint.SetSize = function(_, _, h)
			height = h
		end
		hint.SetFrameStrata = function(_, to)
			strata = to
		end
		return hint
	end
	ns.LootKey.PreviewBack()
	eq(hint.shown, true, "up")
	eq(height, 12 + 8 + 12, "12 to begin with")
	ns.db.lootKeyBackSize = 20
	ns.LootKey.PreviewBack()
	eq(height, 20 + 8 + 12, "follows the setting at once")
	eq(strata, "FULLSCREEN_DIALOG", "over the settings window")
	state.now = 106
	ns.LootKey.Poll()
	eq(hint.shown, false, "gone after a few seconds")
end)

test("settings: one Unlock at the bottom shows everything that can be dragged", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	ns.db.lootKeyLook, ns.db.lootKeyLookChosen = "none", true
	local reach = "none"
	local Paint = ns.LootPopup.Paint
	ns.LootPopup.Paint = function(p, name, word, space, far, ...)
		if p == _G.BagsNastyLootKey then
			reach = far
		end
		return Paint(p, name, word, space, far, ...)
	end
	ns.Settings.Open("lootkey")
	local b = ns.Settings.frame.footerButtons[1]
	eq(b.label:GetText(), "Unlock")
	b.scripts.OnClick(b)
	eq(b.label:GetText(), "Lock")
	eq(ns.LootKey.IsUnlocked() and ns.Rolls.IsUnlocked(), true, "all of them")
	eq(_G.BagsNastyLootKey.shown, true)
	eq(_G.BagsNastyRolls.shown, true)
	eq(reach, nil, "without the marker")
	_G.BagsNastyRolls.scripts.OnMouseUp(_G.BagsNastyRolls, "RightButton")
	eq(b.label:GetText(), "Unlock", "locked by a right-click")
	eq(ns.LootKey.IsUnlocked() or ns.Rolls.IsUnlocked(), false)
	b.scripts.OnClick(b)
	Mock.Fire("PLAYER_REGEN_DISABLED")
	eq(b.label:GetText(), "Unlock", "locked by a fight")
	state.combat = true
	b.scripts.OnClick(b)
	eq(ns.Settings.IsUnlocked(), false, "not in combat")
end)

test("loot key: the last target is offered though it went out of sight on the way to the body", function()
	for _, how in ipairs({ "swap", "mouse" }) do
		local state = Mock.DefaultState()
		state.now, state.padBar = 100, "safe"
		local ns = LootKeyOn(state)
		local hint, NewHint = nil, ns.LootPopup.NewHint
		ns.LootPopup.NewHint = function(parent)
			hint = NewHint(parent)
			return hint
		end
		local function Step(seconds)
			state.now = state.now + (seconds or 0.05)
			ns.LootKey.Poll()
		end
		local ogre, body = { hostile = true, name = "Ogre", id = "Creature-ogre" }, Corpse({ id = "Creature-1" })
		state.lastEnemy = ogre
		state.units = { target = ogre, softinteract = body, mouseover = how == "mouse" and body or nil }
		Step()
		if how == "swap" then
			Mock.Click("BagsNastyLootSwap")
		else
			eq(Mock.keys.F, "INTERACTMOUSEOVER")
			state.units.target = body -- what the game does with it
		end
		Step()
		Step(3)
		Mock.Fire("LOOT_OPENED")
		Step()
		state.units = {}
		Mock.Fire("LOOT_CLOSED")
		Step()
		eq(Mock.keys.F, "CLICK BagsNastyLootBack", how)
		eq(hint and hint.shown, true, how .. ": popup")
		Step(3)
		eq(hint.shown, false)
		eq(Mock.keys.F, nil)
	end
end)

test("loot key: press twice is off for who had the default of 2.20.0, and stays on when chosen", function()
	for from, to in pairs({ auto = "off", on = "on", off = "off" }) do
		local state = Mock.DefaultState()
		state.savedDB = { version = 1, lootKeyTwice = from }
		eq(Mock.Login(state).db.lootKeyTwice, to, from)
	end
end)

test("loot key: one press loots in a fight too, unless told otherwise", function()
	local state = Mock.DefaultState()
	state.now, state.padBar = 100, "safe"
	local ns = LootKeyOn(state)
	local function F(wanted, what)
		Mock.Drive()
		ns.LootKey.Poll()
		eq(Mock.keys.F, wanted, what)
	end
	local body = Corpse()
	Fight(state, ns)
	state.units = { target = body }
	F("INTERACTTARGET", "the kill, before the game ends the fight")
	state.units = { softinteract = body }
	F("INTERACTTARGET", "a body, nothing targeted")
	state.units.target = { hostile = true, name = "Ogre" }
	F("CLICK BagsNastyLootSwap", "the next enemy is targeted already")
	eq(state.cvars.autoInteract, "1", "runs there")
	Mock.Click("BagsNastyLootSwap")
	eq(Mock.interacted, body, "looted by that press")
end)

test("loot key: with press twice, one press never leaves a living enemy in a fight", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	ns.LootKey.ChooseWants("lootKeyTwice", true)
	Fight(state, ns)
	local body = Corpse()
	local function F(wanted, what)
		Mock.Drive()
		ns.LootKey.Poll()
		eq(Mock.keys.F, wanted, what)
	end
	state.units = { target = { hostile = true, name = "Ogre" }, softinteract = body, anyinteract = body }
	F("CLICK BagsNastyLootPick", "the game would go to the body at once")
	eq(state.cvars.autoInteract, "0", "and does not walk")
	state.units.mouseover = body
	F("CLICK BagsNastyLootPick", "the mouse is on it")
	state.units.softinteract = nil
	F(nil, "the mouse is on one out of reach")
	state.units.target = nil
	F(nil, "no enemy targeted, the same")
	state.units.softinteract = body
	F("CLICK BagsNastyLootPick", "a body in reach")
	Mock.Click("BagsNastyLootPick")
	F("INTERACTTARGET", "the second press")
	state.units = { softinteract = Corpse() }
	F("CLICK BagsNastyLootPick", "the next body takes two again")
	state.units = {}
	F(nil, "nothing there")
	ns.LootKey.ChooseWants("lootKeyTwice", false)
	state.combat = false
	Mock.Drive()
	Mock.Fire("PLAYER_REGEN_ENABLED")
	state.units.softinteract = body
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET", "out of combat one press")
	Fight(state, ns)
	F("INTERACTTARGET", "in combat too once it is off")
end)

test("loot key: works in fights for who had the old default, and for who turned it on", function()
	for from, to in pairs({ [false] = "auto", [true] = "on", off = "off" }) do
		local state = Mock.DefaultState()
		state.savedDB = { version = 1, lootKeyCombat = from, lootKeyCombatMoved = true, lootKeyWaitMoved = true }
		local ns = Mock.Login(state)
		eq(ns.db.lootKeyCombat, to)
		eq(ns.LootKey.InFights(), to ~= "off")
	end
end)

test("loot key: loots in fights; turned off there, it is kept ready near a corpse", function()
	local state = Mock.DefaultState()
	local ns = Mock.Login(state)
	eq(ns.LootKey.IsOn(), true)
	eq(ns.LootKey.InFights(), true, "on by default")
	eq(ns.LootKey.Waits(), false, "nothing to wait for")
	Fight(state, ns)
	state.units.softinteract = Corpse()
	Mock.Drive()
	eq(Mock.keys.F, "INTERACTTARGET", "loots in the fight")
	state.units.target = { hostile = true, name = "Ogre" }
	Mock.Drive()
	eq(Mock.keys.F, "CLICK BagsNastyLootPick", "a living enemy targeted: the game's button can't be used")
	state.units, state.combat = {}, false
	Mock.Fire("PLAYER_REGEN_ENABLED")
	ns.LootKey.ChooseCombat(false)
	eq(ns.LootKey.Waits(), true, "ready by default")
	Fight(state, ns)
	eq(Mock.keys.F, nil, "no corpse: the player's")
	state.units.target = { hostile = true, name = "Ogre" }
	state.units.softinteract = Corpse()
	Mock.Drive()
	eq(Mock.keys.F, "CLICK BagsNastyLootWait", "a living enemy targeted: no Assist Target beside a corpse")
	state.units.target = { friend = true, name = "Ann" }
	Mock.Drive()
	eq(Mock.keys.F, nil, "a friend targeted: the player's, for a heal")
	state.units.target = nil
	Mock.Drive()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "CLICK BagsNastyLootWait")
	eq(state.cvars.SoftTargetNameplateInteract, "1", "the popup needs no wait after the fight")
	eq(_G.BagsNastyLootWait:GetAttribute("type"), nil, "does nothing")
	eq(state.cvars.autoInteract, "0")
	state.combat = false
	Mock.Fire("PLAYER_REGEN_ENABLED")
	eq(Mock.keys.F, "INTERACTTARGET", "with the end of the fight")
	Mock.Drive()
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET")
end)

test("loot key: the steps of pressing twice", function()
	local After = LootKeyOn(Mock.DefaultState()).LootKey.After
	eq(After(nil, "none"), nil)
	eq(After("aim", "none"), nil, "the enemy died before the press took")
	eq(After("loot", "none"), "back")
	eq(After("loot", "alive"), "back", "the game picked an enemy")
	eq(After("back", "alive", true), nil, "another corpse goes first")
	eq(After("back", "dead"), nil)
end)

test("loot key: leaves corpses to HarvestMate out of combat, works in combat", function()
	local state = Mock.DefaultState()
	state.addons = { HarvestMate = true }
	local ns = LootKeyOn(state)
	ns.Compat.IsAddOnLoaded = function(name)
		return name == "HarvestMate"
	end
	_G.HarvestMateDB = { opt = { enabled = true, nearby = true, gatherKey = true, lootCorpses = true } }
	eq(ns.LootKey.IsOn(), false, "off beside HarvestMate, until the player turns it on")
	ns.LootKey.Choose(true)
	eq(ns.LootKey.IsOn(), true)
	state.units.softinteract = Corpse()
	ns.LootKey.Poll()
	eq(Mock.keys.F, nil, "HarvestMate's")
	eq(state.cvars.autoInteract, "0")
	Fight(state, ns)
	eq(Mock.keys.F, "INTERACTTARGET", "ours")
	state.combat = false
	Mock.Drive()
	_G.HarvestMateDB.opt.lootCorpses = false
	Mock.Fire("PLAYER_REGEN_ENABLED")
	ns.LootKey.Poll()
	eq(Mock.keys.F, "INTERACTTARGET", "HarvestMate does not loot corpses: ours again")
	_G.HarvestMateDB = nil
end)

test("loot key: secret answers and names, every look, unlock and bag space", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	state.units.softinteract = Corpse({ loot = Mock.SECRET })
	ns.LootKey.Poll()
	eq(Mock.keys.F, nil, "unknown counts as no loot")
	state.units.softinteract = Corpse({ name = Mock.SECRET })
	for _, look in ipairs(ns.LootPopup.LOOKS) do
		ns.db.lootKeyLook = look[1]
		ns.LootKey.Poll()
	end
	eq(Mock.keys.F, "INTERACTTARGET")
	ns.LootKey.SetUnlocked(true)
	eq(_G.BagsNastyLootKey.shown, true, "sample")
	Fight(state, ns)
	eq(ns.LootKey.IsUnlocked(), false, "a fight locks it")
	eq(ns.LootKey.SlotText(5), "")
	eq(ns.LootKey.SlotText(2), "2 free slots")
	eq(ns.LootKey.SlotText(1), "1 free slot")
	eq(ns.LootKey.SlotText(0), "Bags full")
end)

test("loot key: on by default, off once another addon lends a key beside a corpse", function()
	local state = Mock.DefaultState()
	local hooks = {}
	_G.hooksecurefunc = function(name, fn)
		if type(name) == "string" then
			hooks[name] = fn
		end
	end
	local ns = Mock.Login(state)
	_G.hooksecurefunc = nil
	local set = _G.SetOverrideBinding
	_G.SetOverrideBinding = function(...)
		set(...)
		hooks.SetOverrideBinding(...)
	end
	eq(ns.LootKey.IsOn(), true, "on by default")
	eq(ns.db.lootKeyMark, "fireflies")
	_G.SetOverrideBinding({}, true, "G", "INTERACTTARGET")
	Mock.RunTimers()
	eq(ns.LootKey.IsOn(), true, "no corpse there: something else")
	state.units.softinteract = Corpse()
	ns.LootKey.Poll()
	eq(ns.LootKey.IsOn(), true, "our own key is not another addon")
	for i = 1, 4 do
		eq(ns.LootKey.IsOn(), true, "one corpse, or two, can be chance")
		state.units.softinteract.id = "Creature-softinteract" .. (i > 2 and i or "")
		_G.SetOverrideBinding({}, true, "G", "INTERACTTARGET")
		Mock.RunTimers()
	end
	eq(ns.LootKey.IsOn(), false, "caught")
	ns.LootKey.Choose(true)
	eq(ns.LootKey.IsOn(), true, "the player has the last word")
end)

test("loot key: it works in fights when that is on, whatever is on the key", function()
	local state = Mock.DefaultState()
	state.binds = { F = "ACTIONBUTTON5" }
	local ns = LootKeyOn(state)
	ns.LootKey.ChooseWants("lootKeyTwice", false)
	eq(ns.LootKey.InFights(), true)
	state.units.softinteract = Corpse()
	Fight(state, ns)
	eq(Mock.keys.F, "INTERACTTARGET", "in combat too")
	state.combat = false
	Mock.Drive()
	Mock.Fire("PLAYER_REGEN_ENABLED")
	ns.LootKey.ChooseCombat(false)
	Fight(state, ns)
	eq(Mock.keys.F, nil, "off: F stays the player's in combat")
end)

test("loot key: after six corpses a card offers the settings, once", function()
	_G.BagsNastyLootTip = nil
	local state = Mock.DefaultState()
	state.savedDB = { version = 1, welcomed = true, notesSeen = 99 }
	local ns = Mock.Login(state)
	ns.db.lootKeyPin = false
	local realGUID, n = _G.UnitGUID, 0
	_G.UnitGUID = function(unit)
		return state.units[unit] and "Corpse-" .. n or nil
	end
	_G.CanLootUnit = nil
	local function Up()
		return _G.BagsNastyLootTip ~= nil and _G.BagsNastyLootTip.shown == true
	end
	-- Walks up to a corpse (a new one each time, unless same) and loots it.
	local function Loot(same)
		n = same and n or n + 1
		state.units.softinteract = Corpse()
		ns.LootKey.Poll()
		Mock.Fire("LOOT_OPENED")
		Mock.Fire("LOOT_CLOSED")
		state.units.softinteract = nil
		ns.LootKey.Poll()
		Mock.RunTimers()
	end
	Loot()
	Loot(true)
	Loot(true)
	state.units.softinteract = Corpse()
	n = n + 1
	ns.LootKey.Poll()
	state.units.softinteract = nil
	ns.LootKey.Poll()
	eq(ns.db.lootKeyCount, 1, "one corpse opened three times, and one passed without looting")
	ok(not Up())
	Mock.Fire("PLAYER_REGEN_DISABLED")
	state.combat = true
	ns.db.lootKeyCount = 6
	ns.LootKey.Poll()
	Mock.RunTimers()
	ok(not Up(), "never in combat")
	state.combat = false
	ns.db.lootKeyCount = 5
	Mock.Fire("PLAYER_REGEN_ENABLED")
	Loot()
	ok(Up(), "after the sixth")
	eq(_G.BagsNastyLootTip.lines[1].text, "New: tap |cfff2c259F|r to autoloot nearby corpses")
	eq(_G.BagsNastyLootTip.lines[2].text, "Change keybind/look, or turn it off, in settings")
	eq(#_G.BagsNastyLootTip.links, 1)
	_G.BagsNastyLootTip:Hide()
	Loot()
	ok(not Up(), "only once")
	SlashCmdList.BAGSNASTY("loot tip")
	ok(Up(), "/bn loot tip shows it again")
	_G.BagsNastyLootTip.links[1].scripts.OnClick(_G.BagsNastyLootTip.links[1])
	eq(LootTab(ns, "lootkey").scroll.shown, true, "the one button opens the menu")
	ok(not Up(), "and the card closes")
	_G.UnitGUID = realGUID
end)

test("loot popup: after three corpses it goes, and the fireflies get brighter, once", function()
	local realGUID, n = _G.UnitGUID, 0
	local function Three(chosen)
		local state = Mock.DefaultState()
		state.now = 100
		local ns = LootKeyOn(state)
		_G.UnitGUID = function(unit)
			return state.units[unit] and "Corpse-" .. n or nil
		end
		if chosen then
			chosen(ns.db)
		end
		for i = 1, 3 do
			eq(ns.db.lootKeyLook, "key", "corpse " .. i)
			n = n + 1
			state.units.softinteract = Corpse()
			ns.LootKey.Tick(1)
			state.now = state.now + 1
			ns.LootKey.Tick(1)
			Mock.Fire("LOOT_OPENED")
			Mock.Fire("LOOT_CLOSED")
			state.units.softinteract = nil
			ns.LootKey.Tick(1)
		end
		return ns
	end
	local ns = Three()
	eq(ns.db.lootKeyCount, 3)
	eq(ns.db.lootKeyLook, "none")
	eq(ns.db.lootKey_fireflies_Opacity, 90)
	ns.db.lootKeyLook = "key"
	Mock.Fire("LOOT_CLOSED")
	eq(ns.db.lootKeyLook, "key", "only once")
	ns = Three(function(db)
		db.lootKeyLookChosen = true
	end)
	eq(ns.db.lootKeyLook, "key", "the player's own popup stays")
	eq(ns.db.lootKey_fireflies_Opacity, 50)
	ns = Three(function(db)
		db.lootKeyMark = "none"
	end)
	eq(ns.db.lootKeyLook, "key", "without a marker there would be no sign at all")
	ns = Three(function(db)
		db.lootKey_fireflies_Opacity = 30
	end)
	eq(ns.db.lootKeyLook, "none")
	eq(ns.db.lootKey_fireflies_Opacity, 30, "the player's own opacity stays")
	_G.UnitGUID = realGUID
end)

test("loot key: a friend targeted keeps the key the player's in a fight, a fallen player out of one too", function()
	for _, combat in ipairs({ true, false }) do
		local state = Mock.DefaultState()
		local ns = LootKeyOn(state)
		ns.LootKey.ChooseCombat(combat)
		ns.db.lootKeyWait = "on"
		ns.LootKey.Apply()
		state.units.softinteract = Corpse()
		state.units.target = { name = "Tank", player = true }
		Fight(state, ns)
		eq(Mock.keys.F, nil, "a healer's key still heals")
		state.units.target = nil
		Mock.Drive()
		ok(Mock.keys.F ~= nil, "without the friend it is taken")
	end
	local ns = Mock.Login()
	eq(ns.LootKey.Decide({ targetFallen = true, softLoot = true }, true), false)
end)

test("loot key: the Interact Key option goes back at logout", function()
	local state = Mock.DefaultState()
	state.cvars = state.cvars or {}
	state.cvars.SoftTargetInteract = "1"
	LootKeyOn(state)
	eq(state.cvars.SoftTargetInteract, "3")
	Mock.Fire("PLAYER_LOGOUT")
	eq(state.cvars.SoftTargetInteract, "1")
end)

test("loot popup: gone after three corpses, it comes back where there is no nameplate for the marker", function()
	local ns = LootKeyOn(Mock.DefaultState())
	local p = ns.LootPopup.New(_G.UIParent)
	ns.db.lootKeyLook = "none"
	ns.LootPopup.Paint(p, "Gnoll", "Loot", "", nil, 1)
	eq(p.row.shown, true)
	ns.LootPopup.Paint(p, "Gnoll", "Loot", "", 140, 1)
	eq(p.row.shown, false)
	ns.db.lootKeyLookChosen = true
	ns.LootPopup.Paint(p, "Gnoll", "Loot", "", nil, 1)
	eq(p.row.shown, false, "the player wants nothing")
end)

test("loot popup: Questie's icons leave the nameplates, not the target frame", function()
	local state = Mock.DefaultState()
	local plate, target
	local module = { GetIcon = function(guid)
		return "bag " .. guid
	end }
	function module.NameplateCreated()
		plate = module.GetIcon("a")
	end
	function module:UpdateNameplate()
		plate = plate and self.GetIcon("a")
	end
	function module:DrawTargetFrame()
		target = self.GetIcon("b")
	end
	state.questieLoader = { ImportModule = function(_, name)
		return name == "QuestieNameplate" and module or {}
	end }
	module.NameplateCreated()
	eq(plate, "bag a")
	local ns = LootKeyOn(state)
	eq(plate, "bag a", "they stay at first")
	ns.db.lootKeyQuestie = "hide"
	ns.LootKey.Apply()
	eq(plate, nil, "one that was up goes")
	module.NameplateCreated()
	module:DrawTargetFrame()
	eq(plate, nil)
	eq(target, "bag b", "the target frame keeps it")
	ns.db.lootKeyQuestie = "show"
	module.NameplateCreated()
	eq(plate, "bag a", "the player wants them")
	ns.db.lootKeyQuestie = "hide"
	ns.LootKey.Choose(false)
	module.NameplateCreated()
	eq(plate, "bag a", "loot key off")
	ns.Settings.Open("lootkey")
	ns.LootKey.Choose(true)
	ns.db.lootKeyQuestie = "auto"
	state.loadedAddons = { EllesmereUINameplates = true }
	module.NameplateCreated()
	eq(plate, nil, "beside EllesmereUI they would double up")
	ns.db.lootKeyQuestie = "show"
	module.NameplateCreated()
	eq(plate, "bag a", "the player's choice wins")
end)

test("loot key: a key with a spell on it stays the player's in fights and at a living enemy", function()
	for action, mine in pairs({ ACTIONBUTTON4 = true, ["CLICK BarButton7:LeftButton"] = true, ["SPELL Frost Shock"] = true,
		ASSISTTARGET = false }) do
		local state = Mock.DefaultState()
		state.binds = { F = action }
		local ns = Mock.Login(state)
		state.units = { softinteract = Corpse() }
		ns.LootKey.Poll()
		eq(Mock.keys.F, "INTERACTTARGET", action .. ": out of combat it loots")
		state.units.target = { hostile = true, name = "Ogre" }
		ns.LootKey.Poll()
		eq(Mock.keys.F == nil, mine, action .. ": living enemy")
		state.units.target = nil
		ns.LootKey.Poll()
		Fight(state, ns)
		eq(Mock.keys.F == nil, mine, action .. ": in combat")
		eq(ns.LootKey.InFights(), not mine, action)
		eq(ns.LootKey.Waits(), false, action)
		state.combat = false
		Mock.Drive()
		Mock.Fire("PLAYER_REGEN_ENABLED")
		ns.LootKey.ChooseCombat(false)
		ns.LootKey.ChooseWants("lootKeyWait", true)
		Fight(state, ns)
		ok(Mock.keys.F ~= nil, action .. ": the player's choice wins")
		state.units.target = { hostile = true, name = "Ogre" }
		Mock.Drive()
		eq(Mock.keys.F == nil, mine, action .. ": a spell still hits a living enemy beside a corpse")
	end
end)

test("loot key: what to do with the player's own keybind on it", function()
	local ns = Mock.Login(Mock.DefaultState())
	local function Plan(key, binds)
		local how, action, to = ns.LootKey.Spare(key, function(k)
			return binds[k] or ""
		end)
		return how and how .. " " .. action .. " " .. to
	end
	eq(Plan("F", {}), nil, "nothing on it")
	eq(Plan("F", { F = "INTERACTTARGET" }), nil, "loots anyway")
	eq(Plan("F", { F = "ASSISTTARGET" }), "move ASSISTTARGET SHIFT-F", "the default")
	eq(Plan("F", { F = "ASSISTTARGET", ["SHIFT-F"] = "JUMP" }), "offer ASSISTTARGET CTRL-F", "Shift+F is taken: ask")
	eq(Plan("F", { F = "ACTIONBUTTON5" }), "offer ACTIONBUTTON5 SHIFT-F", "the player's own: ask")
	eq(Plan("G", { G = "ASSISTTARGET" }), "offer ASSISTTARGET SHIFT-G", "not where the game has it: ask")
	eq(Plan("F", { F = "JUMP", ["SHIFT-F"] = "A", ["CTRL-F"] = "B", ["ALT-F"] = "C" }), nil, "nowhere to go")
	eq(Plan("SHIFT-F", { ["SHIFT-F"] = "JUMP" }), nil)
	eq(Plan(false, {}), nil, "no loot key")
end)

test("loot key: Assist Target moves off F after the first loot, once; anything else is only offered", function()
	-- Loots one corpse, then lets the card come.
	local function Loot(state, ns)
		state.units.softinteract = Corpse()
		ns.LootKey.Tick(1)
		state.now = state.now + 1
		ns.LootKey.Tick(1)
		Mock.Fire("LOOT_OPENED")
		Mock.Fire("LOOT_CLOSED")
		state.units = {}
		ns.LootKey.Tick(1)
		ns.LootKey.Tick(1)
		Mock.RunTimers()
	end
	local function Start(binds, db)
		local state = Mock.DefaultState()
		_G.BagsNastyFreeCard = nil
		state.now, state.binds = 100, binds
		state.savedDB = db or { version = 1, welcomed = true, notesSeen = 99, lootKeyTipSeen = true }
		local ns = Mock.Login(state)
		ns.LootKey.Tick(1)
		Mock.RunTimers()
		return state, ns
	end
	local function Click(n)
		local link = _G.BagsNastyFreeCard.links[n]
		link.scripts.OnClick(link)
	end
	local state, ns = Start({ F = "ASSISTTARGET" })
	eq(state.binds.F, "ASSISTTARGET", "nothing before a loot")
	Loot(state, ns)
	eq(state.binds.F, nil)
	eq(state.binds["SHIFT-F"], "ASSISTTARGET", "moved")
	eq(state.savedBinds, 1, "saved")
	has(_G.BagsNastyFreeCard.lines[1].text, "Assist Target moved to")
	Click(1)
	eq(state.binds.F, "ASSISTTARGET", "undone")
	eq(state.binds["SHIFT-F"], nil)
	local db = ns.db
	state, ns = Start({ F = "ASSISTTARGET" }, db)
	Loot(state, ns)
	eq(state.binds.F, "ASSISTTARGET", "never a second time")
	eq(_G.BagsNastyFreeCard, nil)

	state, ns = Start({ F = "ACTIONBUTTON5" })
	Loot(state, ns)
	eq(state.binds.F, "ACTIONBUTTON5", "only asked")
	eq(#_G.BagsNastyFreeCard.lines, 2)
	Click(2)
	eq(state.binds.F, "ACTIONBUTTON5", "kept")
	state, ns = Start({ F = "ACTIONBUTTON5" })
	Loot(state, ns)
	Click(1)
	eq(state.binds["SHIFT-F"], "ACTIONBUTTON5", "moved when the player says so")
	eq(state.binds.F, nil)
	state, ns = Start({ F = "ACTIONBUTTON5" })
	Loot(state, ns)
	state.binds["SHIFT-F"] = "JUMP"
	Click(1)
	eq(state.binds["SHIFT-F"], "JUMP", "never over another keybind")
	eq(state.binds.F, "ACTIONBUTTON5")
	state, ns = Start({})
	Loot(state, ns)
	eq(_G.BagsNastyFreeCard, nil, "nothing on F: nothing to say")
end)

test("loot popup: what a new player sees, corpse by corpse", function()
	local realGUID = _G.UnitGUID
	local function Loots(times, change, later)
		local state = Mock.DefaultState()
		_G.BagsNastyLootTip, _G.BagsNastyLookCard = nil, nil
		state.now, state.today = 100, { year = 2026, month = 12, monthDay = 28 }
		state.savedDB = { version = 1, welcomed = true, notesSeen = 99 }
		local ns = Mock.Login(state)
		local n = 0
		_G.UnitGUID = function(unit)
			return state.units[unit] and "Corpse-" .. n or nil
		end
		for i = 1, times do
			if not later or i <= 18 then
				local snow = i >= 17 and i <= 21 and not change
				eq(ns.LootFun.Style(), snow and "snow" or "fireflies", "corpse " .. i)
				eq(ns.db.lootKey_fireflies_Opacity, i <= 3 and 50 or 90, "corpse " .. i)
				eq(ns.db.lootKeyLook, i <= 3 and "key" or "none", "corpse " .. i)
				eq(ns.db.lootKeyTipSeen or false, i > 6, "corpse " .. i)
				eq(ns.db.lootKey_snow_Opacity, 75)
			end
			n = i
			state.units.softinteract = Corpse()
			ns.LootKey.Tick(1)
			state.now = state.now + 1
			ns.LootKey.Tick(1)
			Mock.Fire("LOOT_OPENED")
			Mock.Fire("LOOT_CLOSED")
			state.units.softinteract = nil
			ns.LootKey.Tick(1)
			Mock.RunTimers()
			if i == 7 and change then
				change(ns)
			elseif i == 18 and later then
				later(ns)
			end
		end
		return ns
	end
	Loots(6)
	eq(_G.BagsNastyLootTip.shown, true, "the first card")
	local ns = Loots(25, function(it)
		it.db.lootKeyMarkSize = 120
	end)
	eq(ns.db.lootKeySeason, false, "the player changed something: no holidays, and the page says so")
	ns = Loots(25)
	eq(ns.db.lootKeySeason, true)
	-- Then each holiday brings its own marker.
	eq(ns.LootFun.Style(), "fireflies")
	Mock.state.today = { year = 2026, month = 12, monthDay = 31 }
	eq(ns.LootFun.Style(), "fireworks")
	Mock.state.today = { year = 2027, month = 1, monthDay = 1 }
	eq(ns.LootFun.Style(), "fireflies")
	-- Changes while the snow is up: it stays when it was set up, and goes when another marker is picked.
	ns = Loots(30, nil, function(it)
		it.db.lootKey_snow_Opacity = 40
	end)
	eq(ns.LootFun.Style(), "snow")
	eq(ns.db.lootKeyMark, "snow")
	ns = Loots(30, nil, function(it)
		it.LootFun.Pick("frogs")
		eq(it.LootFun.Style(), "frogs", "at once")
	end)
	eq(ns.LootFun.Style(), "frogs")
	ns = Loots(30, nil, function(it)
		it.LootFun.ChooseSeason(false)
		eq(it.LootFun.Style(), "fireflies", "at once")
	end)
	eq(ns.LootFun.Style(), "fireflies")
	-- The second card.
	local function Card()
		return _G.BagsNastyLookCard ~= nil and _G.BagsNastyLookCard.shown == true
	end
	Loots(49)
	ok(not Card(), "not yet")
	ns = Loots(50)
	ok(Card(), "after fifty")
	eq(_G.BagsNastyLookCard.lines[1].text, "Want a different look? Select from 32 loot markers")
	_G.BagsNastyLookCard.links[1].scripts.OnClick(_G.BagsNastyLookCard.links[1])
	ok(not Card())
	eq(LootTab(ns, "marker").scroll.shown, true, "its one button opens the menu")
	eq(#_G.BagsNastyLookCard.links, 1)
	eq(ns.LootFun.Style(), "fireflies", "nothing changes by itself")
	_G.BagsNastyLookCard = nil
	for _, change in ipairs({ function(it) it.db.lootKey_snow_Opacity = 40 end,
		function(it) it.LootFun.Pick("frogs") end }) do
		Loots(60, nil, change)
		ok(not Card(), "the player changed something")
	end
	_G.UnitGUID = realGUID
end)

test("loot key: a test build can start over as a new player", function()
	local ns = LootKeyOn(Mock.DefaultState())
	ns.db.lootKeyLook, ns.db.lootKeyLookChosen, ns.db.lootKeyCount, ns.db.lootKeyTipSeen = "none", true, 6, true
	ns.db.lootKey_fireflies_Opacity, ns.db.lootKeyQuiet, ns.db.lootKeySeasonPick = 90, true, "winter2026"
	local kept = ns.db.lootKeyKept
	SlashCmdList.BAGSNASTY("loot fresh")
	for key, value in pairs(ns.DEFAULTS) do
		if key:find("^lootKey") then
			eq(ns.db[key], value, key)
		end
	end
	eq(ns.db.lootKeyCount, nil)
	eq(ns.db.lootKeyTipSeen, nil)
	eq(ns.db.lootKeyQuiet, nil)
	eq(ns.db.lootKeyLookChosen, nil)
	eq(ns.db.lootKeyKept, kept, "what the game had is not forgotten")
end)

test("loot popup: every marker draws, stays within its lights, and only shows on a corpse", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local plate = CreateFrame("Frame")
	plate.IsVisible = function()
		return true
	end
	state.plates = { softinteract = plate }
	state.units.softinteract = Corpse()
	ns.LootKey.Tick(0.1)
	_G.BagsNastyLootKey.mark.SetAlpha = function(self, alpha)
		self.seen = alpha
	end
	for _, def in ipairs(ns.LootPopup.MARKS) do
		ns.db.lootKeyMark = def[1]
		ns.LootKey.Apply()
		for _ = 1, 3 do
			state.now = state.now + 0.37
			ns.LootKey.Tick(0.37)
		end
		local mark = _G.BagsNastyLootKey.mark
		eq(mark.style, def[1])
		eq(mark.seen, ({ line = 0.5, pin = 0.5, ring = 0.5, beam = 0.5, sparkles = 1, fireflies = 0.5, none = 1 })[def[1]]
			or ns.DEFAULTS["lootKey_" .. def[1] .. "_Opacity"] / 100, def[1] .. " opacity")
		eq(mark.shown, def[1] ~= "none", def[1] .. " shown")
		eq(mark.count, ({ beam = 6, sparkles = 6, fireflies = 6, butterflies = 6, ghosts = 6, fireworks = 3,
			wisps = 6, moths = 6, frogs = 5, snow = 12, aurora = 2, hearts = 6, bats = 6,
			snail = 1, bubbles = 6, felfire = 4, runes = 3, spirit = 1, shadow = 6, coin = 1, bang = 1, d20 = 1, glitch = 1,
			confetti = 48, spotlight = 1, sparklers = 2, shamrocks = 6, eggs = 5, feathers = 6 })[def[1]] or 0, def[1])
		local fixed = ({ runes = true, coin = true, bang = true, d20 = true, glitch = true, spotlight = true })[def[1]]
		eq(ns.LootPopup.Counts(def[1]), mark.count > 0 and not fixed)
	end
	ns.db.lootKeyMark = "beam"
	state.plates = nil
	for _ = 1, 3 do
		state.now = state.now + 1
		ns.LootKey.Tick(1)
	end
	eq(_G.BagsNastyLootKey.shown, true)
	eq(_G.BagsNastyLootKey.mark.shown, false, "nobody knows where the body is: no marker")
end)

test("loot extras: the seasons, and the player's own pick", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	local Fun = ns.LootFun
	for date, holiday in pairs({ [214] = "love", [317] = "patrick", [704] = "july", [1031] = "hallow", [1225] = "winter",
		[1231] = "newyear" }) do
		local month, day = math.floor(date / 100), date % 100
		eq(Fun.SeasonOn(month, day, 2027), holiday)
		eq(Fun.SeasonOn(month, day - 1, 2027), nil, holiday .. ": not the day before")
		eq(Fun.SeasonOn(month, day + 1, 2027), nil, holiday .. ": not the day after")
	end
	eq(Fun.SeasonOn(1, 1, 2027), nil)
	for year, date in pairs({ [2026] = { 4, 5 }, [2027] = { 3, 28 }, [2028] = { 4, 16 } }) do
		eq(Fun.SeasonOn(date[1], date[2], year), "easter")
		eq(Fun.SeasonOn(date[1], date[2] - 1, year), nil)
		eq(Fun.SeasonOn(date[1], date[2] + 1, year), nil)
	end
	-- 1 November is a Sunday, Monday and Wednesday in these years.
	for year, day in pairs({ [2026] = 26, [2027] = 25, [2028] = 23 }) do
		for other = 1, 30 do
			eq(Fun.SeasonOn(11, other, year), other == day and "thanks" or nil, year .. "-11-" .. other)
		end
	end
	eq(Fun.Style(), "fireflies")
	state.today = { year = 2026, month = 12, monthDay = 25 }
	eq(Fun.Style(), "fireflies", "new to the key")
	ns.db.lootKeySettled = true
	eq(Fun.Style(), "snow")
	eq(ns.db.lootKeyMark, "fireflies", "the player's marker is kept")
	Fun.Pick("frogs")
	eq(Fun.Style(), "frogs", "a pick wins")
	state.today = { year = 2027, month = 2, monthDay = 14 }
	eq(Fun.Style(), "hearts", "until the next event")
	Fun.ChooseSeason(false)
	eq(Fun.Style(), "frogs")
	Fun.ChooseSeason(true)
	Fun.Pick("none")
	state.today = { year = 2027, month = 10, monthDay = 31 }
	eq(Fun.Style(), "none", "no marker means no marker")
end)

test("loot extras: a holiday's marker shows for five corpses, then the player's own is back", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local Fun, realGUID, n = ns.LootFun, _G.UnitGUID, 0
	_G.UnitGUID = function(unit)
		return state.units[unit] and "Corpse-" .. n or nil
	end
	local function Loot(times)
		for _ = 1, times do
			n = n + 1
			state.units.softinteract = Corpse()
			ns.LootKey.Tick(1)
			state.now = state.now + 1
			ns.LootKey.Tick(1)
			for _ = 1, 2 do -- opened twice, counted once
				Mock.Fire("LOOT_OPENED")
				Mock.Fire("LOOT_CLOSED")
			end
			state.units.softinteract = nil
			ns.LootKey.Tick(1)
		end
	end
	ns.db.lootKeySettled, ns.db.lootKeyMark = true, "frogs"
	state.today = { year = 2026, month = 12, monthDay = 30 }
	Loot(12)
	state.today = { year = 2026, month = 12, monthDay = 31 }
	eq(Fun.Style(), "fireworks", "corpses of the day before don't count")
	Loot(4)
	eq(Fun.Style(), "fireworks", "the fifth corpse still has it")
	Loot(1)
	eq(Fun.Style(), "frogs", "the player's own marker is back")
	eq(ns.db.lootKeyMark, "frogs")
	Loot(3)
	eq(Fun.Style(), "frogs", "and stays")
	Fun.ChooseSeason(true)
	eq(Fun.Style(), "fireworks", "turned on again: five more")
	Loot(5)
	eq(Fun.Style(), "frogs")
	state.today = { year = 2027, month = 2, monthDay = 14 }
	eq(Fun.Style(), "hearts", "the next holiday has its own five")
	state.today = { year = 2027, month = 12, monthDay = 31 }
	eq(Fun.Style(), "fireworks", "and so does next year's")
	_G.UnitGUID = realGUID
end)

test("loot extras: quest mark, crown, kill streak", function()
	local state = Mock.DefaultState()
	state.questieData = {
		quests = { [7] = { name = "Ogre Teeth", objectives = { nil, nil, { { 500 } } } } },
		items = { [500] = { name = "Ogre Tooth", npcDrops = { 42 } } },
	}
	local ns = LootKeyOn(state)
	local realGUID = _G.UnitGUID
	_G.UnitGUID = function(unit)
		return unit == "player" and "Player-1" or unit == "a" and "Creature-0-1-2-3-42-0001" or "Creature-0-1-2-3-43-0002"
	end
	state.units.a, state.units.b = Corpse(), Corpse()
	local objective = { itemName = "Ogre Tooth", finished = false }
	ns.snapshot = { questLog = { quests = { { questID = 7, objectives = { objective } } } } }
	eq(ns.LootFun.Extras("a").quest, false, "off by default")
	ns.db.lootKeyQuest = true
	eq(ns.LootFun.Extras("a").quest, true)
	eq(ns.LootFun.Extras("b").quest, false, "drops nothing we need")
	objective.finished = true
	ns.snapshot = { questLog = ns.snapshot.questLog }
	eq(ns.LootFun.Extras("a").quest, false, "all collected")

	eq(ns.LootFun.Extras("a").crown, false)
	state.units.a.rank = "elite"
	eq(ns.LootFun.Extras("a").crown, true)
	state.instance = "party"
	eq(ns.LootFun.Extras("a").crown, false, "everything is elite in a dungeon")
	state.units.a.rank = "rareelite"
	eq(ns.LootFun.Extras("a").crown, true)

	for _ = 1, 10 do
		Mock.Fire("PARTY_KILL", "Player-1", "x")
	end
	eq(ns.LootFun.Heat(), 0, "off by default")
	ns.db.lootKeyStreak = true
	eq(ns.LootFun.Heat(), 2)
	for _ = 1, 10 do
		Mock.Fire("PARTY_KILL", "Player-2", "x")
	end
	eq(ns.LootFun.Heat(), 2, "somebody else's kills")
	Mock.Fire("PLAYER_DEAD")
	eq(ns.LootFun.Heat(), 0)
	_G.UnitGUID = realGUID
end)

test("loot extras: rarity colors and sounds", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local Popup, bursts = ns.LootPopup, {}
	Popup.StartBurst = function(_, _, quality, quiet)
		bursts[#bursts + 1] = quality .. (quiet and "q" or "")
	end
	local realGUID = _G.UnitGUID
	local guid = "Creature-0-1-2-3-42-0001"
	_G.UnitGUID = function(unit)
		return unit == "player" and "Player-1" or guid
	end
	state.items[901] = { name = "Green Hat", quality = 2 }
	state.items[902] = { name = "Purple Hat", quality = 4 }
	-- Walks up to a corpse, opens it, takes the slots in `takes` and closes it.
	local function Loot(items, takes)
		state.now = state.now + 5
		ns.db.lootKeyPin = false
		state.units.softinteract = Corpse()
		ns.LootKey.Tick(0.1)
		state.loot = items
		Mock.Fire("LOOT_READY", true)
		Mock.Fire("LOOT_OPENED", true, false)
		for _, slot in ipairs(takes) do
			Mock.Fire("LOOT_SLOT_CLEARED", slot)
		end
		Mock.Fire("LOOT_CLOSED")
	end
	Loot({ { itemID = 902 } }, { 1 })
	eq(#bursts, 0, "off by default")
	eq(#Mock.sounds, 0, "silent by default")
	ns.db.lootKeyRarity, ns.db.lootKeySound = true, "coin"
	guid = "Creature-0-1-2-3-42-0002"
	Loot({ { itemID = 901 }, { itemID = 902 } }, { 1 })
	eq(table.concat(bursts, ","), "4", "once, for the best item")
	eq(table.concat(Mock.sounds, ","), "coin,coin-big")
	eq(ns.LootFun.Extras("softinteract").color, ns.LootFun.QUALITY[4], "it is still there")
	Loot({ { itemID = 902 } }, { 1 })
	eq(ns.LootFun.Extras("softinteract").color, nil, "taken")
	bursts = {}
	Loot({ { itemID = 901 } }, { 1 })
	eq(#bursts, 0, "nothing for green")
	state.instance = "raid"
	Loot({ { itemID = 902 } }, { 1 })
	eq(table.concat(bursts, ","), "4q", "quiet in a raid")
	-- A clam opened far from any corpse.
	state.units.softinteract = nil
	ns.LootKey.Tick(0.1)
	state.now = state.now + 10
	state.loot = { { itemID = 902 } }
	bursts = {}
	Mock.Fire("LOOT_OPENED", true, true)
	eq(#bursts, 0, "not a corpse")
	_G.UnitGUID = realGUID
end)

test("loot popup: the game's loot bag icon hides under the popup and comes back", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	local function See(self, a)
		self.alpha = a
	end
	local icon = { alpha = 1, SetAlpha = See, Icon = { alpha = 1, SetAlpha = See, GetAtlas = function(self)
		return self.atlas
	end } }
	local plate = _G.CreateFrame("Frame")
	plate.UnitFrame = { SoftTargetFrame = icon }
	plate.IsVisible = function()
		return true
	end
	local function Ticks()
		for _ = 1, 4 do
			state.now = state.now + 0.3
			ns.LootKey.Tick(0.3)
		end
	end
	state.now = 10
	state.plates = { softinteract = plate }
	state.units.softinteract = Corpse()
	Ticks()
	eq(icon.alpha, 0)
	state.units.softinteract = nil
	Ticks()
	eq(icon.alpha, 1, "the nameplate may be a mailbox next")
	state.units.softinteract = Corpse()
	Ticks()
	eq(icon.alpha, 0)
	ns.db.lootKeyNoIcon = false
	ns.LootKey.Apply()
	eq(icon.alpha, 1, "the player wants to keep it")
	ns.db.lootKeyNoIcon = true
	ns.LootKey.Apply()
	eq(icon.alpha, 0)
	ns.LootKey.Choose(false)
	eq(icon.alpha, 1, "loot key off")
	ns.LootKey.Choose(true)
	ns.LootKey.ChooseCombat(false)
	ns.db.lootKeyWait = "on" -- kept ready there, so the corpse has its nameplate
	state.units.softinteract = nil
	Ticks()
	Fight(state, ns)
	eq(icon.alpha, 1)
	state.units.softinteract = Corpse()
	Ticks()
	eq(icon.alpha, 0, "in a fight too, where the popup is not up")
	state.units.softinteract.loot = false
	Ticks()
	eq(icon.alpha, 0, "the game leaves its bag on a looted corpse")
	eq(icon.Icon.alpha, 0)
	icon:SetAlpha(1) -- a nameplate addon takes the frame over
	eq(icon.Icon.alpha, 0, "the picture itself stays hidden")
	ns.LootKey.Tick(0)
	eq(icon.alpha, 0)
	icon.Icon.atlas = "cursor_skin_32"
	Ticks()
	eq(icon.Icon.alpha, 1, "the skinning knife stays")
	icon.Icon.atlas = nil
	state.units.softinteract = { name = "Mailbox" }
	Ticks()
	eq(icon.alpha, 1)
end)

test("settings: inside a built-in addon's pages the rest of the menu steps back", function()
	local ns = Mock.Login(Mock.DefaultState())
	local win = ns.Settings.Window()
	local function Head(name)
		for _, it in ipairs(win.navItems) do
			if it.group and it.group.group == name then
				return it.heading
			end
		end
	end
	ns.Settings.Open("sell")
	eq(win:InGuest(), false, "a BagsNasty page")
	eq(Head("PackYerBags").alpha, 1)
	eq(Head("FullSend").alpha, 1, "nothing steps back on BagsNasty's own pages")
	eq(win:Outside(win:PageDef("display")), false)
	local K = LibStub("ForeverKit-1")
	win:Open(K.GuestKey("PackYerBags", "swap"))
	eq(win:InGuest(), true, "a PackYerBags page")
	eq(Head("PackYerBags").alpha, 1, "its own heading leads")
	ok(Head("FullSend").alpha < 0.5 and Head("LootScooper").alpha < 0.5, "the other addons' headings are faint")
	eq(win:Outside(win:PageDef("display")), true, "BagsNasty's own pages are outside")
	eq(win:Outside(win:PageDef(K.GuestKey("PackYerBags", "offer"))), false, "PackYerBags' other pages are not")
	ns.Settings.Open("display")
	eq(Head("FullSend").alpha, 1, "back to normal")
end)

test("settings: LootScooper turns off with a power button in the menu, Loot rolls on its page", function()
	local ns = LootKeyOn(Mock.DefaultState())
	ns.Settings.Open("lootkey")
	local win = LootTab(ns, "lootkey").window
	local function Item(key)
		for _, it in ipairs(win.navItems) do
			if it.def and it.def.key == key or it.group and it.group.group == key then
				return it
			end
		end
	end
	local loot, rolls = Item("LootScooper"), Item("rolls")
	loot.power.scripts.OnClick(loot.power)
	eq(ns.LootKey.IsOn(), false)
	eq(win:IsOff(LootTab(ns, "lootkey").def), true, "its page is greyed out")
	loot.power.scripts.OnClick(loot.power)
	eq(ns.LootKey.IsOn(), true)
	eq(rolls.power, nil, "no power button on Loot rolls")
	ns.Settings.Open("rolls")
	local function Box(text)
		for _, it in ipairs(ns.Settings.pages.rolls.items) do
			if it.frame and rawget(it.frame, "label") and it.frame.label.text == text then
				return it
			end
		end
	end
	local switch = Box("Show the loot roll popup").control
	eq(switch.get(), true, "on by default")
	switch.scripts.OnClick(switch)
	eq(ns.db.rolls, false)
	switch.scripts.OnClick(switch)
	eq(ns.db.rolls, true)
	eq(Item("display").power, nil)
	-- The popup's look is the first row of the popup's page, and Nothing leaves no empty Plaque section.
	ns.Settings.Open("popup")
	local plaque
	for _, section in ipairs(LootTab(ns, "popup").sections) do
		plaque = section.label == "Plaque" and section or plaque
	end
	local function Look(page)
		for _, it in ipairs(LootTab(ns, page).items) do
			if it.frame and rawget(it.frame, "label") and it.frame.label.text == "Popup" then
				return it
			end
		end
	end
	ok(Look("popup"), "the look, on the popup's page")
	eq(Look("lootkey"), nil, "not on the key's")
	eq(plaque.shown(), true)
	eq(plaque.item.place(100, 400), 134)
	ns.db.lootKeyLook = "none"
	eq(plaque.shown(), false)
	eq(plaque.item.place(100, 400), 100)
	ns.Settings.Refresh()
end)

test("loot key: rests while the LootScooper addon is installed", function()
	local state = Mock.DefaultState()
	state.units = { softinteract = Corpse() }
	state.loadedAddons = { LootScooper = true }
	state.savedDB = { version = 1, lootKey = true, lootKeyChosen = true, lootKeyKill = true }
	local ns = Mock.Login(state)
	ns.LootKey.Poll()
	eq(ns.LootKey.IsOn(), false)
	eq(ns.LootKill.NeedsPlates(), false)
	Fight(state, ns)
	eq(next(Mock.keys), nil, "no key")
	eq(state.cvars.SoftTargetInteract, "1", "Interact Key option untouched")
	local Kit = LibStub("ForeverKit-1")
	eq(Kit.SuiteEntry("LootScooper"), nil, "not in the menu: the addon lists itself")
	-- As that addon does.
	local shown
	Kit.RegisterSuite({ key = "LootScooper", title = "LootScooper", open = function() end, host = "BagsNasty",
		pages = { { group = "LootScooper" }, { key = "lootkey", label = "Loot key", build = function() end } },
		movable = { IsUnlocked = function()
			return shown
		end, SetUnlocked = function(on)
			shown = on
		end } })
	ns.Settings.Open("lootkey")
	ok(LootTab(ns, "lootkey"), "its pages are in our menu")
	eq(ns.Settings.pages.lootkey, nil)
	state.combat = false
	ns.Settings.SetUnlocked(true)
	eq(shown, true, "our Unlock shows its popup")
	eq(ns.LootKey.IsUnlocked(), false, "not ours")
	eq(ns.db.lootKey, true, "the setting stays")
end)

test("loot marker: team colors", function()
	local state = Mock.DefaultState()
	local ns = LootKeyOn(state)
	ns.LootFun.Pick("beam")
	ns.Settings.Open("marker")
	local page, row = LootTab(ns, "marker"), nil
	for _, it in ipairs(page.items) do
		if it.frame and rawget(it.frame, "label") and it.frame.label.text == "Team colors" then
			row = it
		end
	end
	eq(row ~= nil, true)
	row.set("greengold")
	eq(#ns.LootPopup.Colors("beam"), 2)
	eq(ns.LootPopup.Colors("beam")[1][2], 0.55)
	eq(row.list()[2][1], "greengold", "no custom entry")
	ns.db.lootKey_beam_Color1 = { 0.5, 0.5, 0.5 }
	eq(row.list()[2][1], "custom")
	row.set("own")
	eq(ns.db.lootKey_beam_Color1[2], ns.DEFAULTS.lootKey_beam_Color1[2])
end)

test("loot marker: the die shows 20 only for epic loot", function()
	local ns = LootKeyOn(Mock.DefaultState())
	local mark = ns.LootPopup.NewMark(_G.UIParent)
	ns.LootPopup.SetMark(mark, "d20", 1, 6, 100)
	for t = 0, 300, 0.5 do
		ns.LootPopup.DrawMark(mark, t)
		local number = tonumber(mark.number.text)
		eq(number >= 1 and number <= 19, true, "rolled " .. number)
	end
	ns.LootPopup.SetMark(mark, "d20", 1, 6, 100, { epic = true })
	ns.LootPopup.DrawMark(mark, 3)
	eq(tonumber(mark.number.text), 20)
	ns.LootPopup.SetMark(mark, "beam", 1, 6, 100)
	eq(mark.number.shown, false)
end)

test("loot extras: the sparkle over what just died", function()
	local state = Mock.DefaultState()
	state.now = 100
	local ns = LootKeyOn(state)
	local made, NewMark = {}, ns.LootPopup.NewMark
	ns.LootPopup.NewMark = function(parent)
		made[#made + 1] = NewMark(parent)
		return made[#made]
	end
	local plate = _G.CreateFrame("Frame")
	plate.IsVisible = function()
		return true
	end
	plate.GetCenter = function()
		return 400, 300
	end
	plate.GetEffectiveScale = function()
		return 1
	end
	_G.UIParent.GetEffectiveScale = plate.GetEffectiveScale
	state.cvars.SoftTargetNameplateInteract = "1"
	local function Enemy(unit, fields)
		state.units[unit] = { hostile = true }
		for k, v in pairs(fields or {}) do
			state.units[unit][k] = v
		end
		state.plates = state.plates or {}
		state.plates[unit] = plate
		Mock.Fire("NAME_PLATE_UNIT_ADDED", unit)
	end
	local function Kill(unit)
		state.units[unit].dead = true
		Mock.Fire("UNIT_DIED", "Creature-" .. unit)
	end
	Enemy("nameplate1")
	Kill("nameplate1")
	eq(#made, 0, "off by default")
	ns.db.lootKeyKill = true
	Enemy("nameplate2")
	Kill("nameplate2")
	eq(#made, 1)
	eq(made[1].live, true)
	eq(made[1].style, "kill")
	Mock.Fire("PARTY_KILL", "Player-1", "Creature-nameplate2")
	eq(#made, 1, "once for each corpse")
	-- Somebody else's kill, and a corpse that was dead when its nameplate came.
	Enemy("nameplate3", { tapped = true })
	Kill("nameplate3")
	Enemy("nameplate4", { dead = true })
	Mock.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate4")
	eq(#made, 1)
	-- The nameplate goes before the game says that it died.
	Enemy("nameplate5")
	state.units.nameplate5.dead = true
	Mock.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate5")
	eq(#made, 2)
	-- The loot marker takes over at once.
	ns.LootKill.End("Creature-nameplate2")
	state.now = 100.3
	Mock.Fire("NAME_PLATE_UNIT_REMOVED", "nameplate2")
	Enemy("nameplate6")
	Kill("nameplate6")
	eq(made[1].guid, "Creature-nameplate2")
	eq(#made, 3, "a third while two are out")
	-- Hidden IDs: nothing, and no error.
	Mock.Fire("UNIT_DIED", Mock.SECRET)
	Mock.Fire("PARTY_KILL", Mock.SECRET, Mock.SECRET)
	eq(#made, 3)
end)

test("loot extras: the kill sparkle when the game is slow or hides things, and never twice", function()
	local state = Mock.DefaultState()
	state.now = 100
	local frames = {}
	local ns = LootKeyOn(state)
	local Create = _G.CreateFrame
	_G.CreateFrame = function(...)
		local f = Create(...)
		frames[#frames + 1] = f
		return f
	end
	local made, NewMark = {}, ns.LootPopup.NewMark
	ns.LootPopup.NewMark = function(parent)
		made[#made + 1] = NewMark(parent)
		return made[#made]
	end
	ns.LootKill.Setup() -- again, to get hold of its frames
	_G.CreateFrame = Create
	local driver, watch = frames[1], frames[2]
	local function Go(seconds)
		for _ = 1, math.ceil(seconds / 0.1) do
			state.now = state.now + 0.1
			watch.scripts.OnUpdate(watch, 0.1)
			driver.scripts.OnUpdate(driver, 0.1)
		end
	end
	ns.db.lootKeyKill = true
	ns.db.lootKeyCombat = "off"
	Mock.Fire("PLAYER_REGEN_DISABLED")
	state.combat = true
	eq(state.cvars.SoftTargetNameplateInteract, "1", "corpses need nameplates in the fight")
	local plate = Create("Frame")
	plate.IsVisible = function()
		return true
	end
	plate.GetCenter = function()
		return Mock.SECRET, Mock.SECRET
	end
	state.plates = { nameplate1 = plate }
	state.units.nameplate1 = { hostile = true }
	Mock.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
	-- The event comes while the unit still counts as alive.
	Mock.Fire("UNIT_DIED", "Creature-nameplate1")
	eq(#made, 0)
	state.units.nameplate1.dead = true
	Go(0.1)
	eq(#made, 1, "seen a moment later")
	eq(made[1].live, true)
	eq(made[1].spot, false, "the game hides where the nameplate is")
	-- The nameplate goes: gone soon.
	state.plates = {}
	Go(2)
	eq(made[1].live, false)
	-- The next enemy is fought beside it, loot and all: it stays dark, the game's own sparkles are there.
	state.plates = { softinteract = plate }
	state.units.softinteract = Corpse()
	state.units.softinteract.hostile = true
	Go(2)
	eq(made[1].live, false, "once per death")
end)

test("loot extras: the burst draws and goes", function()
	local state = Mock.DefaultState()
	state.now = 50
	local ns = LootKeyOn(state)
	local b = ns.LootPopup.NewBurst()
	ns.LootPopup.StartBurst(b, { 1, 0, 1 }, 5)
	eq(b.shown, true)
	state.now = 50.6
	b.scripts.OnUpdate(b)
	eq(b.shown, true)
	state.now = 52
	b.scripts.OnUpdate(b)
	eq(b.shown, false)
end)

test("loot popup: looks without words show a dot or nothing, and the marker stays", function()
	local ns = LootKeyOn(Mock.DefaultState())
	local p = ns.LootPopup.New(_G.UIParent)
	for _, look in ipairs({ "dot", "none", "key" }) do
		ns.db.lootKeyLook = look
		ns.LootPopup.Paint(p, "Gnoll", "Loot", "", 140, 1)
		eq(p.dot.shown, look == "dot", look)
		eq(p.row.shown, look == "key", look)
		eq(p.name.shown, false, look)
		eq(p.mark.style, "fireflies", look)
	end
end)

test("loot popup: Just the key has the same key and word as Name and key", function()
	local ns = LootKeyOn(Mock.DefaultState())
	local p = ns.LootPopup.New(_G.UIParent)
	local function Fonts(look)
		local seen = {}
		for _, part in ipairs({ "key", "word" }) do
			p[part].SetFont = function(_, file, size)
				seen[#seen + 1] = file .. size
			end
		end
		ns.db.lootKeyLook = look
		ns.LootPopup.Paint(p, "Ogre", "Loot", "", nil, 1)
		return table.concat(seen, " ")
	end
	eq(Fonts("key"), Fonts("name"))
end)

test("loot popup: its settings page, the tiles and Reset page", function()
	local state = Mock.DefaultState()
	state.savedDB = { version = 1, lootKey_beam_Color1 = { "red" } }
	local ns = LootKeyOn(state)
	eq(ns.db.lootKey_beam_Color1[2], 0.80, "a damaged color goes back")
	ns.Settings.Open("marker")
	local page = LootTab(ns, "marker")
	local tiles
	for _, it in ipairs(page.items) do
		tiles = tiles or it.tiles
	end
	eq(#tiles, #ns.LootPopup.MARKS)
	eq(ns.LootPopup.MARKS[#tiles][1], "none", "none is last")
	local function Click(mark)
		for i, def in ipairs(ns.LootPopup.MARKS) do
			if def[1] == mark then
				tiles[i].scripts.OnClick(tiles[i])
			end
		end
	end
	Click("pin")
	eq(ns.db.lootKeyMark, "pin")
	ns.db.lootKeyCapColor = { 0, 1, 0 }
	ns.db.lootKeyPin = false
	ns.LootKey.Apply()
	Click("ring")
	eq(ns.db.lootKeyMark, "pin", "greyed out without the pin")
	ns.db.lootKeyPin = true
	-- Each marker keeps its own colors, and a row shows only while the picked marker uses it.
	local rows = {}
	for _, it in ipairs(page.items) do
		if it.control and rawget(it.control, "counts") then
			rows.colors = rows.colors or it
		end
	end
	for i, def in ipairs(ns.LootPopup.MARKS) do
		if def[1] == "fireworks" or def[1] == "none" then
			tiles[i].scripts.OnClick(tiles[i])
			eq(rows.colors.frame.shown, def[1] == "fireworks", def[1])
		end
		if def[1] == "fireworks" then
			eq(#ns.LootPopup.Colors("fireworks"), 3)
			local counts = rows.colors.control.counts
			counts[0].scripts.OnClick(counts[0])
			eq(ns.LootPopup.Colors("fireworks")[1][1], 1)
			eq(ns.LootPopup.Colors("fireworks")[1][3], 1, "without color it is white")
			eq(#ns.LootPopup.Colors("line"), 1, "the others keep theirs")
		end
	end
	page:ResetToDefaults()
	eq(ns.db.lootKeyMark, "fireflies")
	eq(ns.db.lootKey_fireworks_Colors, 3, "Reset page also reaches the markers not picked")
	eq(ns.db.lootKeyPin, true)
	eq(ns.db.lootKeyCapColor[1], 0, "the popup's, on its own page")
	ns.Settings.Open("popup")
	LootTab(ns, "popup"):ResetToDefaults()
	eq(ns.db.lootKeyCapColor[1], 1)
	eq(ns.DEFAULTS.lootKeyCapColor[2], 0.80, "the defaults stay as they were")
end)

test("loot key: the old default font moves to the new one, a chosen one stays", function()
	local state = Mock.DefaultState()
	state.savedDB = { lootKeyFont = "alegreya", lootKeyFontSize = 20 }
	local ns = Mock.Login(state)
	eq(ns.db.lootKeyFont, "game")
	eq(ns.db.lootKeyFontSize, 12)
	state = Mock.DefaultState()
	state.savedDB = { lootKeyFont = "skurri", lootKeyFontSize = 20 }
	ns = Mock.Login(state)
	eq(ns.db.lootKeyFont, "skurri")
	eq(ns.db.lootKeyFontSize, 20)
end)

test("loot key: settings left on by a crash go back at login", function()
	local state = Mock.DefaultState()
	state.cvars = { autoInteract = "1", autoLootDefault = "0", SoftTargetInteract = "3" }
	state.savedDB = { version = 1, lootKeyKept = { autoInteract = "0" }, lootKeyBind = false }
	local ns = Mock.Login(state)
	eq(state.cvars.autoInteract, "0")
	eq(ns.db.lootKeyBind, false, "a key turned off stays off")
	SlashCmdList.BAGSNASTY("loot")
	ok(LootTab(ns, "lootkey"), "page")
	eq(#Mock.KeyboardTraps(), 0, "no frame swallows keys")
end)

test("/bn opens the settings and prints nothing; /bn summary prints", function()
	local ns = Mock.Login()
	local opened = 0
	ns.Options.Open = function()
		opened = opened + 1
	end
	local lines = #Mock.chat
	SlashCmdList.BAGSNASTY("")
	eq(opened, 1, "settings")
	eq(#Mock.chat, lines, "chat stays quiet")
	SlashCmdList.BAGSNASTY("summary")
	ok(#Mock.chat > lines, "summary in chat")
end)

print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then
	os.exit(1)
end

