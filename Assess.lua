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
	REVIEW = "Maybe",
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

-- The engine settings from the saved settings.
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

-- Adds what the item's tooltip says (Use: line, conjured, class only, already known).
local function WithTooltip(item)
	local tip = item.loaded and ns.Compat.TooltipFacts(item.itemID)
	if tip then
		item.useText = tip.use
		item.conjured = tip.conjured
		item.classRestricted = tip.classRestricted
		item.otherClass = tip.otherClass
		item.classes = tip.classes
		item.known = tip.known
	end
	return item
end

local function AnyLoot(stacks)
	for _, stack in ipairs(stacks or {}) do
		if stack.hasLoot == true then
			return true
		end
	end
	return nil
end

-- The engine's view of one group of stacks.
function Assess.ItemFromGroup(group, location)
	local facts = group.item
	local first = group.stacks and group.stacks[1] or {}
	local quest = group.quest
	return WithTooltip({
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
		startsQuest = quest and quest.questID or nil,
		location = location or first.location,
		count = group.count,
		hasLoot = AnyLoot(group.stacks),
	})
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
	if ns.db and ns.db.auction == false then
		return
	end
	if not result or result.action ~= "VENDOR" or item.isBound == true or (item.sellPrice or 0) <= 0 then
		return
	end
	local price, age = ns.Compat.AuctionPrice(item.itemID)
	if price and age and age <= Assess.AUCTION_MAX_AGE
		and price * (1 - Assess.AUCTION_CUT) >= item.sellPrice * Assess.AUCTION_MARGIN then
		result.auction = true
	end
end

-- -------------------------------------------------------------------- "always keep" marks

-- Items the player marked to always keep, account-wide:
-- db.keep[itemID] = { was = "DISCARD", why = "QUEST_COMPLETED", name = "...", at = time }
-- "was" is what Bags Nasty said before the mark, so a report shows where it was wrong.
function Assess.Marks()
	local db = ns.db
	if not db then
		return {}
	end
	if type(db.keep) ~= "table" then
		db.keep = {}
	end
	return db.keep
end

function Assess.Marked(itemID)
	return itemID ~= nil and Assess.Marks()[itemID] ~= nil
end

-- The verdict with the player's mark on top: Keep, saying what Bags Nasty would have said.
-- The engine's own result is left untouched (it is cached).
function Assess.ApplyMark(result, itemID)
	if not result or result.marked or not Assess.Marked(itemID) then
		return result
	end
	local out = {}
	for k, v in pairs(result) do
		out[k] = v
	end
	out.marked = { action = result.action, decidedBy = result.decidedBy or (result.reasons and result.reasons[1]) }
	out.action = "KEEP"
	out.decidedBy = "USER_PROTECTED"
	out.unplaced = nil
	out.auction = nil
	out.confidence = "High"
	return out
end

-- Marks or unmarks an item. `result` is what Bags Nasty says now (recorded as "was").
-- Returns true when the item is now marked.
function Assess.ToggleMark(itemID, result, name)
	local marks = Assess.Marks()
	if marks[itemID] then
		marks[itemID] = nil
		return false
	end
	local was = result and (result.marked or result)
	marks[itemID] = {
		was = was and was.action or nil,
		why = was and (was.decidedBy or (was.reasons and was.reasons[1])) or nil,
		name = name,
		at = type(time) == "function" and time() or nil,
	}
	return true
end

-- What clearing the marked items would give: slots freed and vendor money, from Sell and Trash.
-- Sell on auction counts at its vendor price, the least it fetches.
-- carriedOnly: leave out the bank (at a vendor, only what you carry counts).
function Assess.Payoff(snapshot, carriedOnly)
	local a = snapshot and snapshot.assessment
	local out = { slots = 0, copper = 0, items = 0 }
	if not a then
		return out
	end
	for _, e in ipairs(a.entries) do
		local action = e.result.action
		if (action == "VENDOR" or action == "DISCARD") and not (carriedOnly and e.location == "bank") then
			out.items = out.items + 1
			out.slots = out.slots + math.max(#(e.group.stacks or {}), 1)
			if action == "VENDOR" then
				local price = e.group.item and e.group.item.sellPrice or 0
				out.copper = out.copper + price * (e.group.count or 1)
			end
		end
	end
	return out
end

-- "8 slots to free, 1g 20s from vendors", or nil when there is nothing to clear.
function Assess.PayoffText(snapshot, carriedOnly)
	local p = Assess.Payoff(snapshot, carriedOnly)
	if p.slots == 0 then
		return nil
	end
	local text = ("%d %s to free"):format(p.slots, p.slots == 1 and "slot" or "slots")
	if p.copper > 0 then
		text = text .. ", " .. ns.Export.Money(p.copper) .. " from vendors"
	end
	return text
end

-- Judges every group in the bags, keyring and bank and stores the result as
-- snapshot.assessment (shape at the top of this file).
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
			result = Assess.ApplyMark(result, group.itemID)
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
		return Assess.ApplyMark(cached or nil, itemID)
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
	}
	WithTooltip(item)
	local result = ns.Engine.Assess(item, current.ctx, Assess.Settings())
	Assess.MarkAuction(result, item)
	if not result.action and not result.unplaced then
		result = false
	end
	current.extra[itemID] = result
	return Assess.ApplyMark(result or nil, itemID)
end

-- -------------------------------------------------------------------- wording

local function Esc(text)
	return ns.EscapeText(text)
end

-- Quest difficulty colors, as the quest log shows them.
Assess.QUEST_COLORS = {
	red = "|cffff1919",
	orange = "|cffff8040",
	yellow = "|cffffd100",
	green = "|cff40c040",
	grey = "|cff808080",
}

-- The quest log's color for a quest of this level, seen by a character of that level.
function Assess.QuestColor(questLevel, level)
	local diff = questLevel - level
	if diff >= 5 then
		return Assess.QUEST_COLORS.red
	elseif diff >= 3 then
		return Assess.QUEST_COLORS.orange
	elseif diff >= -2 then
		return Assess.QUEST_COLORS.yellow
	elseif not ns.Engine.IsTrivial(questLevel, level) then
		return Assess.QUEST_COLORS.green
	end
	return Assess.QUEST_COLORS.grey
end

-- Set by Explain for the sentence it is building: the character's level, and whether to color.
local wording = { level = nil, color = true }

-- "[43] Storm, Earth, and Fire" in the quest's difficulty color, or "Name" in quotes when the
-- quest level is unknown.
local function QuestNamed(q)
	if not q then
		return "a quest"
	end
	if not q.name then
		return "quest " .. q.questID
	end
	if not q.questLevel then
		return "\"" .. Esc(q.name) .. "\""
	end
	local text = ("[%d] %s"):format(q.questLevel, Esc(q.name))
	if wording.color and wording.level then
		return Assess.QuestColor(q.questLevel, wording.level) .. text .. "|r"
	end
	return text
end

-- The first linked quest in one of the given states.
local function QuestIn(result, ...)
	for i = 1, select("#", ...) do
		local state = select(i, ...)
		for _, q in ipairs(result.quests or {}) do
			if q.state == state then
				wording.main = wording.main or q.questID -- the quest the sentence names
				return q
			end
		end
	end
	return nil
end

-- Who can take a quest the player cannot, by why the engine ruled it out.
local NOT_FOR_YOU_WHO = {
	Alliance = "Alliance-only quest:",
	Horde = "Horde-only quest:",
	race = "Quest for other races:",
	class = "Quest for another class:",
}

local WHY = {
	exclusive = "You took another quest that rules it out.",
	breadcrumb = "You already went past it.",
	expired = "It is no longer offered.",
	maxlevel = "You are past its level cap.",
	prereq = "A quest it needs is out of reach.",
}

-- What to do once an item's quests are over, by why the engine chose its action.
local AFTER = {
	DISCARD = "Throw away.",
	VENDOR = "Vendor.",
	tradable = "Vendor.",
	auction = "Auction.",
}

local SENTENCES = {
	ITEM_DATA_PENDING = function()
		return "Item data is taking a moment to load..."
	end,
	USER_PROTECTED = function(result)
		local was = result.marked and Assess.LABELS[result.marked.action]
		if was and result.marked.action ~= "KEEP" then
			return ("You marked it to always keep.\nBags Nasty said: %s."):format(was)
		end
		return "You marked it to always keep."
	end,
	USER_REVIEW = function()
		return "You marked this item to look at yourself."
	end,
	PROTECTED_ITEM = function()
		return "A key, attunement or travel item that stays useful. Never delete."
	end,
	CLASS_TOOL = function()
		return "A class tool or spell reagent, soulbound to you. Never delete."
	end,
	QUEST_LOG_OBJECTIVE = function(result)
		local logged = result.logQuest
		local progress = ""
		if logged and logged.have and logged.need then
			progress = (" (%d/%d)"):format(logged.have, logged.need)
		end
		local title = logged and ns.String(logged.title)
		if not title then
			return "A quest in your log asks for it" .. progress .. "."
		end
		local q = QuestIn(result, "ACTIVE")
		local named = q and q.name == title and QuestNamed(q) or ("\"" .. Esc(title) .. "\"")
		return "A quest in your log asks for it:\n" .. named .. progress
	end,
	ACTIVE_QUEST_REQUIRED = function(result)
		return ("A quest in your log asks for it:\n%s"):format(QuestNamed(QuestIn(result, "ACTIVE")))
	end,
	REPEATABLE_QUEST = function(result)
		return ("Used by repeatable quest:\n%s"):format(QuestNamed(QuestIn(result, "REPEATABLE")))
	end,
	SEASONAL_QUEST = function(result)
		return ("Used by holiday / event quest:\n%s"):format(QuestNamed(QuestIn(result, "SEASONAL")))
	end,
	QUEST_STARTER = function(result)
		return ("Starts quest:\n%s\nRight-click it to begin."):format(QuestNamed(QuestIn(result, "OPEN")))
	end,
	FUTURE_QUEST_REQUIRED = function(result)
		return ("Needed for unstarted quest:\n%s"):format(QuestNamed(QuestIn(result, "OPEN")))
	end,
	QUEST_KEY = function()
		return "Key, quest complete but may still open something."
	end,
	CRAFTING_REAGENT = function()
		return "Component, quest complete but crafters still use it."
	end,
	QUEST_DATA_UNAVAILABLE = function()
		return Assess.UNKNOWN_TEXT
	end,
	QUEST_INDEX_PENDING = function()
		return "Quest data is taking a moment to load..."
	end,
	QUEST_NOT_IN_DB = function()
		return Assess.UNKNOWN_TEXT
	end,
	QUEST_ITEM_USE = function()
		return Assess.UNKNOWN_TEXT
	end,
	HAND_NOTE = function(result)
		local text = result.handNote or ""
		if result.action == "VENDOR" then
			return text .. "\n" .. (result.auction and "Sell on auction." or "Sell to vendor.")
		elseif result.action == "DISCARD" then
			return text .. "\nThrow away."
		end
		return text
	end,
	RETIRED_QUEST_ITEM = function(result)
		local verb = result.action ~= "VENDOR" and "Throw away."
			or (result.auction and "Sell on auction." or "Sell to vendor.")
		return "No quest uses it anymore.\n" .. verb
	end,
	QUEST_OUTLEVELED = function(result)
		local q = QuestIn(result, "OUTLEVELED")
		local verb = q and q.role == "starts" and "Starts" or "Used for"
		return ("%s low level quest:\n%s"):format(verb, QuestNamed(q))
	end,
	QUEST_NOT_FOR_YOU = function(result)
		local q = QuestIn(result, "NOT_FOR_YOU")
		local who = q and NOT_FOR_YOU_WHO[q.why] or "Quest your race or class cannot take:"
		local text = who .. "\n" .. QuestNamed(q)
		if result.action == "VENDOR" then
			text = text .. "\n" .. (result.auction and "Sell on auction." or "Sell to vendor.")
		end
		return text
	end,
	QUEST_COMPLETED = function(result)
		local q = QuestIn(result, "COMPLETED")
		if q and result.afterWhy == "summon" then
			return ("Used for summon during completed quest:\n%s\nKeep if you want to summon again."):format(
				QuestNamed(q))
		end
		if q and result.afterWhy == "gear" then
			return ("Quest complete:\n%s"):format(QuestNamed(q))
		end
		local first
		local sep = "\n"
		if q then
			first = ("Quest complete:\n%s"):format(QuestNamed(q))
		else
			sep = " " -- the action goes after the reason, on its line
			q = QuestIn(result, "CLOSED")
			first = ("Cannot complete quest:\n%s\n%s"):format(QuestNamed(q), WHY[q and q.why] or "It is closed.")
		end
		if result.afterWhy == "oldgear" then
			local verb = result.action == "VENDOR" and "Vendor." or "Throw away."
			return ("%s%sLevel %d (low) gear. %s"):format(first, sep, result.gearLevel or 0, verb)
		end
		if result.afterWhy == "gear" or result.afterWhy == "summon" then
			return first
		end
		local after = result.auction and "auction" or result.afterWhy or result.action
		return first .. sep .. (AFTER[after] or "")
	end,
	VENDOR_JUNK = function(result)
		if result.auction then
			return "Grey item. Sell on auction."
		end
		return "Grey item. Sell to vendor."
	end,
	CLASS_QUEST_ITEM = function(result)
		local first = result.classQuestName and ("Used for class quest:\n\"" .. Esc(result.classQuestName) .. "\"")
			or "Used for a class quest."
		return first .. "\nClass quest items often cannot be replaced, keep unless certain."
	end,
	KEY_ITEM = function()
		return "Key. It may still open something."
	end,
	LEARNABLE = function()
		return "Use it to learn."
	end,
	ALREADY_KNOWN = function(result)
		return result.action == "VENDOR" and "Already known. Sell to vendor." or "Already known. Throw away."
	end,
	OPEN_IT = function()
		return "Open it."
	end,
	CLASS_ITEM = function()
		return "Class item. Keep it to use."
	end,
	OTHER_CLASS = function(result)
		local f = result.otherClass or {}
		local first = f.classes and (Esc(f.classes) .. " item. Not for your class.") or "Not for your class."
		if result.action == "VENDOR" then
			return first .. "\n" .. (result.auction and "Sell on auction." or "Sell to vendor.")
		end
		return first
	end,
	HOLIDAY_ITEM = function()
		return "Holiday item."
	end,
	NO_QUEST = function(result)
		local f = result.noQuest or {}
		local parts = { "No quest needs it." }
		local price = f.price > 0 and "a vendor buys it." or "vendors pay nothing."
		parts[#parts + 1] = f.bound and ("Soulbound, " .. price) or (price:gsub("^%l", string.upper))
		if f.use then
			parts[#parts + 1] = "It has a use. Keep it if you want that."
		elseif f.price == 0 then
			parts[#parts + 1] = "Nothing else to keep it for."
		end
		return table.concat(parts, "\n")
	end,
	QUEST_REWARD_USE = function(result)
		return ("Reward from quest:\n%s\nNo quest needs it. Keep it for its use."):format(
			QuestNamed(QuestIn(result, "REWARD")))
	end,
	QUEST_REWARD = function(result)
		return ("Reward from quest:\n%s\nNo quest needs it."):format(QuestNamed(QuestIn(result, "REWARD")))
	end,
}

-- The player-facing sentence for a reason code (the code itself when it has none).
function Assess.Sentence(code, result, item)
	local fn = SENTENCES[code]
	return fn and fn(result, item) or code
end

local function Coords(t)
	local notes = {}
	if t.patrols then
		notes[#notes + 1] = "walks around" -- the point is the middle of its path
	end
	if t.spotCount and t.nearest then
		notes[#notes + 1] = ("nearest of %d spots"):format(t.spotCount)
	elseif t.spotCount then
		notes[#notes + 1] = ("%d spots"):format(t.spotCount)
	end
	if t.alsoIn then
		notes[#notes + 1] = "also in " .. Esc(t.alsoIn)
	elseif (t.alsoCount or 0) > 1 then
		notes[#notes + 1] = ("also in %d other zones"):format(t.alsoCount)
	end
	local note = #notes > 0 and (" (" .. table.concat(notes, ", ") .. ")") or ""
	-- Several spots and the player is not there yet: any one point would mislead.
	if t.x and t.y and not (t.spotCount and not t.nearest) then
		return (" %.1f, %.1f"):format(t.x, t.y) .. note
	end
	return note
end

-- Detail lines below come as lists, one fact per tooltip line.

-- The turn-in NPC this item itself is taken to, or nil (for a piece or a summoning item, what it
-- leads to is delivered, not the item).
function Assess.DeliveredTo(result)
	local t = result and result.turnin
	if not t or not t.name then
		return nil
	end
	for _, q in ipairs(result.quests or {}) do
		if q.questID == t.questID and (q.role == "makes" or q.role == "summons") then
			return nil
		end
	end
	return t
end

-- True when the item's turn-in NPC is in the zone the player is in now.
local function InZone(t)
	local here = t and t.zone and ns.Compat.PlayerZone()
	return here ~= nil and here == t.zone
end

-- True when the item can be handed in right now (Engine.ReadyTurnin) to an NPC in this zone:
-- the bag mark. Never a guess.
function Assess.TurninHere(result)
	return result ~= nil and InZone(ns.QuestData.Here(result.readyTurnin))
end

-- True when the NPC on the turn-in lines takes the item now (Engine.ReadyTurnin, the same rule
-- as the bag mark, in any zone): those lines show green on the tooltip.
function Assess.TurninReady(result)
	local t = Assess.DeliveredTo(result)
	local r = result and result.readyTurnin
	return t ~= nil and r ~= nil and r.questID == t.questID
end

-- Who takes the item and where: { "Owen Thadd", "Undercity 73.2, 33.6" }, or nil.
function Assess.TurninLine(result)
	local t = ns.QuestData.Here(Assess.DeliveredTo(result))
	if not t then
		return nil
	end
	local who = Esc(t.name) -- no title ("Gadgetzan Water Co."): the name is enough to find them
	local where = t.zone and (Esc(t.zone) .. Coords(t)) or nil
	if where and InZone(t) then
		where = where .. " (you are here)"
	end
	return { who, where }
end

-- { "Summons Witherbark Goliath (level 35 elite)", "Arathi Highlands 68.3, 80.7" }. What it
-- drops is left out: the quest it leads to is named in the verdict.
-- With a subject: "Mallet of Zul'Farrak summons Gahz'rilla ...".
local function SummonText(summon, subject)
	local who = summon.npc and ns.QuestData.Here(ns.QuestData.Creature(summon.npc))
	if not who then
		return nil
	end
	local level = who.level and ((" (level %d%s)"):format(who.level, who.elite and " elite" or "")) or ""
	local verb = subject and (Esc(subject) .. " summons ") or "Summons "
	local out = { verb .. Esc(who.name) .. level }
	if who.zone then
		out[#out + 1] = Esc(who.zone) .. Coords(who)
	end
	return out
end

-- For a piece known only through Bags Nasty's own list: what the thing it makes summons, or
-- "Use it to make Cuergo's Treasure Map." when the game's own Use: line does not already say so.
function Assess.MakesLine(result)
	local product = ns.QuestData.Product(result.itemID)
	if not product then
		return nil
	end
	local name = ns.QuestData.ProductName(product)
	local summon = ns.QuestData.Summon(product)
	if summon then
		return SummonText(summon, name)
	end
	for _, q in ipairs(result.quests or {}) do
		if q.role == "makes" then
			local use = name and ns.Compat.UseText(result.itemID)
			if not name or (use and use:find(name, 1, true)) then
				return nil
			end
			return { "Use it to make " .. Esc(name) }
		end
	end
	return nil
end

-- What a summoning item from Bags Nasty's own list calls up.
function Assess.SummonLine(result)
	local summon = ns.QuestData.Summon(result.itemID)
	return summon and SummonText(summon) or nil
end

-- { "+ 25 Horde rep", "+ 100 Orgrimmar rep" }, or nil.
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
				parts[#parts + 1] = ("+ %d %s rep"):format(r[2], Esc(name))
			else
				parts[#parts + 1] = ("+ %d rep"):format(r[2])
			end
		end
	end
	if #parts == 0 then
		return nil
	end
	return parts
end

-- The game's tooltip already shows the item's own text (its Use: line), so an unknown item gets
-- this and nothing more: repeating the game's words adds nothing.
Assess.UNKNOWN_TEXT = "Unknown quest item"
Assess.UNPLACED_TEXT = "Not a quest item."

-- What the item's other quests are, as the quest log would put it.
local STATE_WORDS = {
	ACTIVE = "in your log",
	OPEN = "not started",
	OUTLEVELED = "not started",
	COMPLETED = "quest complete",
	CLOSED = "closed",
	REPEATABLE = "repeatable",
	SEASONAL = "holiday / event",
}
Assess.MAX_OTHER_QUESTS = 3

-- { "Also used for:", "[45] Errand for Apothecary Zinge (quest complete)", ... } for the
-- quests the sentence does not name, or nil.
function Assess.OtherQuestLines(result, main)
	local out, seen, more = {}, {}, 0
	-- Quests your race or class cannot take are left out (they have no state word), and so is
	-- any quest sharing the main quest's name: the same quest for another race or faction.
	for _, q in ipairs(result.quests or {}) do
		if q.questID == main then
			seen[q.name or q.questID] = true
		end
	end
	for _, q in ipairs(result.quests or {}) do
		local words = STATE_WORDS[q.state]
		local key = q.name or q.questID
		if q.questID ~= main and words and not seen[key] then
			seen[key] = true
			if #out < Assess.MAX_OTHER_QUESTS then
				out[#out + 1] = ("%s (%s)"):format(QuestNamed(q), words)
			else
				more = more + 1
			end
		end
	end
	if #out == 0 then
		return nil
	end
	if more > 0 then
		out[#out + 1] = ("+ %d more"):format(more)
	end
	table.insert(out, 1, main and "Also used for:" or "Used for:")
	return out
end

-- A multi-line sentence on one line, for /bn export: "Quest complete: [30] X. Vendor."
function Assess.OneLine(text)
	local out
	for part in tostring(text):gmatch("[^\n]+") do
		if not out then
			out = part
		elseif out:find(":$") then
			out = out .. " " .. part
		else
			out = out .. (out:find("[%.!?]$") and " " or ". ") .. part
		end
	end
	return out or ""
end

-- Everything worth saying about a verdict: { action, label, why = sentence, lines = { ... },
-- ready }. plain: no color codes (for /bn export).
function Assess.Explain(result, snapshot, plain)
	snapshot = snapshot or ns.snapshot
	wording.level = snapshot and snapshot.character and snapshot.character.level
	wording.color = not plain
	wording.main = nil
	if result.unplaced then
		return { action = nil, label = "No verdict yet", why = Assess.UNPLACED_TEXT, lines = {} }
	end
	local item = { characterLevel = snapshot and snapshot.character and snapshot.character.level }
	local lines = {}
	local function Line(text)
		if type(text) == "table" then
			for _, one in ipairs(text) do
				lines[#lines + 1] = one
			end
		elseif text then
			lines[#lines + 1] = text
		end
	end
	if result.takeFromBank then
		Line("In bank")
	end
	local why = Assess.Sentence(result.decidedBy or result.reasons[1], result, item)
	Line(Assess.MakesLine(result))
	Line(Assess.SummonLine(result))
	local first = #lines + 1
	Line(Assess.TurninLine(result))
	local ready
	if #lines >= first and Assess.TurninReady(result) then
		ready = {}
		for i = first, #lines do
			ready[i] = true
		end
	end
	Line(Assess.RewardLine(result))
	Line(Assess.OtherQuestLines(result, wording.main or (result.turnin and result.turnin.questID)))
	return {
		action = result.action,
		label = Assess.LABELS[result.action] or result.action,
		why = why,
		lines = lines,
		ready = ready, -- line numbers of the turn-in lines when it can be handed in now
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
		lines[#lines + 1] = ("Quest data still loading (%d of %d quests); quest items read Maybe until done."):format(
			q.position or 0, q.total or 0)
	elseif q.state == "unavailable" then
		lines[#lines + 1] = "Quest data not available: " .. (q.reason or "unknown") .. " Quest items read Maybe."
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
		local info = Assess.Explain(e.result, snapshot, true)
		local why = Assess.OneLine(info.why)
		for _, extra in ipairs(info.lines) do
			why = why .. " " .. extra .. (extra:find("[%.!?:]$") and "" or ".")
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

-- "2 keep, 1 use, 3 maybe", or nil when nothing got a verdict.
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
