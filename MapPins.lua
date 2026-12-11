-- MapPins: a "?" on the world map at every NPC who takes something you carry right now. The
-- same strict rule as the bag mark (Engine.ReadyTurnin), so a pin is never a guess. Items in
-- the bank are left out: they are not in hand yet.
--   Hover a pin for who it is and what they take; click it for a waypoint.
-- Off while the Questie addon is loaded, which draws its own turn-in icons there.
-- The pins are plain frames on the map's canvas (no pin templates, no map data provider).

local _, ns = ...

local MapPins = {}
ns.MapPins = MapPins

local SIZE = 18 -- on screen, whatever the map's zoom

-- True when the pins should be drawn.
function MapPins.Enabled()
	return ns.db ~= nil and ns.db.mapPins ~= false and not ns.Compat.IsAddOnLoaded("Questie")
end

-- Every place to hand something in now: { { name, zone, zoneID, x, y, itemID, items = { names } } },
-- one per NPC spot, each with all the carried items that NPC takes.
function MapPins.List()
	local a = ns.snapshot and ns.snapshot.assessment
	local out, byKey = {}, {}
	for _, e in ipairs(a and a.entries or {}) do
		local ready = e.location ~= "bank" and e.result.readyTurnin
		local t = ready and not ready.fromBank and ns.QuestData.Here(ready)
		if t and t.name and t.x and t.y and t.zoneID then
			local key = ("%s:%s:%.1f:%.1f"):format(t.name, t.zoneID, t.x, t.y)
			local pin = byKey[key]
			if not pin then
				pin = { name = t.name, zone = t.zone, zoneID = t.zoneID, x = t.x, y = t.y,
					itemID = e.group.itemID, items = {} }
				byKey[key] = pin
				out[#out + 1] = pin
			end
			local facts = e.group.item
			pin.items[#pin.items + 1] = ns.String(type(facts) == "table" and facts.name) or e.group.link
				or ns.L["item %d"]:format(e.group.itemID)
		end
	end
	return out
end

-- Where a spot on map `from` (0-1) falls on map `shown`: x, y in 0-1, or nil when it is not on it.
function MapPins.Project(from, x, y, shown)
	if from == shown then
		return x, y
	end
	local M = C_Map
	if type(M) ~= "table" or type(M.GetMapRectOnMap) ~= "function" then
		return nil
	end
	local ok, minX, maxX, minY, maxY = pcall(M.GetMapRectOnMap, from, shown)
	minX, maxX, minY, maxY = ns.Number(minX), ns.Number(maxX), ns.Number(minY), ns.Number(maxY)
	if not ok or not (minX and maxX and minY and maxY) or maxX <= minX or maxY <= minY then
		return nil
	end
	local px, py = minX + x * (maxX - minX), minY + y * (maxY - minY)
	if px < 0 or px > 1 or py < 0 or py > 1 then
		return nil
	end
	return px, py
end

local frames = {}

-- The map's canvas (what pins sit on), or nil when the map is not there yet.
local function Canvas()
	local map = _G.WorldMapFrame
	if type(map) ~= "table" or type(map.GetCanvas) ~= "function" or type(map.GetMapID) ~= "function" then
		return nil
	end
	local ok, canvas = pcall(map.GetCanvas, map)
	return ok and type(canvas) == "table" and canvas or nil, map
end

-- The i-th pin frame, made on first use.
local function Frame(i, canvas)
	local f = frames[i]
	if f then
		return f
	end
	f = CreateFrame("Button", nil, canvas)
	f:SetFrameStrata("HIGH")
	local icon = f:CreateTexture(nil, "OVERLAY")
	icon:SetTexture(ns.MEDIA .. "turnin")
	icon:SetAllPoints()
	f:SetScript("OnEnter", function(self)
		local pin = self.pin
		if not pin or type(GameTooltip) ~= "table" then
			return
		end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(ns.EscapeText(pin.name), 1, 0.9, 0.2)
		GameTooltip:AddLine(("%s %.1f, %.1f"):format(pin.zone or "", pin.x, pin.y), 0.7, 0.7, 0.7)
		for _, item in ipairs(pin.items) do
			GameTooltip:AddLine(ns.L["Turn in: %s"]:format(item), 1, 1, 1)
		end
		GameTooltip:Show()
	end)
	f:SetScript("OnLeave", function()
		if type(GameTooltip) == "table" then
			GameTooltip:Hide()
		end
	end)
	f:SetScript("OnClick", function(self)
		if self.pin then
			ns.Waypoint.ForItem(self.pin.itemID)
		end
	end)
	frames[i] = f
	return f
end

-- Draws the pins that fall on the map being shown, and hides the rest.
function MapPins.Refresh()
	local canvas, map = Canvas()
	if not canvas then
		return
	end
	local used = 0
	local visible = type(map.IsShown) ~= "function" or map:IsShown()
	if visible and MapPins.Enabled() then
		local ok, shown = pcall(map.GetMapID, map)
		shown = ok and ns.Number(shown) or nil
		local width, height = ns.Number((canvas:GetWidth())), ns.Number((canvas:GetHeight()))
		local scale = ns.Number((canvas:GetScale())) or 1
		for _, pin in ipairs(shown and width and height and MapPins.List() or {}) do
			local from = ns.QuestData.UiMapID(pin.zoneID)
			local x, y
			if from then
				x, y = MapPins.Project(from, pin.x / 100, pin.y / 100, shown)
			end
			if x then
				used = used + 1
				local f = Frame(used, canvas)
				f.pin = pin
				-- The canvas zooms; the pin keeps its size on screen.
				f:SetSize(SIZE / scale, SIZE / scale)
				f:ClearAllPoints()
				f:SetPoint("CENTER", canvas, "TOPLEFT", x * width, -y * height)
				f:Show()
			end
		end
	end
	for i = used + 1, #frames do
		frames[i]:Hide()
	end
end

-- At login: redraws when the map opens, changes map or zooms, and after every scan.
function MapPins.Setup()
	local map = _G.WorldMapFrame
	if type(map) ~= "table" or type(hooksecurefunc) ~= "function" then
		return
	end
	local function Later()
		pcall(MapPins.Refresh)
	end
	if type(map.HookScript) == "function" then
		pcall(map.HookScript, map, "OnShow", Later)
	end
	for _, method in ipairs({ "OnMapChanged", "OnCanvasScaleChanged" }) do
		if type(map[method]) == "function" then
			pcall(hooksecurefunc, map, method, Later)
		end
	end
	ns.Listen("SNAPSHOT_UPDATED", Later)
	ns.On("ZONE_CHANGED_NEW_AREA", Later)
end
