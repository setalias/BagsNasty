-- Verdicts: a readable window of everything BagsNasty judged in your bags, keyring and bank.
-- Opened with a click on the minimap button (or /bn list). The most actionable rows come first:
-- Turn in (what an NPC takes right now, this zone first), then Trash, Sell (most valuable
-- first), Maybe, Use, Keep. Hovering a row shows the item's full tooltip, a left-click sets a
-- waypoint to who takes it, a right-click opens its menu (at a vendor it sells a Sell row; Shift
-- + right-click is the menu there). The Export button opens the copyable text version.

local _, ns = ...

local Kit = LibStub("ForeverKit-1")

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
-- The section above them all: items an NPC takes right now. Not a verdict of its own (they are
-- Keep or Use), so it has its own key, label and color (the turn-in "?" yellow).
Verdicts.TURNIN = "TURNIN"
local TURNIN_LABEL, TURNIN_COLOR = "Turn in", { 1, 0.9, 0.2 }
local WHERE = { bags = "Bags", bank = "Bank", keyring = "Keyring" }

local frame

-- The icon for a row: the stack's own, else the item's.
local function IconFor(e)
	local first = e.group.stacks and e.group.stacks[1]
	if first and first.icon then
		return first.icon
	end
	return ns.Compat.ItemIcon(e.group.itemID)
end

-- The table's content, worked out without any frames (tested on its own):
-- { counts = "...", note, sections = { { action, label, color,
--   rows = { { itemID, name, count, where, why, icon, quality } } } } }
-- Items marked to always keep never show. carriedOnly: the vendor view, without bank items.
function Verdicts.Build(snapshot, carriedOnly)
	local a = snapshot and snapshot.assessment
	local out = { sections = {} }
	if not a then
		out.empty = "Nothing judged yet. Open your bags once, or wait a moment after logging in."
		return out
	end
	local byAction = {}
	-- Never anything you marked to always keep; at a vendor, only what you carry.
	local function Shown(e)
		if e.result and e.result.marked then
			return false
		end
		return not (carriedOnly and e.location == "bank")
	end
	local function Add(e)
		-- Carried and an NPC takes it now: the Turn in section, saying who and where.
		local turnin = e.location ~= "bank" and ns.Assess.TurninReady(e.result)
			and ns.Assess.TurninLine(e.result) or nil
		local key = turnin and Verdicts.TURNIN or e.result.action
		local list = byAction[key] or {}
		byAction[key] = list
		local why
		if turnin then
			why = turnin[2] and (turnin[1] .. ", " .. turnin[2]) or turnin[1]
		else
			why = ns.Assess.OneLine(ns.Assess.Explain(e.result, snapshot, true).why)
		end
		local price = e.group.item and e.group.item.sellPrice
		list[#list + 1] = {
			itemID = e.group.itemID,
			name = ns.GroupName(e.group),
			count = e.group.countUnknown and "?" or tostring(e.group.count or 1),
			where = WHERE[e.location or "bags"] or tostring(e.location),
			why = why,
			icon = IconFor(e),
			quality = e.group.item and e.group.item.quality,
			result = e.result,
			sellPrice = price,
			-- What the whole stack sells for (0 when unknown): the Sell section's order.
			value = (price or 0) * (e.group.countUnknown and 1 or (e.group.count or 1)),
			here = turnin and ns.Assess.TurninHere(e.result) or false,
			carried = e.location ~= "bank",
		}
	end
	for _, e in ipairs(a.entries) do
		if Shown(e) then
			Add(e)
		end
	end
	local parts = {}
	local function ByName(x, y)
		return x.name < y.name
	end
	local SORTS = {
		-- Sell: the most valuable stack first.
		VENDOR = function(x, y)
			if x.value ~= y.value then
				return x.value > y.value
			end
			return x.name < y.name
		end,
		-- Turn in: this zone first, then zone by zone (the why starts "NPC, Zone").
		[Verdicts.TURNIN] = function(x, y)
			if x.here ~= y.here then
				return x.here
			end
			local zx, zy = x.why:match(", (.*)") or "", y.why:match(", (.*)") or ""
			if zx ~= zy then
				return zx < zy
			end
			return x.name < y.name
		end,
	}
	local order = { Verdicts.TURNIN }
	for _, action in ipairs(Verdicts.ORDER) do
		order[#order + 1] = action
	end
	for _, action in ipairs(order) do
		local rows = byAction[action]
		if rows and #rows > 0 then
			table.sort(rows, SORTS[action] or ByName)
			local turnin = action == Verdicts.TURNIN
			local color = turnin and TURNIN_COLOR or ns.Assess.COLORS[action] or { 1, 1, 1 }
			local label = turnin and TURNIN_LABEL or ns.Assess.LABELS[action] or action
			out.sections[#out.sections + 1] = { action = action, label = label, color = color, rows = rows }
			parts[#parts + 1] = ("%s%d %s|r"):format(ns.ColorCode(color), #rows, label)
		end
	end
	out.counts = #parts > 0 and table.concat(parts, "    ") or "No quest items or junk found."
	out.payoff = ns.Assess.PayoffText(snapshot, carriedOnly)
	-- What a vendor would take: carried Sell rows with a vendor price that are not Sell on
	-- auction. sellable counts them, sellValue adds them up (the Sell all button).
	out.sellable, out.sellValue = 0, 0
	for _, row in ipairs(byAction.VENDOR or {}) do
		if row.carried and row.value > 0 and not row.result.auction then
			out.sellable = out.sellable + 1
			out.sellValue = out.sellValue + row.value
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

-- A one-line font string in a row, at x and width wide.
local function Text(parent, template, x, width, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY", template)
	fs:SetPoint("LEFT", x, 0)
	fs:SetWidth(width)
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(false)
	return fs
end

-- Creates the window: backdrop, scroll list, the corner size grip and the Export and Close
-- buttons.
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
	frame:SetFrameStrata("FULLSCREEN_DIALOG") -- above the settings window (DIALOG)
	frame:SetToplevel(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		-- Remembered across sessions, for every open (at a vendor too).
		ns.SavePoint(self, "verdictsPoint")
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
	-- Off-screen ruler for the longest item name (sets the name column's width).
	frame.measure = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	frame.measure:Hide()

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
	-- At a vendor with something to sell: everything in the Sell section in two clicks (the
	-- second confirms, since Buyback only holds the last 12 items).
	local sellAll = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	sellAll:SetSize(150, 22)
	sellAll:SetPoint("BOTTOM", 0, PAD + 2)
	sellAll:SetScript("OnClick", function()
		Verdicts.SellAllClick()
	end)
	sellAll:Hide()
	frame.sellAll = sellAll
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
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	row:SetScript("OnClick", function(self, button)
		Verdicts.RowClick(self, button, type(IsShiftKeyDown) == "function" and IsShiftKeyDown())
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

-- Turns a row into a section heading ("- Sell 4"), clickable to fold.
local function Heading(row, section)
	row.itemID = nil
	row.result = nil
	row.sellPrice = nil
	row.action = section.action
	row.icon:Hide()
	row.name:SetText("")
	row.why:SetText("")
	local sign = Verdicts.Collapsed()[section.action] and "+" or "-"
	local color = ns.ColorCode(section.color)
	row.heading:SetText(("|cff999999%s|r %s%s %d|r"):format(sign, color, section.label, #section.rows))
	row:Show()
end

-- "Name x5 (bank)": the count only past 1, the place only when it is not your bags.
local function NameText(item)
	local extra = ""
	if item.count and item.count ~= "1" then
		extra = extra .. " |cffaaaaaax" .. item.count .. "|r"
	end
	if item.where and item.where ~= WHERE.bags then
		extra = extra .. " |cff999999(" .. item.where:lower() .. ")|r"
	end
	return ns.Compat.QualityCode(item.quality) .. ns.EscapeText(item.name) .. "|r" .. extra
end

-- Turns a row into an item line: icon, name, count, where and why.
local function Line(row, item)
	row.itemID = item.itemID
	row.action = nil
	row.heading:SetText("")
	row.result = item.result
	row.itemName = item.name
	row.sellPrice = item.sellPrice
	row.icon:SetTexture(item.icon)
	row.icon:Show()
	row.name:SetText(NameText(item))
	row.why:SetText(item.why)
	row:Show()
end

-- Widths for the current window size: the list, the name column and the why column. The name
-- column is as wide as the longest name shown (up to half the list), so the why column starts
-- right after it and gets all the room that is left before anything wraps.
local function Widths(data, collapsed)
	local list = math.max((frame:GetWidth() or WIDTH) - PAD * 2 - 24, 100)
	local widest = 0
	for _, section in ipairs(data.sections) do
		if not collapsed[section.action] then
			for _, item in ipairs(section.rows) do
				frame.measure:SetText(NameText(item))
				widest = math.max(widest, frame.measure:GetStringWidth() or 0)
			end
		end
	end
	local name = math.floor(math.min(math.max(widest + 2, 80), list * 0.5))
	return list, name, list - COLUMNS.name - name - 12
end

-- Lays out the rows of the last build. Folded sections show only their heading. Item rows are as
-- tall as their wrapped text.
function Verdicts.Render(data)
	local collapsed = Verdicts.Collapsed()
	local list, nameW, whyW = Widths(data, collapsed)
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
				row.why:SetPoint("TOPLEFT", COLUMNS.name + nameW + 12, -4)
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

Verdicts.VENDOR_HINT = "Right-click a Sell row to sell it. Shift + right-click for more."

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
	if ns.InCombat() then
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
-- Buyback tab undoes it. done: called when the selling ended, however it ended.
function Verdicts.Sell(itemID, sellPrice, name, done)
	local offer = Verdicts.SellOffer(itemID, sellPrice)
	local use = type(C_Container) == "table" and C_Container.UseContainerItem
	if not offer or type(use) ~= "function" then
		ns.Log("Nothing to sell: the vendor closed or the verdict changed.")
		if done then
			done()
		end
		return false
	end
	local i, sold, price = 0, 0, 0
	local function Finish(stopped)
		if sold > 0 then
			ns.Log(("Sold %d %s for %s."):format(sold, ns.EscapeText(name or ("item " .. itemID)),
				ns.Export.Money(price)))
		end
		if stopped then
			ns.Log(("Stopped selling %s: its verdict changed."):format(ns.EscapeText(name or ("item " .. itemID))))
		end
		ns.ScanNow("sold")
		if frame and frame:IsShown() then
			Verdicts.Show(true)
		end
		if done then
			done()
		end
	end
	local function Step()
		if ns.scanState and ns.scanState.queued then
			C_Timer.After(0.2, Step) -- something changed: wait for the new verdicts first
			return
		end
		i = i + 1
		local s = offer.slots[i]
		if not s or not Verdicts.merchantOpen or ns.InCombat() then
			Finish(false)
			return
		end
		local result = ns.Assess.ForItem(itemID)
		if not result or result.action ~= "VENDOR" or result.marked then
			Finish(true) -- a quest wants it now, or the player marked it always keep
			return
		end
		local now = ns.Compat.SlotItem(s.bag, s.slot)
		if now and now.itemID == itemID then -- still there: nothing moved it meanwhile
			if pcall(use, s.bag, s.slot) then
				sold, price = sold + s.count, price + s.count * sellPrice
			end
		end
		C_Timer.After(0.2, Step)
	end
	Step()
	return true
end

-- The rows the Sell all button would sell now: carried Sell rows a vendor pays for.
local function SellAllRows()
	local out = {}
	for _, section in ipairs(frame and frame.data and frame.data.sections or {}) do
		if section.action == "VENDOR" then
			for _, row in ipairs(section.rows) do
				if Verdicts.SellOffer(row.itemID, row.sellPrice) then
					out[#out + 1] = row
				end
			end
		end
	end
	return out
end

-- Sells every row of the Sell section to the open vendor, one item after another. Each item is
-- checked again just before it sells (Verdicts.Sell), so a changed verdict is skipped. Returns
-- how many items were queued.
function Verdicts.SellAll()
	local rows = SellAllRows()
	local i = 0
	local function Next()
		i = i + 1
		local row = rows[i]
		if row and Verdicts.merchantOpen then
			Verdicts.Sell(row.itemID, row.sellPrice, row.name, Next)
		end
	end
	Next()
	return #rows
end

local CONFIRM_FOR = 4 -- seconds the Sell all button waits for its second click
local armed -- a token while Sell all waits for its second click

-- Paints the Sell all button: hidden away from vendors or with fewer than two things to sell,
-- else "Sell all 3: 1g 20s 0c", or "Click again to sell 3" while it waits for the second click.
function Verdicts.PaintSellAll()
	local b = frame and frame.sellAll
	if not b then
		return
	end
	local data = frame.data
	local n = Verdicts.merchantOpen and data and data.sellable or 0
	if n < 2 then -- one item: its own right-click is already one click
		armed = nil
		b:Hide()
		return
	end
	if armed then
		b:SetText(("Click again to sell %d"):format(n))
	else
		b:SetText(("Sell all %d: %s"):format(n, Kit.MoneyText(data.sellValue)))
	end
	b:Show()
end

-- A click on Sell all: the first arms it for a few seconds, the second sells.
function Verdicts.SellAllClick()
	if not (frame and frame.sellAll) then
		return
	end
	if not armed then
		local token = {}
		armed = token
		Verdicts.PaintSellAll()
		C_Timer.After(CONFIRM_FOR, function()
			if armed == token then
				armed = nil
				Verdicts.PaintSellAll()
			end
		end)
		return
	end
	armed = nil
	Verdicts.SellAll()
	Verdicts.PaintSellAll()
end

-- A click on a row. A heading folds its section. On an item: left-click sets a waypoint to who
-- takes it (when BagsNasty knows a place), right-click opens the menu. At a vendor a right-click
-- on a Sell row sells it at once, and Shift + right-click opens the menu instead.
function Verdicts.RowClick(row, button, shift)
	if row.action then
		Verdicts.Toggle(row.action)
	elseif not row.itemID then
		return
	elseif button == "RightButton" then
		if not shift and Verdicts.SellOffer(row.itemID, row.sellPrice) then
			Verdicts.Sell(row.itemID, row.sellPrice, row.itemName)
		else
			Verdicts.ItemMenu(row)
		end
	elseif ns.Waypoint and ns.Waypoint.Target(row.itemID) then
		ns.Waypoint.ForItem(row.itemID)
	end
end

-- Marks or unmarks an item to always keep, logs it and shows the new verdicts. Returns the
-- message, for callers that answer in chat (/bn keep).
function Verdicts.ToggleMark(itemID, result, name)
	local marked = ns.Assess.ToggleMark(itemID, result, name)
	local label = ns.EscapeText(name or ("item " .. itemID))
	local message = marked and ("Always keeping %s."):format(label)
		or ("%s is no longer marked to keep."):format(label)
	ns.Log(message)
	if frame and frame:IsShown() then
		Verdicts.Show(true)
	else
		ns.ScanNow("mark")
	end
	if ns.Options and ns.Options.refresh then
		ns.Options.refresh()
	end
	return message
end

-- The menu on an item row: sell (at a vendor), always keep (or undo), report a wrong verdict.
function Verdicts.ItemMenu(row)
	local itemID, result, name, price = row.itemID, row.result, row.itemName, row.sellPrice
	local offer = Verdicts.SellOffer(itemID, price)
	local marked = ns.Assess.Marked(itemID)
	local keepText = marked and "Stop always keeping" or "Always keep"
	-- Kit.ContextMenu lifts the menu above this window (both would sit in FULLSCREEN_DIALOG).
	local opened = Kit.ContextMenu(row, function(_, root)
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
	if not opened then
		Verdicts.ToggleMark(itemID, result, name) -- no menus on this client: right-click marks
	end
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
	Verdicts.PaintSellAll()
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
	ns.SavePoint(frame, "verdictsPoint")
end

-- Where the player last dragged it; true when there was a saved place.
local function Restore()
	return ns.RestorePoint(frame, "verdictsPoint")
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
	frame:Raise()
	return data
end

-- True while the list is open.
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

-- Closes the list with the vendor when the vendor opened it.
function Verdicts.OnMerchantClosed()
	Verdicts.merchantOpen = nil
	if frame and frame.openedByVendor then
		frame.openedByVendor = nil
		frame:Hide()
	end
end

-- At login: vendor events, and a refresh of the open list after every scan.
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

-- Closes the list.
function Verdicts.Hide()
	if frame then
		frame:Hide()
	end
end
