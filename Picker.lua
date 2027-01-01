-- Picker: the window behind "Select items" on the Always keep and Always sell pages: a grid of what is in
-- your bags and bank. A click puts an item on the list, another click takes it off. It draws the last scan;
-- nothing here reads the bags.

local _, ns = ...
local Kit = LibStub("ForeverKit-1")
local L = ns.L

local Picker = {}
ns.Picker = Picker

local NAME = "BagsNastyPicker"
local WIDTH, HEIGHT = 300, 330
local MIN_W, MIN_H, MAX_W, MAX_H = 220, 180, 700, 800
local SLOT, GAP = 36, 5
local EDGE = 4 -- room around the grid for the gold edge and the corner icons
local HEAD_H = 20
local OTHER_ALPHA = 0.35 -- an item that is on the other list

-- The two lists: the marks, the click, the corner icon, and which items can go on it.
Picker.LISTS = {
	keep = { title = L["Select items to always keep"], icon = ns.MEDIA .. "keep", other = "sell",
		has = function(id) return ns.Assess.Marked(id) end,
		toggle = function(...) return ns.Verdicts.ToggleMark(...) end,
		fits = function() return true end },
	sell = { title = L["Select items to always sell"], icon = ns.MEDIA .. "sell", other = "keep",
		has = function(id) return ns.Assess.SellMarked(id) end,
		toggle = function(...) return ns.Verdicts.ToggleSellMark(...) end,
		-- Only what a vendor pays for, as in the verdict list's menu. One already on it can come off.
		fits = function(id, facts)
			return ((facts and facts.sellPrice) or 0) > 0 or ns.Assess.SellMarked(id)
		end },
}

-- The items of groups (Scanner.Group) that can go on list key, each item once, in bag order:
-- { { itemID, name, count, icon, quality }, ... }.
function Picker.Items(groups, key)
	local list, byID = {}, {}
	for _, g in ipairs(groups or {}) do
		local seen = byID[g.itemID]
		if seen then
			seen.count = seen.count + (g.count or 0)
		elseif Picker.LISTS[key].fits(g.itemID, g.item) then
			local item = { itemID = g.itemID, name = ns.GroupName(g), count = g.count or 0,
				icon = ns.Compat.ItemIcon(g.itemID), quality = g.item and g.item.quality }
			byID[g.itemID] = item
			list[#list + 1] = item
		end
	end
	return list
end

local panel, scroll, content, none -- the window, made on first use
local current -- the list it fills: "keep" or "sell"
local heads, slots = {}, {} -- made as they are needed, and used again
Picker.slots = slots -- for tests

-- Slot i of the grid.
local function Slot(i)
	local s = slots[i]
	if s then
		return s
	end
	local C = Kit.COLORS
	s = CreateFrame("Button", nil, content)
	s:SetSize(SLOT, SLOT)
	s.ring = Kit.Tex(s, C.gold) -- the gold edge of an item on the list
	s.ring:SetPoint("TOPLEFT", -2, 2)
	s.ring:SetPoint("BOTTOMRIGHT", 2, -2)
	s.icon = s:CreateTexture(nil, "ARTWORK")
	s.icon:SetAllPoints()
	s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	s.count = Kit.Text(s, 11, C.text)
	s.count:SetPoint("BOTTOMRIGHT", -2, 2)
	s.mark = s:CreateTexture(nil, "OVERLAY")
	s.mark:SetSize(16, 16)
	s.mark:SetPoint("TOPLEFT", -4, 4)
	s:SetScript("OnClick", function()
		if s.itemID then
			Picker.LISTS[current].toggle(s.itemID, ns.Assess.ForItem(s.itemID), s.itemName)
		end
	end)
	s:SetScript("OnEnter", function()
		if s.itemID then
			GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(s.itemID)
			GameTooltip:Show()
		end
	end)
	s:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	slots[i] = s
	return s
end

-- Shows an item in a slot: gold edge and the list's icon when it is on this list, faded with the other
-- list's icon when it is on that one.
local function PaintSlot(s, item)
	local def = Picker.LISTS[current]
	local other = Picker.LISTS[def.other]
	local on, away = def.has(item.itemID), other.has(item.itemID)
	s.itemID, s.itemName, s.on, s.away = item.itemID, item.name, on, away
	s.icon:SetTexture(item.icon)
	s.icon:SetAlpha(away and not on and OTHER_ALPHA or 1)
	s.count:SetText(item.count > 1 and tostring(item.count) or "")
	s.ring:SetShown(on)
	s.mark:SetShown(on or away)
	s.mark:SetTexture(on and def.icon or other.icon)
end

-- What the window shows: the bags, then the bank as last seen. { { label, items }, ... }, without empty ones.
function Picker.Sections(snapshot, key)
	local out = {}
	local function Add(label, groups)
		local items = Picker.Items(groups, key)
		if #items > 0 then
			out[#out + 1] = { label = label, items = items }
		end
	end
	if snapshot then
		Add(L["Bags"], snapshot.groups)
		Add(L["Bank"], snapshot.bank and snapshot.bank.groups)
	end
	return out
end

-- Fills the window again, if it is open: after a click, a new scan, a new size.
function Picker.Refresh()
	if not Picker.IsShown() then
		return
	end
	local width = scroll:GetWidth() or 0
	local per = math.max(1, math.floor((width - 2 * EDGE + GAP) / (SLOT + GAP)))
	local y, n = 0, 0
	local sections = Picker.Sections(ns.snapshot, current)
	for i, section in ipairs(sections) do
		local head = heads[i] or Kit.Text(content, 12, Kit.COLORS.gold)
		heads[i] = head
		head:SetText(section.label)
		head:ClearAllPoints()
		head:SetPoint("TOPLEFT", EDGE, -y)
		head:Show()
		y = y + HEAD_H
		for at, item in ipairs(section.items) do
			n = n + 1
			local s = Slot(n)
			PaintSlot(s, item)
			s:ClearAllPoints()
			s:SetPoint("TOPLEFT", EDGE + ((at - 1) % per) * (SLOT + GAP),
				-(y + math.floor((at - 1) / per) * (SLOT + GAP)))
			s:Show()
		end
		y = y + math.ceil(#section.items / per) * (SLOT + GAP) + 8
	end
	for i = #sections + 1, #heads do
		heads[i]:Hide()
	end
	for i = n + 1, #slots do
		slots[i].itemID = nil
		slots[i]:Hide()
	end
	none:SetShown(n == 0)
	content:SetSize(math.max(1, width), math.max(1, y))
	scroll.Update()
end

-- Builds the window.
local function Create()
	panel = Kit.NewPanel({
		name = NAME, title = "", width = WIDTH, height = HEIGHT,
		db = function()
			return ns.db
		end,
		pointKey = "pickerPoint", sizeKey = "pickerSize",
		resize = { MIN_W, MIN_H, MAX_W, MAX_H },
	})
	scroll, content = Kit.ScrollArea(panel.body)
	none = Kit.Text(content, 12, Kit.COLORS.dim)
	none:SetPoint("TOPLEFT", EDGE, 0)
	none:SetText(L["Nothing here can go on this list."])
	panel.frame:SetScript("OnSizeChanged", Picker.Refresh)
end

-- True while the window is open.
function Picker.IsShown()
	return panel ~= nil and panel:IsShown()
end

-- Opens the window for a list ("keep" or "sell"), beside the settings window until the player has moved it.
function Picker.Open(key)
	if not panel then
		Create()
	end
	current = key
	panel:SetTitle(Picker.LISTS[key].title)
	local settings = ns.Settings.frame
	if settings and not ns.db.pickerPoint then
		panel.frame:ClearAllPoints()
		panel.frame:SetPoint("TOPLEFT", settings, "TOPRIGHT", 12, 0)
	end
	panel:Show()
	scroll:SetVerticalScroll(0)
	Picker.Refresh()
end

-- Closes the window.
function Picker.Close()
	if panel then
		panel:Hide()
	end
end

-- "Select items": opens the window, and the same button again closes it.
function Picker.Toggle(key)
	if Picker.IsShown() and current == key then
		Picker.Close()
	else
		Picker.Open(key)
	end
end

-- The bags changed, or a mark did.
ns.Listen("SNAPSHOT_UPDATED", Picker.Refresh)
