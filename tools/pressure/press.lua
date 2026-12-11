-- Pressure run for a hand list of items: every profile, hover and bags, all linked quests done.
local WORK, LIST, OUT = arg[1], arg[2], arg[3]
package.path = "./tests/?.lua;" .. package.path
local Mock = require("mock")
Mock.root = "./"
local D = dofile(WORK .. "/qdb_data.lua")
D.contract = 5
D.raceMaskById = { [1] = 1, [2] = 2, [3] = 4, [4] = 8, [5] = 16, [6] = 32, [7] = 64, [8] = 128 }
D.factionRaceMasks = { Alliance = 77, Horde = 178 }
D.classKeys = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }
local ITEMS, IDS = {}, {}
for line in io.lines(LIST) do
	local id = tonumber(line:match("^(%d+)"))
	local it = id and D.items[id]
	if it then
		local class = it.class or 15
		local gear = class == 2 or class == 4
		ITEMS[id] = { name = it.name, quality = gear and 3 or 1, sellPrice = class == 12 and 0 or 2500, classID = class,
			subclassID = it.subClass or 0, maxStack = 1, equipLoc = gear and "INVTYPE_TRINKET" or "",
			reqLevel = it.requiredLevel, itemLevel = it.itemLevel, tip = { "Use: Does something." }, loaded = true }
		IDS[#IDS + 1] = id
	end
end
table.sort(IDS)
local PROFILES = {
	{ key = "H60-rogue-alldone", level = 60, class = { "Rogue", "ROGUE" }, race = { "Orc", "Orc", 2 }, faction = "Horde", done = true },
	{ key = "A60-mage-alldone", level = 60, class = { "Mage", "MAGE" }, race = { "Human", "Human", 1 }, faction = "Alliance", done = true },
	{ key = "H20-shaman-new", level = 20, class = { "Shaman", "SHAMAN" }, race = { "Orc", "Orc", 2 }, faction = "Horde" },
}
local out = io.open(OUT, "w")
for _, p in ipairs(PROFILES) do
	for _, bound in ipairs({ true, false }) do
		local state = Mock.DefaultState()
		state.level, state.faction, state.class, state.race = p.level, p.faction, p.class, p.race
		state.questieData, state.items = D, ITEMS
		state.completed = {}
		if p.done then for qid in pairs(D.quests) do state.completed[qid] = true end end
		state.savedDB = { version = 1, welcomed = true, notesSeen = 99 }
		state.bags[0] = { size = 200, family = 0, slots = {} }
		for i, id in ipairs(IDS) do Mock.Put(state, 0, i, id, 1, nil, { bound = bound }) end
		local ns = Mock.Login(state)
		local by = ns.snapshot.assessment.byItem
		for _, id in ipairs(IDS) do
			local r = by[id]
			local info = r and r.action and ns.Assess.Explain(r, nil, true)
			out:write(table.concat({ p.key, bound and "bound" or "tradable", id, ITEMS[id].name, r and r.action or "-",
				r and r.decidedBy or "", info and (info.why:gsub("\n", " / ")) or "" }, "\t"), "\n")
		end
	end
end
out:close()
