-- Tooltip: adds the verdict to item tooltips, with why, where the item is and who takes it in.
--
--   Maybe: ...
--   For "Arcanic Systems Manual", a level 20 quest. You are 49: turn it in if you pass by, ...
--   Owen Thadd
--   Undercity 73.2, 33.6
--
-- The lines sit at the bottom, under a blank line.
-- Only reads what the last scan worked out, plus a lookup for items you do not carry (out of
-- combat). Turned off with /bn tooltip off.

local _, ns = ...

local Tooltip = {}
ns.Tooltip = Tooltip

local WHITE = { 0.9, 0.9, 0.9 }
local GREY = { 0.7, 0.7, 0.7 }
local HINT = { 0.4, 0.75, 1 } -- the waypoint key: a control, not a fact

-- Short enough to keep on one line without widening the tooltip much: a quest name, an NPC
-- with their title, a place. Long sentences still wrap.
Tooltip.SHORT = 56
function Tooltip.Short(text)
	local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("||", "|")
	return #plain <= Tooltip.SHORT
end

-- Everything under the verdict line is indented, so it reads as belonging to it.
Tooltip.INDENT = "    "

-- The first line leads with an icon for the verdict, so it reads at a glance.
local function Icon(path)
	return "|T" .. path .. ":0|t "
end
local MEDIA = "Interface\\AddOns\\BagsNasty\\media\\"
Tooltip.ICONS = {
	KEEP = Icon(MEDIA .. "keep"), -- green check
	USE = Icon(MEDIA .. "use"), -- blue !
	REVIEW = Icon(MEDIA .. "maybe"), -- amber ?
	VENDOR = Icon(MEDIA .. "sell"), -- gold coin
	DISCARD = Icon(MEDIA .. "trash"), -- red X
	UNKNOWN = Icon(MEDIA .. "unknown"), -- grey ?
}

local function Hex(c)
	return ("|cff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255)
end

-- Lines to add for an item id: { { text, r, g, b }, ... }, or nil. The first line is the verdict in
-- its color followed by the reason; details follow in grey.
function Tooltip.LinesFor(itemID)
	if not ns.db or ns.db.tooltips == false then
		return nil
	end
	local result = ns.Assess.ForItem(itemID)
	if not result then
		return nil
	end
	local info = ns.Assess.Explain(result)
	if result.unplaced then
		return nil -- not a quest item, and nothing to add
	end
	if not result.action then
		return nil
	end
	local color = ns.Assess.COLORS[info.action] or WHITE
	-- The sentence can run over several lines ("Used by repeatable quest:" then the quest).
	local lines = {}
	for part in info.why:gmatch("[^\n]+") do
		local wrap = true
		if #lines == 0 then
			part = (Tooltip.ICONS[info.action] or "") .. Hex(color) .. info.label .. ":|r " .. part
		else
			wrap = not Tooltip.Short(part)
			part = Tooltip.INDENT .. part
		end
		lines[#lines + 1] = { part, WHITE[1], WHITE[2], WHITE[3], wrap }
	end
	-- Details are short facts (an NPC, a place, a reward): kept whole on their line, since a
	-- wrapped piece would lose its indent and read as a new fact.
	for _, text in ipairs(info.lines) do
		lines[#lines + 1] = { Tooltip.INDENT .. text, GREY[1], GREY[2], GREY[3], not Tooltip.Short(text) }
	end
	local hint = Tooltip.WaypointHint(itemID)
	if hint then
		lines[#lines + 1] = { Tooltip.INDENT .. hint, HINT[1], HINT[2], HINT[3], false }
	end
	return lines
end

-- "Alt + W: waypoint", when a waypoint key is set and the key would find a place for this item
-- (a turn-in NPC or a creature to summon). Nothing when no key is set: the welcome tour and
-- Settings say how to pick one.
function Tooltip.WaypointHint(itemID)
	local key = ns.db and ns.db.wayKey
	if not key or not ns.Waypoint then
		return nil
	end
	local target = ns.Waypoint.Target(itemID)
	if not target then
		return nil
	end
	return ("%s: waypoint"):format(ns.Waypoint.Label(key))
end

local function IsCompare(tooltip)
	return tooltip == _G.ShoppingTooltip1 or tooltip == _G.ShoppingTooltip2
end

-- Lines are added while the game builds the tooltip, under a blank line. (Adding them after it
-- showed needed a re-layout that made tooltips flicker in game; see SETUP_DELAY below instead.)
local function Add(tooltip, itemID)
	itemID = ns.Number(itemID)
	if not itemID or not tooltip or IsCompare(tooltip) then
		return
	end
	if type(tooltip.IsForbidden) == "function" and tooltip:IsForbidden() then
		return
	end
	Tooltip.lastItemID = itemID -- for the waypoint key and /bn way
	if ns.Waypoint then
		ns.Waypoint.Watch(tooltip, itemID)
	end
	local lines = Tooltip.LinesFor(itemID)
	if not lines then
		return
	end
	tooltip:AddLine(" ")
	for _, line in ipairs(lines) do
		tooltip:AddLine(line[1], line[2], line[3], line[4], line[5] ~= false)
	end
end

local function ItemIDFromLink(link)
	link = ns.String(link)
	local id = link and link:match("item:(%d+)")
	return id and tonumber(id) or nil
end

-- Questie adds its own quest lines (name and progress) to item tooltips, which repeat ours. With the
-- setting on (default), its item lines are left out; its NPC and object tooltips are untouched.
-- Questie looks item lines up by keys starting "i_" through QuestieTooltips.GetTooltip, which it
-- keeps stable for other addons (Plater reads it too), so only those keys are filtered.
function Tooltip.HideQuestieItems()
	local db = ns.db
	return db ~= nil and db.hideQuestieItems ~= false and db.tooltips ~= false
end

function Tooltip.HookQuestie()
	if Tooltip.questieHooked then
		return true
	end
	local loader = _G.QuestieLoader
	if type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then
		return false
	end
	local ok, module = pcall(loader.ImportModule, loader, "QuestieTooltips")
	if not ok or type(module) ~= "table" or type(module.GetTooltip) ~= "function" then
		return false
	end
	local original = module.GetTooltip
	module.GetTooltip = function(key, ...)
		if type(key) == "string" and key:sub(1, 2) == "i_" and Tooltip.HideQuestieItems() then
			return nil
		end
		return original(key, ...)
	end
	Tooltip.questieHooked = true
	return true
end

function Tooltip.Setup()
	pcall(Tooltip.HookQuestie)
	if Tooltip.ready then
		return
	end
	Tooltip.ready = true
	local processor = _G.TooltipDataProcessor
	if type(processor) == "table" and type(processor.AddTooltipPostCall) == "function"
		and type(Enum) == "table" and type(Enum.TooltipDataType) == "table" then
		processor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
			local ok, err = pcall(Add, tooltip, type(data) == "table" and data.id or nil)
			if not ok then
				ns.lastError = "tooltip: " .. tostring(err)
			end
		end)
		Tooltip.path = "TooltipDataProcessor"
		return
	end
	-- Older tooltip API.
	if type(GameTooltip) == "table" and type(GameTooltip.HookScript) == "function" then
		GameTooltip:HookScript("OnTooltipSetItem", function(tooltip)
			local ok, err = pcall(function()
				local _, link = tooltip:GetItem()
				Add(tooltip, ItemIDFromLink(link))
			end)
			if not ok then
				ns.lastError = "tooltip: " .. tostring(err)
			end
		end)
		Tooltip.path = "OnTooltipSetItem"
		return
	end
	Tooltip.path = "missing"
end

-- Tooltip additions run in the order they were registered. Registering a few seconds after login,
-- after other addons have registered theirs (at load or at login), puts these lines last, at the
-- bottom of the tooltip, without redrawing it.
Tooltip.SETUP_DELAY = 3

ns.Listen("LOGIN", function()
	C_Timer.After(Tooltip.SETUP_DELAY, Tooltip.Setup)
end)
