-- Verdicts: a readable window of everything Bags Nasty judged in your bags, keyring and bank.
-- Opened with a right-click on the minimap button (or /bn list). The most actionable verdicts
-- come first: Trash, Sell, Maybe, Use, Keep. Hovering a row shows the item's full tooltip.
-- The Export button opens the copyable text version.

local _, ns = ...

local Verdicts = {}
ns.Verdicts = Verdicts

local NAME = "BagsNastyVerdicts"
-- A plain, compact panel in the Pack Yer Bags style: counts and payoff on top, the list, one
-- line of notes and two small buttons. No title bar or close button: Close (or Esc) closes it.
local PAD, WIDTH = 8, 480
local ROW = 20
local TOP = 30 -- below the counts line and its divider
local BOTTOM = 34 -- the buttons
local MAX_ROWS = 18 -- taller lists scroll
local MIN_W, MIN_H, MAX_W, MAX_H = 360, 180, 1200, 1000 -- drag-resize limits
local COLUMNS = { icon = 4, name = 24 } -- the why column starts where the name column ends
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
-- carriedOnly: the vendor view, without bank items or items marked to always keep.
function Verdicts.Build(snapshot, carriedOnly)
	local a = snapshot and snapshot.assessment
	local out = { sections = {} }
	if not a then
		out.empty = "Nothing judged yet. Open your bags once, or wait a moment after logging in."
		return out
	end
	local byAction = {}
	-- The vendor view: only what you carry, and nothing you marked to always keep.
	local function Shown(e)
		return not (carriedOnly and (e.location == "bank" or (e.result and e.result.marked)))
	end
	local function Add(e)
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
	for _, e in ipairs(a.entries) do
		if Shown(e) then
			Add(e)
		end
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
	local unplaced = {}
	for _, e in ipairs(a.unplaced or {}) do
		if Shown(e) then
			unplaced[#unplaced + 1] = e
		end
	end
	if #unplaced > 0 then
		local rows = {}
		for _, e in ipairs(unplaced) do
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
	out.payoff = ns.Assess.PayoffText(snapshot, carriedOnly)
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
	frame = CreateFrame("Frame", NAME, UIParent, "BackdropTemplate")
	frame:SetSize(WIDTH, 200)
	frame:SetPoint("CENTER")
	if frame.SetBackdrop then
		frame:SetBackdrop({
			bgFile = "Interface\\Buttons\\WHITE8X8",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		frame:SetBackdropColor(0.05, 0.05, 0.05, 0.92)
		frame:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
	end
	frame:SetFrameStrata("HIGH")
	frame:SetToplevel(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		-- Remembered across sessions, for every open (at a vendor too).
		local point, _, relativePoint, x, y = self:GetPoint(1)
		if point and ns.db then
			ns.db.verdictsPoint = { point, relativePoint, x, y }
		end
	end)
	frame:SetClampedToScreen(true)
	frame:Hide()
	table.insert(UISpecialFrames, NAME)
	frame:SetResizable(true)
	if frame.SetResizeBounds then
		frame:SetResizeBounds(MIN_W, MIN_H, MAX_W, MAX_H)
	end
	local size = ns.db and ns.db.verdictsSize
	if type(size) == "table" and size[1] then
		frame:SetSize(math.max(size[1], MIN_W), math.max(size[2], MIN_H))
	end

	-- Top: "1 Sell  1 Maybe  29 Keep" on the left, what clearing it gives on the right.
	local payoff = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	payoff:SetPoint("TOPRIGHT", -PAD - 2, -PAD - 4)
	payoff:SetJustifyH("RIGHT")
	frame.payoff = payoff
	local counts = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	counts:SetPoint("TOPLEFT", PAD + 2, -PAD - 3)
	counts:SetPoint("RIGHT", payoff, "LEFT", -8, 0)
	counts:SetJustifyH("LEFT")
	counts:SetWordWrap(false)
	frame.counts = counts

	local divider = frame:CreateTexture(nil, "ARTWORK")
	divider:SetColorTexture(1, 1, 1, 0.15)
	divider:SetHeight(1)
	divider:SetPoint("TOPLEFT", PAD, -TOP + 4)
	divider:SetPoint("TOPRIGHT", -PAD, -TOP + 4)

	local scroll = CreateFrame("ScrollFrame", NAME .. "Scroll", frame, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", PAD, -TOP)
	scroll:SetPoint("BOTTOMRIGHT", -PAD - 22, BOTTOM + 14)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(WIDTH - PAD * 2 - 24, 10)
	scroll:SetScrollChild(content)
	frame.scroll, frame.content = scroll, content
	frame.rows = {}

	-- One line for what matters now: how to sell at a vendor, or why verdicts read Maybe.
	local note = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	note:SetPoint("BOTTOMLEFT", PAD, BOTTOM - 2)
	note:SetPoint("RIGHT", -PAD, 0)
	note:SetJustifyH("CENTER")
	frame.note = note

	-- Bottom-right grip: drag to size the window; the size is remembered.
	local grip = CreateFrame("Button", nil, frame)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -3, 3)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetScript("OnMouseDown", function()
		frame.sizing = true
		frame:StartSizing("BOTTOMRIGHT")
	end)
	grip:SetScript("OnMouseUp", function()
		frame:StopMovingOrSizing()
		frame.sizing = nil
		Verdicts.SaveSize()
	end)
	frame:SetScript("OnSizeChanged", function()
		if frame.data then
			Verdicts.Render(frame.data)
		end
	end)

	local export = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	export:SetSize(70, 22)
	export:SetPoint("BOTTOMLEFT", PAD + 2, PAD + 2)
	export:SetText("Export")
	export:SetScript("OnClick", function()
		ns.Commands.Export()
	end)
	local close = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	close:SetSize(70, 22)
	close:SetPoint("BOTTOMRIGHT", -PAD - 18, PAD + 2)
	close:SetText("Close")
	close:SetScript("OnClick", function()
		frame:Hide()
	end)
end

-- A row is either a section heading or an item line. Rows are reused between shows.
local function RowFrame(i)
	local row = frame.rows[i]
	if row then
		return row
	end
	row = CreateFrame("Button", nil, frame.content)
	row:SetSize(WIDTH - PAD * 2 - 24, ROW)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(ROW - 4, ROW - 4)
	row.icon:SetPoint("TOPLEFT", COLUMNS.icon, -2)
	-- Name and why wrap onto more lines when the window is narrow; the row grows to fit.
	row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.name:SetPoint("TOPLEFT", COLUMNS.name, -4)
	row.name:SetJustifyH("LEFT")
	row.why = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	row.why:SetJustifyH("LEFT")
	row.heading = Text(row, "GameFontNormal", 4, WIDTH - PAD * 2 - 32)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnEnter", function(self)
		if self.itemID then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(self.itemID)
			local sell = Verdicts.SellOffer(self.itemID, self.sellPrice)
			GameTooltip:AddLine(sell and "Right-click: sell, always keep or report" or "Right-click: always keep or report",
				0.6, 0.6, 0.6)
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
	row.why:SetText("")
	local sign = Verdicts.Collapsed()[section.action] and "+" or "-"
	row.heading:SetText(("|cff999999%s|r %s%s %d|r"):format(sign, Hex(section.color), section.label, #section.rows))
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
	-- "Name x5 (bank)": the count only past 1, the place only when it is not your bags.
	local extra = ""
	if item.count and item.count ~= "1" then
		extra = extra .. " |cffaaaaaax" .. item.count .. "|r"
	end
	if item.where and item.where ~= WHERE.bags then
		extra = extra .. " |cff999999(" .. item.where:lower() .. ")|r"
	end
	if item.marked then
		extra = extra .. " |cff66d966(always keep)|r"
	end
	row.name:SetText(QualityHex(item.quality) .. ns.EscapeText(item.name) .. "|r" .. extra)
	row.why:SetText(item.why)
	row:Show()
end

-- Lays out the rows of the last build. Folded sections show only their heading.
-- Widths for the current window size: the list, the name column and the why column.
local function Widths()
	local list = math.max((frame:GetWidth() or WIDTH) - PAD * 2 - 24, 100)
	local name = math.floor(math.min(math.max(list * 0.42, 140), 300))
	return list, name, list - COLUMNS.name - name - 10
end

-- Lays out the rows of the last build. Folded sections show only their heading. Item rows are as
-- tall as their wrapped text.
function Verdicts.Render(data)
	local collapsed = Verdicts.Collapsed()
	local list, nameW, whyW = Widths()
	local i, y = 0, 0
	local function Place(row, height)
		row:SetWidth(list)
		row.heading:SetWidth(list - 8)
		row:SetHeight(height)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -y)
		y = y + height
	end
	for _, section in ipairs(data.sections) do
		i = i + 1
		local row = RowFrame(i)
		Heading(row, section)
		Place(row, ROW)
		if not collapsed[section.action] then
			for _, item in ipairs(section.rows) do
				i = i + 1
				row = RowFrame(i)
				row.name:SetWidth(nameW)
				row.why:SetWidth(whyW)
				row.why:ClearAllPoints()
				row.why:SetPoint("TOPLEFT", COLUMNS.name + nameW + 10, -4)
				Line(row, item)
				local text = math.max(row.name:GetStringHeight() or 0, row.why:GetStringHeight() or 0)
				Place(row, math.max(ROW, math.ceil(text) + 8))
			end
		end
	end
	for j = i + 1, #frame.rows do
		frame.rows[j]:Hide()
		frame.rows[j].itemID = nil
		frame.rows[j].action = nil
	end
	frame.content:SetWidth(list)
	frame.content:SetHeight(math.max(y, 10))
	-- Until the player sizes it: as tall as the list, up to MAX_ROWS rows; longer lists scroll.
	if not (ns.db and ns.db.verdictsSize) and not frame.sizing then
		frame:SetHeight(TOP + math.max(math.min(y, MAX_ROWS * ROW), 2 * ROW) + BOTTOM + 20)
	end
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

Verdicts.VENDOR_HINT = "Right-click a Sell row to sell it."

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

-- Fills the window from a snapshot, without scanning again.
local function Fill(snap, keepPlace)
	local data = Verdicts.Build(snap, Verdicts.merchantOpen)
	frame.data = data
	frame.counts:SetText(data.empty or data.counts)
	local payoff = data.payoff and (data.payoff:sub(1, 1):upper() .. data.payoff:sub(2))
	frame.payoff:SetText(payoff or (data.empty and "" or "Nothing to clear"))
	local note = data.note or (Verdicts.merchantOpen and (data.sellable or 0) > 0 and Verdicts.VENDOR_HINT) or ""
	frame.note:SetText(note)
	local offset = frame.scroll:GetVerticalScroll()
	Verdicts.Render(data)
	frame.scroll:SetVerticalScroll(keepPlace and offset or 0)
	return data
end

-- The size and place after a drag of the grip, remembered across sessions.
function Verdicts.SaveSize()
	if not frame or not ns.db then
		return
	end
	ns.db.verdictsSize = { math.floor(frame:GetWidth() + 0.5), math.floor(frame:GetHeight() + 0.5) }
	local point, _, relativePoint, x, y = frame:GetPoint(1)
	if point then
		ns.db.verdictsPoint = { point, relativePoint, x, y }
	end
end

-- Where the player last dragged it; true when there was a saved place.
local function Restore()
	local p = ns.db and ns.db.verdictsPoint
	if type(p) ~= "table" or not p[1] then
		return false
	end
	frame:ClearAllPoints()
	frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	return true
end

-- keepPlace: leave the window where it is (a refresh, not a new open).
function Verdicts.Show(keepPlace)
	local snap = ns.ScanNow("verdicts") or ns.snapshot
	if not frame then
		BuildFrame()
	end
	if not keepPlace and not frame:IsShown() and not Restore() then
		frame:ClearAllPoints()
		frame:SetPoint("CENTER")
	end
	local data = Fill(snap, keepPlace)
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
	local data = snap and Verdicts.Build(snap, true)
	if not data or (data.sellable or 0) == 0 then
		return
	end
	if not frame then
		BuildFrame()
	end
	-- Popped up to sell: Sell open, Keep and Maybe folded away.
	local collapsed = Verdicts.Collapsed()
	collapsed.VENDOR, collapsed.KEEP, collapsed.REVIEW = nil, true, true
	frame.openedByVendor = true
	if not Restore() then
		-- Never dragged: beside the vendor's window, which the game shows just after this event.
		frame:ClearAllPoints()
		frame:SetPoint("CENTER")
		C_Timer.After(0, function()
			local merchant = _G.MerchantFrame
			if not Restore() and merchant and merchant.IsShown and merchant:IsShown() then
				frame:ClearAllPoints()
				frame:SetPoint("TOPLEFT", merchant, "TOPRIGHT", 12, 0)
			end
		end)
	end
	Verdicts.Show(true)
end

function Verdicts.OnMerchantClosed()
	Verdicts.merchantOpen = nil
	if frame and frame.openedByVendor then
		frame.openedByVendor = nil
		frame:Hide()
	end
end

function Verdicts.Setup()
	ns.On("MERCHANT_SHOW", Verdicts.OnMerchantShow)
	ns.On("MERCHANT_CLOSED", Verdicts.OnMerchantClosed)
	-- Keeps an open list current as bags change (after selling, looting), so no Rescan button.
	ns.Listen("SNAPSHOT_UPDATED", function(snap)
		if frame and frame:IsShown() and snap then
			Fill(snap, true)
		end
	end)
end

function Verdicts.Hide()
	if frame then
		frame:Hide()
	end
end
