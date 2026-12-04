-- Scanner: the one module that reads inventory, quest log and character state. It turns the
-- game's answers into a snapshot, a plain table that the rest of the addon (and later the
-- decision engine) reads without touching the game.
--
-- snapshot = {
--   generation, time,
--   client    = Compat.ClientInfo(),
--   character = Compat.Character(),
--   bags      = { { bag, size, free, family }, ... },
--   capacity  = { total, used, free, specialty },
--   stacks    = { { bag, slot, itemID, link, count, loaded, quest = {...}, item = {...} }, ... },
--   groups    = { { key, itemID, link, count, stacks, item, quest }, ... }, by link
--   questLog  = { quests = {...}, objectiveItems = { [lowercase name] = { questID, have, need } } },
--   waiting   = { [itemID] = true }, items the client has not loaded yet
--   pendingItems = number of stacks still waiting,
-- }

local _, ns = ...

local Scanner = {}
ns.Scanner = Scanner

local generation = 0

local function ScanBags(snapshot)
	local Compat = ns.Compat
	local capacity = { total = 0, used = 0, free = 0, specialty = 0 }
	for _, bag in ipairs(Compat.CarriedBags()) do
		local size = Compat.NumSlots(bag)
		if size > 0 then
			local free, family = Compat.FreeSlots(bag)
			local entry = { bag = bag, size = size, free = free, family = family }
			snapshot.bags[#snapshot.bags + 1] = entry
			capacity.total = capacity.total + size
			if family and family ~= 0 then
				capacity.specialty = capacity.specialty + size
			end
			local used = 0
			for slot = 1, size do
				local item = Compat.SlotItem(bag, slot)
				if item then
					used = used + 1
					local facts = Compat.ItemFacts(item.link or item.itemID)
					local stack = {
						bag = bag,
						slot = slot,
						itemID = item.itemID,
						link = item.link,
						count = item.count,
						quality = item.quality,
						isLocked = item.isLocked,
						isBound = item.isBound,
						hasNoValue = item.hasNoValue,
						icon = item.icon,
						loaded = facts ~= nil,
						item = facts,
						quest = Compat.SlotQuestInfo(bag, slot),
						specialtyBag = family ~= nil and family ~= 0,
					}
					if not facts then
						snapshot.waiting[item.itemID] = true
						snapshot.pendingItems = snapshot.pendingItems + 1
					end
					snapshot.stacks[#snapshot.stacks + 1] = stack
				end
			end
			-- Trust the slot walk for used slots; the free count is reported as the client gives it.
			capacity.used = capacity.used + used
			capacity.free = capacity.free + (size - used)
		end
	end
	snapshot.capacity = capacity
end

-- Groups stacks of the same item. The key is the item link where known, so items with different
-- suffixes, enchants or item levels stay apart; otherwise the item id.
function Scanner.Group(stacks)
	local groups, byKey = {}, {}
	for _, stack in ipairs(stacks) do
		local key = stack.link or ("item:" .. stack.itemID)
		local group = byKey[key]
		if not group then
			group = {
				key = key,
				itemID = stack.itemID,
				link = stack.link,
				count = 0,
				stacks = {},
				item = stack.item,
				quest = stack.quest,
			}
			byKey[key] = group
			groups[#groups + 1] = group
		end
		if stack.count then
			group.count = group.count + stack.count
		else
			group.countUnknown = true -- the client did not say how many are in a stack
		end
		group.stacks[#group.stacks + 1] = stack
		group.item = group.item or stack.item
	end
	return groups
end

local function ScanQuestLog(snapshot)
	local quests = ns.Compat.QuestLog()
	local objectiveItems = {}
	for _, quest in ipairs(quests) do
		for _, objective in ipairs(quest.objectives) do
			if objective.itemName then
				objectiveItems[objective.itemName:lower()] = {
					questID = quest.questID,
					have = objective.have,
					need = objective.need,
				}
			end
		end
	end
	snapshot.questLog = { quests = quests, objectiveItems = objectiveItems }
end

function Scanner.Build()
	generation = generation + 1
	local snapshot = {
		generation = generation,
		time = type(time) == "function" and time() or nil,
		client = ns.Compat.ClientInfo(),
		character = ns.Compat.Character(),
		bags = {},
		stacks = {},
		waiting = {},
		pendingItems = 0,
	}
	ScanBags(snapshot)
	snapshot.groups = Scanner.Group(snapshot.stacks)
	ScanQuestLog(snapshot)
	return snapshot
end
