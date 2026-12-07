-- Sweep: runs every harvested item through BagsNasty under many player profiles, with real
-- QuestieDB Forever data, and writes one TSV row per (profile, path, item).
-- Dev only (never packaged). Data files are local and never committed (see README.md).
--   lua5.1 tools/sweep/sweep.lua <work dir> [profile filter]
-- <work dir> holds qdb_data.lua (export.py), sv.lua (a /bn harvest) and zones.lua (QuestieDB enum).
local WORK = assert(arg[1], "usage: sweep.lua <work dir> [profile]")
local ONLY = arg[2]
package.path = "./tests/?.lua;" .. package.path
local Mock = require("mock")
Mock.root = "./"

local D = dofile(WORK .. "/qdb_data.lua")
D.contract = 5
D.raceMaskById = { [1] = 1, [2] = 2, [3] = 4, [4] = 8, [5] = 16, [6] = 32, [7] = 64, [8] = 128 }
D.factionRaceMasks = { Alliance = 77, Horde = 178 }
D.classKeys = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128,
	WARLOCK = 256, DRUID = 1024 }

-- Zone names from QuestieDB's enum (DUN_MOROGH = 1 -> "Dun Morogh").
local AREAS = {}
do
	local src = io.open(WORK .. "/zones.lua"):read("*a")
	for key, id in src:gmatch("\n%s*([A-Z_0-9]+) = (%d+),") do
		local name = key:lower():gsub("_", " "):gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end)
		name = name:gsub(" Of ", " of "):gsub(" The ", " the "):gsub(" And ", " and ")
		AREAS[tonumber(id)] = AREAS[tonumber(id)] or name
	end
end

-- Real client item facts from the harvest.
local env = {}
setfenv(assert(loadfile(WORK .. "/sv.lua")), env)()
local H = env.BagsNastyHarvest.items
local ITEMS, IDS = {}, {}
for id, h in pairs(H) do
	if type(id) == "number" and type(h) == "table" and h.name then
		local tip = {}
		for _, line in ipairs(h.lines or {}) do
			local text = type(line) == "table" and (line.leftText or line[1]) or line
			if type(text) == "string" then
				tip[#tip + 1] = text
			end
		end
		ITEMS[id] = { name = h.name, quality = h.quality, sellPrice = h.sellPrice, classID = h.classID,
			subclassID = h.subclassID, maxStack = h.maxStack or 1, bindType = h.bindType, equipLoc = h.equipLoc,
			reqLevel = h.reqLevel, itemLevel = h.itemLevel, spellID = h.spellID, spellName = h.spell, tip = tip,
			loaded = true }
		IDS[#IDS + 1] = id
	end
end
table.sort(IDS)

-- Quests each item is linked to in QuestieDB (objective, use, required, provided, starts).
local LINKS = {}
local function Link(item, qid)
	if type(item) == "number" and ITEMS[item] then
		LINKS[item] = LINKS[item] or {}
		LINKS[item][qid] = true
	end
end
for qid, q in pairs(D.quests) do
	local o = q.objectives
	if type(o) == "table" then
		for _, x in ipairs(type(o[3]) == "table" and o[3] or {}) do Link(type(x) == "table" and x[1], qid) end
		for _, x in ipairs(type(o[6]) == "table" and o[6] or {}) do Link(type(x) == "table" and x[3], qid) end
	end
	for _, x in ipairs(type(q.requiredSourceItems) == "table" and q.requiredSourceItems or {}) do Link(x, qid) end
	Link(q.sourceItemId, qid)
	local s = q.startedBy
	if type(s) == "table" then for _, x in ipairs(type(s[3]) == "table" and s[3] or {}) do Link(x, qid) end end
end
local function LinkList(id)
	local out = {}
	for qid in pairs(LINKS[id] or {}) do out[#out + 1] = qid end
	table.sort(out)
	return out
end

local CLASSES = {
	SHAMAN = { "Shaman", "SHAMAN" }, WARRIOR = { "Warrior", "WARRIOR" }, MAGE = { "Mage", "MAGE" },
	PALADIN = { "Paladin", "PALADIN" }, ROGUE = { "Rogue", "ROGUE" }, PRIEST = { "Priest", "PRIEST" },
	HUNTER = { "Hunter", "HUNTER" }, WARLOCK = { "Warlock", "WARLOCK" }, DRUID = { "Druid", "DRUID" },
}
local RACES = { Orc = { "Orc", "Orc", 2 }, Human = { "Human", "Human", 1 }, Tauren = { "Tauren", "Tauren", 6 },
	NightElf = { "Night Elf", "NightElf", 4 }, Undead = { "Undead", "Scourge", 5 }, Gnome = { "Gnome", "Gnome", 7 } }

-- a & b for small non-negative integers (Lua 5.1 has no bit operators).
local function Band(a, b)
	local r, bit = 0, 1
	while a > 0 and b > 0 do
		if a % 2 == 1 and b % 2 == 1 then r = r + bit end
		a, b, bit = math.floor(a / 2), math.floor(b / 2), bit * 2
	end
	return r
end

-- True when the quest is open to this race and class (0 or missing masks mean everyone).
local function OpenTo(q, raceID, classKey)
	local races = tonumber(q.requiredRaces) or 0
	local classes = tonumber(q.requiredClasses) or 0
	if races ~= 0 and Band(races, D.raceMaskById[raceID] or 0) == 0 then return false end
	if classes ~= 0 and Band(classes, D.classKeys[classKey] or 0) == 0 then return false end
	return true
end

-- Completed: every quest open to the player at or below a quest level.
local function DoneBelow(maxLevel, raceID, classKey)
	local done = {}
	for qid, q in pairs(D.quests) do
		local lvl = tonumber(q.questLevel) or 0
		if lvl > 0 and lvl <= maxLevel and OpenTo(q, raceID, classKey) then
			done[qid] = true
		end
	end
	return done
end

local PROFILES = {
	{ key = "H10-shaman-new", level = 10, class = "SHAMAN", race = "Orc", faction = "Horde" },
	{ key = "H30-warrior-new", level = 30, class = "WARRIOR", race = "Tauren", faction = "Horde" },
	{ key = "H49-shaman-vet", level = 49, class = "SHAMAN", race = "Orc", faction = "Horde", doneBelow = 44 },
	{ key = "H60-mage-vet", level = 60, class = "MAGE", race = "Undead", faction = "Horde", doneBelow = 58 },
	{ key = "A15-priest-new", level = 15, class = "PRIEST", race = "Human", faction = "Alliance" },
	{ key = "A49-paladin-vet", level = 49, class = "PALADIN", race = "Human", faction = "Alliance", doneBelow = 44 },
	{ key = "A60-druid-vet", level = 60, class = "DRUID", race = "NightElf", faction = "Alliance", doneBelow = 58 },
}

local function Clean(s)
	s = tostring(s or "")
	s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
	return (s:gsub("\t", " "):gsub("\r", ""):gsub("\n", " / "))
end

local out = io.open(WORK .. "/sweep.tsv", ONLY and "a" or "w")
if not ONLY then
	out:write(table.concat({ "profile", "path", "itemID", "name", "class", "subclass", "quality", "sell", "action",
		"label", "decidedBy", "reasons", "confidence", "why", "lines", "linkedQuests", "error" }, "\t"), "\n")
end

local function Row(profile, path, id, r, err, ns)
	local it = ITEMS[id]
	local info = r and r.action and ns.Assess.Explain(r, nil, true)
	local links = table.concat(LinkList(id), ",")
	out:write(table.concat({ profile, path, id, Clean(it.name), it.classID or "", it.subclassID or "",
		it.quality or "", it.sellPrice or "", r and r.action or "", info and Clean(info.label) or "",
		r and (r.decidedBy or "") or "", r and table.concat(r.reasons or {}, ",") or "",
		r and (r.confidence or "") or "", info and Clean(info.why) or "",
		info and Clean(table.concat(info.lines or {}, "\n")) or "", links, Clean(err) }, "\t"), "\n")
end

local function State(p)
	local state = Mock.DefaultState()
	state.level, state.faction = p.level, p.faction
	state.class, state.race = CLASSES[p.class], RACES[p.race]
	state.areas = AREAS
	state.questieData = D
	state.items = ITEMS
	state.completed = p.doneBelow and DoneBelow(p.doneBelow, RACES[p.race][3], p.class) or {}
	state.savedDB = { version = 1, welcomed = true }
	return state
end

local count, errors = 0, 0
local t0 = os.clock()
for _, p in ipairs(PROFILES) do
	if not ONLY or p.key:find(ONLY, 1, true) then
		local ns = Mock.Login(State(p))
		assert(ns.QuestData.index.state == "ready", "quest index not ready: " .. tostring(ns.QuestData.index.state))
		for _, id in ipairs(IDS) do
			local ok, r = pcall(ns.Assess.ForItem, id)
			local err = not ok and r or nil
			if not ok then r = nil; errors = errors + 1 end
			if ok and r and r.action then
				local ok2, e2 = pcall(ns.Assess.Explain, r, nil, true)
				if not ok2 then err = "Explain: " .. tostring(e2); errors = errors + 1 end
			end
			Row(p.key, "hover", id, r, err, ns)
			count = count + 1
		end
		io.stderr:write(string.format("%s done, %d rows, %.0fs\n", p.key, count, os.clock() - t0))
	end
end
-- Bag path: items in the bags, with every quest they link to in one of three states:
-- "active" (in the log, objectives not done), "ready" (in the log, done), "done" (completed).
-- Batches keep the log at 25 quests or fewer, as in the game.
local BAG_PROFILES = {
	{ key = "H49-shaman", level = 49, class = "SHAMAN", race = "Orc", faction = "Horde" },
	{ key = "A49-paladin", level = 49, class = "PALADIN", race = "Human", faction = "Alliance" },
}
local function Batches(p)
	local raceID = RACES[p.race][3]
	local list, cur, quests, n = {}, {}, {}, 0
	for _, id in ipairs(IDS) do
		local mine = {}
		for _, qid in ipairs(LinkList(id)) do
			if OpenTo(D.quests[qid], raceID, p.class) then mine[#mine + 1] = qid end
		end
		if #mine > 0 and #mine <= 25 then
			local add = 0
			for _, qid in ipairs(mine) do if not quests[qid] then add = add + 1 end end
			if n + add > 25 or #cur >= 60 then
				list[#list + 1] = { items = cur, quests = quests }
				cur, quests, n = {}, {}, 0
			end
			cur[#cur + 1] = id
			for _, qid in ipairs(mine) do if not quests[qid] then quests[qid] = true; n = n + 1 end end
		end
	end
	if #cur > 0 then list[#list + 1] = { items = cur, quests = quests } end
	return list
end

local function Objectives(qid, finished)
	local q = D.quests[qid]
	local objs = {}
	local o = type(q.objectives) == "table" and q.objectives or {}
	for _, x in ipairs(type(o[3]) == "table" and o[3] or {}) do
		local item = type(x) == "table" and ITEMS[x[1]]
		local need = type(x) == "table" and tonumber(x[2]) or 1
		local name = item and item.name or ("Item " .. tostring(type(x) == "table" and x[1]))
		objs[#objs + 1] = { text = name .. ": " .. (finished and need or 0) .. "/" .. need, type = "item",
			finished = finished, numFulfilled = finished and need or 0, numRequired = need }
	end
	for _, x in ipairs(type(o[1]) == "table" and o[1] or {}) do
		local need = type(x) == "table" and tonumber(x[2]) or 1
		objs[#objs + 1] = { text = "Slain: " .. (finished and need or 0) .. "/" .. need, type = "monster",
			finished = finished, numFulfilled = finished and need or 0, numRequired = need }
	end
	return objs
end

local bagRows = 0
if not ONLY or ONLY == "bags" then
	for _, p in ipairs(BAG_PROFILES) do
		for b, batch in ipairs(Batches(p)) do
			for _, mode in ipairs({ "active", "ready", "done" }) do
				local state = State(p)
				state.bags[0] = { size = 100, family = 0, slots = {} }
				for i, id in ipairs(batch.items) do
					local stack = ITEMS[id].maxStack or 1
					Mock.Put(state, 0, i, id, stack > 1 and math.min(stack, 5) or 1)
				end
				if mode == "done" then
					for qid in pairs(batch.quests) do state.completed[qid] = true end
				else
					for qid in pairs(batch.quests) do
						local q = D.quests[qid]
						state.quests[#state.quests + 1] = { questID = qid, title = q.name, level = q.questLevel,
							objectives = Objectives(qid, mode == "ready"), complete = mode == "ready" }
					end
				end
				local ok, ns = pcall(Mock.Login, state)
				if not ok then
					io.stderr:write("login failed " .. p.key .. " batch " .. b .. ": " .. tostring(ns) .. "\n")
					errors = errors + 1
				else
					local by = ns.snapshot and ns.snapshot.assessment and ns.snapshot.assessment.byItem or {}
					for _, id in ipairs(batch.items) do
						local r, err = by[id], nil
						if r and r.action then
							local ok2, e2 = pcall(ns.Assess.Explain, r, nil, true)
							if not ok2 then err = "Explain: " .. tostring(e2); errors = errors + 1 end
						elseif not r then
							err = "no assessment for a bag item"
						end
						Row(p.key, "bag-" .. mode, id, r, err, ns)
						bagRows = bagRows + 1
					end
				end
			end
		end
		io.stderr:write(string.format("%s bags done, %d rows, %.0fs\n", p.key, bagRows, os.clock() - t0))
	end
end
count = count + bagRows
out:close()
io.stderr:write(string.format("rows %d, errors %d\n", count, errors))
