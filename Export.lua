-- Export: plain-text reports built from a snapshot, for copying out of the game
-- or for checking a recommendation elsewhere. Pure: reads only the snapshot.
-- Character name and realm are left out on purpose.

local _, ns = ...

local Export = {}
ns.Export = Export

local QUALITY = { [0] = "poor", "common", "uncommon", "rare", "epic", "legendary", "artifact", "heirloom" }

-- Copper as "1g 2s 3c"; "?" when unknown.
function Export.Money(copper)
	if type(copper) ~= "number" then
		return "?"
	end
	local g = math.floor(copper / 10000)
	local s = math.floor(copper / 100) % 100
	local c = copper % 100
	if g > 0 then
		return ("%dg %ds %dc"):format(g, s, c)
	elseif s > 0 then
		return ("%ds %dc"):format(s, c)
	end
	return ("%dc"):format(c)
end

local Text = ns.TextOrUnknown

-- The lines every report starts with: version, client, character (no name) and bag space.
function Export.Header(snapshot, title)
	local client, char = snapshot.client or {}, snapshot.character or {}
	local lines = {
		("%s %s: %s"):format(ns.TITLE, ns.Version(), title),
		("Client %s (build %s), interface %s%s"):format(
			Text(client.version),
			Text(client.build),
			Text(client.interface),
			client.isForever and ", Forever" or ""
		),
		("Character: level %s %s %s (%s)"):format(
			Text(char.level),
			Text(char.raceName),
			Text(char.className),
			Text(char.faction)
		),
	}
	local cap = snapshot.capacity
	if cap then
		lines[#lines + 1] = ("Bags: %d slots, %d used, %d free (%d in specialty bags)"):format(
			cap.total,
			cap.used,
			cap.free,
			cap.specialty
		)
	end
	if (snapshot.pendingItems or 0) > 0 then
		lines[#lines + 1] = ("Still loading item data for %d stacks; export again in a moment."):format(
			snapshot.pendingItems
		)
	end
	return lines
end

-- One line per stack:
-- bag:slot | itemID | xCount | quality | type/subtype | bound | quest | sell each | name
function Export.StackLine(stack)
	local item = stack.item or {}
	local quest = stack.quest or {}
	local questText = "-"
	-- The client's own flag marks items a quest in the log wants; the item class says what the
	-- item is. Both are shown, since a quest-class item no current quest wants has only the class.
	if quest.questID then
		questText = "starts " .. quest.questID .. (quest.isActive and " (active)" or "")
	elseif quest.isQuestItem then
		questText = "for a quest"
	elseif item.classID == 12 then
		questText = "quest class"
	end
	local bound = stack.isBound
	local where = stack.location == "keyring" and "key" or tostring(stack.bag)
	return ("%s:%d | %d | x%s | %s | %s/%s | %s | %s | %s | %s"):format(
		where,
		stack.slot,
		stack.itemID,
		stack.count and tostring(stack.count) or "?",
		QUALITY[stack.quality or item.quality or -1] or "?",
		Text(item.typeName),
		Text(item.subtypeName),
		bound == true and "bound" or (bound == false and "unbound" or "?"),
		questText,
		Export.Money(item.sellPrice),
		stack.loaded and Text(item.name) or "(loading)"
	)
end

-- When the bank was seen, as words.
function Export.BankStatus(bank)
	if not bank or bank.status == "unseen" then
		return "Bank: not seen yet. Open your bank once and BagsNasty will remember it."
	end
	local cap = bank.capacity
	local size = cap and (" %d slots, %d used, %d free."):format(cap.total, cap.used, cap.free) or ""
	if bank.status == "live" then
		return "Bank: open now." .. size
	end
	local when = "at an unknown time"
	if type(bank.seenAt) == "number" and type(date) == "function" then
		when = date("%Y-%m-%d %H:%M", bank.seenAt)
	end
	return ("Bank: as last seen %s.%s Open your bank to refresh it."):format(when, size)
end

-- The bank's status, then one line per bank stack.
function Export.BankLines(snapshot)
	local bank = snapshot.bank
	local lines = { Export.BankStatus(bank) }
	if bank and bank.status ~= "unseen" then
		lines[#lines + 1] = "bag:slot | itemID | count | quality | type/subtype | bound | quest | sell each | name"
		for _, stack in ipairs(bank.stacks or {}) do
			lines[#lines + 1] = Export.StackLine(stack)
		end
	end
	return lines
end

-- Every carried stack, one line each, under the header. Returns a list of lines.
function Export.Inventory(snapshot)
	local lines = Export.Header(snapshot, "inventory")
	lines[#lines + 1] = ""
	lines[#lines + 1] = "bag:slot | itemID | count | quality | type/subtype | bound | quest | sell each | name"
	for _, stack in ipairs(snapshot.stacks or {}) do
		lines[#lines + 1] = Export.StackLine(stack)
	end
	return table.concat(lines, "\n")
end

-- One line per quest in the log: level, ID, title and objectives.
function Export.QuestLines(snapshot)
	local lines = {}
	local quests = snapshot.questLog and snapshot.questLog.quests or {}
	for _, quest in ipairs(quests) do
		lines[#lines + 1] = ("[%s] %d %s%s"):format(
			quest.level and tostring(quest.level) or "?",
			quest.questID,
			Text(quest.title),
			quest.isComplete and " (complete)" or ""
		)
		for _, o in ipairs(quest.objectives or {}) do
			lines[#lines + 1] = ("    %s %s"):format(o.finished and "[x]" or "[ ]", Text(o.text))
		end
	end
	if #lines == 0 then
		lines[1] = "(quest log is empty)"
	end
	return lines
end

-- The quest log as text, under the header.
function Export.Quests(snapshot)
	local lines = Export.Header(snapshot, "quest log")
	lines[#lines + 1] = ""
	for _, line in ipairs(Export.QuestLines(snapshot)) do
		lines[#lines + 1] = line
	end
	return table.concat(lines, "\n")
end

-- The completed quests list for /bn quests: grouped under zone or category headings (A to Z),
-- each quest as "[level] name (id)" by level then name. Quests with a name but no heading go
-- under "Zone not known"; ids with no name at all (mostly hidden flags the game sets) come last.
-- quests is QuestData.Completed()'s list, or nil when the client would not say.
function Export.Completed(snapshot, quests)
	local L = ns.L
	local NO_ZONE = L["Zone not known"]
	local lines = Export.Header(snapshot, "completed quests")
	lines[#lines + 1] = ""
	if not quests then
		lines[#lines + 1] = L["The game did not give the list of completed quests."]
		return table.concat(lines, "\n")
	end
	local groups, headings, unnamed, named = {}, {}, {}, 0
	for _, q in ipairs(quests) do
		if q.name then
			named = named + 1
			local heading = q.heading and L[q.heading] or NO_ZONE
			if not groups[heading] then
				groups[heading] = {}
				headings[#headings + 1] = heading
			end
			table.insert(groups[heading], q)
		else
			unnamed[#unnamed + 1] = q.questID
		end
	end
	lines[#lines + 1] = L["%d completed quests with a name, plus %d unnamed ids."]:format(named, #unnamed)
	table.sort(headings, function(a, b)
		if (a == NO_ZONE) ~= (b == NO_ZONE) then
			return b == NO_ZONE
		end
		return a < b
	end)
	for _, heading in ipairs(headings) do
		local group = groups[heading]
		table.sort(group, function(a, b)
			if (a.level or 0) ~= (b.level or 0) then
				return (a.level or 0) < (b.level or 0)
			end
			if a.name ~= b.name then
				return a.name < b.name
			end
			return a.questID < b.questID
		end)
		lines[#lines + 1] = ""
		lines[#lines + 1] = ("== %s (%d) =="):format(heading, #group)
		for _, q in ipairs(group) do
			lines[#lines + 1] = ("[%s] %s (%d)"):format(q.level and tostring(q.level) or "?", q.name, q.questID)
		end
	end
	if #unnamed > 0 then
		table.sort(unnamed)
		lines[#lines + 1] = ""
		lines[#lines + 1] = L["== No name: hidden flags the game sets (%d) =="]:format(#unnamed)
		for i = 1, #unnamed, 12 do
			lines[#lines + 1] = table.concat(unnamed, ", ", i, math.min(i + 11, #unnamed))
		end
	end
	return table.concat(lines, "\n")
end

-- Bags, bank and quest log together, the default for /bn export.
function Export.Full(snapshot)
	local lines = Export.Header(snapshot, "bags, bank and quest log")
	lines[#lines + 1] = ""
	lines[#lines + 1] = "== Assessment =="
	for _, line in ipairs(ns.Assess.ExportLines(snapshot)) do
		lines[#lines + 1] = line
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = "== Inventory =="
	lines[#lines + 1] = "bag:slot | itemID | count | quality | type/subtype | bound | quest | sell each | name"
	for _, stack in ipairs(snapshot.stacks or {}) do
		lines[#lines + 1] = Export.StackLine(stack)
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = "== Bank =="
	for _, line in ipairs(Export.BankLines(snapshot)) do
		lines[#lines + 1] = line
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = "== Quest log =="
	for _, line in ipairs(Export.QuestLines(snapshot)) do
		lines[#lines + 1] = line
	end
	return table.concat(lines, "\n")
end

-- -------------------------------------------------------------------- gear

-- Equipped slot numbers to SimulationCraft's slot names (the readable part uses them too).
local SLOT_NAMES = {
	"head", "neck", "shoulder", "shirt", "chest", "waist", "legs", "feet", "wrist", "hands",
	"finger1", "finger2", "trinket1", "trinket2", "back", "main_hand", "off_hand", "ranged", "tabard",
}
Export.SLOT_NAMES = SLOT_NAMES

-- An item's equip location to the slot it goes in, for gear carried or in the bank.
local EQUIP_SLOTS = {
	INVTYPE_HEAD = "head", INVTYPE_NECK = "neck", INVTYPE_SHOULDER = "shoulder", INVTYPE_BODY = "shirt",
	INVTYPE_CHEST = "chest", INVTYPE_ROBE = "chest", INVTYPE_WAIST = "waist", INVTYPE_LEGS = "legs",
	INVTYPE_FEET = "feet", INVTYPE_WRIST = "wrist", INVTYPE_HAND = "hands", INVTYPE_FINGER = "finger1",
	INVTYPE_TRINKET = "trinket1", INVTYPE_CLOAK = "back", INVTYPE_WEAPON = "main_hand",
	INVTYPE_2HWEAPON = "main_hand", INVTYPE_WEAPONMAINHAND = "main_hand", INVTYPE_WEAPONOFFHAND = "off_hand",
	INVTYPE_SHIELD = "off_hand", INVTYPE_HOLDABLE = "off_hand", INVTYPE_RANGED = "ranged",
	INVTYPE_RANGEDRIGHT = "ranged", INVTYPE_THROWN = "ranged", INVTYPE_RELIC = "ranged",
	INVTYPE_TABARD = "tabard",
}
Export.EQUIP_SLOTS = EQUIP_SLOTS

-- SimulationCraft's race names where the client's race file differs from "lower case".
local SIMC_RACES = { Scourge = "undead", NightElf = "night_elf", BloodElf = "blood_elf" }

-- The numbers inside an item link: itemID, enchantID, gems (ids, zeros left out), suffixID,
-- bonus ids. nil when the text holds no item link.
function Export.LinkParts(link)
	local body = type(link) == "string" and link:match("item:([%-%d:]*)")
	if not body then
		return nil
	end
	local f = {}
	for field in (body .. ":"):gmatch("([^:]*):") do
		f[#f + 1] = tonumber(field) or 0
	end
	local parts = { itemID = f[1], enchant = f[2] or 0, gems = {}, suffix = f[7] or 0, bonus = {} }
	for i = 3, 6 do
		if (f[i] or 0) ~= 0 then
			parts.gems[#parts.gems + 1] = f[i]
		end
	end
	local numBonus = f[13] or 0
	for i = 14, 13 + numBonus do
		if f[i] and f[i] ~= 0 then
			parts.bonus[#parts.bonus + 1] = f[i]
		end
	end
	return parts
end

-- True for things worn in a gear slot: not bags, quivers, ammo or items that only look equippable.
function Export.IsGear(item)
	return type(item) == "table" and EQUIP_SLOTS[item.equipLoc or ""] ~= nil
end

-- One readable gear line: "head: Name | id 123 | ilvl 60 | enchant 2588 | gems Name, 456".
local function GearLine(slotName, name, link, ilvl, look)
	local parts = Export.LinkParts(link) or { gems = {}, bonus = {} }
	local bits = { ("%s: %s"):format(slotName, Text(name)), "id " .. Text(parts.itemID), "ilvl " .. Text(ilvl) }
	if (parts.enchant or 0) ~= 0 then
		bits[#bits + 1] = "enchant " .. parts.enchant
	end
	if #parts.gems > 0 then
		local gems = {}
		for i, gemID in ipairs(parts.gems) do
			gems[i] = look.Gem and look.Gem(link, i) or tostring(gemID)
		end
		bits[#bits + 1] = "gems " .. table.concat(gems, ", ")
	end
	if (parts.suffix or 0) ~= 0 then
		bits[#bits + 1] = "suffix " .. parts.suffix
	end
	return table.concat(bits, " | ")
end

-- One SimulationCraft item line: "head=,id=123,enchant_id=2588,gem_id=1/2,bonus_id=3".
local function SimcLine(slotName, link)
	local parts = Export.LinkParts(link)
	if not parts then
		return nil
	end
	local line = ("%s=,id=%d"):format(slotName, parts.itemID or 0)
	if (parts.enchant or 0) ~= 0 then
		line = line .. ",enchant_id=" .. parts.enchant
	end
	if #parts.gems > 0 then
		line = line .. ",gem_id=" .. table.concat(parts.gems, "/")
	end
	if #parts.bonus > 0 then
		line = line .. ",bonus_id=" .. table.concat(parts.bonus, "/")
	end
	return line
end

-- Grey-free gear among stacks, sorted by slot then name: { { slotName, name, link, ilvl }, ... }.
-- Returns the list and how many grey pieces were left out.
local function StoredGear(stacks, look)
	local list, greys = {}, 0
	for _, stack in ipairs(stacks or {}) do
		local item = stack.item
		if Export.IsGear(item) then
			if (item.quality or stack.quality) == 0 then
				greys = greys + 1
			else
				list[#list + 1] = {
					slotName = EQUIP_SLOTS[item.equipLoc],
					name = item.name,
					link = stack.link,
					ilvl = look.Level and look.Level(stack.link) or item.itemLevel,
				}
			end
		end
	end
	table.sort(list, function(a, b)
		if a.slotName ~= b.slotName then
			return a.slotName < b.slotName
		end
		return (a.name or "") < (b.name or "")
	end)
	return list, greys
end

-- The gear export: what the character wears (marked equipped), then gear in the bags and the
-- bank, then the same as SimulationCraft input, ready to paste into a sim site or a chat.
-- gear = { name, equipped = { { slot, link, item, ilvl }, ... } } (from Commands.Gear);
-- look = { Level(link), Gem(link, index) } reads the game; both optional, for tests.
function Export.Gear(snapshot, gear, look)
	look = look or {}
	local char = snapshot.character or {}
	local specName = ns.SpecName(char.specialization and char.specialization.group, snapshot)
	local lines = {
		("%s %s: gear"):format(ns.TITLE, ns.Version()),
		("%s, level %s %s %s%s"):format(
			Text(gear.name),
			Text(char.level),
			Text(char.raceName),
			Text(char.className),
			specName and (", spec " .. specName) or ""
		),
		"",
		("== Equipped (%d) =="):format(#gear.equipped),
	}
	for _, piece in ipairs(gear.equipped) do
		local item = piece.item or {}
		local slotName = SLOT_NAMES[piece.slot] or tostring(piece.slot)
		lines[#lines + 1] = "[equipped] " .. GearLine(slotName, item.name, piece.link, piece.ilvl or item.itemLevel, look)
	end
	local bags, bagGreys = StoredGear(snapshot.stacks, look)
	local bank = snapshot.bank or {}
	local banked, bankGreys = StoredGear(bank.stacks, look)
	lines[#lines + 1] = ""
	lines[#lines + 1] = ("== In bags (%d) =="):format(#bags)
	for _, piece in ipairs(bags) do
		lines[#lines + 1] = "[bags] " .. GearLine(piece.slotName, piece.name, piece.link, piece.ilvl, look)
	end
	lines[#lines + 1] = ""
	if bank.status == "unseen" or not bank.status then
		lines[#lines + 1] = "== In bank: not seen yet (open it once) =="
	else
		local when = "open now"
		if bank.status == "saved" then
			when = type(bank.seenAt) == "number" and type(date) == "function"
				and ("as seen " .. date("%Y-%m-%d %H:%M", bank.seenAt)) or "as last seen"
		end
		lines[#lines + 1] = ("== In bank, %s (%d) =="):format(when, #banked)
		for _, piece in ipairs(banked) do
			lines[#lines + 1] = "[bank] " .. GearLine(piece.slotName, piece.name, piece.link, piece.ilvl, look)
		end
	end
	if bagGreys + bankGreys > 0 then
		lines[#lines + 1] = ("Grey gear left out: %d."):format(bagGreys + bankGreys)
	end

	lines[#lines + 1] = ""
	lines[#lines + 1] = "== SimulationCraft =="
	lines[#lines + 1] = ('%s="%s"'):format((char.classFile or "unknown"):lower(), gear.name or "player")
	if char.level then
		lines[#lines + 1] = "level=" .. char.level
	end
	if char.raceFile then
		lines[#lines + 1] = "race=" .. (SIMC_RACES[char.raceFile] or char.raceFile:lower())
	end
	if specName then
		lines[#lines + 1] = "spec=" .. specName:lower():gsub("%s+", "_")
	end
	lines[#lines + 1] = ""
	for _, piece in ipairs(gear.equipped) do
		local line = SLOT_NAMES[piece.slot] and SimcLine(SLOT_NAMES[piece.slot], piece.link)
		if line then
			lines[#lines + 1] = line
		end
	end
	if #bags + #banked > 0 then
		lines[#lines + 1] = ""
		lines[#lines + 1] = "### Gear from bags and bank"
		for _, list in ipairs({ bags, banked }) do
			for _, piece in ipairs(list) do
				local line = SimcLine(piece.slotName, piece.link)
				if line then
					lines[#lines + 1] = ("# %s (%s)"):format(Text(piece.name), Text(piece.ilvl))
					lines[#lines + 1] = "# " .. line
					lines[#lines + 1] = "#"
				end
			end
		end
	end
	return table.concat(lines, "\n")
end
