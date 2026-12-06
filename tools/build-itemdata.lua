-- Builds ItemData.lua, Bags Nasty's own item list, from a /bn harvest.
--
--   lua5.1 tools/build-itemdata.lua <path to SavedVariables/BagsNasty.lua> > ItemData.lua
--
-- The harvest is what the Forever client itself says about each item. This keeps only the
-- relations QuestieDB does not have: items you use to make another item (map fragments joined
-- into a treasure map, doll pieces attached into a doll). At runtime the product's quests then
-- speak for its pieces, and only when QuestieDB knows nothing about the piece itself.
-- Only BagsNastyHarvest is read; nothing else in the saved variables file is used.

local path = assert(arg[1], "usage: lua5.1 tools/build-itemdata.lua <BagsNasty.lua>")
local env = {}
local chunk = assert(loadfile(path))
setfenv(chunk, env)
chunk()
local h = assert(env.BagsNastyHarvest, "no BagsNastyHarvest in " .. path)
local items = assert(h.items, "harvest has no items")

-- Products the client's text does not name, checked by hand: [spellID] = product itemID.
local MANUAL = {
	[11438] = 9254, -- Join Map Fragments: Cuergo's Treasure Map
}

-- Summoning items, checked by hand against the client's Use: text and QuestieDB's Forever data:
-- [itemID] = { npc = the creature it summons, drops = the item that creature drops for a quest }.
local SUMMONS = {
	-- "Strike the gong inside the Witherbark's den": Witherbark Goliath, whose Goliath's
	-- Wristguards start The Giant in the Den.
	[216483] = { npc = 218032, npcName = "Witherbark Goliath", drops = 253711, dropsName = "Goliath's Wristguards" },
	-- "Gong Zul'Farrak Gong": the Mallet of Zul'Farrak (made from the Sacred Mallet) rings the
	-- gong in Zul'Farrak and calls up Gahz'rilla, whose Electrified Scale is for quest Gahz'rilla.
	[9240] = { npc = 7273, npcName = "Gahz'rilla", drops = 8707, dropsName = "Gahz'rilla's Electrified Scale" },
	-- Silithus, the Abyssal Council: a Crest, Signet or Scepter of Beckoning is used at a wind stone
	-- to summon a Templar, Duke or Lord, who drops an Abyssal Crest, Signet or Scepter for Bor
	-- Wildmane's quests in Cenarion Hold (Abyssal Crests/Signets/Scepters).
	[20416] = { npc = 15209, npcName = "Crimson Templar", drops = 20513, dropsName = "Abyssal Crest" }, -- Crest of Beckoning: Fire
	[20418] = { npc = 15212, npcName = "Hoary Templar", drops = 20513, dropsName = "Abyssal Crest" }, -- Crest of Beckoning: Thunder
	[20419] = { npc = 15307, npcName = "Earthen Templar", drops = 20513, dropsName = "Abyssal Crest" }, -- Crest of Beckoning: Stone
	[20420] = { npc = 15211, npcName = "Azure Templar", drops = 20513, dropsName = "Abyssal Crest" }, -- Crest of Beckoning: Water
	[20432] = { npc = 15206, npcName = "The Duke of Cynders", drops = 20514, dropsName = "Abyssal Signet" }, -- Signet of Beckoning: Fire
	[20433] = { npc = 15220, npcName = "The Duke of Zephyrs", drops = 20514, dropsName = "Abyssal Signet" }, -- Signet of Beckoning: Thunder
	[20435] = { npc = 15208, npcName = "The Duke of Shards", drops = 20514, dropsName = "Abyssal Signet" }, -- Signet of Beckoning: Stone
	[20436] = { npc = 15207, npcName = "The Duke of Fathoms", drops = 20514, dropsName = "Abyssal Signet" }, -- Signet of Beckoning: Water
	[20447] = { npc = 15203, npcName = "Prince Skaldrenox", drops = 20515, dropsName = "Abyssal Scepter" }, -- Scepter of Beckoning: Fire
	[20448] = { npc = 15204, npcName = "High Marshal Whirlaxis", drops = 20515, dropsName = "Abyssal Scepter" }, -- Scepter of Beckoning: Thunder
	[20449] = { npc = 15205, npcName = "Baron Kazum", drops = 20515, dropsName = "Abyssal Scepter" }, -- Scepter of Beckoning: Stone
	[20450] = { npc = 15305, npcName = "Lord Skwol", drops = 20515, dropsName = "Abyssal Scepter" }, -- Scepter of Beckoning: Water
}

local function UseLine(item)
	for _, line in ipairs(item.lines or {}) do
		local use = line:match("^Use: (.*)")
		if use then
			return use
		end
	end
	return nil
end

local function StartsQuest(item)
	for _, line in ipairs(item.lines or {}) do
		if line == "This Item Begins a Quest" then
			return true
		end
	end
	return false
end

-- Name to item ID. When two items share a name, prefer a quest item, then one that starts a
-- quest, then the lowest ID.
local byName = {}
local function Better(a, b)
	local ia, ib = items[a], items[b]
	local qa, qb = ia.classID == 12, ib.classID == 12
	if qa ~= qb then
		return qa
	end
	local sa, sb = StartsQuest(ia), StartsQuest(ib)
	if sa ~= sb then
		return sa
	end
	return a < b
end
for id, item in pairs(items) do
	local name = item.name
	if name and (not byName[name] or Better(id, byName[name])) then
		byName[name] = id
	end
end

local function Lookup(name)
	if not name then
		return nil
	end
	name = name:gsub("^an? ", ""):gsub("^the ", ""):gsub("[%.,!]+$", "")
	return byName[name]
end

-- A Darkmoon card ("Three of Elementals") makes its suit's deck ("Elementals Deck"). Old and new
-- card sets share suit names, so the deck must be filed the same way as the card.
local CARD_RANKS = { Ace = true, Two = true, Three = true, Four = true, Five = true, Six = true, Seven = true,
	Eight = true }
local function Deck(item)
	local rank, suit = (item.name or ""):match("^(%a+) of (%a+)$")
	if not rank or not CARD_RANKS[rank] then
		return nil
	end
	local best
	for deckID, deck in pairs(items) do
		if deck.name == suit .. " Deck" and deck.classID == item.classID and (not best or deckID < best) then
			best = deckID
		end
	end
	return best
end

-- Forever's supply crates: a "Waylaid Crate: Expert Ore", once filled, becomes a "Sealed Expert
-- Crate" that the trade representative takes. Lowest item ID of that name.
local CRATE_TIERS = { "Apprentice", "Journeyman", "Expert", "Artisan", "Elite" }
local function FirstNamed(name)
	local best
	for otherID, other in pairs(items) do
		if other.name == name and (not best or otherID < best) then
			best = otherID
		end
	end
	return best
end
local function SealedCrate(item)
	local name = item.name or ""
	if not name:find("^Waylaid Crate: ") then
		return nil
	end
	for _, tier in ipairs(CRATE_TIERS) do
		if name:find(tier, 1, true) then
			return FirstNamed("Sealed " .. tier .. " Crate")
		end
	end
	return nil
end

-- The item a piece makes, from its spell name or its "Use:" text.
local function Product(id, item)
	if item.spellID and MANUAL[item.spellID] then
		return MANUAL[item.spellID], "manual"
	end
	local deck = Deck(item)
	if deck then
		return deck, "card"
	end
	local crate = SealedCrate(item)
	if crate then
		return crate, "crate"
	end
	-- The Beckoning scrolls say Air and Earth; the items they make are Thunder and Stone.
	local spell = (item.spell or ""):gsub("(of Beckoning): Air$", "%1: Thunder"):gsub("(of Beckoning): Earth$", "%1: Stone")
	local found = Lookup(spell:match("^Create (.+)$")) or Lookup(spell:match("^Combine (.+)$"))
	if found then
		return found, "spell"
	end
	local use = UseLine(item)
	if not use then
		return nil
	end
	-- A set of pieces whose spell is named after the set ("Combine the Ace through Eight of
	-- Beasts to complete the set": Beasts Deck). Only for pieces that say they combine, since
	-- many ordinary spells share a name with an item.
	if use:find("[Cc]ombine") then
		found = Lookup(spell)
		if found then
			return found, "spell"
		end
	end
	-- "Bind pages 5-8 into Chapter 2 of the Shredder Operating Manual."
	local chapter, book = use:match("into (Chapter %w+) of the ([^%.]+)%.")
	if chapter then
		found = Lookup(book .. " - " .. chapter)
		if found then
			return found, "use"
		end
	end
	for _, pattern in ipairs({
		"into an? ([^%.]+)%.",
		"into ([^%.]+)%.",
		"to form the ([^%.]+)%.",
		"to create an? ([^%.:]+)",
	}) do
		found = Lookup(use:match(pattern))
		if found then
			return found, "use"
		end
	end
	return nil
end

local makes, names, count = {}, {}, 0
local ids = {}
for id in pairs(items) do
	ids[#ids + 1] = id
end
table.sort(ids)
for _, id in ipairs(ids) do
	local product = Product(id, items[id])
	if product and product ~= id then
		makes[#makes + 1] = { id, product }
		names[product] = items[product].name
		count = count + 1
	end
end

for _, summon in pairs(SUMMONS) do
	names[summon.drops] = (items[summon.drops] and items[summon.drops].name) or summon.dropsName
end

-- Items that go to the same quest as another item QuestieDB does link: every sealed supply crate
-- is delivered in "A Sealed Crate", but QuestieDB lists only some tiers. They follow the Journeyman
-- crate, which it lists.
local sameAs = {}
local crateAnchor = FirstNamed("Sealed Journeyman Crate")
for _, id in ipairs(ids) do
	local name = items[id].name or ""
	if crateAnchor and id ~= crateAnchor and name:find("^Sealed %a+ Crate$") and name ~= "Sealed Journeyman Crate" then
		sameAs[#sameAs + 1] = { id, crateAnchor }
	end
end

local function Quote(s)
	return ("%q"):format(s):gsub("\\\n", "\\n")
end

local out = {}
out[#out + 1] = "-- Generated by tools/build-itemdata.lua from a /bn harvest of the Forever client"
out[#out + 1] = ("-- (build %s, %d items read). Do not edit by hand; change the generator instead.")
	:format(tostring(h.build), #ids)
out[#out + 1] = "-- makes: [piece itemID] = the item it is used to make. names: item names, for text."
out[#out + 1] = "-- summons: [itemID] = { npc it summons, drops: the quest item that creature drops }."
out[#out + 1] = "-- sameAs: [itemID] = an item delivered in the same quest, whose quest links it borrows."
out[#out + 1] = ""
out[#out + 1] = "local _, ns = ..."
out[#out + 1] = ""
out[#out + 1] = "ns.ItemData = {"
out[#out + 1] = ("\tbuild = %s,"):format(Quote(tostring(h.build)))
out[#out + 1] = "\tmakes = {"
for _, pair in ipairs(makes) do
	out[#out + 1] = ("\t\t[%d] = %d, -- %s"):format(pair[1], pair[2], items[pair[1]].name)
end
out[#out + 1] = "\t},"
out[#out + 1] = "\tnames = {"
local productIDs = {}
for product in pairs(names) do
	productIDs[#productIDs + 1] = product
end
table.sort(productIDs)
for _, product in ipairs(productIDs) do
	out[#out + 1] = ("\t\t[%d] = %s,"):format(product, Quote(names[product]))
end
out[#out + 1] = "\t},"
out[#out + 1] = "\tsameAs = {"
for _, pair in ipairs(sameAs) do
	out[#out + 1] = ("\t\t[%d] = %d, -- %s"):format(pair[1], pair[2], items[pair[1]].name)
end
out[#out + 1] = "\t},"
out[#out + 1] = "\tsummons = {"
local summonIDs = {}
for id in pairs(SUMMONS) do
	summonIDs[#summonIDs + 1] = id
end
table.sort(summonIDs)
for _, id in ipairs(summonIDs) do
	local summon = SUMMONS[id]
	out[#out + 1] = ("\t\t[%d] = { npc = %d, drops = %d }, -- %s"):format(id, summon.npc, summon.drops,
		items[id] and items[id].name or "?")
end
out[#out + 1] = "\t},"
out[#out + 1] = "\tnpcNames = {"
for _, id in ipairs(summonIDs) do
	out[#out + 1] = ("\t\t[%d] = %s,"):format(SUMMONS[id].npc, Quote(SUMMONS[id].npcName))
end
out[#out + 1] = "\t},"
out[#out + 1] = "}"
io.write(table.concat(out, "\n"), "\n")
io.stderr:write(("%d pieces make %d products\n"):format(count, #productIDs))
