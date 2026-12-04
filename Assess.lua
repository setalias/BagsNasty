-- Assess: runs the engine over a snapshot (bags, keyring and bank) and turns verdicts into
-- plain sentences for the export and the tooltip. The engine stays pure; this module is where
-- game facts (faction names) and wording come in.
--
-- snapshot.assessment = {
--   entries = { { group, location, result }, ... },   every group that got a verdict
--   counts  = { KEEP = n, USE = n, ... , none = n },
--   byItem  = { [itemID] = result },  carried copy preferred over the bank's
--   quest   = { state, reason, position, total },     the quest index when this ran
-- }

local _, ns = ...

local Assess = {}
ns.Assess = Assess

-- What the player reads. The engine's codes stay KEEP, USE, REVIEW, VENDOR, DISCARD.
Assess.LABELS = {
	KEEP = "Keep",
	USE = "Use",
	REVIEW = "Your call",
	VENDOR = "Sell",
	DISCARD = "Trash",
}

-- Tooltip colors per verdict (r, g, b).
Assess.COLORS = {
	KEEP = { 0.4, 0.85, 0.4 },
	USE = { 0.35, 0.75, 1 },
	REVIEW = { 1, 0.82, 0 },
	VENDOR = { 0.85, 0.65, 0.4 },
	DISCARD = { 1, 0.4, 0.4 },
}

function Assess.Settings()
	local db = ns.db or {}
	local threshold = tonumber(db.outleveledThreshold)
	if threshold == nil then
		threshold = ns.Engine.DEFAULTS.outleveledThreshold
	end
	return { outleveledThreshold = threshold }
end

local function FirstBound(stacks)
	local known
	for _, stack in ipairs(stacks or {}) do
		if stack.isBound == true then
			return true
		elseif stack.isBound == false then
			known = false
		end
	end
	return known
end

-- The engine's view of one group of stacks.
function Assess.ItemFromGroup(group, location)
	local facts = group.item
	local first = group.stacks and group.stacks[1] or {}
	local quest = group.quest
	return {
		itemID = group.itemID,
		name = facts and facts.name,
		loaded = facts ~= nil,
		classID = facts and facts.classID,
		subclassID = facts and facts.subclassID,
		quality = (facts and facts.quality) or first.quality,
		isBound = FirstBound(group.stacks),
		sellPrice = facts and facts.sellPrice,
		isCraftingReagent = facts and facts.isCraftingReagent,
		equipLoc = facts and facts.equipLoc,
		reqLevel = facts and facts.reqLevel,
		maxStack = facts and facts.maxStack,
		useText = facts and ns.Compat.UseText(group.itemID) or nil,
		startsQuest = quest and quest.questID or nil,
		location = location or first.location,
		count = group.count,
	}
end

-- One assessment context per snapshot, reused by tooltips until the next scan.
local current = { generation = nil, ctx = nil, extra = {} }

local function ContextFor(snapshot)
	if current.generation ~= snapshot.generation or not current.ctx then
		current.generation = snapshot.generation
		current.ctx = ns.QuestData.Context(snapshot)
		current.extra = {}
	end
	return current.ctx
end

-- Say "sell on auction" instead of "sell to vendor" only when it clearly pays: Auctionator saw the item in
-- the last few days, and after the house's cut it fetches well over the vendor price. Bound items
-- cannot be listed. No price is shown here; Auctionator already prints its own above.
Assess.AUCTION_MAX_AGE = 3 -- days
Assess.AUCTION_MARGIN = 1.5 -- times the vendor price, after the cut
Assess.AUCTION_CUT = 0.05

function Assess.MarkAuction(result, item)
	if not result or result.action ~= "VENDOR" or item.isBound == true or (item.sellPrice or 0) <= 0 then
		return
	end
	local price, age = ns.Compat.AuctionPrice(item.itemID)
	if price and age and age <= Assess.AUCTION_MAX_AGE
		and price * (1 - Assess.AUCTION_CUT) >= item.sellPrice * Assess.AUCTION_MARGIN then
		result.auction = true
	end
end

function Assess.Run(snapshot)
	local ctx = ContextFor(snapshot)
	local settings = Assess.Settings()
	local out = {
		entries = {},
		unplaced = {}, -- no verdict, and not an ordinary item: worth a look
		counts = { none = 0, unplaced = 0 },
		byItem = {},
		quest = {
			state = ns.QuestData.index.state,
			reason = ns.QuestData.index.reason,
			position = ns.QuestData.index.position,
			total = ns.QuestData.index.total,
		},
	}
	local function Run(groups, location)
		for _, group in ipairs(groups or {}) do
			local item = Assess.ItemFromGroup(group, location)
			local result = ns.Engine.Assess(item, ctx, settings)
			Assess.MarkAuction(result, item)
			if result.unplaced then
				out.unplaced[#out.unplaced + 1] = { group = group, location = item.location, result = result }
				out.byItem[group.itemID] = out.byItem[group.itemID] or result
				out.counts.unplaced = (out.counts.unplaced or 0) + 1
			elseif result.action then
				out.entries[#out.entries + 1] = { group = group, location = item.location, result = result }
				out.counts[result.action] = (out.counts[result.action] or 0) + 1
				if not out.byItem[group.itemID] or out.byItem[group.itemID].location == "bank" then
					out.byItem[group.itemID] = result
				end
			else
				out.counts.none = out.counts.none + 1
			end
		end
	end
	Run(snapshot.groups, nil)
	Run(snapshot.bank and snapshot.bank.groups, "bank")
	snapshot.assessment = out
	return out
end

local function InCombat()
	return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

-- The verdict for any item id: from the last scan when the player has it, otherwise worked out
-- now (out of combat only) for items seen elsewhere, such as loot or a quest reward. nil when
-- there is nothing to say.
function Assess.ForItem(itemID)
	local snapshot = ns.snapshot
	if not snapshot or type(itemID) ~= "number" then
		return nil
	end
	local known = snapshot.assessment and snapshot.assessment.byItem[itemID]
	if known then
		return known
	end
	ContextFor(snapshot)
	local cached = current.extra[itemID]
	if cached ~= nil then
		return cached or nil
	end
	if InCombat() then
		return nil -- combat first: no new reads
	end
	local facts = ns.Compat.ItemFacts(itemID)
	if not facts then
		return nil -- not loaded yet; the next hover asks again
	end
	local item = {
		itemID = itemID,
		name = facts.name,
		loaded = true,
		classID = facts.classID,
		subclassID = facts.subclassID,
		quality = facts.quality,
		isBound = nil, -- not in the bags: binding not known
		sellPrice = facts.sellPrice,
		isCraftingReagent = facts.isCraftingReagent,
		equipLoc = facts.equipLoc,
		reqLevel = facts.reqLevel,
		maxStack = facts.maxStack,
		useText = ns.Compat.UseText(itemID),
	}
	local result = ns.Engine.Assess(item, current.ctx, Assess.Settings())
	Assess.MarkAuction(result, item)
	if not result.action and not result.unplaced then
		result = false
	end
	current.extra[itemID] = result
	return result or nil
end

-- -------------------------------------------------------------------- wording

local function Esc(text)
	return ns.EscapeText(text)
end

local function QuestNamed(q)
	if not q then
		return "a quest"
	end
	return q.name and ("\"" .. Esc(q.name) .. "\"") or ("quest " .. q.questID)
end

-- The first linked quest in one of the given states.
local function QuestIn(result, ...)
	for i = 1, select("#", ...) do
		local state = select(i, ...)
		for _, q in ipairs(result.quests or {}) do
			if q.state == state then
				return q
			end
		end
	end
	return nil
end

local WHY = {
	exclusive = "you took another quest that rules it out",
	breadcrumb = "you already went past it",
	expired = "it is no longer offered",
	maxlevel = "you are past its level cap",
	prereq = "a quest it needs is out of reach",
}

-- What to do once an item's quests are over, by why the engine chose its action.
local AFTER = {
	DISCARD = "It has no other use: throw it away.",
	VENDOR = "It has no other use: sell to vendor.",
	tradable = "It has no other use: sell to vendor.",
	gear = "It is gear, so you may still want to wear it. Your call.",
	auction = "It has no other use: sell on auction.",
	summon = "What it summons still drops loot, so keep it only if you want another go.",
}

local SENTENCES = {
	ITEM_DATA_PENDING = function()
		return "Item details are still loading."
	end,
	USER_PROTECTED = function()
		return "You marked this item to keep."
	end,
	USER_REVIEW = function()
		return "You marked this item to look at yourself."
	end,
	PROTECTED_ITEM = function()
		return "A key, attunement or travel item that stays useful. Never toss it."
	end,
	CLASS_TOOL = function()
		return "A class tool or spell reagent, soulbound to you. Keep it."
	end,
	QUEST_LOG_OBJECTIVE = function(result)
		local logged = result.logQuest
		local progress = ""
		if logged and logged.have and logged.need then
			progress = (" (%d/%d)"):format(logged.have, logged.need)
		end
		local title = logged and ns.String(logged.title)
		return ("A quest in your log asks for it%s%s."):format(title and (": \"" .. Esc(title) .. "\"") or "", progress)
	end,
	ACTIVE_QUEST_REQUIRED = function(result)
		return ("Needed for %s, which is in your quest log."):format(QuestNamed(QuestIn(result, "ACTIVE")))
	end,
	REPEATABLE_QUEST = function(result)
		return ("Used by a repeatable quest: %s."):format(QuestNamed(QuestIn(result, "REPEATABLE")))
	end,
	SEASONAL_QUEST = function(result)
		return ("Used by a holiday or event quest: %s."):format(QuestNamed(QuestIn(result, "SEASONAL")))
	end,
	QUEST_STARTER = function(result)
		return ("Starts %s. Right-click it to begin."):format(QuestNamed(QuestIn(result, "OPEN")))
	end,
	FUTURE_QUEST_REQUIRED = function(result)
		return ("Needed for %s, which you have not done yet."):format(QuestNamed(QuestIn(result, "OPEN")))
	end,
	QUEST_KEY = function()
		return "A key. Its quest is done, but it may still open something."
	end,
	CRAFTING_REAGENT = function()
		return "Its quest is done, but crafters still use it."
	end,
	QUEST_DATA_UNAVAILABLE = function(result)
		if result and result.doneWithoutData then
			return ("Its quest is done: %s. Without QuestieDB, Bags Nasty cannot check whether a later quest "
				.. "needs it."):format(QuestNamed(QuestIn(result, "COMPLETED")))
		end
		local reason = ns.QuestData.index.reason
		return "A quest item, but quest data is not available" .. (reason and (": " .. reason) or ".")
	end,
	QUEST_INDEX_PENDING = function()
		return "Quest data is still loading. Look again in a moment."
	end,
	QUEST_NOT_IN_DB = function()
		return "A quest item that QuestieDB does not know yet."
	end,
	QUEST_ITEM_USE = function(result)
		return ("A quest item that does something: \"%s\" Likely part of a quest chain."):format(
			Esc(result.useText or "?"))
	end,
	QUEST_OUTLEVELED = function(result, item)
		local q = QuestIn(result, "OUTLEVELED")
		local level = q and q.questLevel
		local yours = item and item.characterLevel
		if level and yours then
			return ("For %s, a level %d quest. You are %d: turn it in if you pass by, or let it go."):format(
				QuestNamed(q), level, yours)
		end
		return ("For %s, a quest far below your level: turn it in if you pass by, or let it go."):format(QuestNamed(q))
	end,
	QUEST_NOT_FOR_YOU = function(result)
		return ("For %s, which your race or class cannot take."):format(QuestNamed(QuestIn(result, "NOT_FOR_YOU")))
	end,
	QUEST_COMPLETED = function(result)
		local q = QuestIn(result, "COMPLETED")
		local first
		if q then
			first = ("Its quest is done: %s."):format(QuestNamed(q))
		else
			q = QuestIn(result, "CLOSED")
			first = ("Its quest is out of reach: %s, %s."):format(QuestNamed(q), WHY[q and q.why] or "closed")
		end
		if result.afterWhy == "oldgear" then
			local verb = result.action == "VENDOR" and "sell to vendor" or "throw it away"
			return ("%s Level %d gear you have outgrown: %s."):format(first, result.gearLevel or 0, verb)
		end
		local after = result.auction and "auction" or result.afterWhy or result.action
		return first .. " " .. (AFTER[after] or "")
	end,
	VENDOR_JUNK = function(result)
		if result.auction then
			return "Grey item. Sell on auction."
		end
		return "Grey item. Sell to vendor."
	end,
	CLASS_QUEST_ITEM = function(result)
		local name = result.classQuestName and ("\"" .. Esc(result.classQuestName) .. "\"") or "done"
		return ("From a class quest (%s). Class quest items often cannot be replaced, so keep it unless you are sure.")
			:format(name)
	end,
	UNKNOWN_USE = function(result)
		return ("Not tied to any quest Bags Nasty knows, but it does something: \"%s\" Check before you toss it."):format(
			Esc(result.useText or "?"))
	end,
}

function Assess.Sentence(code, result, item)
	local fn = SENTENCES[code]
	return fn and fn(result, item) or code
end

local function Coords(t)
	if t.x and t.y then
		return (" %.1f, %.1f"):format(t.x, t.y)
	end
	return ""
end

-- "Deliver to Owen Thadd (Librarian), Undercity 73.2, 33.6", or nil.
function Assess.TurninLine(result)
	local t = result.turnin
	if not t or not t.name then
		return nil
	end
	local who = Esc(t.name) .. (t.subName and (" (" .. Esc(t.subName) .. ")") or "")
	local where = t.zone and (", " .. Esc(t.zone) .. Coords(t)) or ""
	local verb = "Deliver to"
	for _, q in ipairs(result.quests or {}) do
		if q.questID == t.questID and (q.role == "makes" or q.role == "summons") then
			return nil -- the item itself is not delivered; what it leads to is
		end
		if q.questID == t.questID and q.role == "starts" and q.state == "OPEN" then
			verb = "Bring to" -- starting the quest is the first step; the giver takes it in
		end
	end
	return verb .. " " .. who .. where
end

-- "Use it to make Cuergo's Treasure Map." for a piece known only through Bags Nasty's own list.
function Assess.MakesLine(result)
	for _, q in ipairs(result.quests or {}) do
		if q.role == "makes" then
			local name = ns.QuestData.ProductName(ns.QuestData.Product(result.itemID))
			return name and ("Use it to make " .. Esc(name) .. ".") or nil
		end
	end
	return nil
end

-- "Summons Witherbark Goliath (level 35 elite), Arathi Highlands 68.3, 80.7. It drops Goliath's
-- Wristguards." for a summoning item from Bags Nasty's own list.
function Assess.SummonLine(result)
	local summon = ns.QuestData.Summon(result.itemID)
	if not summon then
		return nil
	end
	local who = summon.npc and ns.QuestData.Creature(summon.npc)
	if not who then
		return nil
	end
	local level = who.level and ((" (level %d%s)"):format(who.level, who.elite and " elite" or "")) or ""
	local where = who.zone and (", " .. Esc(who.zone) .. Coords(who)) or ""
	local text = "Summons " .. Esc(who.name) .. level .. where .. "."
	local drops = summon.drops and ns.QuestData.ProductName(summon.drops)
	if drops then
		text = text .. " It drops " .. Esc(drops) .. "."
	end
	return text
end

-- "Rewards: 250 Undercity reputation", or nil.
function Assess.RewardLine(result)
	local t = result.turnin
	if not t then
		return nil
	end
	local q
	for _, entry in ipairs(result.quests or {}) do
		if entry.questID == t.questID then
			q = entry
		end
	end
	local rep = q and q.reputationReward
	if type(rep) ~= "table" then
		return nil
	end
	local parts = {}
	for _, r in ipairs(rep) do
		if type(r) == "table" and type(r[1]) == "number" and type(r[2]) == "number" and r[2] > 0 then
			local name = ns.QuestData.FactionName(r[1])
			if name then
				parts[#parts + 1] = ("%d %s reputation"):format(r[2], Esc(name))
			else
				parts[#parts + 1] = ("%d reputation with a faction you have not met yet"):format(r[2])
			end
		end
	end
	if #parts == 0 then
		return nil
	end
	return "Rewards: " .. table.concat(parts, ", ")
end

-- Everything worth saying about a verdict: { label, why = sentence, lines = { ... } }.
Assess.UNPLACED_TEXT = "Not tied to any quest Bags Nasty knows."

function Assess.Explain(result, snapshot)
	snapshot = snapshot or ns.snapshot
	if result.unplaced then
		return { action = nil, label = "No verdict yet", why = Assess.UNPLACED_TEXT, lines = {} }
	end
	local item = { characterLevel = snapshot and snapshot.character and snapshot.character.level }
	local lines = {}
	local function Line(text)
		if text then
			lines[#lines + 1] = text
		end
	end
	if result.takeFromBank then
		Line("It is in your bank: take it out.")
	end
	Line(Assess.MakesLine(result))
	Line(Assess.SummonLine(result))
	Line(Assess.TurninLine(result))
	Line(Assess.RewardLine(result))
	return {
		action = result.action,
		label = Assess.LABELS[result.action] or result.action,
		why = Assess.Sentence(result.decidedBy or result.reasons[1], result, item),
		lines = lines,
	}
end

-- Copyable lines for the export, most protective verdict first.
function Assess.ExportLines(snapshot)
	local a = snapshot.assessment
	local lines = {}
	if not a then
		lines[1] = "No assessment yet."
		return lines
	end
	local q = a.quest
	if q.state == "building" then
		lines[#lines + 1] = ("Quest data still loading (%d of %d quests); quest items read Your call until done."):format(
			q.position or 0, q.total or 0)
	elseif q.state == "unavailable" then
		lines[#lines + 1] = "Quest data not available: " .. (q.reason or "unknown") .. " Quest items read Your call."
	end
	local rank = {}
	for i, action in ipairs(ns.Engine.ORDER) do
		rank[action] = i
	end
	local entries = {}
	for _, e in ipairs(a.entries) do
		entries[#entries + 1] = e
	end
	local function Name(e)
		return (e.group.item and e.group.item.name) or ("item " .. e.group.itemID)
	end
	table.sort(entries, function(x, y)
		local rx, ry = rank[x.result.action] or 9, rank[y.result.action] or 9
		if rx ~= ry then
			return rx < ry
		end
		return Name(x) < Name(y)
	end)
	lines[#lines + 1] = "verdict | name | count | where | confidence | why"
	for _, e in ipairs(entries) do
		local info = Assess.Explain(e.result, snapshot)
		local why = info.why
		for _, extra in ipairs(info.lines) do
			why = why .. " " .. extra .. (extra:find("[%.!?]$") and "" or ".")
		end
		lines[#lines + 1] = ("%s | %s | x%s | %s | %s | %s"):format(
			info.label,
			Esc(Name(e)),
			e.group.countUnknown and "?" or tostring(e.group.count),
			e.location or "bags",
			e.result.confidence or "?",
			why
		)
	end
	for _, e in ipairs(a.unplaced or {}) do
		lines[#lines + 1] = ("No verdict yet | %s | x%s | %s | - | %s"):format(
			Esc(Name(e)),
			e.group.countUnknown and "?" or tostring(e.group.count),
			e.location or "bags",
			Assess.UNPLACED_TEXT
		)
	end
	lines[#lines + 1] = ("%d other items have no verdict yet: gear, consumables and materials come later."):format(
		a.counts.none or 0
	)
	return lines
end

-- "2 keep, 1 use, 3 review", or nil when nothing got a verdict.
function Assess.CountsText(snapshot)
	local a = snapshot and snapshot.assessment
	if not a then
		return nil
	end
	local parts = {}
	for _, action in ipairs(ns.Engine.ORDER) do
		local n = a.counts[action]
		if n and n > 0 then
			parts[#parts + 1] = ("%d %s"):format(n, Assess.LABELS[action]:lower())
		end
	end
	if (a.counts.unplaced or 0) > 0 then
		parts[#parts + 1] = ("%d no verdict yet"):format(a.counts.unplaced)
	end
	return #parts > 0 and table.concat(parts, ", ") or nil
end
