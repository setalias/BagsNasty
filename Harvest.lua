-- /bn harvest: a one-time tool for building Bags Nasty's own item list from what the Forever
-- client itself knows. It walks every item ID, keeps the kinds of items a quest or event might
-- hand out (consumables, reagents, quest items, keys, miscellaneous), and saves what the game
-- says about each one to BagsNastyHarvest. Nothing here judges items; it only collects facts.
-- Combat first: it pauses in combat and picks up where it left off.

local _, ns = ...

local Harvest = {}
ns.Harvest = Harvest

local String, Number, Known = ns.String, ns.Number, ns.Known

Harvest.MAX_ID = 260000
Harvest.SCAN_PER_TICK = 4000 -- instant lookups, read from the client's own files
Harvest.LOAD_PER_TICK = 20 -- full lookups, which may ask the server
Harvest.TICK = 0.1
Harvest.PASSES = 4
Harvest.PASS_WAIT = 3 -- seconds between passes, for the server to answer

-- Item classes worth collecting: consumable, reagent, quest, key, miscellaneous.
Harvest.CLASSES = { [0] = true, [5] = true, [12] = true, [13] = true, [15] = true }

local running = false

local function Store()
	BagsNastyHarvest = type(BagsNastyHarvest) == "table" and BagsNastyHarvest or {}
	local h = BagsNastyHarvest
	h.items = h.items or {}
	h.queue = h.queue or {}
	h.nextID = h.nextID or 1
	return h
end

local function InCombat()
	return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

local function Clean(text)
	text = String(text)
	if not text then
		return nil
	end
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|4[^:;]*:([^;]*);", "%1")
	return text
end

-- Every left-hand tooltip line after the name, cleaned: binding, "Quest Item", "Unique",
-- "Use:", "This Item Begins a Quest", flavor text.
local function TooltipLines(itemID)
	if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then
		return nil
	end
	local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
	if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then
		return nil
	end
	local out = {}
	for i = 2, #data.lines do
		local line = data.lines[i]
		local text = type(line) == "table" and Clean(line.leftText)
		if text and text ~= "" then
			out[#out + 1] = text
		end
	end
	return out
end

local function ItemSpell(itemID)
	if not (C_Item and C_Item.GetItemSpell) then
		return nil
	end
	local ok, name, spellID = pcall(C_Item.GetItemSpell, itemID)
	if not ok then
		return nil
	end
	return String(name), Number(spellID)
end

-- One item's facts, or nil while the client is still loading it.
function Harvest.Read(itemID)
	local ok, name, _, quality, _, reqLevel, _, _, maxStack, equipLoc, _, sellPrice, classID, subclassID,
		bindType = pcall(C_Item.GetItemInfo, itemID)
	name = ok and String(name)
	if not name then
		return nil
	end
	local lines = TooltipLines(itemID)
	if not lines then
		return nil
	end
	local spellName, spellID = ItemSpell(itemID)
	return {
		name = name,
		quality = Number(quality),
		reqLevel = Number(reqLevel),
		maxStack = Number(maxStack),
		equipLoc = String(equipLoc) ~= "" and String(equipLoc) or nil,
		sellPrice = Number(sellPrice),
		classID = Number(classID),
		subclassID = Number(subclassID),
		bindType = Number(bindType),
		spell = spellName,
		spellID = spellID,
		lines = lines,
	}
end

local function Progress(h)
	local queued = 0
	for _ in pairs(h.queue) do
		queued = queued + 1
	end
	local saved = 0
	for _ in pairs(h.items) do
		saved = saved + 1
	end
	return queued, saved
end

-- Phase 1: find the item IDs that exist and are of a kind worth collecting.
local function ScanStep(h)
	local last = math.min(h.nextID + Harvest.SCAN_PER_TICK - 1, Harvest.MAX_ID)
	for id = h.nextID, last do
		local ok, found, _, _, _, _, classID = pcall(C_Item.GetItemInfoInstant, id)
		if ok and Known(found) then
			h.highestID = id
			if Harvest.CLASSES[Number(classID) or -1] and not h.items[id] then
				h.queue[id] = true
			end
		end
	end
	h.nextID = last + 1
	if h.nextID > Harvest.MAX_ID then
		h.scanned = true
		local queued = Progress(h)
		ns.Print(("Harvest: found %d items to read. Reading them now."):format(queued))
	end
end

-- Phase 2: read each queued item in full, in passes. An item that is not loaded yet is asked
-- for and tried again in the next pass; after a few passes it is dropped and counted, so the
-- harvest always ends.
local function LoadStep(h)
	if not h.list then
		h.list, h.pos, h.pass, h.retry = {}, 1, 1, {}
		for id in pairs(h.queue) do
			h.list[#h.list + 1] = id
		end
		table.sort(h.list)
	end
	local last = math.min(h.pos + Harvest.LOAD_PER_TICK - 1, #h.list)
	for i = h.pos, last do
		local id = h.list[i]
		local facts = Harvest.Read(id)
		if facts then
			h.items[id] = facts
			h.queue[id] = nil
		elseif h.pass >= Harvest.PASSES then
			h.queue[id] = nil
			h.missing = (h.missing or 0) + 1
		else
			h.retry[#h.retry + 1] = id
			if C_Item.RequestLoadItemDataByID then
				pcall(C_Item.RequestLoadItemDataByID, id)
			end
		end
	end
	h.pos = last + 1
	if h.pos <= #h.list then
		return false
	end
	if #h.retry == 0 then
		return true
	end
	h.list, h.pos, h.pass, h.retry = h.retry, 1, h.pass + 1, {}
	return false, Harvest.PASS_WAIT
end

local lastReport = 0

local function Step()
	if not running then
		return
	end
	if InCombat() then
		C_Timer.After(1, Step) -- combat first: wait it out
		return
	end
	local h = Store()
	local finished, wait
	if not h.scanned then
		ScanStep(h)
	else
		finished, wait = LoadStep(h)
	end
	if finished then
		running = false
		h.done = true
		h.finished = time and time() or nil
		local _, saved = Progress(h)
		ns.Print(("Harvest done: %d items saved, %d never loaded. Type /reload to write it to disk.")
			:format(saved, h.missing or 0))
		return
	end
	local now = GetTime and GetTime() or 0
	if now - lastReport > 15 then
		lastReport = now
		local queued, saved = Progress(h)
		if h.scanned then
			ns.Print(("Harvest: %d items saved, %d to go."):format(saved, queued))
		else
			ns.Print(("Harvest: looking through item IDs, %d of %d."):format(h.nextID - 1, Harvest.MAX_ID))
		end
	end
	C_Timer.After(wait or Harvest.TICK, Step)
end

function Harvest.Start()
	if running then
		ns.Print("Harvest is already running. /bn harvest stop pauses it.")
		return
	end
	if not (C_Item and C_Item.GetItemInfoInstant and C_Item.GetItemInfo) then
		ns.Print("Harvest needs C_Item, which this client does not have.")
		return
	end
	local h = Store()
	if h.done then
		ns.Print("Harvest already finished. /bn harvest clear starts over.")
		return
	end
	local info = ns.Compat.ClientInfo and ns.Compat.ClientInfo() or {}
	h.build = info.build or h.build
	h.version = info.version or h.version
	h.addonVersion = ns.Version()
	h.started = h.started or (time and time() or nil)
	running = true
	lastReport = 0
	ns.Print("Harvest started. It pauses in combat and survives a /reload; run /bn harvest again to resume.")
	Step()
end

function Harvest.Stop()
	running = false
	ns.Print("Harvest paused. /bn harvest resumes it.")
end

function Harvest.Clear()
	running = false
	BagsNastyHarvest = nil
	ns.Print("Harvest data cleared.")
end

function Harvest.Status()
	local h = Store()
	local queued, saved = Progress(h)
	local state = h.done and "done" or (running and "running" or "paused")
	return ("Harvest %s: %d items saved, %d to go, item IDs looked at %d of %d."):format(
		state, saved, queued, math.min(h.nextID - 1, Harvest.MAX_ID), Harvest.MAX_ID)
end
