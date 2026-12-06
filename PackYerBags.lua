-- Pack Yer Bags: when your bags are full and you try to loot something, a small window offers
-- the cheapest junk in your bags, with what each is worth. The cheapest is picked for you when it
-- is worth less than the loot; when everything is worth more, the window says so and picks
-- nothing. Press Delete & Loot: that one item is deleted and the loot is picked up. Cancel leaves
-- the loot.
--
-- Nothing is ever deleted without that button press. Only these can be offered:
--   * grey (junk) items, except quest items Bags Nasty has not judged Trash or Sell
--   * items Bags Nasty itself judged Trash or Sell (finished quest leftovers), except gear,
--     consumables and crafting materials
--   * white trade goods and crafting materials, only when the player turns that on
-- and never: bags, gems, recipes, quivers, keys, locked items, items with no vendor price,
-- anything Bags Nasty says to Keep, Use or Maybe, anything marked to always keep, and anything
-- on the never-offer list (right-click an item in the window).
--
-- The rules live in plain functions (Pack.Eligible, Pack.Value, Pack.Choices) that tests drive
-- without frames. The window is built the first time it is needed.

local _, ns = ...

local Pack = {}
ns.Pack = Pack

Pack.NAME = "Pack Yer Bags"
Pack.CHOICES = 3 -- how many bag items the window offers
Pack.AUCTION_DAYS = 7 -- Auctionator prices older than this are ignored
Pack.AUCTION_CUT = 0.95 -- what an auction pays after the house's cut
Pack.WAIT = 3 -- seconds to wait for the game to confirm a delete
Pack.SCALE_MIN, Pack.SCALE_MAX = 0.5, 1.5

local Number, String = ns.Number, ns.String

-- Item classes that are never offered, whatever their quality.
local NEVER_CLASS = {
	[1] = true, -- containers (bags)
	[3] = true, -- gems
	[9] = true, -- recipes
	[11] = true, -- quivers and ammo pouches
	[13] = true, -- keys
}
local CLASS_TRADE_GOODS = 7
local CLASS_CONSUMABLE = 0
local CLASS_QUEST = 12

-- Bags Nasty verdicts that mean "get rid of it".
local DUMP = { DISCARD = true, VENDOR = true }
-- Verdicts that mean "hold on to it": never offered.
local HOLD = { KEEP = true, USE = true, REVIEW = true }

-- -------------------------------------------------------------------- settings

function Pack.Enabled()
	return ns.db ~= nil and ns.db.pack ~= false
end

-- db.packNever[itemID] = item name: items the player said never to offer.
function Pack.Never()
	local db = ns.db
	if not db then
		return {}
	end
	if type(db.packNever) ~= "table" then
		db.packNever = {}
	end
	return db.packNever
end

-- -------------------------------------------------------------------- rules

local function IsGear(facts)
	local loc = facts.equipLoc
	if not loc or loc == "" or loc:find("NON_EQUIP", 1, true) then
		return false
	end
	return true
end

-- May this bag item be offered for deletion? `slot` is Compat.SlotItem's answer, `facts`
-- Compat.ItemFacts', `verdict` Bags Nasty's result for the item (or nil). Returns true, or
-- false and a short reason (for tests and debug).
function Pack.Eligible(slot, facts, verdict, tradeGoods)
	if not slot or not facts then
		return false, "unknown item"
	end
	local itemID = slot.itemID
	if slot.isLocked then
		return false, "locked"
	end
	if Pack.Never()[itemID] then
		return false, "never offer"
	end
	if ns.Assess and ns.Assess.Marked(itemID) then
		return false, "always keep"
	end
	local action = verdict and verdict.action
	if HOLD[action] then
		return false, "Bags Nasty says " .. action
	end
	if NEVER_CLASS[facts.classID] then
		return false, "protected kind of item"
	end
	-- No vendor price: odd items (event tokens, quest leftovers) are only offered when Bags Nasty
	-- itself judged them Trash or Sell.
	if (facts.sellPrice or 0) <= 0 and not DUMP[action] then
		return false, "no vendor price"
	end
	local quality = slot.quality or facts.quality
	if quality == 0 then
		if facts.classID == CLASS_QUEST and not DUMP[action] then
			return false, "quest item"
		end
		return true
	end
	-- Materials (cloth, herbs, meat, fish...) only with the trade goods option, whatever Bags Nasty
	-- says: a finished quest does not make a crafting material junk.
	if facts.classID == CLASS_TRADE_GOODS or facts.isCraftingReagent == true then
		if tradeGoods and quality == 1 and not slot.isBound then
			return true
		end
		return false, "trade goods"
	end
	-- Potions, food, scrolls: useful whatever their quest status.
	if facts.classID == CLASS_CONSUMABLE then
		return false, "consumable"
	end
	if DUMP[action] then
		if IsGear(facts) then
			return false, "gear"
		end
		return true
	end
	return false, "not junk"
end

-- What a stack is worth in copper: the better of its vendor price and a recent auction price
-- after the house's cut (bound items cannot be listed). nil when neither is known.
function Pack.Value(itemID, count, facts, bound)
	local unit = facts and facts.sellPrice or nil
	if not bound and ns.Compat then
		local price, age = ns.Compat.AuctionPrice(itemID)
		if price and (age == nil or age <= Pack.AUCTION_DAYS) then
			local auction = math.floor(price * Pack.AUCTION_CUT)
			if not unit or auction > unit then
				unit = auction
			end
		end
	end
	if not unit then
		return nil
	end
	return unit * math.max(count or 1, 1)
end

-- Can freeing a slot in a bag of this family make room for an item of this family? Family 0
-- bags hold anything; profession bags (herbs, ore, enchanting...) only hold their own kind.
function Pack.Fits(bagFamily, itemFamily)
	if not bagFamily or bagFamily == 0 then
		return true
	end
	if not itemFamily or itemFamily == 0 then
		return false
	end
	local band = type(bit) == "table" and bit.band
	return band ~= nil and band(bagFamily, itemFamily) ~= 0
end

local function ItemFamily(itemID)
	local C = C_Item
	if type(C) == "table" and type(C.GetItemFamily) == "function" then
		local ok, family = pcall(C.GetItemFamily, itemID)
		if ok then
			return Number(family) or 0
		end
	end
	return 0
end

local function ItemGUID(bag, slot)
	local C = C_Item
	if type(ItemLocation) ~= "table" or type(C) ~= "table" or type(C.GetItemGUID) ~= "function" then
		return nil
	end
	local ok, guid = pcall(function()
		return C.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot))
	end)
	return ok and String(guid) or nil
end

local function GUIDInBags(guid)
	local C = C_Item
	if type(C) == "table" and type(C.IsItemGUIDInInventory) == "function" then
		local ok, inBags = pcall(C.IsItemGUIDInInventory, guid)
		if ok then
			return inBags == true
		end
	end
	return nil
end

local function VerdictFor(itemID)
	local a = ns.snapshot and ns.snapshot.assessment
	return a and a.byItem and a.byItem[itemID] or nil
end

-- Every bag item that may be offered to make room for `loot` ({ itemID, family }), cheapest
-- first: { bag, slot, itemID, link, name, icon, count, value, guid }.
function Pack.Candidates(loot)
	local C = ns.Compat
	local tradeGoods = ns.db and ns.db.packTradeGoods == true
	local out = {}
	for _, bag in ipairs(C.CarriedBags()) do
		local _, family = C.FreeSlots(bag)
		if Pack.Fits(family, loot.family) then
			for slotIndex = 1, C.NumSlots(bag) do
				local slot = C.SlotItem(bag, slotIndex)
				if slot and slot.itemID ~= loot.itemID then
					local facts = C.ItemFacts(slot.itemID)
					if Pack.Eligible(slot, facts, VerdictFor(slot.itemID), tradeGoods) then
						local value = Pack.Value(slot.itemID, slot.count, facts, slot.isBound)
						if value then
							out[#out + 1] = {
								bag = bag,
								slot = slotIndex,
								itemID = slot.itemID,
								link = slot.link,
								name = facts.name,
								icon = slot.icon,
								count = slot.count or 1,
								value = value,
							}
						end
					end
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if a.value ~= b.value then
			return a.value < b.value
		end
		if a.count ~= b.count then
			return a.count < b.count
		end
		if a.bag ~= b.bag then
			return a.bag < b.bag
		end
		return a.slot < b.slot
	end)
	return out
end

-- The cheapest candidates, at most Pack.CHOICES, whatever they are worth: the window shows
-- them even when they are all worth more than the loot (then nothing is picked for the player).
function Pack.Choices(loot)
	local out = {}
	for _, c in ipairs(Pack.Candidates(loot)) do
		out[#out + 1] = c
		if #out == Pack.CHOICES then
			break
		end
	end
	return out
end

-- The first choice is picked for the player only when it is worth less than the loot.
function Pack.DefaultPick(loot, choices)
	if choices[1] and choices[1].value < loot.value then
		return 1
	end
	return nil
end

-- -------------------------------------------------------------------- loot window

local lootOpen, lastLootSlot = false, nil

-- The loot window slot as { slot, itemID, link, name, icon, count, value, family }, or nil when
-- it holds no item (money, currency, already taken) or its value cannot be worked out.
function Pack.LootItem(slot)
	if not slot or type(GetLootSlotLink) ~= "function" or type(GetLootSlotInfo) ~= "function" then
		return nil
	end
	if type(GetNumLootItems) == "function" and slot > (Number(GetNumLootItems()) or 0) then
		return nil
	end
	local link = String(GetLootSlotLink(slot))
	local itemID = link and tonumber(link:match("item:(%d+)"))
	if not itemID then
		return nil
	end
	local icon, name, count = GetLootSlotInfo(slot)
	local facts = ns.Compat.ItemFacts(itemID)
	local value = facts and Pack.Value(itemID, Number(count), facts, facts.bindType == 1)
	if not value then
		return nil
	end
	return {
		slot = slot,
		itemID = itemID,
		link = link,
		name = String(name) or facts.name,
		icon = icon,
		count = Number(count) or 1,
		value = value,
		family = ItemFamily(itemID),
	}
end

-- The loot slot the player just tried to take: the one clicked last if it still holds an item,
-- otherwise the first item left in the window (autoloot takes items without a click).
function Pack.StuckSlot()
	if lastLootSlot and Pack.LootItem(lastLootSlot) then
		return lastLootSlot
	end
	local n = type(GetNumLootItems) == "function" and Number(GetNumLootItems()) or 0
	for slot = 1, n do
		if Pack.LootItem(slot) then
			return slot
		end
	end
	return nil
end

-- -------------------------------------------------------------------- money text

-- Money with the game's coin icons where the client offers them, else "1g 2s 3c".
local function Money(copper)
	local C = C_CurrencyInfo
	local fn = (type(C) == "table" and C.GetCoinTextureString) or GetCoinTextureString
	if type(fn) == "function" then
		local ok, text = pcall(fn, copper)
		if ok and type(text) == "string" and text ~= "" then
			return text
		end
	end
	return ns.Export.Money(copper)
end
Pack.Money = Money

-- "2s 48c", or "2s 48c (62c each)" for a stack.
local function Worth(item)
	local text = Money(item.value)
	if (item.count or 1) > 1 then
		text = text .. " (" .. Money(math.floor(item.value / item.count + 0.5)) .. " each)"
	end
	return text
end

local function Label(item)
	local text = item.link or ns.EscapeText(item.name or ("item " .. item.itemID))
	if (item.count or 1) > 1 then
		text = text .. " x" .. item.count
	end
	return text
end

-- -------------------------------------------------------------------- window

local frame
local state = { loot = nil, choices = {}, selected = nil, pending = nil }
Pack.state = state -- for tests

local Render -- forward

-- The window's size as a scale, 0.5 to 1.5 (Settings slider, or Ctrl + mouse wheel on it).
function Pack.Scale()
	local v = tonumber(ns.db and ns.db.packScale) or 0.8
	return math.max(Pack.SCALE_MIN, math.min(Pack.SCALE_MAX, v))
end

function Pack.SetScale(value)
	value = math.floor((tonumber(value) or 0.8) * 20 + 0.5) / 20 -- steps of 5%
	ns.db.packScale = math.max(Pack.SCALE_MIN, math.min(Pack.SCALE_MAX, value))
	if frame then
		frame:SetScale(Pack.Scale())
	end
end

local function SavePosition()
	local point, _, relativePoint, x, y = frame:GetPoint(1)
	if point then
		ns.db.packPoint = { point, relativePoint, x, y }
	end
end

local function RestorePosition()
	frame:ClearAllPoints()
	local p = ns.db and ns.db.packPoint
	if type(p) == "table" and p[1] then
		frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	else
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
	end
end

-- Right-click on a choice: never offer that item again; the next cheapest takes its place.
function Pack.NeverOffer(itemID, name)
	Pack.Never()[itemID] = name or ("item " .. itemID)
	ns.Print(("%s: never offering %s again. Undo in Settings."):format(Pack.NAME,
		ns.EscapeText(name or ("item " .. itemID))))
	if ns.Options and ns.Options.refresh then
		ns.Options.refresh()
	end
	if frame and frame:IsShown() then
		Pack.Refresh()
	end
end

local function ChoiceMenu(row)
	local c = row.choice
	if not c then
		return
	end
	local M = _G.MenuUtil
	if type(M) ~= "table" or type(M.CreateContextMenu) ~= "function" then
		Pack.NeverOffer(c.itemID, c.name) -- no menus on this client: right-click is the action
		return
	end
	M.CreateContextMenu(row, function(_, root)
		root:CreateTitle(c.name or ("item " .. c.itemID))
		root:CreateButton("Never offer this item", function()
			Pack.NeverOffer(c.itemID, c.name)
		end)
	end)
end

local ROW_W, ROW_H = 250, 38

local function ChoiceRow(i)
	local row = frame.rows[i]
	if row then
		return row
	end
	row = CreateFrame("Button", nil, frame)
	row:SetSize(ROW_W, ROW_H)
	row:SetPoint("TOPLEFT", 196, -60 - (i - 1) * (ROW_H + 4))
	row.selected = row:CreateTexture(nil, "BACKGROUND")
	row.selected:SetAllPoints()
	row.selected:SetColorTexture(1, 0.82, 0, 0.22)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(32, 32)
	row.icon:SetPoint("LEFT", 3, 0)
	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	row.name:SetPoint("TOPLEFT", 42, -4)
	row.name:SetWidth(ROW_W - 46)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.value:SetPoint("BOTTOMLEFT", 42, 5)
	row.value:SetJustifyH("LEFT")
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnClick", function(self, button)
		if button == "RightButton" then
			ChoiceMenu(self)
		else
			state.selected = self.index
			Render()
		end
	end)
	row:SetScript("OnEnter", function(self)
		local c = self.choice
		if c then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetBagItem(c.bag, c.slot)
			GameTooltip:AddLine("Right-click: never offer this item", 0.6, 0.6, 0.6)
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	frame.rows[i] = row
	return row
end

local function BuildFrame()
	local NAME = "BagsNastyPackYerBags"
	frame = CreateFrame("Frame", NAME, UIParent, "ButtonFrameTemplate")
	frame:SetSize(470, 272)
	frame:SetFrameStrata("DIALOG")
	frame:SetToplevel(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		SavePosition()
	end)
	frame:SetClampedToScreen(true)
	frame:Hide()
	table.insert(UISpecialFrames, NAME)
	if type(ButtonFrameTemplate_HidePortrait) == "function" then
		pcall(ButtonFrameTemplate_HidePortrait, frame)
	end
	if frame.SetTitle then
		frame:SetTitle(Pack.NAME .. ": bags full")
	end
	frame.rows = {}

	-- Left: the loot.
	local lootLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	lootLabel:SetPoint("TOPLEFT", 18, -36)
	lootLabel:SetText("Trying to loot")
	local lootButton = CreateFrame("Button", nil, frame)
	lootButton:SetSize(44, 44)
	lootButton:SetPoint("TOPLEFT", 18, -56)
	lootButton.icon = lootButton:CreateTexture(nil, "ARTWORK")
	lootButton.icon:SetAllPoints()
	lootButton:SetScript("OnEnter", function(self)
		local loot = state.loot
		if loot then
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			if loot.slot then
				GameTooltip:SetLootItem(loot.slot)
			else
				GameTooltip:SetBagItem(loot.bag, loot.bagSlot) -- preview
			end
			GameTooltip:Show()
		end
	end)
	lootButton:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	frame.lootButton = lootButton
	local lootName = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	lootName:SetPoint("TOPLEFT", 18, -106)
	lootName:SetWidth(160)
	lootName:SetJustifyH("LEFT")
	frame.lootName = lootName
	local lootValue = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	lootValue:SetPoint("TOPLEFT", lootName, "BOTTOMLEFT", 0, -4)
	lootValue:SetJustifyH("LEFT")
	frame.lootValue = lootValue

	-- Right: what to delete for it.
	local bagLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	bagLabel:SetPoint("TOPLEFT", 196, -36)
	bagLabel:SetText("Delete one of these for it")

	-- Shown in place of the choices when nothing can be offered.
	local empty = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	empty:SetPoint("TOPLEFT", 196, -62)
	empty:SetWidth(250)
	empty:SetJustifyH("LEFT")
	empty:SetText("Nothing in your bags can be deleted for it. Only grey items, and items Bags Nasty "
		.. "says to Sell or Trash, are ever offered.")
	frame.empty = empty

	-- A warning when everything on offer is worth more than the loot.
	local warn = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	warn:SetPoint("BOTTOMLEFT", 18, 66)
	warn:SetPoint("RIGHT", -18, 0)
	warn:SetJustifyH("CENTER")
	warn:SetTextColor(1, 0.4, 0.4)
	frame.warn = warn

	local note = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	note:SetPoint("BOTTOMLEFT", 18, 44)
	note:SetPoint("RIGHT", -18, 0)
	note:SetJustifyH("CENTER")
	frame.note = note

	local ok = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	ok:SetSize(140, 24)
	ok:SetPoint("BOTTOM", 0, 12)
	ok:SetText("Delete & Loot")
	ok:SetScript("OnClick", function()
		Pack.Confirm()
	end)
	frame.ok = ok
	local cancel = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	cancel:SetSize(100, 24)
	cancel:SetPoint("BOTTOMRIGHT", -16, 12)
	cancel:SetText("Cancel")
	cancel:SetScript("OnClick", function()
		Pack.Close()
	end)
	frame:SetScript("OnHide", function()
		if not state.pending then
			state.loot = nil
		end
	end)
	frame:SetScale(Pack.Scale())
	frame:EnableMouseWheel(true)
	frame:SetScript("OnMouseWheel", function(_, delta)
		if IsControlKeyDown() then
			Pack.SetScale(Pack.Scale() + delta * 0.05)
			if ns.Options and ns.Options.refresh then
				ns.Options.refresh()
			end
		end
	end)
	RestorePosition()
end

Render = function()
	local loot = state.loot
	frame.lootButton.icon:SetTexture(loot.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
	frame.lootName:SetText(Label(loot))
	frame.lootValue:SetText("Worth " .. Worth(loot))
	for i, c in ipairs(state.choices) do
		local row = ChoiceRow(i)
		row.index, row.choice = i, c
		row.icon:SetTexture(c.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
		row.name:SetText(Label(c))
		-- Red when deleting it would lose money.
		row.value:SetText(c.value >= loot.value and ("|cffff6060" .. Worth(c) .. "|r") or Worth(c))
		if i == state.selected then
			row.selected:Show()
		else
			row.selected:Hide()
		end
		row:Show()
	end
	for i = #state.choices + 1, #frame.rows do
		frame.rows[i]:Hide()
		frame.rows[i].choice = nil
	end
	local n = #state.choices
	if n == 0 then
		frame.empty:Show()
	else
		frame.empty:Hide()
	end
	if n > 0 and state.choices[1].value >= loot.value then
		frame.warn:SetText("Everything here is worth more than the loot. Click one only if you still want the swap.")
	else
		frame.warn:SetText("")
	end
	local pick = state.selected and state.choices[state.selected]
	if state.preview then
		frame.note:SetText("Preview: nothing is deleted. Close it with Cancel.")
		frame.ok:Disable()
	elseif pick then
		frame.note:SetText(("Deletes %s  <->  Picks up %s"):format(Label(pick), Label(loot)))
		frame.ok:Enable()
	else
		frame.note:SetText(n > 0 and "Click an item to pick it." or "")
		frame.ok:Disable()
	end
end

-- Works out the choices again (bags changed, an item was set to never offer). Closes the window
-- only when the loot is gone.
function Pack.Refresh()
	if state.preview then
		return
	end
	local loot = state.loot and Pack.LootItem(state.loot.slot)
	if not loot or loot.link ~= state.loot.link then
		Pack.Close()
		return
	end
	local keep = state.choices[state.selected]
	state.loot = loot
	state.choices = Pack.Choices(loot)
	state.selected = Pack.DefaultPick(loot, state.choices)
	-- Keep the player's pick if it is still on offer.
	for i, c in ipairs(state.choices) do
		if keep and c.bag == keep.bag and c.slot == keep.slot and c.itemID == keep.itemID then
			state.selected = i
		end
	end
	Render()
end

-- Opens the window for one loot slot. Returns true when it opened.
function Pack.Offer(slot)
	local loot = Pack.LootItem(slot)
	if not loot then
		return false
	end
	local choices = Pack.Choices(loot)
	if not frame then
		BuildFrame()
	end
	state.preview = false
	state.loot, state.choices, state.selected = loot, choices, Pack.DefaultPick(loot, choices)
	Render()
	frame:Show()
	return true
end

-- Shows the window as it would look, using the most valuable item in your bags as the loot.
-- Nothing can be deleted from it.
function Pack.Preview()
	local C = ns.Compat
	local best
	for _, bag in ipairs(C.CarriedBags()) do
		for slotIndex = 1, C.NumSlots(bag) do
			local slot = C.SlotItem(bag, slotIndex)
			local facts = slot and C.ItemFacts(slot.itemID)
			local value = facts and Pack.Value(slot.itemID, slot.count, facts, slot.isBound)
			if value and (not best or value > best.value) then
				best = { bag = bag, bagSlot = slotIndex, itemID = slot.itemID, link = slot.link, name = facts.name,
					icon = slot.icon, count = slot.count or 1, value = value, family = ItemFamily(slot.itemID) }
			end
		end
	end
	if not best then
		ns.Print(("%s: put something in your bags to preview the window."):format(Pack.NAME))
		return
	end
	if not frame then
		BuildFrame()
	end
	state.preview = true
	state.loot, state.choices = best, Pack.Choices(best)
	state.selected = Pack.DefaultPick(best, state.choices)
	Render()
	frame:Show()
end

function Pack.Close()
	state.preview = false
	state.loot = nil
	if frame then
		frame:Hide()
	end
end

function Pack.IsShown()
	return frame ~= nil and frame:IsShown()
end

-- -------------------------------------------------------------------- delete, then loot

local function Fail(message)
	state.pending = nil
	ns.Print(("%s: |cffff6060%s|r"):format(Pack.NAME, message))
	if Pack.IsShown() and state.loot then
		Render()
	end
end

-- The Delete & Loot button. Checks once more that the bag slot still holds the same item and
-- the loot is still there, deletes that exact item (by its unique id, so a bag that shifted can
-- never cost a different item), then loots once the game confirms the delete.
function Pack.Confirm()
	local loot, pick = state.loot, state.choices[state.selected]
	if state.pending or state.preview or not loot or not pick then
		return
	end
	local now = Pack.LootItem(loot.slot)
	if not now or now.link ~= loot.link then
		Pack.Close()
		Fail("the loot is gone, nothing was deleted.")
		return
	end
	local slot = ns.Compat.SlotItem(pick.bag, pick.slot)
	local guid = ItemGUID(pick.bag, pick.slot)
	if not slot or slot.itemID ~= pick.itemID or (slot.count or 1) ~= pick.count or not guid then
		Fail("your bags changed, have another look.")
		Pack.Refresh()
		return
	end
	local C = C_Item
	-- restricted-ok: only checks that the function exists.
	if type(C) ~= "table" or type(C.DeleteItem) ~= "function" then
		Fail("this game client does not let addons delete items.")
		return
	end
	state.pending = { guid = guid, pick = pick, loot = loot, started = GetTime() }
	-- If the game blocks the delete (in combat, say), ADDON_ACTION_BLOCKED or the timeout reports it.
	-- restricted-ok: only ever runs from the Delete & Loot button, the player's own click.
	local ok, err = pcall(C.DeleteItem, guid)
	if not ok then
		Fail("the game refused the delete (" .. tostring(err) .. "). Nothing was deleted.")
		return
	end
	frame.ok:Disable()
	C_Timer.After(Pack.WAIT, function()
		if state.pending and state.pending.guid == guid then
			Fail(("the game did not delete %s. Nothing was deleted."):format(Label(pick)))
			if frame:IsShown() then
				Pack.Refresh()
			end
		end
	end)
end

-- Bags changed. If a delete is waiting and the item is gone, loot.
function Pack.OnBagsChanged()
	local p = state.pending
	if not p then
		if Pack.IsShown() then
			Pack.Refresh()
		end
		return
	end
	local inBags = GUIDInBags(p.guid)
	if inBags == nil then
		local slot = ns.Compat.SlotItem(p.pick.bag, p.pick.slot)
		inBags = slot ~= nil and slot.itemID == p.pick.itemID
	end
	if inBags then
		return
	end
	state.pending = nil
	local stillThere = Pack.LootItem(p.loot.slot)
	if stillThere and stillThere.link == p.loot.link then
		LootSlot(p.loot.slot)
		ns.Print(("%s: deleted %s (%s), looting %s (%s)."):format(Pack.NAME, Label(p.pick),
			ns.Export.Money(p.pick.value), Label(p.loot), ns.Export.Money(p.loot.value)))
	else
		ns.Print(("%s: deleted %s, but the loot window closed before %s could be looted."):format(
			Pack.NAME, Label(p.pick), Label(p.loot)))
	end
	Pack.Close()
end

-- -------------------------------------------------------------------- events

function Pack.Setup()
	if type(hooksecurefunc) == "function" and type(LootSlot) == "function" then
		hooksecurefunc("LootSlot", function(slot)
			lastLootSlot = slot
		end)
	end
	ns.On("LOOT_OPENED", function()
		lootOpen, lastLootSlot = true, nil
	end)
	ns.On("LOOT_CLOSED", function()
		lootOpen, lastLootSlot = false, nil
		if not state.pending then
			Pack.Close()
		end
	end)
	ns.On("UI_ERROR_MESSAGE", function(_, _, message)
		if not lootOpen or not Pack.Enabled() or state.pending or message ~= ERR_INV_FULL then
			return
		end
		local slot = Pack.StuckSlot()
		if slot and not (Pack.IsShown() and state.loot and state.loot.slot == slot) then
			Pack.Offer(slot)
		end
	end)
	ns.On("BAG_UPDATE_DELAYED", function()
		Pack.OnBagsChanged()
	end)
	ns.On("ADDON_ACTION_BLOCKED", function(_, addon, what)
		if addon == ns.ADDON and state.pending then
			Fail(("the game blocked the delete (%s). Nothing was deleted."):format(tostring(what)))
		end
	end)
	ns.On("ADDON_ACTION_FORBIDDEN", function(_, addon, what)
		if addon == ns.ADDON and state.pending then
			Fail(("the game blocked the delete (%s). Nothing was deleted."):format(tostring(what)))
		end
	end)
end
