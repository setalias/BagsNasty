-- Tooltip: adds the verdict to item tooltips, with why, where the item is and who takes it in.
--
--   [icon] Keep: Needed for unstarted quest:
--       [20] Arcanic Systems Manual
--       Owen Thadd
--       Undercity 73.2, 33.6
--
-- The lines sit at the bottom, under a blank line.
-- Only reads what the last scan worked out, plus a lookup for items you do not carry (out of
-- combat). Turned off with /bn tooltip off.

local _, ns = ...

local Tooltip = {}
ns.Tooltip = Tooltip

local WHITE = { 0.9, 0.9, 0.9 }
local GREY = { 0.7, 0.7, 0.7 }

-- The colors of Keep while a quest wants the item: those of its mark (Overlay.QuestState).
local READY = { 0.4, 0.85, 0.4 } -- the Keep green
local QUEST_COLORS = { HERE = READY, AWAY = { 0.62, 0.8, 0.62 }, ACTIVE = { 0.75, 0.75, 0.75 },
	WANTED = { 0.75, 0.75, 0.75 } }

-- Short enough to keep on one line without widening the tooltip much: a quest name, an NPC
-- with their title, a place. Long sentences still wrap.
Tooltip.SHORT = 56
function Tooltip.Short(text)
	local plain = ns.StripColors(text):gsub("||", "|")
	return #plain <= Tooltip.SHORT
end

-- Everything under the verdict line is indented, so it reads as belonging to it.
Tooltip.INDENT = "    "

-- The first line leads with an icon for the verdict, so it reads at a glance.
local function Icon(path)
	return "|T" .. path .. ":0|t "
end
local MEDIA = ns.MEDIA
Tooltip.ICONS = {
	KEEP = Icon(MEDIA .. "keep"), -- green check
	USE = Icon(MEDIA .. "use"), -- blue !
	-- REVIEW has no icon: a "?" always means a quest, as below.
	VENDOR = Icon(MEDIA .. "sell"), -- gold coin
	DISCARD = Icon(MEDIA .. "trash"), -- red X
	-- The bag slot's quest marks. The numbers: file size, the part of the picture to show (most of
	-- the glow is cut off, so the "?" is as big as the others).
	HERE = "|T" .. MEDIA .. "ready:0:0:0:0:128:128:14:114:14:114|t ", -- bright green ?
	AWAY = Icon(MEDIA .. "away"), -- pale green ?
	ACTIVE = Icon(MEDIA .. "unknown"), -- grey ?
	WANTED = Icon(MEDIA .. "start"), -- grey !
}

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
	if not result.action then
		return nil
	end
	local color = ns.Assess.COLORS[info.action] or WHITE
	local icon = Tooltip.ICONS[info.action] or ""
	-- The same mark as on its bag slot. Use and Maybe keep their own word color: they say what to
	-- do, not how far the quest is.
	local state = info.turnin and ns.Overlay.ReadyState(result) or ns.Overlay.QuestState(result)
	if state then
		icon = Tooltip.ICONS[state]
		color = state == "HERE" and info.turnin and ns.Assess.TURNIN_COLOR
			or (info.turnin or info.action == "KEEP") and QUEST_COLORS[state] or color
	end
	-- The sentence can run over several lines ("Used by repeatable quest:" then the quest).
	local lines = {}
	for part in info.why:gmatch("[^\n]+") do
		local wrap = true
		if #lines == 0 then
			part = icon .. ns.ColorCode(color) .. info.label .. ":|r " .. part
		else
			wrap = not Tooltip.Short(part)
			part = Tooltip.INDENT .. part
		end
		lines[#lines + 1] = { part, WHITE[1], WHITE[2], WHITE[3], wrap }
	end
	-- Details are short facts (an NPC, a place, a reward): kept whole on their line, since a
	-- wrapped piece would lose its indent and read as a new fact.
	-- The turn-in NPC and place take the color of the "?" when the item can be handed in now.
	for i, text in ipairs(info.lines) do
		local c = info.ready and info.ready[i] and QUEST_COLORS[state] or GREY
		lines[#lines + 1] = { Tooltip.INDENT .. text, c[1], c[2], c[3], not Tooltip.Short(text) }
	end
	return lines
end

-- True for the side-by-side comparison tooltips, which get no lines.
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
	local lines = Tooltip.LinesFor(itemID) or {}
	-- The account's recipes that use it, under the verdict (2026-12-23).
	for _, line in ipairs(ns.Recipes and ns.Recipes.LinesFor(itemID) or {}) do
		lines[#lines + 1] = line
	end
	if #lines == 0 then
		return
	end
	tooltip:AddLine(" ")
	for _, line in ipairs(lines) do
		tooltip:AddLine(line[1], line[2], line[3], line[4], line[5] ~= false)
	end
end

-- The item ID in an item link, or nil.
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

-- Wraps Questie's item tooltip lookup so its item lines are left out while the setting is on.
-- Returns true when hooked (or already hooked).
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

-- Registers the tooltip hook (TooltipDataProcessor, or OnTooltipSetItem on older clients) and
-- the Questie filter. Runs once, SETUP_DELAY seconds after login.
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
