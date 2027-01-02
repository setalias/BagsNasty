-- Mail: what the mail tool would send, to whom, and in which letters. Pure: no game calls, so
-- all of it is tested on its own. MailBox.lua reads the game and sends; MailPanel.lua is the
-- window beside the mailbox.
--
-- The idea: pick a recipient (your bank alt in one click, another alt, a friend, a guild
-- member), tick the kinds of things to send (herbs, ore, cloth, unbound greens...), look at the
-- list, press Send. Everything that is not soulbound is offered, each under its kind. Quest
-- items and whatever BagsNasty says to keep sit in a kind of their own, unticked and folded
-- until the player says otherwise; of a material a quest in the log asks for, that many stay.
--
-- Saved (db.mail). What a character selected is its own:
--   mine["Name-Realm" of the sender] = {      one per character (Mail.Mine)
--     sets["Name-Realm"] = { HERB = true, ... } the kinds selected for that recipient
--     skips["Name-Realm"] = { [itemID] = true }  items left out for that recipient, until put back
--     folded[kind] = true / false               kinds folded shut in the list (else the kind's default)
--     routes = { [kind] = name, ["item:" .. id] = name }  what always goes to whom (Mail.Routes)
--     numbers["Name-Realm"] = { keep, send, gold, goldSend }  the numbers set for that recipient
--                                             (Mail.NumbersFor; "*" = no recipient picked)
--     used["Name-Realm"] = n, tick = n          when each recipient was last used: at most
--                                             Mail.MAX_RECIPIENTS are remembered (Mail.Touch)
--   }
--   sets, skips, folded                       the same three as saved before 1.2, for the whole
--                                             account: each character starts from a copy of them
--   last["Name-Realm" of the sender] = { name, tab } who that character mailed last
--   keep["Name-Realm" of the sender] = { [itemID] = n }  numbers saved before they were per recipient:
--   send["Name-Realm" of the sender] = { [itemID] = n }  each recipient starts from a copy of them
-- The rest is account-wide:
--   bank[realm .. "-" .. faction] = { [name] = true }  the starred alts (one name as text before 1.6.3)
--   hidden[kind] = true                       kinds taken off the list on the Mail settings page
--   friends[realm .. "-" .. faction] = { [name] = { level } }  Battle.net friends seen playing here
--   favs[realm .. "-" .. faction] = { [name] = { classFile, level } }  starred friends and guild members
--   routes[realm .. "-" .. faction] = { ... }  routes saved before they were per character:
--                                             each character there starts from a copy of them
--   goldSend["Name-Realm" of the sender] = n  copper sent / kept, saved before it was per recipient
--   gold["Name-Realm" of the sender] = n      (seeds as keep and send do)
--   goldInCopper = true                       gold/goldSend are copper (before 1.2.1 they were whole gold)
--   manual = true                             this client wants a click for every letter

local _, top = ...
local ns = top.FullSend or top -- its own table when built into BagsNasty (Core.lua)
local L = ns.L

local Mail = {}
ns.Mail = Mail

Mail.PER_LETTER = 12 -- attachments in one letter (the game's ATTACHMENTS_MAX_SEND)

-- The kinds of things to send, in the order shown. on: the usual materials (a recipient never
-- mailed before still starts with nothing selected). folded: starts shut (the player's own folding
-- is remembered after that). Every unbound item lands in one of them.
Mail.CATEGORIES = {
	{ key = "HERB", label = L["Herbs"], on = true },
	{ key = "ORE", label = L["Ore, stone and bars"], on = true },
	{ key = "CLOTH", label = L["Cloth"], on = true },
	{ key = "LEATHER", label = L["Leather"], on = true },
	{ key = "ENCHANT", label = L["Enchanting"], on = true },
	{ key = "GEM", label = L["Gems"], on = true },
	{ key = "ELEMENTAL", label = L["Elemental"], on = true },
	{ key = "COOKING", label = L["Cooking"], on = true },
	{ key = "PARTS", label = L["Engineering parts"], on = true },
	{ key = "OTHER", label = L["Other trade goods"], on = true },
	{ key = "RECIPE", label = L["Recipes"] },
	{ key = "GREEN", label = L["Unbound greens"] },
	{ key = "BLUE", label = L["Unbound blues and better"] },
	{ key = "POTION", label = L["Potions and elixirs"] },
	{ key = "FOOD", label = L["Food and drink"] },
	{ key = "CONSUMABLE", label = L["Other consumables"] },
	{ key = "AUCTION", label = L["Worth selling on auction"] },
	{ key = "GEAR", label = L["Other gear"] },
	{ key = "MISC", label = L["Everything else"] },
	{ key = "JUNK", label = L["Junk"], folded = true },
	{ key = "KEPT", label = L["Quest and Keep items"], folded = true },
}

local CLASS_CONSUMABLE, CLASS_WEAPON, CLASS_GEM, CLASS_ARMOR, CLASS_TRADE, CLASS_ENHANCE, CLASS_RECIPE, CLASS_QUEST =
	0, 2, 3, 4, 7, 8, 9, 12
-- Trade goods subclasses (the game's own numbers).
local TRADE = { [1] = "PARTS", [2] = "PARTS", [3] = "PARTS", [4] = "GEM", [5] = "CLOTH", [6] = "LEATHER",
	[7] = "ORE", [8] = "COOKING", [9] = "HERB", [10] = "ELEMENTAL", [12] = "ENCHANT" }
local POTIONS = { [1] = true, [2] = true, [3] = true } -- potion, elixir, flask
local FOOD = 5

-- Which kind an item is (a key of Mail.CATEGORIES): every item has one. facts:
-- Compat.ItemFacts; auction: BagsNasty says "Sell on auction". Items a verdict holds back are
-- moved to KEPT or JUNK by Mail.Plan, whatever they are.
function Mail.CategoryOf(facts, auction)
	if type(facts) ~= "table" then
		return nil
	end
	local class, sub, quality = facts.classID, facts.subclassID, facts.quality or 1
	if class == CLASS_QUEST then
		return "KEPT"
	elseif quality == 0 then
		return "JUNK"
	elseif class == CLASS_TRADE then
		return TRADE[sub or -1] or "OTHER"
	elseif class == CLASS_GEM then
		return "GEM"
	elseif class == CLASS_RECIPE then
		return "RECIPE"
	elseif class == CLASS_WEAPON or class == CLASS_ARMOR then
		if ns.Engine.Equippable(facts) and quality >= 2 then
			return quality == 2 and "GREEN" or "BLUE"
		end
		return "GEAR"
	elseif class == CLASS_CONSUMABLE then
		-- Potions, food, and the rest: bandages, scrolls, fishing lures and baubles...
		return POTIONS[sub or -1] and "POTION" or (sub == FOOD and "FOOD" or "CONSUMABLE")
	elseif class == CLASS_ENHANCE then
		return "CONSUMABLE" -- sharpening stones, oils, armor kits
	elseif facts.isCraftingReagent == true then
		return "OTHER"
	elseif auction then
		return "AUCTION"
	end
	return "MISC"
end

-- How many of an item (by name) the quests in the log ask for in all. Two quests that both want
-- Linen Cloth need both amounts, so both are counted. 0 when no quest names it.
function Mail.QuestNeed(name, snapshot)
	local log = snapshot and snapshot.questLog
	if type(name) ~= "string" or type(log) ~= "table" then
		return 0
	end
	local lower, total = name:lower(), 0
	for _, quest in ipairs(type(log.quests) == "table" and log.quests or {}) do
		for _, o in ipairs(type(quest.objectives) == "table" and quest.objectives or {}) do
			if type(o.itemName) == "string" and o.itemName:lower() == lower and type(o.need) == "number" and o.need > 0 then
				total = total + o.need
			end
		end
	end
	if total == 0 then
		-- A scan that lists the items but not the quests: the one entry kept by name.
		local wanted = type(log.objectiveItems) == "table" and log.objectiveItems[lower]
		if type(wanted) == "table" and type(wanted.need) == "number" and wanted.need > 0 then
			total = wanted.need
		end
	end
	return total
end

-- How many of an item stay home, by BagsNasty's verdict: 0 (all may go), a number (a quest in
-- the log still asks for that many), or math.huge (BagsNasty would keep all of it: Mail.Plan
-- then lists it under KEPT, or JUNK for Trash). kind: the item's category.
function Mail.HeldBack(result, name, snapshot, kind)
	if not result or not result.action then
		return 0 -- nothing to say about it: an ordinary material or piece of gear
	end
	if result.marked then
		return math.huge -- always keep
	end
	if result.action == "VENDOR" then
		return 0 -- BagsNasty would sell it: nothing here needs it
	end
	if kind == "RECIPE" and result.decidedBy == "LEARNABLE" then
		return 0 -- "learn it" is no reason to hold a recipe the player ticked to send
	end
	-- Keep or Use because a quest in the log asks for it: that many stay, the rest may go.
	local need = Mail.QuestNeed(name, snapshot)
	if need > 0 then
		return need
	end
	return math.huge -- Keep, Use, Maybe, Trash
end

-- The verdict of each carried group: [group] = result.
local function ResultsByGroup(snapshot)
	local out = {}
	for _, e in ipairs(snapshot.assessment and snapshot.assessment.entries or {}) do
		out[e.group] = e.result
	end
	return out
end

-- The stacks of a group that can go in a letter now: in the bags (never the keyring or bank),
-- not soulbound (unknown counts as bound), not locked, with a known count. Biggest first, so a
-- held-back remainder comes off as few stacks as possible.
local function FreeStacks(group)
	local out = {}
	for _, s in ipairs(group.stacks or {}) do
		if (s.location or "bags") == "bags" and s.isBound == false and not s.isLocked and type(s.count) == "number"
			and s.count > 0 then
			out[#out + 1] = s
		end
	end
	table.sort(out, function(a, b)
		if a.count ~= b.count then
			return a.count > b.count
		end
		if a.bag ~= b.bag then
			return a.bag < b.bag
		end
		return a.slot < b.slot
	end)
	return out
end

-- How many of a group sit in the bags, bound or not (what "keep on hand" counts).
local function InBags(group)
	local n = 0
	for _, s in ipairs(group.stacks or {}) do
		if (s.location or "bags") == "bags" and type(s.count) == "number" then
			n = n + s.count
		end
	end
	return n
end

-- Everything the bags hold that could be mailed, kind by kind, and what would go with these
-- picks. picks: { HERB = true, ... }. skip: { [itemID] = true } for items the player left out.
-- hidden: { [kind] = true } for kinds taken off the list (nothing of them is shown or sent).
-- keep: { [itemID] = n } for items this character keeps n of in its bags: only what the bags
-- hold over n goes. Such an item stays listed when nothing goes, so the number can be changed.
-- {
--   categories = { { key, label, picked, state, stacks, rows = { row } } },   only kinds with something
--   slots = { { bag, slot, count, itemID, name, split } },             what goes, in order
--   stacks, letters,                                                   totals of what goes
--   sendable,                                                          stacks of every kind, picked or not
-- }
-- row = { key, itemID, name, quality, icon, count (going), stacks, held (staying for a quest),
--         keep (the number kept on hand), rest (a copy that stays: the send number is used up
--         by the copies listed before it; it goes dim and says nothing), skipped, route (always goes to that
--         other character),
--         mine (always goes to the picked one) }
-- route: { routes = { [kind] = name, ["item:" .. id] = name }, to = the picked recipient,
-- self = this character's own mail name, send = { [itemID] = n } for items of which n go and no
-- more (row.send; it wins over a keep number) }. A routed kind or item always goes to its character,
-- whoever is picked and whatever is ticked (an item's route beats its kind's). What goes to the
-- others is in plan.routed = { { to, slots } }, A to Z; plan.jobs lists every letter run of one
-- Send click (the picked recipient last), plan.allStacks and plan.allLetters total them.
function Mail.Plan(snapshot, picks, skip, hidden, keep, route)
	picks, skip, hidden, keep = picks or {}, skip or {}, hidden or {}, keep or {}
	route = route or {}
	local routes, routed, sends = route.routes or {}, {}, route.send or {}
	local plan = { categories = {}, slots = {}, stacks = 0, letters = 0, sendable = 0, routed = {}, jobs = {},
		allStacks = 0, allLetters = 0 }
	if not snapshot then
		return plan
	end
	local results = ResultsByGroup(snapshot)
	local byKind = {}
	-- One item can sit in several groups (bags and other things that don't stack). Its send or
	-- keep number is for the item, so it is shared out over them in the list's order: what one
	-- group takes is gone for the next.
	local groups = {}
	for i, group in ipairs(snapshot.groups or {}) do
		groups[i] = group
	end
	table.sort(groups, function(a, b)
		return tostring(a.key) < tostring(b.key)
	end)
	local sendLeft, keepLeft = {}, {}
	for _, group in ipairs(groups) do
		local facts, result = group.item, results[group]
		local kind = facts and not group.countUnknown and Mail.CategoryOf(facts, result and result.auction)
		local free = kind and FreeStacks(group) or {}
		if #free > 0 then
			local held = Mail.HeldBack(result, facts.name, snapshot, kind)
			if held == math.huge then
				-- BagsNasty would not part with it. It is still the player's to send: listed
				-- apart, under a kind that starts unticked.
				kind, held = (result.action == "DISCARD") and "JUNK" or "KEPT", 0
			end
			local freeCount = 0
			for _, s in ipairs(free) do
				freeCount = freeCount + s.count
			end
			local going = math.min(freeCount, (group.count or 0) - held)
			local keepN = type(keep[group.itemID]) == "number" and keep[group.itemID] > 0 and keep[group.itemID] or nil
			local sendN = sends[group.itemID]
			sendN = type(sendN) == "number" and sendN > 0 and sendN or nil
			local rest -- true for a copy left behind because the send number is already used up
			if sendN then
				local left = sendLeft[group.itemID] or sendN
				rest = left <= 0
				keepN, going = nil, math.min(going, left)
				sendLeft[group.itemID] = left - going
			elseif keepN then
				local carried = InBags(group)
				local stays = math.min(keepLeft[group.itemID] or keepN, carried)
				keepLeft[group.itemID] = (keepLeft[group.itemID] or keepN) - stays
				going = math.max(math.min(going, carried - stays), 0)
			end
			if going > 0 or (keepN and going == 0) or rest then
				local row = {
					key = group.key, itemID = group.itemID, name = facts.name, quality = facts.quality,
					icon = free[1].icon, count = going, stacks = 0, slots = {},
					held = held > 0 and held < math.huge and held or nil,
					keep = keepN,
					send = sendN,
					rest = rest or nil,
					skipped = skip[group.itemID] == true,
				}
				local left = going
				for _, s in ipairs(free) do
					if left <= 0 then
						break
					end
					local take = math.min(s.count, left)
					left = left - take
					row.stacks = row.stacks + 1
					row.slots[#row.slots + 1] = { bag = s.bag, slot = s.slot, count = take, itemID = group.itemID,
						name = facts.name, split = take < s.count }
				end
				byKind[kind] = byKind[kind] or {}
				table.insert(byKind[kind], row)
			end
		end
	end
	for _, def in ipairs(Mail.CATEGORIES) do
		local rows = not hidden[def.key] and byKind[def.key]
		if rows then
			table.sort(rows, function(a, b)
				if a.name ~= b.name then
					return a.name < b.name
				end
				return a.key < b.key
			end)
			local cat = { key = def.key, label = def.label, picked = picks[def.key] == true, rows = rows, stacks = 0 }
			cat.route = routes[def.key] ~= route.self and routes[def.key] or nil
			local out, some = 0, 0 -- rows left out, rows with something to send (to the picked one)
			for _, row in ipairs(rows) do
				local dest = routes[Mail.RouteKey(row.itemID)] or routes[def.key]
				if dest == route.self then
					dest = nil -- on the character it is routed to: nothing to do
				end
				if dest and dest == route.to then
					row.mine, row.skipped = true, false
				elseif dest then
					row.route = dest
				end
				cat.stacks = cat.stacks + row.stacks
				plan.sendable = plan.sendable + row.stacks
				local into
				if row.route then
					routed[dest] = routed[dest] or {}
					into = routed[dest]
				else
					some = some + (row.stacks > 0 and 1 or 0)
					out = out + ((row.skipped and row.stacks > 0) and 1 or 0)
					into = (row.mine or (cat.picked and not row.skipped)) and plan.slots or nil
					if row.stacks > 0 and not row.mine and not cat.picked then
						out = out + (row.skipped and 0 or 1)
					end
				end
				for _, slot in ipairs(into and row.slots or {}) do
					into[#into + 1] = slot
				end
			end
			-- "all": everything in it goes; "some": ticked, with items left out; "none": nothing goes.
			cat.state = out == some and "none" or (out > 0 and "some" or "all")
			plan.categories[#plan.categories + 1] = cat
		end
	end
	plan.stacks = #plan.slots
	plan.letters = math.ceil(plan.stacks / Mail.PER_LETTER)
	local names = {}
	for name in pairs(routed) do
		names[#names + 1] = name
	end
	table.sort(names)
	for _, name in ipairs(names) do
		plan.routed[#plan.routed + 1] = { to = name, slots = routed[name] }
		plan.jobs[#plan.jobs + 1] = plan.routed[#plan.routed]
	end
	-- The picked recipient comes last: spare gold rides in the final letter, after all postage.
	if route.to and plan.stacks > 0 then
		plan.jobs[#plan.jobs + 1] = { to = route.to, slots = plan.slots, picked = true }
	end
	for _, run in ipairs(plan.jobs) do
		plan.allStacks = plan.allStacks + #run.slots
		plan.allLetters = plan.allLetters + math.ceil(#run.slots / Mail.PER_LETTER)
	end
	return plan
end

-- Splits what goes into letters of at most twelve: { { slot, ... }, ... }.
function Mail.Letters(slots)
	local letters = {}
	for i, slot in ipairs(slots or {}) do
		local n = math.floor((i - 1) / Mail.PER_LETTER) + 1
		letters[n] = letters[n] or {}
		table.insert(letters[n], slot)
	end
	return letters
end

-- A letter's subject: its first item, and how many other stacks ride along.
function Mail.Subject(letter)
	local first = letter[1] and letter[1].name or L["Items"]
	if #letter <= 1 then
		return first
	end
	return (L["%s and %d more"]):format(first, #letter - 1)
end

-- A letter with only coins: the amount as its subject ("125g 30s 0c"), so the inbox shows it.
function Mail.GoldSubject(copper)
	local Kit = LibStub and LibStub("ForeverKit-1", true)
	if type(copper) == "number" and copper > 0 and Kit and Kit.MoneyText then
		return Kit.MoneyText(copper)
	end
	return L["Gold"]
end

-- ----------------------------------------------------------------- saved picks

-- db.mail, made on first use.
function Mail.DB()
	local db = ns.db
	if not db then
		return { bank = {}, sets = {}, skips = {}, last = {}, folded = {}, hidden = {}, keep = {}, favs = {},
			routes = {}, gold = {}, friends = {}, send = {}, mine = {}, goldSend = {} }
	end
	if type(db.mail) ~= "table" then
		db.mail = {}
	end
	for _, key in ipairs({ "bank", "sets", "skips", "last", "folded", "hidden", "keep", "favs", "routes", "gold",
		"friends", "send", "mine", "goldSend" }) do
		if type(db.mail[key]) ~= "table" then
			db.mail[key] = {}
		end
	end
	if not db.mail.goldInCopper then
		-- Saved before silver and copper counted: whole gold, now copper.
		for _, key in ipairs({ "gold", "goldSend" }) do
			for who, n in pairs(db.mail[key]) do
				db.mail[key][who] = tonumber(n) and math.floor(tonumber(n) * 10000) or nil
			end
		end
		db.mail.goldInCopper = true
	end
	return db.mail
end

-- ----------------------------------------------------------------- money typed in

-- What each coin word or letter means: gold, silver or copper. The game's own symbols come
-- first (German writes copper "k"), then the usual English, French and Spanish ones.
local function CoinWords()
	local words = {}
	local function Add(symbol, copper)
		if type(symbol) == "string" and symbol ~= "" then
			words[symbol:lower()] = copper
		end
	end
	for symbol, copper in pairs({ g = 10000, s = 100, c = 1, k = 1, po = 10000, pa = 100, pc = 1, o = 10000,
		p = 100 }) do
		Add(symbol, copper)
	end
	Add(_G.GOLD_AMOUNT_SYMBOL, 10000)
	Add(_G.SILVER_AMOUNT_SYMBOL, 100)
	Add(_G.COPPER_AMOUNT_SYMBOL, 1)
	return words
end

-- Money typed in the number box, as copper: "70s", "1g 20s", "5c", "1g20s5c"; a bare number is
-- gold ("12", "1.5"). nil when it cannot be read; empty text is nil too.
function Mail.ParseMoney(text)
	text = type(text) == "string" and text:lower():gsub(",", "."):gsub("^%s+", ""):gsub("%s+$", "") or ""
	if text == "" then
		return nil
	end
	local bare = tonumber(text)
	if bare then
		return bare >= 0 and math.floor(bare * 10000 + 0.5) or nil
	end
	local words, copper, rest = CoinWords(), 0, text
	for number, word in text:gmatch("(%d+)%s*(%a+)") do
		local each = words[word]
		if not each then
			return nil
		end
		copper = copper + tonumber(number) * each
	end
	rest = rest:gsub("%d+%s*%a+", ""):gsub("%s", "")
	if rest ~= "" or not text:find("%d") then
		return nil
	end
	return copper
end

-- The three coin boxes (gold, silver, copper) as copper; nil when all three are empty.
function Mail.CoinsCopper(g, s, c)
	local function N(text)
		return tonumber(type(text) == "string" and text:match("^%s*(%d+)%s*$") or text)
	end
	local gold, silver, copper = N(g), N(s), N(c)
	if not gold and not silver and not copper then
		return nil
	end
	return (gold or 0) * 10000 + (silver or 0) * 100 + (copper or 0)
end

-- Copper split for the three coin boxes, as text: zero coins stay empty, an amount of 0 shows in
-- the gold box, nil leaves all three empty.
function Mail.CoinsOf(copper)
	copper = tonumber(copper)
	if not copper then
		return "", "", ""
	elseif copper <= 0 then
		return "0", "", ""
	end
	local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, math.floor(copper) % 100
	local function T(n)
		return n > 0 and tostring(n) or ""
	end
	return T(g), T(s), T(c)
end

-- Copper as plain text to type over ("1g 20s", "70s", "5c"), zero coins left out; the game's coin
-- letters where it has them.
function Mail.MoneyInput(copper)
	copper = math.floor(tonumber(copper) or 0)
	local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	local parts = {}
	for _, coin in ipairs({ { g, _G.GOLD_AMOUNT_SYMBOL or "g" }, { s, _G.SILVER_AMOUNT_SYMBOL or "s" },
		{ c, _G.COPPER_AMOUNT_SYMBOL or "c" } }) do
		if coin[1] > 0 then
			parts[#parts + 1] = coin[1] .. coin[2]
		end
	end
	return #parts > 0 and table.concat(parts, " ") or "0"
end

-- What a character keeps on hand: { [itemID] = n }, saved per sending character ("Name-Realm").
function Mail.KeepFor(senderKey)
	local keep = Mail.DB().keep
	senderKey = senderKey or "?"
	if type(keep[senderKey]) ~= "table" then
		keep[senderKey] = {}
	end
	return keep[senderKey]
end

-- How many of an item a character sends at a time: { [itemID] = n }, saved per sending character.
function Mail.SendFor(senderKey)
	local send = Mail.DB().send
	senderKey = senderKey or "?"
	if type(send[senderKey]) ~= "table" then
		send[senderKey] = {}
	end
	return send[senderKey]
end

-- A copy of a saved table, tables inside it copied too.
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

-- What one character selected: { sets, skips, folded }, saved per sending character. A
-- character seen for the first time starts from a copy of what was saved for the whole account
-- before selections were kept per character. Without a key (the character's name is not known
-- yet) it is the account's own tables.
function Mail.Mine(senderKey)
	local db = Mail.DB()
	if not senderKey then
		return db
	end
	local mine = db.mine[senderKey]
	if type(mine) ~= "table" then
		mine = { sets = Copy(db.sets), skips = Copy(db.skips), folded = Copy(db.folded) }
		db.mine[senderKey] = mine
	end
	for _, key in ipairs({ "sets", "skips", "folded" }) do
		if type(mine[key]) ~= "table" then
			mine[key] = {}
		end
	end
	return mine
end

-- True when a kind is folded shut in the list: as this character left it, else the kind's default.
function Mail.Folded(key, senderKey)
	local saved = Mail.Mine(senderKey).folded[key]
	if saved ~= nil then
		return saved == true
	end
	for _, def in ipairs(Mail.CATEGORIES) do
		if def.key == key then
			return def.folded == true
		end
	end
	return false
end

-- Folds a kind shut or open, remembered for the character.
function Mail.SetFolded(key, folded, senderKey)
	Mail.Mine(senderKey).folded[key] = folded and true or false
end

-- What was saved for "Name-?" (before the surname was known) moves to the full "Name-Surname".
function Mail.Adopt(saved, recipientKey)
	local first = Mail.SplitKey(recipientKey)
	local old = first and (first .. "-?")
	if old and old ~= recipientKey and saved[recipientKey] == nil and saved[old] ~= nil then
		saved[recipientKey], saved[old] = saved[old], nil
	end
end

-- How many recipients one character remembers (selected kinds, items left out, numbers). Past
-- that, the one it used longest ago is forgotten first.
Mail.MAX_RECIPIENTS = 50

-- Marks a recipient as just used by a character, and forgets the recipient used longest ago once
-- more than Mail.MAX_RECIPIENTS are remembered. Recipients saved before this was counted are the
-- oldest.
function Mail.Touch(mine, recipientKey)
	if type(mine.used) ~= "table" then
		mine.used = {}
	end
	mine.tick = (tonumber(mine.tick) or 0) + 1
	mine.used[recipientKey] = mine.tick
	local tables = { mine.sets, mine.skips, type(mine.numbers) == "table" and mine.numbers or {} }
	local known, count = {}, 0
	for _, saved in ipairs(tables) do
		for key in pairs(saved) do
			if key ~= "*" and not known[key] then
				known[key], count = true, count + 1
			end
		end
	end
	while count > Mail.MAX_RECIPIENTS do
		local oldest, at
		for key in pairs(known) do
			local when = tonumber(mine.used[key]) or 0
			if not at or when < at or (when == at and key < oldest) then
				oldest, at = key, when
			end
		end
		for _, saved in ipairs(tables) do
			saved[oldest] = nil
		end
		mine.used[oldest], known[oldest], count = nil, nil, count - 1
	end
	for key in pairs(mine.used) do
		if not known[key] then
			mine.used[key] = nil
		end
	end
end

-- The numbers a character set for one recipient ("Name-Realm"): { keep = { [itemID] = n }, send =
-- { [itemID] = n }, gold = copper kept, goldSend = copper sent }. Saved, so setting a number writes
-- straight into it. A recipient seen for the first time starts from a copy of what the character
-- set before numbers were kept per recipient (Mail.KeepFor, Mail.SendFor, gold, goldSend). Without
-- a recipient it is the character's own record ("*"), started the same way.
function Mail.NumbersFor(recipientKey, senderKey)
	local db = Mail.DB()
	local mine = Mail.Mine(senderKey)
	if type(mine.numbers) ~= "table" then
		mine.numbers = {}
	end
	local key = recipientKey or "*"
	if recipientKey then
		Mail.Adopt(mine.numbers, recipientKey)
	end
	local numbers = mine.numbers[key]
	if type(numbers) ~= "table" then
		local who = senderKey or "?"
		numbers = { keep = Copy(db.keep[who]), send = Copy(db.send[who]), gold = tonumber(db.gold[who]),
			goldSend = tonumber(db.goldSend[who]) }
		mine.numbers[key] = numbers
	end
	for _, part in ipairs({ "keep", "send" }) do
		if type(numbers[part]) ~= "table" then
			numbers[part] = {}
		end
	end
	if recipientKey and senderKey then
		Mail.Touch(mine, recipientKey)
	end
	return numbers
end

-- The items left out for a recipient ("Name-Realm"): { [itemID] = true }, saved, so an item
-- unticked once stays home on every later visit until it is ticked again.
function Mail.SkipsFor(recipientKey, senderKey)
	local skips = Mail.Mine(senderKey).skips
	Mail.Adopt(skips, recipientKey)
	if type(skips[recipientKey]) ~= "table" then
		skips[recipientKey] = {}
	end
	if senderKey then
		Mail.Touch(Mail.Mine(senderKey), recipientKey)
	end
	return skips[recipientKey]
end

-- The kinds selected for a recipient ("Name-Realm"): what was selected last time, else nothing
-- (a recipient this character never mailed starts with nothing going). The table is saved, so
-- selecting writes straight into it.
function Mail.PicksFor(recipientKey, senderKey)
	local sets = Mail.Mine(senderKey).sets
	Mail.Adopt(sets, recipientKey)
	if type(sets[recipientKey]) ~= "table" then
		local picks = {}
		for _, def in ipairs(Mail.CATEGORIES) do
			picks[def.key] = false
		end
		sets[recipientKey] = picks
	end
	if senderKey then
		Mail.Touch(Mail.Mine(senderKey), recipientKey)
	end
	return sets[recipientKey]
end

-- The key the starred alts are saved under: realm and faction ("?" without realm names).
local function BankKey(me)
	return (me.realm or "?") .. "-" .. (me.faction or "?")
end

-- Battle.net friends seen playing here, for this realm and faction: { [name] = { level } }. The
-- game only names a Battle.net friend's character while they are online, so the names are kept
-- to list them when they are not.
function Mail.SeenFriends(me)
	local seen = Mail.DB().friends
	local key = BankKey(me)
	if type(seen[key]) ~= "table" then
		seen[key] = {}
	end
	return seen[key]
end

-- The key an item's route is saved under.
function Mail.RouteKey(itemID)
	return "item:" .. tostring(itemID)
end

-- What always goes to whom from this character: { [kind] = name, ["item:" .. id] = name }.
-- Saved per character (in Mail.Mine); a character seen for the first time starts from a copy of
-- what its realm and faction had before routes were kept per character. Without the character's
-- name (not known yet) it is the realm and faction's shared table. Setting a route writes
-- straight into it.
function Mail.Routes(me)
	local db = Mail.DB()
	local key = BankKey(me)
	if me.key then
		local mine = Mail.Mine(me.key)
		if type(mine.routes) ~= "table" then
			mine.routes = Copy(type(db.routes[key]) == "table" and db.routes[key] or {})
		end
		return mine.routes
	end
	if type(db.routes[key]) ~= "table" then
		db.routes[key] = {}
	end
	return db.routes[key]
end

-- The starred friends and guild members of this realm and faction, A to Z: { { name, classFile,
-- level, fav = true } }. Shared by every character there.
function Mail.Favorites(me)
	local out = {}
	local saved = Mail.DB().favs[BankKey(me)]
	for name, who in pairs(type(saved) == "table" and saved or {}) do
		if name ~= me.name and name ~= me.full then
			who = type(who) == "table" and who or {}
			out[#out + 1] = { name = name, classFile = who.classFile, level = who.level, fav = true }
		end
	end
	table.sort(out, function(a, b)
		return a.name < b.name
	end)
	return out
end

-- True when a name is starred as a favorite.
function Mail.IsFavorite(me, name)
	local saved = Mail.DB().favs[BankKey(me)]
	return type(saved) == "table" and saved[name] ~= nil
end

-- Stars a person as a favorite, or takes the star off. person: { name, classFile, level }.
function Mail.ToggleFavorite(me, person)
	local favs = Mail.DB().favs
	local key = BankKey(me)
	if type(favs[key]) ~= "table" then
		favs[key] = {}
	end
	if favs[key][person.name] then
		favs[key][person.name] = nil
	else
		favs[key][person.name] = { classFile = person.classFile, level = person.level }
	end
	return favs[key][person.name] ~= nil
end

-- The starred alts of this realm and faction: { [name] = true }, as many as the player likes.
function Mail.StarredAlts(me)
	if not me then
		return {}
	end
	local bank = Mail.DB().bank
	local key = BankKey(me)
	if bank[key] == nil and me.realm == nil then
		-- An early version took the character's surname for the realm: that star still counts.
		for old, saved in pairs(bank) do
			if old:match("%-(.*)$") == (me.faction or "?") then
				bank[key], bank[old] = saved, nil
				break
			end
		end
	end
	if type(bank[key]) == "string" then
		bank[key] = { [bank[key]] = true } -- saved when only one alt could wear the star
	elseif type(bank[key]) ~= "table" then
		bank[key] = {}
	end
	return bank[key]
end

-- Stars an alt, or takes its star off; the other alts keep theirs. name: the alt's mail name;
-- first: its first name, which an older star may have saved instead. Returns true when starred now.
function Mail.ToggleAlt(me, name, first)
	local stars = Mail.StarredAlts(me)
	local favs = Mail.DB().favs[BankKey(me)]
	favs = type(favs) == "table" and favs or {} -- starred on the Guild or Friends tab before
	local hyphened = name:gsub(" ", "-", 1)
	local starred = false
	for _, form in ipairs({ name, hyphened, first }) do
		starred = starred or stars[form] ~= nil or favs[form] ~= nil
		stars[form], favs[form] = nil, nil
	end
	if not starred then
		stars[name] = true
	end
	return not starred
end

-- The starred alt this character used last (A to Z before any was used), or nil without a star.
-- alts: Mail.Alts.
function Mail.DefaultAlt(alts, me)
	local used = me.key and Mail.Mine(me.key).used
	used = type(used) == "table" and used or {}
	local best, at
	for _, alt in ipairs(alts) do
		local when = tonumber(used[Mail.RecipientKey(alt.name, me)]) or 0
		if alt.starred and (not best or when > at) then
			best, at = alt, when
		end
	end
	return best
end

-- Forever has no realms: a character is "First Surname", and mail wants both ("Please enter a
-- full character name" otherwise). Saved keys and some of the game's lists write it
-- "First-Surname"; this gives the form mail takes and the window shows. With real realms a name
-- stays as it is.
function Mail.Display(name, me)
	if type(name) == "string" and me and me.realm == nil then
		return (name:gsub("%-", " ", 1))
	end
	return name
end

-- True when mail can be addressed to this name: anywhere with realms, and on Forever only a
-- name with both parts.
function Mail.Complete(name, me)
	return type(name) == "string" and name ~= "" and (me.realm ~= nil or name:find(" ", 1, true) ~= nil)
end

-- A name typed into the search box, as mail wants it ("cora nerr" -> "Cora Nerr"), or nil when it
-- is not a whole name (Mail.Complete) or holds anything but letters.
function Mail.Typed(text, me)
	text = type(text) == "string" and text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ") or ""
	if text == "" or text:find("[%d%p]") or not Mail.Complete(text, me) then
		return nil
	end
	local _, spaces = text:gsub(" ", "")
	if spaces > 1 or (me.realm ~= nil and spaces > 0) then
		return nil
	end
	return (text:gsub("(%S)(%S*)", function(first, rest)
		return first:upper() .. rest:lower()
	end))
end

-- The key a recipient's choices are saved under: "Name-Realm", on Forever "First-Surname".
function Mail.RecipientKey(name, me)
	if me.realm == nil then
		name = name:gsub(" ", "-", 1)
	end
	return name:find("-", 1, true) and name or (name .. "-" .. (me.realm or "?"))
end

-- ----------------------------------------------------------------- recipients

-- "Name", "Realm" from "Name-Realm" (character names hold no hyphen; realm names may).
function Mail.SplitKey(key)
	if type(key) ~= "string" then
		return nil
	end
	local name, realm = key:match("^([^%-]+)%-(.+)$")
	return name, realm
end

-- Your other characters on this realm who ran FullSend, the starred ones first, then A to Z.
-- chars: db.chars; me: { name, realm, faction, key }. Where the client does not name the realm (keys
-- read "Name-?", me.realm is nil), every saved character counts as being on it. A character of the other
-- faction is left out;
-- one whose faction was never saved (not logged in since this tool arrived) is listed.
-- { { name, first, classFile, level, starred } }
function Mail.Alts(chars, me)
	local out = {}
	local stars = Mail.StarredAlts(me)
	for key, record in pairs(chars or {}) do
		local first, realm = Mail.SplitKey(key)
		local who = type(record) == "table" and type(record.who) == "table" and record.who or {}
		local here = realm == me.realm or realm == "?" or me.realm == nil
		if first and here and key ~= me.key and not (realm == "?" and first == me.name)
			and (who.faction == nil or me.faction == nil or who.faction == me.faction) then
			-- No realms (Forever): the key holds the full name once the character logged in with
			-- this version; before that only the first name is known (and mail cannot reach it).
			local name = (me.realm == nil and realm ~= "?") and Mail.Display(key, me) or first
			out[#out + 1] = { name = name, first = first, classFile = who.classFile, level = who.level,
				starred = (stars[name] or stars[first] or stars[key]) == true or Mail.IsFavorite(me, name) }
		end
	end
	table.sort(out, function(a, b)
		if a.starred ~= b.starred then
			return a.starred
		end
		return a.name < b.name
	end)
	return out
end

-- The rows of a list whose name contains what was typed (any case). Empty text: all of them.
function Mail.Filter(list, text)
	text = type(text) == "string" and text:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
	if text == "" then
		return list
	end
	local out = {}
	for _, row in ipairs(list) do
		if row.name:lower():find(text, 1, true) then
			out[#out + 1] = row
		end
	end
	return out
end

-- A realm name as mail addresses write it: no spaces, hyphens or apostrophes.
local function RealmWord(realm)
	return (realm:gsub("[%s%-']", ""))
end

-- Tidies a list read from the game (friends, guild) for this realm: names from another realm
-- and your own go, "Name-ThisRealm" becomes "Name", doubles go, online first, then A to Z.
-- A row may carry its realm apart (row.realm). On Forever (no realms) what comes after a
-- hyphen is the surname: the name becomes "First Surname", the form mail takes.
function Mail.Tidy(list, me)
	local out, seen = {}, {}
	local home = me.realm and RealmWord(me.realm) or nil
	for _, row in ipairs(list or {}) do
		local name, realm = row.name, row.realm
		if type(name) == "string" and name:find("-", 1, true) then
			name, realm = Mail.SplitKey(name)
		end
		realm = type(realm) == "string" and realm ~= "" and realm or nil
		local here = realm == nil or home == nil or RealmWord(realm) == home
		if type(name) == "string" and name ~= "" and home == nil and realm then
			name = name .. " " .. realm -- no realms here: this is the surname, and part of the name
		end
		local mine = name == me.name or name == me.full
		if type(name) == "string" and name ~= "" and here and not mine and not seen[name] then
			seen[name] = true
			out[#out + 1] = { name = name, classFile = row.classFile, level = row.level, online = row.online == true }
		end
	end
	table.sort(out, function(a, b)
		if a.online ~= b.online then
			return a.online
		end
		return a.name < b.name
	end)
	return out
end
