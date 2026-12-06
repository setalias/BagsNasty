-- Diagnostics: what the client and the optional addons actually answered, so a problem can be
-- reported with one paste instead of a round of manual Lua commands. /bn diag
-- Every probe runs under pcall and only reads.

local _, ns = ...

local Diagnostics = {}
ns.Diagnostics = Diagnostics

-- Game functions BagsNasty uses. Present means the function exists in this
-- client; it does not prove the function behaves as expected.
Diagnostics.APIS = {
	"C_Container.GetContainerNumSlots",
	"C_Container.GetContainerNumFreeSlots",
	"C_Container.GetContainerItemInfo",
	"C_Container.GetContainerItemQuestInfo",
	"C_Item.GetItemInfo",
	"C_Item.GetItemInfoInstant",
	"C_Item.RequestLoadItemDataByID",
	"C_Item.IsItemDataCachedByID",
	"C_QuestLog.GetNumQuestLogEntries",
	"C_QuestLog.GetInfo",
	"C_QuestLog.GetQuestObjectives",
	"C_QuestLog.IsComplete",
	"C_QuestLog.IsQuestFlaggedCompleted",
	"C_QuestLog.IsRepeatableQuest",
	"C_QuestLog.GetAllCompletedQuestIDs",
	"C_SkillInfo.GetSkillLineInfoByID",
	"C_Bank.FetchPurchasedBankTabIDs",
	"C_SpecializationInfo.GetActiveSpecGroup",
	"C_Map.GetAreaInfo",
	"C_TooltipInfo.GetItemByID",
	"C_Reputation.GetFactionDataByID",
	"C_QuestLog.GetLogIndexForQuestID",
	"C_QuestLog.IsRepeatableQuest",
	"C_QuestLog.GetTitleForQuestID",
	"C_AddOns.IsAddOnLoaded",
	"C_AddOns.GetAddOnMetadata",
	"C_Timer.After",
	"C_Container.GetContainerItemEquipmentSetInfo",
	"C_TransmogCollection.GetItemInfo",
	"C_TransmogCollection.PlayerHasTransmogByItemInfo",
	"C_TransmogCollection.PlayerCanCollectSource",
	"IsInInstance",
}

-- True when a dotted name ("C_Item.GetItemInfo") is a function in this client.
local function HasFunction(path)
	local t = _G
	for part in path:gmatch("[^%.]+") do
		if type(t) ~= "table" then
			return false
		end
		t = t[part]
	end
	return type(t) == "function"
end

-- One line per game function BagsNasty uses, marking the ones this client lacks.
function Diagnostics.ApiLines()
	local lines, missing = {}, 0
	for _, path in ipairs(Diagnostics.APIS) do
		local ok = HasFunction(path)
		if not ok then
			missing = missing + 1
		end
		lines[#lines + 1] = ("  %s %s"):format(ok and "OK     " or "MISSING", path)
	end
	return lines, missing
end

-- Optional addons and the parts of them BagsNasty would use.
function Diagnostics.IntegrationLines()
	local Compat = ns.Compat
	local lines = {}

	local questie = "not loaded"
	if type(LibQuestieDB) == "table" then
		local contract = ns.Number(LibQuestieDB.contractVersion)
		local ok, message = false, nil
		if type(LibQuestieDB.RequireContract) == "function" then
			local pok, a, b = pcall(LibQuestieDB.RequireContract, 4)
			ok, message = pok and a == true, pok and b or a
		end
		questie = ("loaded, contract %s, mode %s, needed contract 4: %s"):format(
			contract and tostring(contract) or "?",
			tostring(ns.Known(LibQuestieDB.readMode) or ns.Known(LibQuestieDB.mode) or "?"),
			ok and "yes" or ("no" .. (message and (" (" .. tostring(message) .. ")") or ""))
		)
	elseif Compat.IsAddOnLoaded("QuestieDB") then
		questie = "addon loaded, but LibQuestieDB is missing"
	end
	lines[#lines + 1] = "  QuestieDB: " .. questie

	local auctionator = "not loaded"
	if type(Auctionator) == "table" then
		local api = type(Auctionator.API) == "table" and Auctionator.API.v1
		if type(api) == "table" then
			auctionator = ("loaded, API v1: price by link %s, age by link %s"):format(
				type(api.GetAuctionPriceByItemLink) == "function" and "yes" or "no",
				type(api.GetAuctionAgeByItemLink) == "function" and "yes" or "no"
			)
		else
			auctionator = "loaded, no API v1"
		end
	end
	lines[#lines + 1] = "  Auctionator: " .. auctionator

	local pawn = "not loaded"
	if Compat.IsAddOnLoaded("Pawn") then
		pawn = ("loaded, PawnGetItemValue %s"):format(type(PawnGetItemValue) == "function" and "yes" or "no")
	end
	lines[#lines + 1] = "  Pawn: " .. pawn

	local baganator = "not loaded"
	if type(Baganator) == "table" then
		local api = type(Baganator.API) == "table" and Baganator.API or {}
		baganator = ("loaded, corner widgets %s"):format(
			type(api.RegisterCornerWidget) == "function" and "yes" or "no"
		)
	end
	lines[#lines + 1] = "  Baganator: " .. baganator
	local hooks = ns.Overlay and ns.Overlay.hooks
	if hooks then
		lines[#lines + 1] = ("  Bag slot icons: game bags %s, EllesmereUI Bags %s, Baganator %s"):format(
			hooks.blizzard and "yes" or "no", hooks.ellesmere and "yes" or "no", hooks.baganator and "yes" or "no")
	end

	return lines
end

-- The full /bn diag text: client, APIs, optional addons, which paths Compat took, scan
-- results, spec slots and the last error.
function Diagnostics.Report(snapshot)
	snapshot = snapshot or {}
	local lines = ns.Export.Header(snapshot, "diagnostics")
	local client = snapshot.client or {}
	lines[#lines + 1] = ("Project id %s, Forever detected: %s"):format(
		tostring(client.projectID or "?"),
		client.isForever and "yes" or "no"
	)
	lines[#lines + 1] = ""

	local apiLines, missing = Diagnostics.ApiLines()
	lines[#lines + 1] = ("Client functions (%d missing):"):format(missing)
	for _, line in ipairs(apiLines) do
		lines[#lines + 1] = line
	end
	lines[#lines + 1] = ""

	lines[#lines + 1] = "Paths used by the last scan:"
	local names = {}
	for name in pairs(ns.Compat.paths) do
		names[#names + 1] = name
	end
	table.sort(names)
	for _, name in ipairs(names) do
		lines[#lines + 1] = ("  %s: %s"):format(name, ns.Compat.paths[name])
	end
	lines[#lines + 1] = ""

	lines[#lines + 1] = "Scan results:"
	lines[#lines + 1] = ("  generation %s, %d stacks, %d distinct items, %d stacks waiting for item data"):format(
		tostring(snapshot.generation or "none"),
		#(snapshot.stacks or {}),
		#(snapshot.groups or {}),
		snapshot.pendingItems or 0
	)
	for _, bag in ipairs(snapshot.bags or {}) do
		lines[#lines + 1] = ("  bag %d: %d slots, %s free, family %s"):format(
			bag.bag,
			bag.size,
			tostring(bag.free or "?"),
			tostring(bag.family or "?")
		)
	end
	if snapshot.keyring then
		lines[#lines + 1] = ("  keyring (bag %d): %d slots"):format(snapshot.keyring.bag, snapshot.keyring.size)
	else
		lines[#lines + 1] = "  keyring: none found"
	end
	local bank = snapshot.bank or {}
	lines[#lines + 1] = ("  bank: %s, %d stacks"):format(bank.status or "?", #(bank.stacks or {}))
	local bankBags = {}
	for _, b in ipairs(bank.bags or {}) do
		bankBags[#bankBags + 1] = ("%d (%d slots)"):format(b.bag, b.size)
	end
	lines[#lines + 1] = "  bank bags read: " .. (#bankBags > 0 and table.concat(bankBags, ", ") or "none")
	local ids = ns.Compat.BankBags()
	local idText = {}
	for _, id in ipairs(ids) do
		idText[#idText + 1] = tostring(id)
	end
	lines[#lines + 1] = "  bank bag ids the client offers: " .. (#idText > 0 and table.concat(idText, ", ") or "none")
	local quests = snapshot.questLog and snapshot.questLog.quests or {}
	local objectiveItems = 0
	for _ in pairs(snapshot.questLog and snapshot.questLog.objectiveItems or {}) do
		objectiveItems = objectiveItems + 1
	end
	lines[#lines + 1] = ("  quest log: %d quests, %d item objectives"):format(#quests, objectiveItems)
	local char = snapshot.character or {}
	local skillNames = {}
	for id, skill in pairs(char.skills or {}) do
		skillNames[#skillNames + 1] = ("%s %d"):format(ns.Compat.PROFESSION_LINES[id] or tostring(id), skill.rank)
	end
	table.sort(skillNames)
	lines[#lines + 1] = "  skills: " .. (#skillNames > 0 and table.concat(skillNames, ", ") or "none read")
	local spec = type(char.specialization) == "table" and char.specialization or {}
	lines[#lines + 1] = "  active spec slot: " .. tostring(spec.group or "unknown")
	for group = 1, 2 do
		local name, source = ns.SpecName(group, snapshot)
		local trees = {}
		for _, tree in ipairs(spec.trees and spec.trees[group] or {}) do
			trees[#trees + 1] = ("%s %s"):format(ns.EscapeText(tree.name), tostring(tree.points or "?"))
		end
		lines[#lines + 1] = ("  spec slot %d: %s%s; talent trees read: %s"):format(
			group,
			name and ns.EscapeText(name) or "unknown",
			source == "set" and " (set with /bn spec)" or "",
			#trees > 0 and table.concat(trees, ", ") or "none"
		)
	end
	local index = ns.QuestData.index
	local linked = 0
	for _ in pairs(index.byItem) do
		linked = linked + 1
	end
	lines[#lines + 1] = ("  quest index: %s, %d of %d quests read, %d items linked%s"):format(
		index.state,
		index.position or 0,
		index.total or 0,
		linked,
		index.reason and (" (" .. ns.EscapeText(index.reason) .. ")") or ""
	)
	local learnedItems, learnedQuests = ns.Learn.Count()
	lines[#lines + 1] = ("  learned from your quest log: %d items across %d quests"):format(learnedItems, learnedQuests)
	local counts = ns.Assess.CountsText(snapshot)
	lines[#lines + 1] = "  verdicts: " .. (counts or "none")
	local off = ns.db and ns.db.tooltips == false
	lines[#lines + 1] = "  tooltips: " .. tostring(ns.Tooltip.path or "not set up") .. (off and ", turned off" or "")
	lines[#lines + 1] = ""

	lines[#lines + 1] = "Optional addons:"
	for _, line in ipairs(Diagnostics.IntegrationLines()) do
		lines[#lines + 1] = line
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = "Last error: " .. (ns.lastError and ns.EscapeText(ns.lastError) or "none")
	return table.concat(lines, "\n")
end
