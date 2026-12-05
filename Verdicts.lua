-- Verdicts: a readable window of everything Bags Nasty judged in your bags, keyring and bank.
-- Opened with a right-click on the minimap button (or /bn list). The most actionable verdicts
-- come first: Trash, Sell, Maybe, Use, Keep. Hovering a row shows the item's full tooltip.
-- The Export button opens the copyable text version.

local _, ns = ...

local Verdicts = {}
ns.Verdicts = Verdicts

local NAME = "BagsNastyVerdicts"
local WIDTH, HEIGHT = 660, 500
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

	local note = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	note:SetPoint("TOPLEFT", 16, -52)
	note:SetPoint("RIGHT", -16, 0)
	note:SetJustifyH("LEFT")
	frame.note = note

	-- Column headings.
	local head = CreateFrame("Frame", nil, frame)
	head:SetPoint("TOPLEFT", 14, -68)
	head:SetSize(WIDTH - 50, ROW)
	Text(head, "GameFontNormalSmall", COLUMNS.name, 190):SetText("Item")
	Text(head, "GameFontNormalSmall", COLUMNS.count, 36, "RIGHT"):SetText("Qty")
	Text(head, "GameFontNormalSmall", COLUMNS.where, 50):SetText("Where")
	Text(head, "GameFontNormalSmall", COLUMNS.why, 270):SetText("Why")

	local scroll = CreateFrame("ScrollFrame", NAME .. "Scroll", frame, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 14, -90)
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
	row:SetScript("OnClick", function(self)
		if self.action then
			Verdicts.Toggle(self.action)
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
	row.icon:SetTexture(item.icon)
	row.icon:Show()
	row.name:SetText(QualityHex(item.quality) .. ns.EscapeText(item.name) .. "|r")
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

function Verdicts.Show()
	local snap = ns.ScanNow("verdicts") or ns.snapshot
	if not frame then
		BuildFrame()
	end
	local data = Verdicts.Build(snap)
	frame.data = data
	frame.counts:SetText(data.empty or data.counts)
	frame.note:SetText(data.note or "Click a heading to fold it. Hover a row for the item's full tooltip.")
	Verdicts.Render(data)
	frame.scroll:SetVerticalScroll(0)
	frame:Show()
end

function Verdicts.Hide()
	if frame then
		frame:Hide()
	end
end
