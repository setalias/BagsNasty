-- Verdicts: a readable window of everything BagsNasty judged in your bags, keyring and bank.
-- Opened with a click on the minimap button (or /bn list). The most actionable rows come first:
-- Turn in (what an NPC takes right now, this zone first), then Trash, Sell (most valuable
-- first), Maybe, Use, Keep. Hovering a row shows the item's full tooltip, a left-click sets a
-- waypoint to who takes it, a right-click opens its menu (at a vendor it sells a Sell row; Shift
-- + right-click is the menu there). Export opens the copyable text version. The header says what
-- clearing up gives, over one tab per section; a tab filters the list to its section.

local _, ns = ...

local Kit = LibStub("ForeverKit-1")
local L = ns.L

local Verdicts = {}
ns.Verdicts = Verdicts

local NAME = "BagsNastyVerdicts"
-- A compact kit panel (the settings window's look): the payoff over the section tabs in the header,
-- the list, one line of notes, and Export, Sell all and Close in the footer.
local WIDTH = 540
local HEADER_H = 56 -- two lines: the payoff, then the tabs
local TAB_H = 24
local ROW, HEAD = 24, 28 -- an item line; a section heading, with more room over it than under it
local ICON = 18 -- an item's icon
local NOTE_H = 18 -- the note line under the list
local EDGE = 2 * Kit.Panel.PAD + 6 -- what the panel's margins and the scroll thumb take off the width
-- Everything around the list: header, the body's margins, the note line and the footer.
-- The note line only takes room while it says something.
local CHROME = HEADER_H + 8 + 4 + Kit.Panel.FOOTER_H
local MAX_LIST = 440 -- taller lists scroll
local MIN_W, MIN_H, MAX_W, MAX_H = 360, 180, 1200, 1000 -- drag-resize limits
local COLUMNS = { icon = 20, name = 46 } -- the why column starts where the name column ends
local TEXT_Y = 6 -- from a row's top to its first line of text
local REPEATED = 0.7 -- opacity of a reason that only repeats the row above
Verdicts.ORDER = { "DISCARD", "VENDOR", "REVIEW", "USE", "KEEP", "TOOL" }
-- The section above them all: items an NPC takes right now. Not a verdict of its own (they are
-- Keep or Use), so it has its own key, label and color (the ready "?" green).
Verdicts.TURNIN = "TURNIN"
local ZONE_COLOR = "|cfff2ebdd" -- a Turn in row's place name: near white on the dim line
local TURNIN_LABEL, TURNIN_COLOR = ns.Assess.TURNIN_LABEL, ns.Assess.TURNIN_COLOR
-- Each section's painted icon, the same picture as on bag slots and in tooltips. Turn in wears a quest
-- "?" (SetVerdictIcon). Maybe has none, as in the tooltip: a yellow "?" is a quest that is not done.
local ICONS = { DISCARD = "trash", VENDOR = "sell", USE = "use", KEEP = "keep" }
local MARK = 14 -- a painted icon, and the "?" of a quest mark without its glow
local WHERE = { bags = L["Bags"], bank = L["Bank"], keyring = L["Keyring"] }

local frame

-- The icon for a row: the stack's own, else the item's.
local function IconFor(e)
	local first = e.group.stacks and e.group.stacks[1]
	if first and first.icon then
		return first.icon
	end
	return ns.Compat.ItemIcon(e.group.itemID)
end

-- The state of the quest "?" an entry wears, the same as on its bag slot (Overlay.QuestState), or nil.
-- What lies in the bank cannot be handed in on the spot.
local function MarkFor(e, turnin, here)
	local state
	if turnin then
		state = here and "HERE" or "AWAY"
	else
		state = ns.Overlay.QuestState(e.result)
	end
	return state == "HERE" and e.location == "bank" and "AWAY" or state
end

-- The table's content, worked out without any frames (tested on its own):
-- { counts = "...", note, sections = { { action, label, color,
--   rows = { { itemID, name, count, where, why, icon, quality } } } } }
-- Items marked to always keep never show. carriedOnly: the vendor view, without bank items.
function Verdicts.Build(snapshot, carriedOnly)
	local a = snapshot and snapshot.assessment
	local out = { sections = {} }
	if not a then
		-- Bags are never read in combat, so a login or /reload mid-fight waits for it to end.
		out.empty = ns.InCombat() and L["Nothing judged yet. Your bags are checked when combat ends."]
			or L["Nothing judged yet. Open your bags once, or wait a moment after logging in."]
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
			-- The place name reads brighter than the NPC and the coordinates.
			local where = turnin[2]
			if where and turnin.zone and where:sub(1, #turnin.zone) == turnin.zone then
				where = ZONE_COLOR .. turnin.zone .. "|r" .. where:sub(#turnin.zone + 1)
			end
			why = where and (turnin[1] .. ", " .. where) or turnin[1]
		else
			why = ns.Assess.OneLine(ns.Assess.Explain(e.result, snapshot).why)
		end
		local here = turnin and ns.Assess.TurninHere(e.result) or false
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
			here = here,
			mark = MarkFor(e, turnin, here),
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
	out.counts = #parts > 0 and table.concat(parts, "    ") or L["No quest items or junk found."]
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
		out.note = L["Quest data is still loading, so some quest items read Maybe for now."]
	elseif a.quest and a.quest.state == "unavailable" then
		out.note = L["QuestieDB is not available, so quest items read Maybe."]
	end
	return out
end

-- ----------------------------------------------------------------- frames

local C = Kit.COLORS
local panel
local FONT = _G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

-- The list's text size (db.listFont): points added to every size in the window. Set from the
-- header's right-click menu or the Display page.
Verdicts.FONT_SIZES = { { -1, L["Small"] }, { 0, L["Normal"] }, { 2, L["Large"] }, { 4, L["Larger"] } }

-- The size to draw base-point text at.
local function Size(base)
	local add = ns.db and tonumber(ns.db.listFont) or 0
	return base + add
end

-- Sets a font string to base points plus the list's text size.
local function Sized(fs, base)
	fs:SetFont(FONT, Size(base), "")
end

-- Draws a quest "?" at the right of its spot, just as Overlay puts it on a bag slot: the glow of the
-- one you can hand in here reaches past the spot, the "?" itself stays the size of the others.
local function SetMark(t, state, anchor, x, y)
	ns.Overlay.Draw(t, ns.Overlay.StateTexture(state), state, MARK, anchor, x, y)
	t:SetAlpha(1) -- the opacity setting is for the bag slots
end

-- Puts a section's painted icon on a texture, whose spot starts x from the left of anchor's middle or
-- bottom (point). Turn in wears the ? of its best item you carry. Returns true when the section has one.
local function SetVerdictIcon(t, section, anchor, point, x, y)
	local file = ICONS[section.action]
	local state
	if section.action == Verdicts.TURNIN then
		-- It glows only when a row does: an item in the bank cannot be handed in on the spot.
		state = "AWAY"
		for _, item in ipairs(section.rows) do
			if item.mark == "HERE" then
				state = "HERE"
			end
		end
	end
	t:ClearAllPoints()
	if state then
		SetMark(t, state)
		local out = ((t:GetWidth() or MARK) - MARK) / 2
		t:SetPoint(point, anchor, point, x - out, point == "LEFT" and y or y - out)
	elseif file then
		t:SetTexture(ns.MEDIA .. file)
		t:SetSize(MARK, MARK)
		t:SetPoint(point, anchor, point, x, y)
	end
	t:SetShown(state ~= nil or file ~= nil)
	return state ~= nil or file ~= nil
end

-- Creates the window: a kit panel with the payoff and the tabs in its header, the scrolling list,
-- the note line, and Export, Sell all and Close in its footer. A grip sizes it.
local function BuildFrame()
	panel = Kit.NewPanel({
		name = NAME,
		width = WIDTH,
		height = 200,
		headerHeight = HEADER_H,
		db = function()
			return ns.db
		end,
		pointKey = "verdictsPoint", -- remembered across sessions, for every open (at a vendor too)
		sizeKey = "verdictsSize",
		resize = { MIN_W, MIN_H, MAX_W, MAX_H },
		buttons = {
			{ L["Export"], 70, function()
				ns.Commands.Export()
			end },
			-- At a vendor with something to sell: everything in the Sell section in two clicks
			-- (the second confirms, since Buyback only holds the last 12 items).
			{ "", 170, function()
				Verdicts.SellAllClick()
			end, primary = true },
		},
	})
	frame = panel.frame
	frame.panel = panel

	-- Header: what clearing up gives, as the window's title, over the section tabs (PaintCounts).
	panel.closeX:ClearAllPoints()
	panel.closeX:SetPoint("TOPRIGHT", -6, -4)
	local payoff = Kit.Text(panel.header, 13, C.gold)
	payoff:SetPoint("TOPLEFT", Kit.Panel.PAD, -9)
	payoff:SetPoint("TOPRIGHT", -34, -9)
	payoff:SetWordWrap(false)
	frame.payoff = payoff
	frame.segs = {}
	-- With no sections: the reason, in the middle of the empty list under the addon's icon.
	local empty = CreateFrame("Frame", nil, panel.body)
	empty:SetAllPoints()
	empty:Hide()
	local badge = empty:CreateTexture(nil, "ARTWORK")
	badge:SetTexture(Kit.BadgeIcon("BagsNasty"))
	badge:SetSize(40, 40)
	badge:SetPoint("CENTER", 0, 24)
	local counts = Kit.Text(empty, 12, C.text)
	counts:SetPoint("TOPLEFT", empty, "LEFT", 24, -6)
	counts:SetPoint("TOPRIGHT", empty, "RIGHT", -24, -6)
	counts:SetJustifyH("CENTER")
	frame.empty, frame.counts = empty, counts
	-- Right-click the header: the text size menu.
	panel.header:SetScript("OnMouseUp", function(self, button)
		if button == "RightButton" then
			Verdicts.HeaderMenu(self)
		end
	end)

	-- One line for what matters now: how to sell at a vendor, or why verdicts read Maybe.
	local note = Kit.Text(panel.body, 10, C.dim)
	note:SetPoint("BOTTOMLEFT")
	note:SetPoint("BOTTOMRIGHT")
	note:SetJustifyH("CENTER")
	frame.note = note

	local list = CreateFrame("Frame", nil, panel.body)
	list:SetPoint("TOPLEFT")
	list:SetPoint("BOTTOMRIGHT")
	frame.list = list
	frame.scroll, frame.content = Kit.ScrollArea(list)
	frame.rows = {}
	-- Off-screen ruler for the longest item name (sets the name column's width).
	frame.measure = Kit.Text(frame, 11, C.text)
	frame.measure:Hide()

	-- Sell all is the footer's one gold button (the kit's footer style: the rest is quiet words).
	frame.sellAll = panel.buttons[2]
	frame.sellAll:Hide()
	frame.export = panel.buttons[1]

	-- While a vendor opened the list: "Don't show this again | Close" on the right (that turns
	-- off the Display page's "Open the verdict list at vendors", which turns it back on).
	local foot = panel.footer
	frame.neverBar = Kit.Bar(foot)
	frame.neverBar:SetPoint("RIGHT", panel.closeButton, "LEFT", -6, 0)
	frame.never = Kit.TextLink(foot, L["Don't show this again"], Verdicts.NeverAtVendor)
	frame.never:SetPoint("RIGHT", frame.neverBar, "LEFT", -6, 0)
	frame.never:Hide()
	frame.neverBar:Hide()
	frame:SetScript("OnSizeChanged", function()
		if frame.data then
			Verdicts.PaintCounts(frame.data)
			Verdicts.Render(frame.data)
		end
	end)
end

-- The vendor footer: Sell all, Don't show this again and Close (no room for Export too), or
-- back to Export, Sell all and Close.
local function VendorFooter(on)
	if not frame then
		return
	end
	frame.never:SetShown(on)
	frame.neverBar:SetShown(on)
	frame.export:SetShown(not on)
	frame.sellAll:ClearAllPoints()
	if on then
		frame.sellAll:SetPoint("LEFT", Kit.Panel.PAD, 0)
	else
		frame.sellAll:SetPoint("LEFT", frame.export, "RIGHT", 12, 0)
	end
end

-- A row is either a section heading or an item line. Rows are reused between shows.
local function RowFrame(i)
	local row = frame.rows[i]
	if row then
		return row
	end
	row = CreateFrame("Button", nil, frame.content)
	row:SetSize(WIDTH - EDGE, ROW)
	-- An item: its icon inside a thin edge in its quality's color, as on a bag slot.
	row.edge = row:CreateTexture(nil, "BACKGROUND")
	row.edge:SetSize(ICON + 2, ICON + 2)
	row.edge:SetPoint("TOPLEFT", COLUMNS.icon - 1, -2)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(ICON, ICON)
	row.icon:SetPoint("TOPLEFT", COLUMNS.icon, -3)
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	-- Name and why wrap onto more lines when the window is narrow; the row grows to fit.
	row.name = Kit.Text(row, 11, C.text)
	row.name:SetPoint("TOPLEFT", COLUMNS.name, -TEXT_Y)
	row.why = Kit.Text(row, 11, C.dim)
	-- At the right edge: what the stack sells for, or the ? its bag slot wears.
	row.value = Kit.Text(row, 11, C.text)
	row.value:SetPoint("TOPRIGHT", -8, -TEXT_Y)
	row.value:SetJustifyH("RIGHT")
	row.value:SetWordWrap(false)
	row.mark = row:CreateTexture(nil, "ARTWORK")
	row.mark:SetSize(14, 14)
	row.mark:SetPoint("TOPRIGHT", -8, -5)
	-- A heading: chevron, painted icon, name and count, and a line that fades out.
	row.chevron = row:CreateTexture(nil, "ARTWORK")
	row.chevron:SetTexture(Kit.MEDIA .. "chevron")
	row.chevron:SetSize(12, 12)
	row.chevron:SetPoint("BOTTOMLEFT", 3, 5)
	row.chevron:SetVertexColor(C.dim[1], C.dim[2], C.dim[3], 0.9)
	row.badge = row:CreateTexture(nil, "ARTWORK")
	row.badge:SetSize(14, 14)
	row.badge:SetPoint("BOTTOMLEFT", COLUMNS.icon, 4)
	row.heading = Kit.Text(row, 13, C.text)
	row.heading:SetPoint("BOTTOMLEFT", COLUMNS.icon + 20, 4)
	row.heading:SetWordWrap(false)
	row.line = Kit.Gradient(row, "HORIZONTAL", { C.gold[1], C.gold[2], C.gold[3], 0.35 },
		{ C.gold[1], C.gold[2], C.gold[3], 0 }, "ARTWORK")
	row.line:SetHeight(1)
	row.line:SetPoint("LEFT", row.heading, "RIGHT", 10, 0)
	row.line:SetPoint("RIGHT", -8, 0)
	local glow = row:CreateTexture(nil, "HIGHLIGHT")
	glow:SetColorTexture(1, 0.9, 0.7, 0.09)
	glow:SetAllPoints()
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnEnter", function(self)
		if self.itemID then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(self.itemID)
			GameTooltip:Show()
			Verdicts.ShowHint(self)
		end
	end)
	row:SetScript("OnLeave", function()
		GameTooltip:Hide()
		Verdicts.HideHint()
	end)
	row:SetScript("OnClick", function(self, button)
		Verdicts.RowClick(self, button, type(IsShiftKeyDown) == "function" and IsShiftKeyDown())
	end)
	frame.rows[i] = row
	return row
end

-- What the small hint by the mouse says on a row whose item has a place: "Alt + Right click to
-- mark location" with the player's own waypoint click, or the left click when that key is off
-- or is a keyboard key. nil when there is no place to mark.
function Verdicts.HintText(itemID)
	if not (itemID and ns.Waypoint and ns.Waypoint.Target(itemID)) then
		return nil
	end
	local key = ns.db and ns.db.wayKey
	local how = ns.Waypoint.IsClick(key) and ns.Waypoint.Label(key) or L["Left click"]
	return L["%s to mark location"]:format(how)
end

local hint -- { frame, text, row, itemID, shown }: one small dim line that rides beside the mouse
local HINT_DX, HINT_DY = 16, 14 -- up and to the right of the pointer, clear of the text under it

-- Puts the hint beside the mouse.
local function PlaceHint()
	if type(GetCursorPosition) ~= "function" then
		return
	end
	local x, y = GetCursorPosition()
	local scale = UIParent:GetEffectiveScale() or 1
	hint.frame:ClearAllPoints()
	hint.frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / scale + HINT_DX, y / scale + HINT_DY)
end

-- Every frame while the hint shows: follow the mouse, and follow the row. The row can leave the
-- mouse (the list scrolls) or get another item (the list is redrawn) with no OnLeave.
local function HintUpdate()
	local row = hint.row
	local over = row and type(row.IsMouseOver) == "function" and row:IsMouseOver()
		and (type(row.IsVisible) ~= "function" or row:IsVisible())
	if not over then
		Verdicts.HideHint()
	elseif row.itemID ~= hint.itemID then
		Verdicts.ShowHint(row)
	else
		PlaceHint()
	end
end

-- Shows the hint for row, beside the mouse: small, dim, no border. Nothing when the row's item
-- has no place.
function Verdicts.ShowHint(row)
	local text = Verdicts.HintText(row.itemID)
	if not text then
		Verdicts.HideHint()
		return
	end
	if not hint then
		local f = CreateFrame("Frame", nil, UIParent)
		f:SetFrameStrata("TOOLTIP")
		local bg = f:CreateTexture(nil, "BACKGROUND")
		bg:SetColorTexture(0.04, 0.03, 0.02, 0.8)
		bg:SetAllPoints()
		local fs = Kit.Text(f, 10, C.dim)
		fs:SetPoint("CENTER")
		hint = { frame = f, text = fs }
		f:SetScript("OnUpdate", HintUpdate)
	end
	hint.row, hint.itemID = row, row.itemID
	hint.text:SetText(text)
	hint.frame:SetSize((hint.text:GetStringWidth() or 150) + 10, 16)
	PlaceHint()
	hint.frame:Show()
	hint.shown = text -- for tests
end

-- Hides the hint.
function Verdicts.HideHint()
	if hint then
		hint.frame:Hide()
		hint.row, hint.itemID, hint.shown = nil, nil, nil
	end
end

-- The hint showing now, or nil (for tests).
function Verdicts.HintShown()
	return hint and hint.shown or nil
end

-- Which sections are folded shut. Keep starts folded: it is the long, safe list.
function Verdicts.Collapsed()
	local db = ns.db or {}
	if type(db.collapsed) ~= "table" then
		db.collapsed = { KEEP = true }
	end
	return db.collapsed
end

-- Shows the pieces of a heading (true) or of an item line (false).
local function Wear(row, heading)
	for _, piece in ipairs({ row.chevron, row.badge, row.heading, row.line }) do
		piece:SetShown(heading)
	end
	for _, piece in ipairs({ row.edge, row.icon, row.name, row.why, row.value, row.mark }) do
		piece:SetShown(not heading)
	end
end

-- Turns a row into a section heading: chevron, icon and "Sell 4". A click folds it.
local function Heading(row, section, collapsed)
	row.itemID = nil
	row.result = nil
	row.sellPrice = nil
	row.action = section.action
	Wear(row, true)
	row.chevron:SetRotation(collapsed[section.action] and math.pi / 2 or 0)
	local badge = SetVerdictIcon(row.badge, section, row, "BOTTOMLEFT", COLUMNS.icon, 4)
	row.heading:SetPoint("BOTTOMLEFT", COLUMNS.icon + (badge and 20 or 0), 4)
	row.heading:SetText(("%s%s|r  %d"):format(ns.ColorCode(section.color), section.label, #section.rows))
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

-- An item's quality color as numbers, for Uncommon and better; a quiet brown edge for the rest.
local function QualityColor(quality)
	local code = type(quality) == "number" and quality > 1 and ns.Compat.QualityCode(quality) or ""
	local r, g, b = code:match("^|c%x%x(%x%x)(%x%x)(%x%x)")
	if r then
		return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255
	end
	return C.border[1], C.border[2], C.border[3]
end

-- What a row says at its right edge: a Sell row's worth, else nothing.
local function ValueText(section, item)
	return section.action == "VENDOR" and (item.value or 0) > 0 and Kit.Money(item.value) or ""
end

-- Turns a row into an item line: icon, name, count, where, why and what it sells for. above: the
-- item in the row over it; a reason that only repeats is dimmer, so the ones that differ stand out.
local function Line(row, section, item, above)
	row.itemID = item.itemID
	row.action = nil
	Wear(row, false)
	row.result = item.result
	row.itemName = item.name
	row.sellPrice = item.sellPrice
	row.icon:SetTexture(item.icon)
	local r, g, b = QualityColor(item.quality)
	row.edge:SetColorTexture(r, g, b, 0.75)
	row.name:SetText(NameText(item))
	row.why:SetText(item.why)
	row.why:SetAlpha(above and above.why == item.why and REPEATED or 1)
	row.value:SetText(ValueText(section, item))
	-- The ? of the bag slot, in every section.
	row.mark:SetShown(item.mark ~= nil)
	if item.mark then
		SetMark(row.mark, item.mark, row, -8, -5)
	end
	row:Show()
end

-- Widths for the current window size: the list, the name column and, for each section, the why column
-- (it ends where the section's values begin). The name
-- column is as wide as the longest name shown (up to half the list), so the why column starts
-- right after it and gets all the room that is left before anything wraps.
local function Widths(data, collapsed)
	local list = math.max((frame:GetWidth() or WIDTH) - EDGE, 100)
	local widest, whys = 0, {}
	Sized(frame.measure, 11)
	for _, section in ipairs(data.sections) do
		if not collapsed[section.action] then
			local value = 0
			for _, item in ipairs(section.rows) do
				value = math.max(value, item.mark and MARK or 0)
				frame.measure:SetText(NameText(item))
				widest = math.max(widest, frame.measure:GetStringWidth() or 0)
				frame.measure:SetText(ValueText(section, item))
				value = math.max(value, frame.measure:GetStringWidth() or 0)
			end
			whys[section.action] = value > 0 and value + 12 or 0
		end
	end
	local name = math.floor(math.min(math.max(widest + 2, 80), list * 0.5))
	for action, value in pairs(whys) do
		whys[action] = math.max(list - COLUMNS.name - name - 12 - 8 - math.ceil(value), 40)
	end
	return list, name, whys
end

-- Lays out the rows of the last build. Folded sections show only their heading. Item rows are as
-- tall as their wrapped text.
function Verdicts.Render(data)
	local collapsed = Verdicts.Collapsed()
	-- A header count picked: only that section, unfolded (its fold is kept for later).
	local only = Verdicts.filter
	if only then
		local found
		for _, section in ipairs(data.sections) do
			found = found or section.action == only
		end
		if found then
			local view = {}
			for _, section in ipairs(data.sections) do
				view[section.action] = section.action ~= only
			end
			collapsed = view
		else
			Verdicts.filter, only = nil, nil -- that section emptied: back to all
		end
	end
	local list, nameW, whys = Widths(data, collapsed)
	local i, y = 0, 0
	local function Place(row, height)
		row:SetWidth(list)
		row:SetHeight(height)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -y)
		y = y + height
	end
	for _, section in ipairs(data.sections) do
		if not only or section.action == only then
			i = i + 1
			local row = RowFrame(i)
			Heading(row, section, collapsed)
			Sized(row.heading, 13)
			Place(row, Size(HEAD))
			if not collapsed[section.action] then
				for n, item in ipairs(section.rows) do
					i = i + 1
					row = RowFrame(i)
					Sized(row.name, 11)
					Sized(row.why, 11)
					Sized(row.value, 11)
					row.name:SetWidth(nameW)
					row.why:SetWidth(whys[section.action])
					row.why:ClearAllPoints()
					row.why:SetPoint("TOPLEFT", COLUMNS.name + nameW + 12, -TEXT_Y)
					Line(row, section, item, section.rows[n - 1])
					local text = math.max(row.name:GetStringHeight() or 0, row.why:GetStringHeight() or 0)
					Place(row, math.max(Size(ROW), math.ceil(text) + 2 * TEXT_Y - 2))
				end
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
	-- Until the player sizes it: as tall as the list, up to MAX_LIST; longer lists scroll.
	if not (ns.db and ns.db.verdictsSize) and not panel.sizing then
		local least = i > 0 and 2 * ROW or 110 -- room for the empty list's icon and reason
		frame:SetHeight(CHROME + (Verdicts.noteShown and NOTE_H or 0) + math.max(math.min(y, MAX_LIST), least))
	end
	frame.scroll.Update()
	return i
end

-- Clicking a heading folds or unfolds its section, without rescanning the bags.
function Verdicts.Toggle(action)
	if Verdicts.filter then -- showing one section alone: its heading goes back to all
		return Verdicts.Filter(Verdicts.filter)
	end
	local collapsed = Verdicts.Collapsed()
	collapsed[action] = not collapsed[action]
	if frame and frame.data then
		Verdicts.Render(frame.data)
	end
end

Verdicts.VENDOR_HINT = L["Right-click a Sell row to sell it. Shift + right-click for more."]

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
		ns.Log(L["Nothing to sell: the vendor closed or the verdict changed."])
		if done then
			done()
		end
		return false
	end
	local i, sold, price = 0, 0, 0
	local function Finish(stopped)
		if sold > 0 then
			ns.Log((L["Sold %d %s for %s."]):format(sold, ns.EscapeText(name or L["item %d"]:format(itemID)),
				ns.Export.Money(price)))
		end
		if stopped then
			ns.Log((L["Stopped selling %s: its verdict changed."]):format(ns.EscapeText(name or L["item %d"]:format(itemID))))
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

-- What Destroy would delete now: { slots, count } or nil. Any carried item (the player's call),
-- out of combat.
function Verdicts.DestroyOffer(itemID)
	if not itemID or ns.InCombat() then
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
	return { slots = slots, count = count }
end

-- The item's unique id in a bag slot, or nil when the game will not say.
local function SlotGUID(bag, slot)
	local CI = C_Item
	if type(ItemLocation) ~= "table" or type(CI) ~= "table" or type(CI.GetItemGUID) ~= "function" then
		return nil
	end
	local ok, guid = pcall(function()
		return CI.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot))
	end)
	return ok and type(guid) == "string" and guid or nil
end

-- Deletes every carried stack of an item, right away, from the player's
-- click on "Yes, destroy" in the row menu. Each stack is deleted by its unique id after checking
-- the slot still holds this item, so a bag that shifted never costs a different item. Can't be
-- undone. Returns how many were destroyed.
function Verdicts.Destroy(itemID, name)
	local offer = Verdicts.DestroyOffer(itemID)
	local CI = C_Item
	local label = ns.EscapeText(name or L["item %d"]:format(itemID))
	-- restricted-ok: only checks that the function exists.
	if not offer or type(CI) ~= "table" or type(CI.DeleteItem) ~= "function" then
		ns.Log((L["%s was not destroyed."]):format(label))
		return 0
	end
	local gone = 0
	for _, s in ipairs(offer.slots) do
		local now = ns.Compat.SlotItem(s.bag, s.slot)
		local guid = now and now.itemID == itemID and SlotGUID(s.bag, s.slot)
		-- restricted-ok: only from the row menu's "Yes, destroy", the player's own click.
		if guid and pcall(CI.DeleteItem, guid) then
			gone = gone + s.count
		end
	end
	ns.Log(gone > 0 and (L["Destroyed %d %s."]):format(gone, label) or (L["%s was not destroyed."]):format(label))
	ns.ScanNow("destroyed")
	if frame and frame:IsShown() then
		Verdicts.Show(true)
	end
	return gone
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

-- Option (off to start, 2026-12-17): grey junk sells by itself when a vendor opens. Only grey
-- (poor quality) items whose verdict is Sell, never an Always keep item, never from the bank.
-- Each one is checked again just before it sells (Verdicts.Sell). Hold Shift to skip it.
-- Returns how many items were queued.
function Verdicts.SellGreys()
	if not (ns.db and ns.db.sellGreys and Verdicts.merchantOpen) or ns.InCombat() then
		return 0
	end
	local snap = ns.ScanNow("vendor") or ns.snapshot
	local data = snap and Verdicts.Build(snap, true)
	local rows = {}
	for _, section in ipairs(data and data.sections or {}) do
		if section.action == "VENDOR" then
			for _, row in ipairs(section.rows) do
				if row.quality == 0 and row.carried and Verdicts.SellOffer(row.itemID, row.sellPrice) then
					rows[#rows + 1] = row
				end
			end
		end
	end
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
		b.label:SetText((L["Click again to sell %d"]):format(n))
	else
		b.label:SetText((L["Sell all %d: %s"]):format(n, Kit.MoneyText(data.sellValue)))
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

-- A click on a row. A heading folds its section. On an item: the waypoint click (Alt + Right
-- click unless the player changed it) or a left-click sets a waypoint to who takes it (when
-- BagsNasty knows a place), right-click opens the menu. At a vendor a right-click on a Sell row
-- sells it at once, and Shift + right-click opens the menu instead.
function Verdicts.RowClick(row, button, shift)
	if row.action then
		Verdicts.Toggle(row.action)
	elseif not row.itemID then
		return
	elseif ns.Waypoint and ns.db.wayKey and ns.Waypoint.ClickCombo(button) == ns.db.wayKey then
		-- The waypoint click never opens the menu. With the item's tooltip up the waypoint is
		-- already set by the tooltip's own listener (Waypoint.Watch).
		if not ns.Waypoint.Armed(row.itemID) and ns.Waypoint.Target(row.itemID) then
			ns.Waypoint.ForItem(row.itemID)
		end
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

-- Logs a list change and shows the new verdicts. Returns the message.
local function AfterMark(message)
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

-- Marks or unmarks an item to always keep, logs it and shows the new verdicts. Returns the
-- message, for callers that answer in chat (/bn keep).
function Verdicts.ToggleMark(itemID, result, name)
	local marked = ns.Assess.ToggleMark(itemID, result, name)
	local label = ns.EscapeText(name or L["item %d"]:format(itemID))
	return AfterMark(marked and (L["Always keeping %s."]):format(label)
		or (L["%s is no longer marked to keep."]):format(label))
end

-- Marks or unmarks an item to always sell, as ToggleMark (/bn sell).
function Verdicts.ToggleSellMark(itemID, result, name)
	local marked = ns.Assess.ToggleSellMark(itemID, result, name)
	local label = ns.EscapeText(name or L["item %d"]:format(itemID))
	return AfterMark(marked and (L["Always selling %s."]):format(label)
		or (L["%s is no longer marked to sell."]):format(label))
end

-- The Destroy line of the row menu. One item: just "Destroy". More: "Destroy all" and the count
-- after it, dim and with an x like the list's own "Bear Jaw x2", so it reads as an amount and
-- not as part of a name.
function Verdicts.DestroyLabel(count)
	if (count or 1) <= 1 then
		return L["Destroy"]
	end
	return ("%s |cff9e9180x%d|r"):format(L["Destroy all"], count)
end

-- The menu on an item row: sell (at a vendor), always keep, always sell (items a vendor pays
-- for), undo either list, or destroy (any carried item, with a confirm step).
function Verdicts.ItemMenu(row)
	local itemID, result, name, price = row.itemID, row.result, row.itemName, row.sellPrice
	local offer = Verdicts.SellOffer(itemID, price)
	local keepText = ns.Assess.Marked(itemID) and L["Stop always keeping"] or L["Always keep"]
	local selling = ns.Assess.SellMarked(itemID)
	-- Always sell only for what a vendor pays for. Destroy for anything carried, after a second
	-- click in its submenu (it can't be undone).
	local canSell = selling or (price or 0) > 0
	local sellText = selling and L["Stop always selling"] or L["Always sell"]
	local destroy = Verdicts.DestroyOffer(itemID)
	-- Kit.ContextMenu lifts the menu above this window (both would sit in FULLSCREEN_DIALOG).
	local opened = Kit.ContextMenu(row, function(_, root)
		root:CreateTitle(name or L["item %d"]:format(itemID))
		if offer then
			root:CreateButton((L["Sell %d (%s)"]):format(offer.count, ns.Export.Money(offer.price)), function()
				Verdicts.Sell(itemID, price, name)
			end)
		end
		root:CreateButton(keepText, function()
			Verdicts.ToggleMark(itemID, result, name)
		end)
		if canSell then
			root:CreateButton(sellText, function()
				Verdicts.ToggleSellMark(itemID, result, name)
			end)
		end
		if destroy then
			local sub = root:CreateButton(Verdicts.DestroyLabel(destroy.count))
			sub:CreateTitle(L["Can't be undone."])
			sub:CreateButton(L["Yes, destroy"], function()
				Verdicts.Destroy(itemID, name)
			end)
		end
	end)
	if not opened then
		Verdicts.ToggleMark(itemID, result, name) -- no menus on this client: right-click marks
	end
end

-- A header tab: the section's painted icon and "3 Sell", clickable. The one shown alone is gold and
-- underlined; while one is, the others dim.
local function Segment(i)
	local seg = frame.segs[i]
	if seg then
		return seg
	end
	seg = CreateFrame("Button", nil, panel.header)
	seg.icon = seg:CreateTexture(nil, "ARTWORK")
	seg.icon:SetSize(14, 14)
	seg.icon:SetPoint("LEFT", 5, 0)
	seg.label = Kit.Text(seg, 11, C.text)
	seg.label:SetPoint("LEFT", 23, 0)
	seg.label:SetWordWrap(false)
	seg.under = seg:CreateTexture(nil, "OVERLAY")
	seg.under:SetHeight(2)
	seg.under:SetPoint("BOTTOMLEFT")
	seg.under:SetPoint("BOTTOMRIGHT")
	local glow = seg:CreateTexture(nil, "HIGHLIGHT")
	glow:SetColorTexture(1, 0.9, 0.7, 0.09)
	glow:SetAllPoints()
	seg:SetScript("OnClick", function(self)
		Verdicts.Filter(self.action)
	end)
	-- The section's name when the window is too narrow to write it.
	seg:SetScript("OnEnter", function(self)
		if self.short then
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
			GameTooltip:SetText(self.short)
			GameTooltip:Show()
		end
	end)
	seg:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	frame.segs[i] = seg
	return seg
end

-- Writes the tabs, with the section names or with only the counts. Returns their width together.
local function WriteTabs(data, names)
	local width = 0
	-- A tab without an icon always says its name.
	for i, section in ipairs(data.sections) do
		local seg = Segment(i)
		Sized(seg.label, 11)
		local icon = section.action == Verdicts.TURNIN or ICONS[section.action] ~= nil
		local named = names or not icon
		seg.label:SetText(named and ("%d %s"):format(#section.rows, section.label) or tostring(#section.rows))
		seg.short = not named and section.label or nil
		local w = math.ceil(seg.label:GetStringWidth() or 0) + (icon and 30 or 16)
		seg:SetSize(w, TAB_H)
		width = width + w
	end
	return width
end

-- The header tabs, one per section, side by side. Only the counts when the names do not all fit.
function Verdicts.PaintCounts(data)
	local shown = #data.sections
	local room = (frame:GetWidth() or WIDTH) - 2 * (Kit.Panel.PAD - 5)
	if WriteTabs(data, true) > room then
		WriteTabs(data, false)
	end
	for i, section in ipairs(data.sections) do
		local seg = frame.segs[i]
		seg.action = section.action
		local x = SetVerdictIcon(seg.icon, section, seg, "LEFT", 5, 0) and 23 or 5
		seg.label:SetPoint("LEFT", x, 0)
		local picked = Verdicts.filter == section.action
		local on = picked or Verdicts.filter == nil
		local c = picked and C.gold or C.text
		seg.label:SetTextColor(c[1], c[2], c[3], on and 1 or 0.6)
		seg.icon:SetAlpha(on and 1 or 0.6)
		seg.under:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
		seg.under:SetShown(picked)
		seg:ClearAllPoints()
		if i > 1 then
			seg:SetPoint("LEFT", frame.segs[i - 1], "RIGHT", 0, 0)
		else
			seg:SetPoint("BOTTOMLEFT", Kit.Panel.PAD - 5, 1)
		end
		seg:Show()
	end
	for i = shown + 1, #frame.segs do
		frame.segs[i]:Hide()
	end
	-- No sections: the plain line ("No quest items or junk found.", or why nothing is judged).
	frame.counts:SetText(shown == 0 and (data.empty or data.counts) or "")
	frame.empty:SetShown(shown == 0)
	return shown
end

-- Changes the list's text size and redraws the open list.
function Verdicts.SetFontSize(add)
	if ns.db then
		ns.db.listFont = add
	end
	if frame and frame.data then
		Verdicts.PaintCounts(frame.data)
		Verdicts.Render(frame.data)
	end
end

-- The header's right-click menu: text size. Without menus on this client a right-click steps
-- to the next size.
function Verdicts.HeaderMenu(owner)
	local now = ns.db and tonumber(ns.db.listFont) or 0
	local opened = Kit.ContextMenu(owner, function(_, root)
		root:CreateTitle(L["Font size"])
		for _, size in ipairs(Verdicts.FONT_SIZES) do
			root:CreateRadio(size[2], function()
				return (ns.db and tonumber(ns.db.listFont) or 0) == size[1]
			end, function()
				Verdicts.SetFontSize(size[1])
			end)
		end
	end)
	if not opened then
		local sizes, nextOne = Verdicts.FONT_SIZES, 1
		for i, size in ipairs(sizes) do
			if size[1] == now then
				nextOne = i % #sizes + 1
			end
		end
		Verdicts.SetFontSize(sizes[nextOne][1])
	end
end

-- A click on a header count: show only that section (unfolded); a second click shows all again.
function Verdicts.Filter(action)
	Verdicts.filter = Verdicts.filter ~= action and action or nil
	if frame and frame.data then
		Verdicts.PaintCounts(frame.data)
		Verdicts.Render(frame.data)
		frame.scroll:SetVerticalScroll(0)
		frame.scroll.Update()
	end
end

-- Fills the window from a snapshot, without scanning again.
local function Fill(snap, keepPlace)
	local data = Verdicts.Build(snap, Verdicts.merchantOpen)
	frame.data = data
	local payoff = data.payoff and (data.payoff:sub(1, 1):upper() .. data.payoff:sub(2))
	-- What clearing gives, in gold; "Nothing to clear" quiet.
	local c = (payoff or data.empty) and C.gold or C.dim
	frame.payoff:SetTextColor(c[1], c[2], c[3], 1)
	frame.payoff:SetText(payoff or (data.empty and "BagsNasty" or L["Nothing to clear"]))
	local note = data.note or (Verdicts.merchantOpen and (data.sellable or 0) > 0 and Verdicts.VENDOR_HINT) or ""
	frame.note:SetText(note)
	-- The list runs down to the footer unless there is a note to show.
	Verdicts.noteShown = note ~= ""
	frame.list:ClearAllPoints()
	frame.list:SetPoint("TOPLEFT")
	frame.list:SetPoint("BOTTOMRIGHT", 0, Verdicts.noteShown and NOTE_H or 0)
	Verdicts.PaintSellAll()
	Verdicts.PaintCounts(data)
	local offset = frame.scroll:GetVerticalScroll()
	Verdicts.Render(data)
	frame.scroll:SetVerticalScroll(keepPlace and offset or 0)
	frame.scroll.Update()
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
	if not frame:IsShown() then
		Verdicts.filter = nil -- every open starts with all sections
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

-- At a vendor: open beside the vendor's window, with Sell unfolded (with the vendorSellOnly
-- setting, only when something reads Sell). Closes again with the vendor, unless the player had
-- it open already.
function Verdicts.OnMerchantShow()
	Verdicts.merchantOpen = true
	if ns.db and ns.db.sellGreys and not (IsShiftKeyDown and IsShiftKeyDown()) then
		C_Timer.After(0.3, Verdicts.SellGreys) -- once the vendor's window is up
	end
	if not ns.db or ns.db.openAtVendor == false or Verdicts.IsShown() then
		return
	end
	local snap = ns.ScanNow("vendor") or ns.snapshot
	local data = snap and Verdicts.Build(snap, true)
	if not data or (ns.db.vendorSellOnly and (data.sellable or 0) == 0) then
		return
	end
	if not frame then
		BuildFrame()
	end
	-- Popped up to sell: Sell open, Keep and Maybe folded away.
	local collapsed = Verdicts.Collapsed()
	collapsed.VENDOR, collapsed.KEEP, collapsed.REVIEW = nil, true, true
	frame.openedByVendor = true
	VendorFooter(true)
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

-- The "Don't show this again" button: the list no longer opens by itself at vendors.
function Verdicts.NeverAtVendor()
	if ns.db then
		ns.db.openAtVendor = false
	end
	if frame then
		frame.openedByVendor = nil
		VendorFooter(false)
		frame:Hide()
	end
	ns.Print(L["The verdict list won't open at vendors any more. Turn it back on in settings, Display page."])
end

-- Closes the list with the vendor when the vendor opened it.
function Verdicts.OnMerchantClosed()
	Verdicts.merchantOpen = nil
	VendorFooter(false)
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
