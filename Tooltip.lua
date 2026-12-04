-- Tooltip: adds the verdict to item tooltips, with why, where the item is and who takes it in.
--
--   Bags Nasty: Your call
--   For "Arcanic Systems Manual", a level 20 quest. You are 49: turn it in if you pass by, ...
--   Deliver to Owen Thadd (Librarian), Undercity 73.2, 33.6
--
-- The lines go at the bottom, under a blank line, after anything other addons add.
-- Only reads what the last scan worked out, plus a lookup for items you do not carry (out of
-- combat). Turned off with /bn tooltip off.

local _, ns = ...

local Tooltip = {}
ns.Tooltip = Tooltip

local WHITE = { 0.9, 0.9, 0.9 }
local GREY = { 0.7, 0.7, 0.7 }

-- Lines to add for an item id: { { text, r, g, b }, ... }, or nil.
function Tooltip.LinesFor(itemID)
	if not ns.db or ns.db.tooltips == false then
		return nil
	end
	local result = ns.Assess.ForItem(itemID)
	if not result or not result.action then
		return nil
	end
	local info = ns.Assess.Explain(result)
	local color = ns.Assess.COLORS[info.action] or WHITE
	local lines = {
		{ ns.TITLE .. ": " .. info.label, color[1], color[2], color[3] },
		{ info.why, WHITE[1], WHITE[2], WHITE[3] },
	}
	for _, text in ipairs(info.lines) do
		lines[#lines + 1] = { text, GREY[1], GREY[2], GREY[3] }
	end
	return lines
end

local function IsCompare(tooltip)
	return tooltip == _G.ShoppingTooltip1 or tooltip == _G.ShoppingTooltip2
end

-- Lines go at the very bottom: they are added one frame after the tooltip is built, after the
-- lines other addons add when it shows, with a blank line above them. A token per tooltip makes
-- sure a tooltip that was cleared or rebuilt in between is left alone.
local tokens = setmetatable({}, { __mode = "k" })
local hooked = setmetatable({}, { __mode = "k" })

local function Bump(tooltip)
	tokens[tooltip] = (tokens[tooltip] or 0) + 1
	return tokens[tooltip]
end

local function Append(tooltip, token, lines)
	if tokens[tooltip] ~= token then
		return -- cleared or showing something else now
	end
	if type(tooltip.IsShown) == "function" and not tooltip:IsShown() then
		return
	end
	Bump(tooltip) -- once per build
	tooltip:AddLine(" ")
	for _, line in ipairs(lines) do
		tooltip:AddLine(line[1], line[2], line[3], line[4], true)
	end
	tooltip:Show() -- resize to fit the new lines
end

local function Add(tooltip, itemID)
	if not tooltip or IsCompare(tooltip) then
		return
	end
	if type(tooltip.IsForbidden) == "function" and tooltip:IsForbidden() then
		return
	end
	if not hooked[tooltip] and type(tooltip.HookScript) == "function" then
		hooked[tooltip] = true
		pcall(tooltip.HookScript, tooltip, "OnTooltipCleared", Bump)
		pcall(tooltip.HookScript, tooltip, "OnHide", Bump)
	end
	local token = Bump(tooltip)
	itemID = ns.Number(itemID)
	if not itemID then
		return
	end
	local lines = Tooltip.LinesFor(itemID)
	if not lines then
		return
	end
	C_Timer.After(0, function()
		local ok, err = pcall(Append, tooltip, token, lines)
		if not ok then
			ns.lastError = "tooltip: " .. tostring(err)
		end
	end)
end

local function ItemIDFromLink(link)
	link = ns.String(link)
	local id = link and link:match("item:(%d+)")
	return id and tonumber(id) or nil
end

function Tooltip.Setup()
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

ns.Listen("LOGIN", Tooltip.Setup)
