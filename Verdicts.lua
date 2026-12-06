-- Verdicts: a readable window of everything Bags Nasty judged in your bags, keyring and bank.
-- Opened with a right-click on the minimap button (or /bn list). The most actionable verdicts
-- come first: Trash, Sell, Maybe, Use, Keep. Hovering a row shows the item's full tooltip.
-- The Export button opens the copyable text version.

local _, ns = ...

local Verdicts = {}
ns.Verdicts = Verdicts

local NAME = "BagsNastyVerdicts"
local WIDTH, HEIGHT = 660, 520
local ROW = 20
local COLUMNS = { icon = 8, name = 32, count = 236, where = 280, why = 336 }
Verdicts.ORDER = { "DISCARD", "VENDOR", "REVIEW", "USE", "KEEP" }
local WHERE = { bags = "Bags", bank = "Bank", keyring = "Keyring" }

local frame

local function Hex(c)
	return ("|cff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255)
end

local function ItemName(group)
	return (group.item and group.item.name) or ("item " .. group.itemID)
end

local function QualityHex(quality)
	local C = C_Item
	if type(quality) == "number" and type(C) == "table" and type(C.GetItemQualityColor) == "function" then
		local ok, _, _, _, hex = pcall(C.GetItemQualityColor, quality)
		if ok and type(hex) == "string" then
			return "|c" .. hex
		end
	end
	return "|cffffffff"
end

local function IconFor(e)
	local first = e.group.stacks and e.group.stacks[1]
	if first and first.icon then
		return first.icon
	end
	local C = C_Item
	if type(C) == "table" and type(C.GetItemIconByID) == "function" then
		local ok, icon = pcall(C.GetItemIconByID, e.group.itemID)
		if ok then
			return icon
		end
	end
	return "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- The table's content, worked out without any frames (tested on its own):
-- { counts = "...", note, sections = { { action, label, color,
--   rows = { { itemID, name, count, where, why, icon, quality } } } } }
function Verdicts.Build(snapshot)
	local a = snapshot and snapshot.assessment
	local out = { sections = {} }
	if not a then
		out.empty = "Nothing judged yet. Open your bags once, or wait a moment after logging in."
		return out
	end
	local byAction = {}
	for _, e in ipairs(a.entries) do
		local list = byAction[e.result.action] or {}
		byAction[e.result.action] = list
		local info = ns.Assess.Explain(e.result, snapshot, true)
		list[#list + 1] = {
			itemID = e.group.itemID,
			name = ItemName(e.group),
			count = e.group.countUnknown and "?" or tostring(e.group.count or 1),
			where = WHERE[e.location or "bags"] or tostring(e.location),
			why = ns.Assess.OneLine(info.why),
			icon = IconFor(e),
			quality = e.group.item and e.group.item.quality,
			result = e.result,
			marked = e.result.marked ~= nil,
			sellPrice = e.group.item and e.group.item.sellPrice,
		}
	end
	local parts = {}
	for _, action in ipairs(Verdicts.ORDER) do
		local rows = byAction[action]
		if rows and #rows > 0 then
			table.sort(rows, function(x, y)
				return x.name < y.name
			end)
			local color = ns.Assess.COLORS[action] or { 1, 1, 1 }
			local label = ns.Assess.LABELS[action] or action
			out.sections[#out.sections + 1] = { action = action, label = label, color = color, rows = rows }
			parts[#parts + 1] = ("%s%d %s|r"):format(Hex(color), #rows, label)
		end
	end
	if #(a.unplaced or {}) > 0 then
		local rows = {}
		for _, e in ipairs(a.unplaced) do
			rows[#rows + 1] = {
				itemID = e.group.itemID,
				name = ItemName(e.group),
				count = e.group.countUnknown and "?" or tostring(e.group.count or 1),
				where = WHERE[e.location or "bags"] or tostring(e.location),
				why = ns.Assess.UNPLACED_TEXT,
				icon = IconFor(e),
				quality = e.group.item and e.group.item.quality,
				result = e.result,
			}
		end
		table.sort(rows, function(x, y)
			return x.name < y.name
		end)
		out.sections[#out.sections + 1] = { action = "UNKNOWN", label = "No verdict yet", color = { 0.6, 0.6, 0.6 },
			rows = rows }
		parts[#parts + 1] = ("|cff999999%d no verdict yet|r"):format(#rows)
	end
	out.counts = #parts > 0 and table.concat(parts, "    ") or "No quest items or junk found."
	out.payoff = ns.Assess.PayoffText(snapshot)
	out.sellable = 0
	for _, e in ipairs(a.entries) do
		if e.result.action == "VENDOR" and e.location ~= "bank" then
			out.sellable = out.sellable + 1
		end
	end
	if a.quest and a.quest.state == "building" then
		out.note = "Quest data is still loading, so some quest items read Maybe for now."
	elseif a.quest and a.quest.state == "unavailable" then
		out.note = "QuestieDB is not available, so quest items read Maybe."
	end
	return out
end

-- ----------------------------------------------------------------- frames

local function Text(parent, template, x, width, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", template)
	fs:SetPoint("LEFT", x, 0)
	fs:SetWidth(width)
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(false)
	return fs
end

local function BuildFrame()
	frame = CreateFrame("Frame", NAME, UIParent, "ButtonFrameTemplate")
	frame:SetSize(WIDTH, HEIGHT)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("HIGH")
	frame:SetToplevel(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:SetClampedToScreen(true)
	frame:Hide()
	table.insert(UISpecialFrames, NAME)
	if type(ButtonFrameTemplate_HidePortrait) == "function" then
		pcall(ButtonFrameTemplate_HidePortrait, frame)
	end
	if frame.SetTitle then
		frame:SetTitle("Bags Nasty: Verdicts")
	end

	local counts = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	counts:SetPoint("TOPLEFT", 16, -34)
	counts:SetPoint("RIGHT", -16, 0)
	counts:SetJustifyH("LEFT")
	frame.counts = counts

	local payoff = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	payoff:SetPoint("TOPLEFT", 16, -52)
	payoff:SetPoint("RIGHT", -16, 0)
	payoff:SetJustifyH("LEFT")
	payoff:SetTextColor(1, 0.82, 0)
	frame.payoff = payoff

	local note = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	note:SetPoint("TOPLEFT", 16, -70)
	note:SetPoint("RIGHT", -16, 0)
	note:SetJustifyH("LEFT")
	frame.note = note

	-- Column headings.
	local head = CreateFrame("Frame", nil, frame)
	head:SetPoint("TOPLEFT", 14, -86)
	head:SetSize(WIDTH - 50, ROW)
	Text(head, "GameFontNormalSmall", COLUMNS.name, 190):SetText("Item")
	Text(head, "GameFontNormalSmall", COLUMNS.count, 36, "RIGHT"):SetText("Qty")
	Text(head, "GameFontNormalSmall", COLUMNS.where, 50):SetText("Where")
	Text(head, "GameFontNormalSmall", COLUMNS.why, 270):SetText("Why")

	local scroll = CreateFrame("ScrollFrame", NAME .. "Scroll", frame, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 14, -108)
	scroll:SetPoint("BOTTOMRIGHT", -34, 44)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(WIDTH - 50, 10)
	scroll:SetScrollChild(content)
	frame.scroll, frame.content = scroll, content
	frame.rows = {}

	local export = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	export:SetSize(140, 24)
	export:SetPoint("BOTTOMLEFT", 14, 12)
	export:SetText("Export as text")
	export:SetScript("OnClick", function()
		ns.Commands.Export()
	end)
	local rescan = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	rescan:SetSize(110, 24)
	rescan:SetPoint("LEFT", export, "RIGHT", 10, 0)
	rescan:SetText("Rescan")
	rescan:SetScript("OnClick", function()
		Verdicts.Show()
	end)
	local options = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	options:SetSize(110, 24)
	options:SetPoint("BOTTOMRIGHT", -14, 12)
	options:SetText("Settings")
	options:SetScript("OnClick", function()
		ns.Options.Open()
	end)
end

-- A row is either a section heading or an item line. Rows are reused between shows.
local function RowFrame(i)
	local row = frame.rows[i]
	if row then
		return row
	end
	row = CreateFrame("Button", nil, frame.content)
	row:SetSize(WIDTH - 50, ROW)
	row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(ROW - 4, ROW - 4)
	row.icon:SetPoint("LEFT", COLUMNS.icon, 0)
	row.name = Text(row, "GameFontHighlightSmall", COLUMNS.name, 196)
	row.count = Text(row, "GameFontHighlightSmall", COLUMNS.count, 36, "RIGHT")
	row.where = Text(row, "GameFontHighlightSmall", COLUMNS.where, 50)
	row.why = Text(row, "GameFontHighlightSmall", COLUMNS.why, 270)
	row.heading = Text(row, "GameFontNormal", 4, WIDTH - 60)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnEnter", function(self)
		if self.itemID then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(self.itemID)
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	row:SetScript("OnClick", function(self, button)
		if self.action then
			Verdicts.Toggle(self.action)
		elseif self.itemID and button == "RightButton" then
			Verdicts.ItemMenu(self)
		end
	end)
	frame.rows[i] = row
	return row
end

-- Which sections are folded shut. Keep starts folded: it is the long, safe list.
function Verdicts.Collapsed()
	local db = ns.db or {}
	if type(db.collapsed) ~= "table" then
		db.collapsed = { KEEP = true }
	end
	return db.collapsed
end

local function Heading(row, section)
	row.itemID = nil
	row.result = nil
	row.sellPrice = nil
	row.action = section.action
	row.icon:Hide()
	row.name:SetText("")
	row.count:SetText("")
	row.where:SetText("")
	row.why:SetText("")
	local sign = Verdicts.Collapsed()[section.action] and "+" or "-"
	row.heading:SetText(("|cff999999[%s]|r %s%s|r  |cff999999(%d)|r"):format(sign, Hex(section.color), section.label,
		#section.rows))
	row:Show()
end

local function Line(row, item)
	row.itemID = item.itemID
	row.action = nil
	row.heading:SetText("")
	row.result = item.result
	row.itemName = item.name
	row.sellPrice = item.sellPrice
	row.icon:SetTexture(item.icon)
	row.icon:Show()
	row.name:SetText(QualityHex(item.quality) .. ns.EscapeText(item.name) .. "|r"
		.. (item.marked and " |cff66d966(always keep)|r" or ""))
	row.count:SetText(item.count)
	row.where:SetText(item.where)
	row.why:SetText(item.why)
	row:Show()
end

-- Lays out the rows of the last build. Folded sections show only their heading.
function Verdicts.Render(data)
	local collapsed = Verdicts.Collapsed()
	local i = 0
	for _, section in ipairs(data.sections) do
		i = i + 1
		Heading(RowFrame(i), section)
		if not collapsed[section.action] then
			for _, item in ipairs(section.rows) do
				i = i + 1
				Line(RowFrame(i), item)
			end
		end
	end
	for j = i + 1, #frame.rows do
		frame.rows[j]:Hide()
		frame.rows[j].itemID = nil
		frame.rows[j].action = nil
	end
	frame.content:SetHeight(math.max(i * ROW, 10))
	return i
end

-- Clicking a heading folds or unfolds its section, without rescanning the bags.
function Verdicts.Toggle(action)
	local collapsed = Verdicts.Collapsed()
	collapsed[action] = not collapsed[action]
	if frame and frame.data then
		Verdicts.Render(frame.data)
	end
end

Verdicts.HINT = "Click a heading to fold it. Hover a row for the item's tooltip. Right-click a row to always keep it."
Verdicts.VENDOR_HINT = "Right-click a Sell row to sell it. Bags Nasty sells only what you pick."

-- The bag slots (never the bank or the keyring) holding an item, unlocked: { { bag, slot, count } }.
local function CarriedSlots(itemID)
	local out = {}
	for _, bag in ipairs(ns.Compat.CarriedBags()) do
		for slot = 1, ns.Compat.NumSlots(bag) do
			local it = ns.Compat.SlotItem(bag, slot)
			if it and it.itemID == itemID and not it.isLocked then
				out[#out + 1] = { bag = bag, slot = slot, count = it.count or 1 }
			end
		end
	end
	return out
end

-- What right-click Sell would sell now: { slots, count, price } or nil. Only at an open vendor,
-- only for an item whose verdict is Sell to vendor right now (not Sell on auction, not marked to
-- always keep), with a vendor price, out of combat.
function Verdicts.SellOffer(itemID, sellPrice)
	if not Verdicts.merchantOpen or not itemID or (sellPrice or 0) <= 0 then
		return nil
	end
	if type(InCombatLockdown) == "function" and InCombatLockdown() then
		return nil
	end
	local result = ns.Assess.ForItem(itemID)
	if not result or result.action ~= "VENDOR" or result.auction or result.marked then
		return nil
	end
	local slots = CarriedSlots(itemID)
	if #slots == 0 then
		return nil
	end
	local count = 0
	for _, s in ipairs(slots) do
		count = count + s.count
	end
	return { slots = slots, count = count, price = count * sellPrice }
end

-- Sells every carried stack of an item to the open vendor, one stack at a time. The vendor's
-- Buyback tab undoes it.
function Verdicts.Sell(itemID, sellPrice, name)
	local offer = Verdicts.SellOffer(itemID, sellPrice)
	local use = type(C_Container) == "table" and C_Container.UseContainerItem
	if not offer or type(use) ~= "function" then
		ns.Print("Nothing to sell: the vendor closed or the verdict changed.")
		return false
	end
	local i = 0
	local function Step()
		i = i + 1
		local s = offer.slots[i]
		if not s or not Verdicts.merchantOpen then
			ns.ScanNow("sold")
			if frame and frame:IsShown() then
				Verdicts.Show(true)
			end
			return
		end
		local now = ns.Compat.SlotItem(s.bag, s.slot)
		if now and now.itemID == itemID then -- still there: nothing moved it meanwhile
			pcall(use, s.bag, s.slot)
		end
		C_Timer.After(0.2, Step)
	end
	ns.Print(("Selling %d %s for %s. The vendor's Buyback tab undoes it."):format(offer.count,
		ns.EscapeText(name or ("item " .. itemID)), ns.Export.Money(offer.price)))
	Step()
	return true
end

-- Marks or unmarks an item to always keep, says so in chat and shows the new verdicts.
function Verdicts.ToggleMark(itemID, result, name)
	local marked = ns.Assess.ToggleMark(itemID, result, name)
	local label = ns.EscapeText(name or ("item " .. itemID))
	ns.Print(marked and ("Always keeping %s."):format(label) or ("%s is no longer marked to keep."):format(label))
	if frame and frame:IsShown() then
		Verdicts.Show(true)
	else
		ns.ScanNow("mark")
	end
	if ns.Options and ns.Options.refresh then
		ns.Options.refresh()
	end
end

-- Right-click on an item row: always keep (or undo), report a wrong verdict.
function Verdicts.ItemMenu(row)
	local itemID, result, name, price = row.itemID, row.result, row.itemName, row.sellPrice
	local offer = Verdicts.SellOffer(itemID, price)
	local marked = ns.Assess.Marked(itemID)
	local keepText = marked and "Stop always keeping" or "Always keep"
	local M = _G.MenuUtil
	if type(M) ~= "table" or type(M.CreateContextMenu) ~= "function" then
		Verdicts.ToggleMark(itemID, result, name) -- no menus on this client: right-click marks
		return
	end
	M.CreateContextMenu(row, function(_, root)
		root:CreateTitle(name or ("item " .. itemID))
		if offer then
			root:CreateButton(("Sell %d (%s)"):format(offer.count, ns.Export.Money(offer.price)), function()
				Verdicts.Sell(itemID, price, name)
			end)
		end
		root:CreateButton(keepText, function()
			Verdicts.ToggleMark(itemID, result, name)
		end)
		root:CreateButton("Report a wrong verdict", function()
			ns.Report.Show(itemID)
		end)
	end)
end

-- keepPlace: leave the window where it is (a refresh, not a new open).
function Verdicts.Show(keepPlace)
	local snap = ns.ScanNow("verdicts") or ns.snapshot
	if not frame then
		BuildFrame()
	end
	if not keepPlace and frame.atVendor and not frame:IsShown() then
		frame.atVendor = nil
		frame:ClearAllPoints()
		frame:SetPoint("CENTER")
	end
	local data = Verdicts.Build(snap)
	frame.data = data
	frame.counts:SetText(data.empty or data.counts)
	frame.payoff:SetText(data.payoff and (data.payoff:sub(1, 1):upper() .. data.payoff:sub(2) .. ".")
		or (data.empty and "" or "Nothing to sell or throw away right now."))
	frame.note:SetText(data.note or (frame.atVendor and Verdicts.VENDOR_HINT) or Verdicts.HINT)
	local offset = frame.scroll:GetVerticalScroll()
	Verdicts.Render(data)
	frame.scroll:SetVerticalScroll(keepPlace and offset or 0)
	frame:Show()
	return data
end

function Verdicts.IsShown()
	return frame ~= nil and frame:IsShown()
end

-- At a vendor: open beside the vendor's window when there is something to sell, with Sell unfolded.
-- Closes again with the vendor, unless the player had it open already.
function Verdicts.OnMerchantShow()
	Verdicts.merchantOpen = true
	if not ns.db or ns.db.openAtVendor == false or Verdicts.IsShown() then
		return
	end
	local snap = ns.ScanNow("vendor") or ns.snapshot
	local data = snap and Verdicts.Build(snap)
	if not data or (data.sellable or 0) == 0 then
		return
	end
	if not frame then
		BuildFrame()
	end
	Verdicts.Collapsed().VENDOR = nil
	frame.atVendor = true
	frame.openedByVendor = true
	local merchant = _G.MerchantFrame
	frame:ClearAllPoints()
	if merchant and merchant.IsShown and merchant:IsShown() then
		frame:SetPoint("TOPLEFT", merchant, "TOPRIGHT", 12, 0)
	else
		frame:SetPoint("CENTER")
	end
	Verdicts.Show(true)
end

function Verdicts.OnMerchantClosed()
	Verdicts.merchantOpen = nil
	if frame and frame.openedByVendor then
		frame.openedByVendor = nil
		frame:Hide()
	end
	if frame then
		frame.atVendor = nil
	end
end

function Verdicts.Setup()
	ns.On("MERCHANT_SHOW", Verdicts.OnMerchantShow)
	ns.On("MERCHANT_CLOSED", Verdicts.OnMerchantClosed)
end

function Verdicts.Hide()
	if frame then
		frame:Hide()
	end
end
