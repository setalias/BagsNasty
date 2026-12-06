-- /bn harvest: a one-time tool for building Bags Nasty's own item list from what the Forever
-- client itself knows. It walks every item ID, keeps the kinds of items a quest or event might
-- hand out (consumables, reagents, quest items, keys, miscellaneous), and saves what the game
-- says about each one to BagsNastyHarvest. Nothing here judges items; it only collects facts.
-- Combat first: it pauses in combat and picks up where it left off.

local _, ns = ...

local Harvest = {}
ns.Harvest = Harvest

local String, Number, Known = ns.String, ns.Number, ns.Known

Harvest.MAX_ID = 300000
Harvest.SCAN_PER_TICK = 4000 -- instant lookups, read from the client's own files
Harvest.LOAD_PER_TICK = 20 -- full lookups per tick, which may ask the server
Harvest.MAX_INFLIGHT = 40 -- items waiting on the server at once
Harvest.TIMEOUT = 10 -- seconds before an unanswered item waits for the next pass
Harvest.TICK = 0.1
Harvest.PASSES = 3

-- Item classes worth collecting: consumable, reagent, quest, key, miscellaneous.
Harvest.CLASSES = { [0] = true, [5] = true, [12] = true, [13] = true, [15] = true }

local running = false

-- The saved harvest (BagsNastyHarvest), created on first use.
local function Store()
	BagsNastyHarvest = type(BagsNastyHarvest) == "table" and BagsNastyHarvest or {}
	local h = BagsNastyHarvest
	h.items = h.items or {}
	h.queue = h.queue or {}
	h.nextID = h.nextID or 1
	return h
end

-- Tooltip text without color codes or plural markers, or nil.
local function Clean(text)
	text = String(text)
	if not text then
		return nil
	end
	text = ns.StripColors(text):gsub("|4[^:;]*:([^;]*);", "%1")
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

-- The spell an item casts when used: name, spellID, or nil.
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
		return nil, "no item info"
	end
	local lines = TooltipLines(itemID)
	if not lines then
		return nil, "no tooltip"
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

-- How many item IDs wait in the queue and how many items are saved.
local function Progress(h)
	return ns.Count(h.queue), ns.Count(h.items)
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

-- Phase 2: read each queued item in full. Items already cached are read at once. The rest are
-- asked for a few at a time, and read when the server answers (GET_ITEM_INFO_RECEIVED). An item
-- the server says does not exist, or that never answers, is dropped and counted, so the harvest
-- always ends. Unanswered items get another pass before they are dropped.
local inflight = {} -- [itemID] = time asked; not saved, rebuilt after a reload

-- Stores one item's facts and takes it off the queue.
local function Save(h, id, facts)
	h.items[id] = facts
	h.queue[id] = nil
	inflight[id] = nil
end

-- Gives up on an item the server never answered for.
local function Drop(h, id)
	h.queue[id] = nil
	inflight[id] = nil
	h.missing = (h.missing or 0) + 1
end

-- GET_ITEM_INFO_RECEIVED: the server answered for an item we asked about.
function Harvest.OnItemInfo(itemID, success)
	local h = BagsNastyHarvest
	if type(h) ~= "table" or not inflight[itemID] then
		return
	end
	if success == false then
		h.why = h.why or {}
		h.why["server says no such item"] = (h.why["server says no such item"] or 0) + 1
		Drop(h, itemID) -- the server does not have it
		return
	end
	local facts = Harvest.Read(itemID)
	if facts then
		Save(h, itemID, facts)
	end
end

-- Second phase: full lookups for the queued items, a few per tick, retrying unanswered ones
-- on later passes (Harvest.PASSES).
local function LoadStep(h)
	if not h.list then
		h.list, h.pos, h.pass, h.retry = {}, 1, 1, {}
		for id in pairs(h.queue) do
			h.list[#h.list + 1] = id
		end
		table.sort(h.list)
	end
	local now = ns.Now()
	-- Unanswered for too long: try once more next pass, or give up.
	for id, asked in pairs(inflight) do
		local facts, why = Harvest.Read(id)
		if facts then
			Save(h, id, facts)
		elseif now - asked > Harvest.TIMEOUT then
			inflight[id] = nil
			if h.pass >= Harvest.PASSES then
				h.why = h.why or {}
				h.why[why or "?"] = (h.why[why or "?"] or 0) + 1
				Drop(h, id)
			else
				h.retry[#h.retry + 1] = id
			end
		end
	end
	-- Ask for more, keeping a limited number waiting on the server.
	local budget = Harvest.LOAD_PER_TICK
	local waiting = ns.Count(inflight)
	while budget > 0 and waiting < Harvest.MAX_INFLIGHT and h.pos <= #h.list do
		local id = h.list[h.pos]
		h.pos = h.pos + 1
		if h.queue[id] then
			local facts = Harvest.Read(id)
			if facts then
				Save(h, id, facts)
			else
				inflight[id] = now
				waiting = waiting + 1
				if C_Item.RequestLoadItemDataByID then
					pcall(C_Item.RequestLoadItemDataByID, id)
				end
			end
			budget = budget - 1
		end
	end
	if h.pos <= #h.list or waiting > 0 then
		return false
	end
	if #h.retry == 0 then
		return true
	end
	h.list, h.pos, h.pass, h.retry = h.retry, 1, h.pass + 1, {}
	return false
end

local lastReport = 0

-- One tick: the instant scan of item IDs first, then the full lookups. Reschedules itself
-- until done; pauses in combat.
local function Step()
	if not running then
		return
	end
	if ns.InCombat() then
		C_Timer.After(1, Step) -- combat first: wait it out
		return
	end
	local h = Store()
	local finished
	if not h.scanned then
		ScanStep(h)
	else
		finished = LoadStep(h)
	end
	if finished then
		running = false
		h.done = true
		h.finished = time and time() or nil
		local _, saved = Progress(h)
		ns.Print(("Harvest done: %d items saved, %d never loaded. Type /reload to write it to disk.")
			:format(saved, h.missing or 0))
		for why, n in pairs(h.why or {}) do
			ns.Print(("  %d: %s"):format(n, why))
		end
		return
	end
	local now = GetTime and GetTime() or 0
	if now - lastReport > 15 then
		lastReport = now
		local queued, saved = Progress(h)
		if h.scanned then
			ns.Print(("Harvest: %d items saved, %d to go (pass %d, %d waiting on the server, %d the server does not have).")
				:format(saved, queued, h.pass or 1, ns.Count(inflight), h.missing or 0))
		else
			ns.Print(("Harvest: looking through item IDs, %d of %d."):format(h.nextID - 1, Harvest.MAX_ID))
		end
	end
	C_Timer.After(Harvest.TICK, Step)
end

-- Starts or resumes the harvest.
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
	if h.list then
		-- Resuming after a reload: what was waiting on the server is asked for again.
		h.pos = 1
	end
	running = true
	lastReport = 0
	ns.Print("Harvest started. It pauses in combat and survives a /reload; run /bn harvest again to resume.")
	Step()
end

-- Pauses the harvest; /bn harvest resumes it.
function Harvest.Stop()
	running = false
	ns.Print("Harvest paused. /bn harvest resumes it.")
end

-- Stops and throws away everything collected.
function Harvest.Clear()
	running = false
	wipe(inflight)
	BagsNastyHarvest = nil
	ns.Print("Harvest data cleared.")
end

-- One line on how far the harvest got.
function Harvest.Status()
	local h = Store()
	local queued, saved = Progress(h)
	local state = h.done and "done" or (running and "running" or "paused")
	return ("Harvest %s: %d items saved, %d to go, item IDs looked at %d of %d."):format(
		state, saved, queued, math.min(h.nextID - 1, Harvest.MAX_ID), Harvest.MAX_ID)
end

ns.On("GET_ITEM_INFO_RECEIVED", function(_, itemID, success)
	if running then
		Harvest.OnItemInfo(itemID, success)
	end
end)

-- /bn harvest [stop|clear|status]. Only in a copy of the addon from the repository: the
-- release zip leaves this file out (see .pkgmeta and the TOC).
function Harvest.Command(arg)
	if arg == "stop" then
		Harvest.Stop()
	elseif arg == "clear" then
		Harvest.Clear()
	elseif arg == "status" then
		ns.Print(Harvest.Status())
	else
		Harvest.Start()
	end
end
