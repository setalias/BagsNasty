-- Wording: turns verdicts into what the player reads: the tooltip sentence and detail lines,
-- the export table and the short summaries. Adds to ns.Assess (Assess.Explain and so on).

local _, ns = ...

local Assess = ns.Assess
local L = ns.L

-- -------------------------------------------------------------------- wording

local Esc = ns.EscapeText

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

-- Link roles where the quest takes the item (or what it makes) from the player.
local TURNED_IN = { objective = true, required = true, makes = true }

-- Each Explain call builds its sentence with its own state table w:
--   w.level  the character's level (for quest colors), w.color  false for plain text,
--   w.snapshot  the scan the verdict is from, w.inLog  set by NeededFor to the quest it names,
--   w.main   set by QuestIn to the quest the sentence names (left out of "Also used for:").

-- QuestieDB's dungeons and raids by zone (AreaID, alternative ids included): { [area] = main
-- area }, plus their names. Built on first use; empty without QuestieDB.
local dungeonOf, dungeonNames
local NOT_A_DUNGEON = { [2257] = true } -- Deeprun Tram: QuestieDB files it with the dungeons

local function LoadDungeons()
	dungeonOf, dungeonNames = {}, {}
	local lib = LibQuestieDB
	local support = type(lib) == "table" and type(lib.Support) == "table" and lib.Support
	local ok, zones = pcall(function()
		return support and support.Get("ZoneDB")
	end)
	local list = ok and type(zones) == "table" and type(zones.private) == "table" and zones.private.dungeons
	if type(list) ~= "table" then
		return
	end
	for area, entry in pairs(list) do
		if type(area) == "number" and type(entry) == "table" and type(entry[1]) == "string"
			and not NOT_A_DUNGEON[area] then
			dungeonOf[area], dungeonNames[area] = area, entry[1]
			for _, alt in ipairs(type(entry[2]) == "table" and entry[2] or {}) do
				dungeonOf[alt] = area
			end
		end
	end
end

-- The dungeon or raid a quest is done in ("Blackrock Depths"), from its QuestieDB zone, or nil
-- for quests out in the world. The game's own (localized) zone name when it has one.
function Assess.QuestDungeon(questID)
	local static = questID and ns.QuestData.StaticQuest(questID)
	local zone = static and static.zoneOrSort
	if type(zone) ~= "number" or zone <= 0 then
		return nil
	end
	if not dungeonOf then
		LoadDungeons()
	end
	local area = dungeonOf[zone]
	if not area then
		return nil
	end
	if type(C_Map) == "table" and type(C_Map.GetAreaInfo) == "function" then
		local okName, name = pcall(C_Map.GetAreaInfo, area)
		if okName and type(name) == "string" and name ~= "" and not ns.IsSecret(name) then
			return name
		end
	end
	return dungeonNames[area]
end

-- "[43] Storm, Earth, and Fire" in the quest's difficulty color, or just the name when the quest
-- level is unknown. A quest done in a dungeon says where: "[58] A Taste of Flame - Blackrock
-- Depths", so the item only needs to come along there.
local function QuestNamed(q, w)
	if not q or not q.name then
		return L["a quest"] -- never "quest 9353": an id means nothing to the player
	end
	local dungeon = Assess.QuestDungeon(q.questID)
	local name = dungeon and (q.name .. " - " .. dungeon) or q.name
	if not q.questLevel then
		return Esc(name)
	end
	local text = ("[%d] %s"):format(q.questLevel, Esc(name))
	if w and w.color and w.deliver then
		-- Handed in on the spot: how hard the quest would be does not matter, so no difficulty color.
		return "|cffffd100" .. text .. "|r"
	end
	if w and w.color and w.level then
		return Assess.QuestColor(q.questLevel, w.level) .. text .. "|r"
	end
	return text
end

-- The first linked quest in one of the given states.
local function QuestIn(result, w, ...)
	for i = 1, select("#", ...) do
		local state = select(i, ...)
		for _, q in ipairs(result.quests or {}) do
			if q.state == state then
				w.main = w.main or q.questID -- the quest the sentence names
				return q
			end
		end
	end
	return nil
end

-- "weekly" or "daily" for a quest in the log that resets, by the game's word or our own list, else nil.
function Assess.QuestKind(questID, snapshot)
	local hand = questID and ns.QuestData.HandQuest(questID)
	if hand and hand.weekly then
		return "weekly"
	end
	local kinds = type(Enum) == "table" and Enum.QuestFrequency
	local log = snapshot and snapshot.questLog
	if type(kinds) ~= "table" or not log then
		return nil
	end
	for _, quest in ipairs(log.quests or {}) do
		if quest.questID == questID and quest.frequency then
			return quest.frequency == kinds.Weekly and "weekly" or quest.frequency == kinds.Daily and "daily" or nil
		end
	end
	return nil
end

-- Who can take a quest the player cannot, by why the engine ruled it out.
local NOT_FOR_YOU_WHO = {
	Alliance = L["Alliance-only quest:"],
	Horde = L["Horde-only quest:"],
	race = L["Quest for other races:"],
	class = L["Quest for another class:"],
	raceclass = L["Quest for another race and class:"],
}

-- Which ruled-out quest to name first: the one that misses the player by the least.
local NEAREST = { class = 1, race = 2, raceclass = 3 }

local WHY = {
	exclusive = L["You took another quest that rules it out."],
	breadcrumb = L["You already went past it."],
	expired = L["It is no longer offered."],
	maxlevel = L["You are past its level cap."],
	prereq = L["A quest it needs is out of reach."],
}

-- What to do once an item's quests are over, by why the engine chose its action.
local AFTER = {
	DISCARD = L["Throw away."],
	VENDOR = L["Sell to vendor."],
	tradable = L["Sell to vendor."],
	auction = L["Sell on auction."],
	name = L["Linked to it by name only. Your call."],
	mission = L["Repeat missions may ask for more. Keep it if you want that."],
	reuse = L["It has a use. Keep it if you want that."],
}

-- What stops the character starting a quest an item begins (Engine Unmet), instead of
-- "Right-click it to begin".
local BLOCKED = {
	prereq = L["Finish an earlier quest first."],
	skill = L["It needs a profession first."],
	rep = L["It needs more reputation first."],
}

-- "Reward from quest:\n[10] Sleep Tight", or "Reward from a quest." when the quest has no name.
local function RewardFrom(result, w)
	local q = QuestIn(result, w, "REWARD")
	if not q or not q.name then
		return L["Reward from a quest."]
	end
	return L["Reward from quest:"] .. "\n" .. QuestNamed(q, w)
end

-- "Needed for weekly quest: [60] In Demand - Plague Records (1/1)": the quest in the log that wants
-- the item, by name, on the verdict's own line. Kept on w.inLog for "Quest ready:" (Explain).
local function NeededFor(questID, named, w)
	w.inLog = named
	local kind = Assess.QuestKind(questID, w.snapshot)
	if kind == "weekly" then
		return L["Needed for weekly quest: %s"]:format(named)
	elseif kind == "daily" then
		return L["Needed for daily quest: %s"]:format(named)
	end
	return L["Needed for quest: %s"]:format(named)
end

local SENTENCES = {
	ITEM_DATA_PENDING = function()
		return L["Item data is taking a moment to load..."]
	end,
	USER_PROTECTED = function(result)
		local was = result.marked and Assess.LABELS[result.marked.action]
		if was and result.marked.action ~= "KEEP" then
			return (L["You marked it to always keep.\nBagsNasty said: %s."]):format(was)
		end
		return L["You marked it to always keep."]
	end,
	USER_SELL = function(result)
		local was = result.sellMarked and Assess.LABELS[result.sellMarked.action]
		if was and result.sellMarked.action ~= "VENDOR" then
			return (L["You marked it to always sell.\nBagsNasty said: %s."]):format(was)
		end
		return L["You marked it to always sell."]
	end,
	USER_REVIEW = function()
		return L["You marked this item to look at yourself."]
	end,
	PROTECTED_ITEM = function(result)
		local why = result and ns.Engine.KEPT_FOR[result.itemID]
		if why then
			return L[why] -- a one-of-a-kind item with its own line
		end
		return L["A key, attunement or travel item that stays useful."]
	end,
	CLASS_TOOL = function()
		return L["A class tool or spell reagent, soulbound to you."]
	end,
	QUEST_LOG_OBJECTIVE = function(result, w)
		local logged = result.logQuest or {}
		local progress = ""
		if logged.have and logged.need then
			progress = (" (%d/%d)"):format(logged.have, logged.need)
		end
		local title = ns.String(logged.title)
		local q = QuestIn(result, w, "ACTIVE")
		local named = (not title or (q and q.name == title)) and QuestNamed(q, w) or Esc(title)
		return NeededFor(logged.questID, named .. progress, w)
	end,
	ACTIVE_QUEST_REQUIRED = function(result, w)
		local q = QuestIn(result, w, "ACTIVE")
		return NeededFor(q and q.questID, QuestNamed(q, w), w)
	end,
	REPEATABLE_QUEST = function(result, w)
		local q = QuestIn(result, w, "REPEATABLE")
		if q and q.stepOf then
			-- Not a quest to farm: it only repeats until the quest it is a step of is done.
			return (L["Needed until you finish:\n%s"]):format(QuestNamed(q.stepOf, w))
		end
		if q and Assess.QuestKind(q.questID) == "weekly" then
			-- A rotating weekly the player does not have: the NPC may be offering another one.
			return L["Weekly quest, not in your log:\n%s\nIt is only offered some weeks."]:format(QuestNamed(q, w))
		end
		return (L["Used by repeatable quest:\n%s"]):format(QuestNamed(q, w))
	end,
	SEASONAL_QUEST = function(result, w)
		local q = QuestIn(result, w, "SEASONAL")
		local event = q and q.why
		if not event then
			return (L["Used by holiday / event quest:\n%s"]):format(QuestNamed(q, w))
		elseif q.role == "starts" then
			return L["Starts %s quest:\n%s"]:format(L[event], QuestNamed(q, w))
		elseif TURNED_IN[q.role] then
			-- "Darkmoon Faire turn-in:" for paws, tickets, armor kits, decks and their cards.
			return L["%s turn-in:\n%s"]:format(L[event], QuestNamed(q, w))
		end
		return L["%s quest:\n%s"]:format(L[event], QuestNamed(q, w))
	end,
	QUEST_STARTER = function(result, w)
		local q = QuestIn(result, w, "OPEN")
		local how = L["Right-click it to begin."]
		if q and q.blocked == "level" and q.requiredLevel then
			how = (L["You can start it at level %d."]):format(q.requiredLevel)
		elseif q and BLOCKED[q.blocked] then
			how = BLOCKED[q.blocked]
		end
		return (L["Starts quest:\n%s\n%s"]):format(QuestNamed(q, w), how)
	end,
	QUEST_STARTER_UNKNOWN = function()
		return L["Starts a quest. Right-click it to see if you can take it."]
	end,
	FUTURE_QUEST_REQUIRED = function(result, w)
		return L["Needed for unstarted quest:"] .. "\n" .. QuestNamed(QuestIn(result, w, "OPEN"), w)
	end,
	QUEST_KEY = function()
		return L["Key, quest complete but may still open something."]
	end,
	CRAFTING_REAGENT = function()
		return L["Component, quest complete but crafters still use it."]
	end,
	QUEST_DATA_UNAVAILABLE = function()
		return Assess.UNKNOWN_TEXT
	end,
	QUEST_INDEX_PENDING = function()
		return L["Quest data is taking a moment to load..."]
	end,
	QUEST_NOT_IN_DB = function()
		return Assess.UNKNOWN_TEXT
	end,
	QUEST_ITEM_USE = function()
		return Assess.UNKNOWN_TEXT
	end,
	QUEST_READ_ONLY = function()
		return L["Something to read. No known quest uses it."]
	end,
	HAND_NOTE = function(result)
		local text = result.handNote and L[result.handNote] or ""
		if result.action == "VENDOR" then
			return text .. "\n" .. (result.auction and L["Sell on auction."] or L["Sell to vendor."])
		elseif result.action == "DISCARD" then
			return text .. "\n" .. L["Throw away."]
		end
		return text
	end,
	RETIRED_QUEST_ITEM = function(result)
		local verb = result.action ~= "VENDOR" and L["Throw away."]
			or (result.auction and L["Sell on auction."] or L["Sell to vendor."])
		return L["No quest uses it anymore."] .. "\n" .. verb
	end,
	QUEST_OUTLEVELED = function(result, w)
		local q = QuestIn(result, w, "OUTLEVELED")
		local label = q and q.role == "starts" and L["Starts low level quest:"] or L["Used for low level quest:"]
		return label .. "\n" .. QuestNamed(q, w)
	end,
	QUEST_NOT_FOR_YOU = function(result, w)
		-- The quest nearest to being the player's: the same quest often comes once per race.
		local q
		for _, entry in ipairs(result.quests or {}) do
			if entry.state == "NOT_FOR_YOU" and (not q or (NEAREST[entry.why] or 9) < (NEAREST[q.why] or 9)) then
				q = entry
			end
		end
		w.main = w.main or (q and q.questID)
		local who = q and q.why == "race" and q.race and L["%s-only quest:"]:format(Esc(q.race))
			or q and NOT_FOR_YOU_WHO[q.why] or L["Quest your race or class cannot take:"]
		local text = who .. "\n" .. QuestNamed(q, w)
		if result.action == "VENDOR" then
			text = text .. "\n" .. (result.auction and L["Sell on auction."] or L["Sell to vendor."])
		end
		return text
	end,
	QUEST_COMPLETED = function(result, w)
		local q = QuestIn(result, w, "COMPLETED")
		if q and result.afterWhy == "summon" then
			return (L["Used for summon during completed quest:\n%s\nKeep if you want to summon again."]):format(
				QuestNamed(q, w))
		end
		local first
		local sep = "\n"
		if q then
			first = (L["Quest complete:\n%s"]):format(QuestNamed(q, w))
		else
			sep = " " -- the action goes after the reason, on its line
			q = QuestIn(result, w, "CLOSED")
			first = (L["Cannot complete quest:\n%s\n%s"]):format(QuestNamed(q, w), WHY[q and q.why] or L["It is closed."])
		end
		if result.afterWhy == "oldgear" then
			local verb = result.action == "VENDOR" and L["Sell to vendor."] or L["Throw away."]
			return (L["%s%sLevel %d (low) gear. %s"]):format(first, sep, result.gearLevel or 0, verb)
		end
		if result.afterWhy == "gear" then
			-- Wearable: the player picks, but say what the choices are.
			local choice = (result.sellPrice or 0) > 0 and L["Wear it or sell it."] or L["Wear it or throw it away."]
			return first .. sep .. choice
		end
		if result.afterWhy == "summon" then
			return first .. sep .. L["Keep if you want to summon again."]
		end
		local after = result.auction and "auction" or result.afterWhy or result.action
		return first .. sep .. (AFTER[after] or "")
	end,
	VENDOR_JUNK = function(result)
		if result.auction then
			return L["Grey item. Sell on auction."]
		end
		return L["Grey item. Sell to vendor."]
	end,
	CLASS_QUEST_ITEM = function(result)
		local first = result.classQuestName and (L["Used for class quest:"] .. "\n" .. Esc(result.classQuestName))
			or L["Used for a class quest."]
		return first .. "\n" .. L["Class quest items often cannot be replaced, keep unless certain."]
	end,
	KEY_ITEM = function()
		return L["Key. It may still open something."]
	end,
	LEARNABLE = function()
		return L["Use it to learn."]
	end,
	ALREADY_KNOWN = function(result)
		return result.action == "VENDOR" and L["Already known. Sell to vendor."] or L["Already known. Throw away."]
	end,
	OPEN_IT = function()
		return L["Open it."]
	end,
	CLASS_ITEM = function()
		return L["Class item. Keep it to use."]
	end,
	OTHER_CLASS = function(result, w)
		local f = result.otherClass or {}
		local first = f.classes and L["%s item. Not for your class."]:format(Esc(f.classes)) or L["Not for your class."]
		if result.openQuest then
			return first .. "\n" .. L["A quest you can take asks for it:"] .. "\n" .. QuestNamed(result.openQuest, w)
		end
		if result.action == "VENDOR" then
			return first .. "\n" .. (result.auction and L["Sell on auction."] or L["Sell to vendor."])
		end
		return first
	end,
	HOLIDAY_ITEM = function()
		return L["Holiday item."]
	end,
	NO_QUEST = function(result)
		local f = result.noQuest or {}
		local parts = { L["No quest needs it."] }
		if f.bound then
			parts[#parts + 1] = f.price > 0 and L["Soulbound, a vendor buys it."] or L["Soulbound, vendors pay nothing."]
		else
			parts[#parts + 1] = f.price > 0 and L["A vendor buys it."] or L["Vendors pay nothing."]
		end
		if f.use then
			parts[#parts + 1] = L["It has a use. Keep it if you want that."]
		elseif f.price == 0 then
			parts[#parts + 1] = L["Nothing else to keep it for."]
		end
		return table.concat(parts, "\n")
	end,
	QUEST_REWARD_USE = function(result, w)
		local note = result and ns.Engine.REWARD_NOTES[result.itemID]
		if note then
			return RewardFrom(result, w) .. "\n" .. L[note] -- a reward with its own line (the torch)
		end
		return RewardFrom(result, w) .. "\n" .. L["No quest needs it. Keep it if you use it."]
	end,
	QUEST_REWARD = function(result, w)
		local note = result and ns.Engine.REWARD_NOTES[result.itemID]
		if note then
			return RewardFrom(result, w) .. "\n" .. L[note]
		end
		return RewardFrom(result, w) .. "\n" .. L["No quest needs it."]
	end,
}

-- Text with its first words "from" (plain text, not a pattern) replaced by "to".
local function Swap(text, from, to)
	if text:sub(1, #from) == from then
		return to .. text:sub(#from + 1)
	end
	return text
end

-- The player-facing sentence for a reason code (the code itself when it has none).
function Assess.Sentence(code, result, w)
	local fn = SENTENCES[code]
	return fn and fn(result, w or {}) or code
end

-- " 73.2, 33.6 (walks around, nearest of 3 spots)": a place's coordinates and notes on how
-- far to trust them.
local function Coords(t)
	local notes = {}
	if t.patrols then
		notes[#notes + 1] = L["walks around"] -- the point is the middle of its path
	end
	if t.spotCount and t.nearest then
		notes[#notes + 1] = (L["nearest of %d spots"]):format(t.spotCount)
	elseif t.spotCount then
		notes[#notes + 1] = (L["%d spots"]):format(t.spotCount)
	end
	if t.alsoIn then
		notes[#notes + 1] = L["also in %s"]:format(Esc(t.alsoIn))
	elseif (t.alsoCount or 0) > 1 then
		notes[#notes + 1] = (L["also in %d other zones"]):format(t.alsoCount)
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
	-- No title ("Gadgetzan Water Co."): the name is enough to find them.
	local who = Esc(t.place and (t.name .. ", " .. t.place) or t.name)
	local where = t.zone and (Esc(t.zone) .. Coords(t)) or nil
	if where and InZone(t) then
		where = where .. L[" (you are here)"]
	end
	-- zone: the place name alone, as where starts with it (the verdict list sets it apart).
	return { who, where, zone = where and Esc(t.zone) or nil }
end

-- { "Summons Witherbark Goliath (level 35 elite)", "Arathi Highlands 68.3, 80.7" }. What it
-- drops is left out: the quest it leads to is named in the verdict.
-- With a subject: "Mallet of Zul'Farrak summons Gahz'rilla ...".
local function SummonText(summon, subject)
	local who = summon.npc and ns.QuestData.Here(ns.QuestData.Creature(summon.npc))
	if not who then
		return nil
	end
	local level = who.level and (" " .. (who.elite and L["(level %d elite)"] or L["(level %d)"]):format(who.level)) or ""
	local text = subject and L["%s summons %s"]:format(Esc(subject), Esc(who.name))
		or L["Summons %s"]:format(Esc(who.name))
	local out = { text .. level }
	if who.zone then
		out[#out + 1] = Esc(who.zone) .. Coords(who)
	end
	return out
end

-- For a piece known only through BagsNasty's own list: what the thing it makes summons, or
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
			return { L["Use it to make %s"]:format(Esc(name)) }
		end
	end
	return nil
end

-- What a summoning item from BagsNasty's own list calls up.
function Assess.SummonLine(result)
	local summon = ns.QuestData.Summon(result.itemID)
	return summon and SummonText(summon) or nil
end

-- { "Reward: Gadgetzan Water Co. Care Package", "+ 85s", "+ 6500 XP", "+ 10 Gadgetzan rep" }, or nil.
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
	local parts = {}
	-- What the quest hands out, so a repeatable can be weighed at a glance. Three names at most.
	-- QuestieDB first; for a quest in the log the game itself knows (items, coin, experience).
	local paid = ns.Compat.QuestRewards(t.questID)
	local items = ns.QuestData.RewardItems(t.questID) or (paid and paid.items[1] and paid.items)
	if items then
		local shown = {}
		for i = 1, math.min(#items, 3) do
			shown[i] = Esc(items[i])
		end
		local more = #items > 3 and (" " .. (L["+ %d more"]):format(#items - 3)) or ""
		parts[1] = (L["Reward: %s"]):format(table.concat(shown, ", ") .. more)
	end
	-- What the reward does, when its name says nothing (a libram's Lesser Arcanum).
	local note = ns.Engine.TURNIN_REWARD_NOTES[t.questID]
	if note then
		parts[#parts + 1] = L[note]
	end
	if paid and paid.money > 0 then
		parts[#parts + 1] = "+ " .. ns.Compat.CoinText(paid.money)
	end
	if paid and paid.xp > 0 then
		parts[#parts + 1] = (L["+ %d XP"]):format(paid.xp)
	end
	local rep = q and q.reputationReward
	for _, r in ipairs(type(rep) == "table" and rep or {}) do
		if type(r) == "table" and type(r[1]) == "number" and type(r[2]) == "number" and r[2] > 0 then
			local name = ns.QuestData.FactionName(r[1])
			if name then
				parts[#parts + 1] = (L["+ %d %s rep"]):format(r[2], Esc(name))
			else
				parts[#parts + 1] = (L["+ %d rep"]):format(r[2])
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
Assess.UNKNOWN_TEXT = L["Unknown quest item"]

-- True when any of these groups holds the item.
local function Holds(groups, itemID)
	for _, group in ipairs(groups or {}) do
		if group.itemID == itemID then
			return true
		end
	end
	return false
end

-- For a piece of a quest in the log whose pieces drop in different places (HandData.QUESTS):
-- { "Still needed from:", "Scholomance: Darkmaster Gandling", ..., "Then bring all 3 to:" }, the
-- last one leading into the turn-in lines. nil for other items, and once every piece is in the bags.
function Assess.PiecesLine(result, snapshot)
	local questID = result.logQuest and result.logQuest.questID
	for _, q in ipairs(result.quests or {}) do
		if q.state == "ACTIVE" and ns.QuestData.HandQuest(q.questID) then
			questID = q.questID
		end
	end
	local quest = questID and ns.QuestData.HandQuest(questID)
	if not quest or not snapshot then
		return nil
	end
	local missing, banked = {}, {}
	for _, piece in ipairs(quest.pieces) do
		if not Holds(snapshot.groups, piece.item) then
			local zone = ns.QuestData.ZoneName(piece.zoneID, piece.zone)
			local place = Esc(piece.wing and ("%s (%s)"):format(zone, L[piece.wing]) or zone)
			if not Holds(snapshot.bank and snapshot.bank.groups, piece.item) then
				missing[#missing + 1] = ("%s: %s"):format(place, Esc(piece.boss))
			elseif piece.item ~= result.itemID then
				banked[#banked + 1] = L["In your bank: the one from %s"]:format(place)
			end
		end
	end
	if #missing == 0 and #banked == 0 then
		return nil
	end
	local out = {}
	if #missing > 0 then
		out[1] = L["Still needed from:"]
	end
	for _, list in ipairs({ missing, banked }) do
		for _, line in ipairs(list) do
			out[#out + 1] = line
		end
	end
	out[#out + 1] = L["Then bring all %d to:"]:format(#quest.pieces)
	return out
end

-- What the item's other quests are, as the quest log would put it.
local STATE_WORDS = {
	ACTIVE = L["in your log"],
	OPEN = L["not started"],
	OUTLEVELED = L["not started"],
	COMPLETED = L["quest complete"],
	CLOSED = L["closed"],
	REPEATABLE = L["repeatable"],
	SEASONAL = L["holiday / event"],
}
Assess.MAX_OTHER_QUESTS = 3

-- { "Also used for:", "[45] Errand for Apothecary Zinge (quest complete)", ... } for the
-- quests the sentence does not name, or nil.
function Assess.OtherQuestLines(result, main, w)
	local out, seen, more = {}, {}, 0
	-- Quests your race or class cannot take are left out (they have no state word), and so is
	-- any quest sharing the main quest's name: the same quest for another race or faction.
	for _, q in ipairs(result.quests or {}) do
		if q.questID == main then
			seen[q.name or q.questID] = true
		end
	end
	for _, q in ipairs(result.quests or {}) do
		local words = q.state == "SEASONAL" and q.why and L[q.why] or STATE_WORDS[q.state]
		local key = q.name or q.questID
		if q.questID ~= main and words and not seen[key] then
			seen[key] = true
			if #out < Assess.MAX_OTHER_QUESTS then
				out[#out + 1] = ("%s (%s)"):format(QuestNamed(q, w), words)
			else
				more = more + 1
			end
		end
	end
	if #out == 0 then
		return nil
	end
	if more > 0 then
		out[#out + 1] = (L["+ %d more"]):format(more)
	end
	table.insert(out, 1, main and L["Also used for:"] or L["Used for:"])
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

-- What the tooltip and the verdict list call an item that can be handed in now.
Assess.TURNIN_LABEL = L["Turn in"]
Assess.TURNIN_COLOR = { 1, 0.9, 0.2 } -- the turn-in "?" yellow

-- Everything worth saying about a verdict: { action, label, why = sentence, lines = { ... },
-- ready, turnin }. plain: no color codes (for /bn export).
function Assess.Explain(result, snapshot, plain)
	snapshot = snapshot or ns.snapshot
	local w = { level = snapshot and snapshot.character and snapshot.character.level, color = not plain,
		snapshot = snapshot }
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
	local banked = result.readyTurnin and result.readyTurnin.fromBank
	if result.takeFromBank and not banked then
		Line(L["In bank"])
	end
	-- A quest not yet taken that the item finishes on the spot (a library book): see below.
	local r = result.readyTurnin
	for _, q in ipairs(r and result.quests or {}) do
		if q.questID == r.questID and q.state ~= "ACTIVE" then
			w.deliver = true
		end
	end
	local why = Assess.Sentence(result.decidedBy or result.reasons[1], result, w)
	Line(Assess.MakesLine(result))
	Line(Assess.SummonLine(result))
	Line(Assess.PiecesLine(result, snapshot))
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
	Line(Assess.OtherQuestLines(result, w.main or (result.turnin and result.turnin.questID), w))
	-- Ready to hand in: the tooltip says "Turn in", which is what to do, where the verdict
	-- (Keep, Use or Maybe) only says the item is safe. The verdict itself is unchanged.
	local label = Assess.LABELS[result.action] or result.action
	if ready then
		label = Assess.TURNIN_LABEL
		if w.inLog then
			local lead = banked and L["Take it out of your bank and the quest is ready:"] or L["Quest ready:"]
			why = lead .. "\n" .. w.inLog
		end
		-- Nothing to start first: the NPC below takes it and the quest is done.
		why = Swap(why, L["Needed for unstarted quest:"], L["Hand it in now for:"])
		why = Swap(why, L["Used for low level quest:"], L["Hand it in now for:"])
	end
	return {
		action = result.action,
		label = label,
		why = why,
		lines = lines,
		ready = ready, -- line numbers of the turn-in lines when it can be handed in now
		turnin = ready ~= nil, -- the label is "Turn in"
	}
end

-- Copyable lines for the export, most protective verdict first.
function Assess.ExportLines(snapshot)
	local a = snapshot.assessment
	local lines = {}
	if not a then
		lines[1] = L["No assessment yet."]
		return lines
	end
	local q = a.quest
	if q.state == "building" then
		lines[#lines + 1] = (L["Quest data still loading (%d of %d quests); quest items read Maybe until done."]):format(
			q.position or 0, q.total or 0)
	elseif q.state == "unavailable" then
		lines[#lines + 1] = L["Quest data not available: %s Quest items read Maybe."]:format(L[q.reason or "unknown"])
	end
	local entries = {}
	for _, e in ipairs(a.entries) do
		entries[#entries + 1] = e
	end
	local function Name(e)
		return ns.GroupName(e.group)
	end
	table.sort(entries, function(x, y)
		local rx, ry = ns.Engine.Rank(x.result.action) or 9, ns.Engine.Rank(y.result.action) or 9
		if rx ~= ry then
			return rx < ry
		end
		return Name(x) < Name(y)
	end)
	lines[#lines + 1] = L["verdict | name | count | where | confidence | why"]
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
	lines[#lines + 1] = (L["%d other items have no verdict yet: gear, consumables and materials come later."]):format(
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
	return #parts > 0 and table.concat(parts, ", ") or nil
end


-- -------------------------------------------------------------------- summaries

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
	local text = (p.slots == 1 and L["%d slot to free"] or L["%d slots to free"]):format(p.slots)
	if p.copper > 0 then
		text = L["%s, %s from vendors"]:format(text, ns.Export.Money(p.copper))
	end
	return text
end
