-- Bags Nasty test suite. Run from the repository root:  lua5.1 tests/run.lua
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
	eq(UISpecialFrames[1], "BagsNastyTextWindow", "Escape closes it")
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

print(("%d passed, %d failed"):format(passed, failed))
if failed > 0 then
	os.exit(1)
end
