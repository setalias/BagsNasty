-- Welcome: a short tour shown once, a few seconds after a player's very first login with
-- BagsNasty, out of combat. Updates never show it again; /bn welcome or the Welcome tour button
-- in Settings does. What's new is a separate small card, shown once per account per notes version, only
-- for releases where we choose to raise Welcome.NOTES.version.

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")

local Welcome = {}
ns.Welcome = Welcome

local WIDTH = 500
local DELAY = 6 -- seconds after login

-- { icon, text }: the things worth knowing on day one.
Welcome.POINTS = {
	{ ns.MEDIA .. "keep",
		L["Hover any quest item and BagsNasty returns a verdict and explanation, along with who takes it in and where."] },
	{ "Interface\\Icons\\INV_Misc_Map_01",
		L["Alt + right-click a quest item to get a waypoint to whoever takes it in. Change the key in Settings."] },
	{ "Interface\\Icons\\INV_Misc_Bag_08",
		L["Right-click the minimap button for the verdict list: everything judged, most urgent first, and how many slots you can free. It opens on its own at vendors, where a right-click sells a row. Shift + right-click a row to always keep or always sell it."] }, -- luacheck: no max line length
	{ ns.MEDIA .. "sell",
		L["Sell and Trash items get a coin or a red X right on their bag slot. A ? marks quest items: green when you can hand it in, yellow when the quest isn't done yet, grey when you don't have the quest."] }, -- luacheck: no max line length
}

-- What's new: a small card shown once per account after an update that carries notes. Leave
-- version alone for quiet releases; to announce one, write the points and raise version by one.
-- New players never get it (they get the tour), and /bn notes shows it again.
-- One short line per point, never wrapped. GOLD marks the words the eye should land on.
local GOLD = "|cfff2c259"
local DIM = "|cff9d9a92" -- asides in brackets
local SUB = "\1" -- first character of a detail line in NOTES.points
Welcome.NOTES = {
	version = 6,
	-- A point that starts with SUB is a detail under the point above it: indented and quieter.
	points = {
		L["Hover a herb, cloth or any reagent to see what is %sCraftable|r"]:format(GOLD),
		L["Only shows recipes known by %syour characters|r %s(account wide)|r"]:format(GOLD, DIM),
		L["Available once each %sprofession window|r is opened once"]:format(GOLD),
	},
}

-- True when the player has the addon, loaded or not.
local function Installed(name)
	if Kit.IsAddOnLoaded(name) then
		return true
	end
	local exists = C_AddOns and C_AddOns.DoesAddOnExist
	if type(exists) ~= "function" then
		return false
	end
	local ok, found = pcall(exists, name)
	return ok and found == true
end

-- The sister addons the card still names: those the player doesn't have.
function Welcome.MissingAddons()
	local out = {}
	for _, addon in ipairs(Welcome.NOTES.addons or {}) do
		if not (Installed(addon.name) or (addon.was and Installed(addon.was))) then
			out[#out + 1] = addon
		end
	end
	return out
end

-- The card's lines, top to bottom: { text, sub = detail line, url = a copy box instead of text,
-- inset = extra indent, gap = extra space below }. The points, then the sister addons the player doesn't have as detail
-- lines under their intro line, each with its copy box. No points
-- and no addons to name: no lines. all: name every addon, installed or not (/bn notes).
function Welcome.NoteLines(all)
	local notes = Welcome.NOTES
	local missing = notes.addons and (all and notes.addons or Welcome.MissingAddons()) or {}
	local lines = {}
	for _, point in ipairs(notes.points or {}) do
		local sub = point:sub(1, 1) == SUB
		lines[#lines + 1] = { text = sub and point:sub(2) or point, sub = sub }
	end
	if #missing > 0 and notes.addonsIntro then
		lines[#lines + 1] = { text = notes.addonsIntro, gap = 6 } -- a breath before its sub-points
	end
	for i, addon in ipairs(missing) do
		lines[#lines + 1] = { text = addon.text, sub = true }
		-- The copy box sits under the sub line's text; a small gap before the next addon.
		lines[#lines + 1] = { url = addon.url, sub = true, inset = 13, gap = i < #missing and 5 or nil }
	end
	return lines
end

local cards = {}

-- Builds a card: a kit panel with the logo, an intro line, one line per point (icon + text) and
-- buttons along the bottom ({ text, width, onClick, primary }: the kit's quiet words, or its gold
-- button; the last one sits on the right, where the panel's Close would be).
local function Card(name, title, intro, points, buttons)
	local C = Kit.COLORS
	local defs = {}
	for i = 1, #buttons - 1 do
		defs[i] = buttons[i]
	end
	local panel = Kit.NewPanel({ name = name, title = title, width = WIDTH, height = 300, y = 60,
		buttons = defs, close = false })
	local frame = panel.frame
	local last = buttons[#buttons]
	local done = Kit.TextLink(panel.footer, last[1], last[3])
	done:SetPoint("RIGHT", -Kit.Panel.PAD, 0)
	panel.buttons[#buttons] = done
	-- Every button closes the card first, then does its own thing.
	for i, button in ipairs(panel.buttons) do
		local spec = buttons[i]
		button:SetScript("OnClick", function()
			frame:Hide()
			if spec[3] then
				spec[3]()
			end
		end)
	end

	local body = panel.body
	local logo = body:CreateTexture(nil, "ARTWORK")
	logo:SetTexture(ns.MEDIA .. "icon")
	logo:SetSize(48, 48)
	logo:SetPoint("TOPLEFT", 4, -4)
	local lead = Kit.Text(body, 16, C.text)
	lead:SetPoint("LEFT", logo, "RIGHT", 12, 0)
	lead:SetPoint("RIGHT", -4, 0)
	lead:SetText(intro)

	local y = -68
	local textWidth = WIDTH - 2 * Kit.Panel.PAD - 36
	for _, point in ipairs(points) do
		local icon = body:CreateTexture(nil, "ARTWORK")
		icon:SetTexture(point[1])
		icon:SetSize(18, 18)
		icon:SetPoint("TOPLEFT", 6, y)
		local fs = Kit.Text(body, 12, C.text)
		fs:SetPoint("TOPLEFT", 34, y)
		fs:SetWidth(textWidth)
		fs:SetSpacing(2)
		fs:SetText(point[2])
		y = y - math.max(fs:GetStringHeight() or 0, 18) - 12
	end
	-- As tall as its points: header, the body's margins, the points, footer.
	frame:SetHeight(Kit.Panel.HEADER_H + 8 - y + 6 + Kit.Panel.FOOTER_H)
	return frame
end

-- Shows a card, building it on first use.
local function ShowCard(key, build)
	cards[key] = cards[key] or build()
	cards[key]:Show()
	cards[key]:Raise()
end

-- Shows the tour and marks it as seen. A player who has seen the tour skips the patch notes
-- that were current then.
function Welcome.Show()
	if ns.db then
		ns.db.welcomed = true
		ns.db.notesSeen = math.max(tonumber(ns.db.notesSeen) or 0, Welcome.NOTES.version)
	end
	ShowCard("welcome", function()
		return Card("BagsNastyWelcome", L["Welcome to BagsNasty"], L["Your bags, judged."], Welcome.POINTS, {
			{ L["Show my verdicts"], 170, function()
				ns.Verdicts.Show()
			end, primary = true },
			{ L["Settings"], 110, function()
				ns.Options.Open()
			end },
			{ L["Got it"], 100 },
		})
	end)
end

-- True when there are patch notes at all (all: counting addons the player already has).
function Welcome.HasNotes(all)
	return Welcome.NOTES.version > 0 and #Welcome.NoteLines(all) > 0
end

-- Detail lines are set in a light italic (Alegreya Sans, SIL OFL: media/fonts/OFL.txt). Its
-- letters run smaller than the game's font, hence the larger size.
local ITALIC, ITALIC_SIZE = ns.MEDIA .. "fonts\\AlegreyaSans-MediumItalic.ttf", 12
local MARK_W, MARK_H = 104, 30 -- media/wordmark on the card (it uses 442x128 of 512x128)
local NOTE_PAD, NOTE_LINE = 14, 17
local NOTE_SOFT = { 0.8, 0.78, 0.74 } -- detail lines: between the text and the dim color
local NOTE_BG, NOTE_WASH = { 0.045, 0.05, 0.045, 0.97 }, { 0.16, 0.62, 0.2 }
local notes, fadeIn, fadeOut
Welcome.copyBoxes = {} -- the card's link boxes, top to bottom

-- Makes region (text or texture) turn gold under the mouse and dim again after it.
local function Hover(button, region)
	local C = Kit.COLORS
	local set = region.SetTextColor or region.SetVertexColor
	set(region, C.dim[1], C.dim[2], C.dim[3])
	button:SetScript("OnEnter", function()
		set(region, C.gold[1], C.gold[2], C.gold[3])
	end)
	button:SetScript("OnLeave", function()
		set(region, C.dim[1], C.dim[2], C.dim[3])
	end)
end

-- A texture that is tint on the left and clear on the right.
local function Fade(parent, tint, alpha, layer)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, 1)
	t:SetTexture(Kit.MEDIA .. "fade")
	t:SetVertexColor(tint[1], tint[2], tint[3], alpha)
	return t
end

-- An alpha animation on frame, or nil where the client has none.
local function Alpha(frame, from, to, seconds, smoothing, done)
	local group = frame.CreateAnimationGroup and frame:CreateAnimationGroup()
	if type(group) ~= "table" then
		return nil
	end
	local a = group:CreateAnimation("Alpha")
	a:SetFromAlpha(from)
	a:SetToAlpha(to)
	a:SetDuration(seconds)
	a:SetSmoothing(smoothing)
	group:SetScript("OnFinished", done)
	return group
end

-- Fades the card out, then hides it.
local function CloseNotes()
	if fadeOut then
		fadeOut:Play()
	else
		notes:Hide()
	end
end

-- A link on the card: the address in a small box that selects itself when clicked, so Ctrl+C
-- copies it (addons can't open a browser), and a quiet hint beside it. Typing never changes it.
-- Returns how wide the two are together.
local function CopyBox(parent, url, left, y)
	local C = Kit.COLORS
	local box = CreateFrame("EditBox", nil, parent)
	box:SetAutoFocus(false)
	box:SetFont(_G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "")
	box:SetTextColor(C.text[1], C.text[2], C.text[3], 1)
	box:SetTextInsets(5, 5, 0, 0)
	box:SetText(url)
	local probe = Kit.Text(parent, 10, C.text)
	probe:SetText(url)
	local width = math.ceil(tonumber((probe:GetStringWidth())) or 200) + 14
	probe:Hide()
	box:SetSize(width, 16)
	box:SetPoint("TOPLEFT", left, -(y - 2))
	Kit.Tex(box, { 0, 0, 0, 0.35 }):SetAllPoints()
	local paint = Kit.Outline(box, { C.border[1], C.border[2], C.border[3], 0.8 })
	local hint = Kit.Text(parent, 9, C.dim)
	hint:SetPoint("LEFT", box, "RIGHT", 8, 0)
	hint:SetText(L["click to copy"])
	box:SetScript("OnEditFocusGained", function(self)
		self:HighlightText()
		paint(C.gold)
		hint:SetText(L["Ctrl+C to copy"])
	end)
	box:SetScript("OnEditFocusLost", function(self)
		self:HighlightText(0, 0)
		paint({ C.border[1], C.border[2], C.border[3], 0.8 })
		hint:SetText(L["click to copy"])
	end)
	box:SetScript("OnMouseUp", function(self)
		self:SetFocus()
		self:HighlightText()
	end)
	box:SetScript("OnTextChanged", function(self, typed)
		if typed then
			self:SetText(url)
			self:HighlightText()
		end
	end)
	box:SetScript("OnEnterPressed", box.ClearFocus)
	box:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
		CloseNotes()
	end)
	box:SetScript("OnHide", box.ClearFocus)
	-- The hint is clickable too: it selects the box, the same as clicking the box. (An addon
	-- can't put text on the clipboard itself, so the player still presses Ctrl+C.)
	local hintButton = CreateFrame("Button", nil, parent)
	hintButton:SetPoint("TOPLEFT", hint, "TOPLEFT", -4, 4)
	hintButton:SetPoint("BOTTOMRIGHT", hint, "BOTTOMRIGHT", 4, -4)
	hintButton:SetScript("OnClick", function()
		box:SetFocus()
		box:HighlightText()
	end)
	hintButton:SetScript("OnEnter", function()
		hint:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
	end)
	hintButton:SetScript("OnLeave", function()
		hint:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
	end)
	box.hintButton = hintButton -- for tests
	Welcome.copyBoxes[#Welcome.copyBoxes + 1] = box -- for tests
	-- Room for the longer of the hint's two wordings.
	local hintW = tonumber((hint:GetStringWidth())) or 70
	hint:SetText(L["Ctrl+C to copy"])
	hintW = math.max(hintW, tonumber((hint:GetStringWidth())) or 70)
	hint:SetText(L["click to copy"])
	return width + 8 + math.ceil(hintW)
end

-- What every card is: near the top of the screen, draggable, closed by Escape.
local function CardFrame(name)
	local card = CreateFrame("Frame", name, UIParent)
	card:SetPoint("TOP", UIParent, "TOP", 0, -140)
	card:SetFrameStrata("MEDIUM")
	card:SetClampedToScreen(true)
	card:SetMovable(true)
	card:EnableMouse(true)
	card:RegisterForDrag("LeftButton")
	card:SetScript("OnDragStart", card.StartMoving)
	card:SetScript("OnDragStop", card.StopMovingOrSizing)
	if UISpecialFrames then
		local listed = false
		for _, known in ipairs(UISpecialFrames) do
			listed = listed or known == name
		end
		if not listed then
			table.insert(UISpecialFrames, name)
		end
	end
	return card
end

-- The shell every card of this look shares: the painted name on a soft green wash with a gold
-- left edge, a gold hairline that fades out to the right, a small X (with a roomy click area),
-- Escape closes it, and it can be dragged. Returns the frame, the height of its head and the
-- wash (as wide as the caller makes it).
local function CardShell(name, onClose)
	local C = Kit.COLORS
	local card = CardFrame(name)
	-- A darker, more neutral ground than the settings window's leather, so the green wash stays
	-- green (on the brown it read olive) and sits cleanly against the gold.
	Kit.Tex(card, NOTE_BG):SetAllPoints()
	Kit.Outline(card, { C.border[1], C.border[2], C.border[3], 0.6 })

	local wash = Fade(card, NOTE_WASH, 0.2)
	wash:SetPoint("TOPLEFT", 1, -1)
	wash:SetPoint("BOTTOMLEFT", 1, 1)
	local edge = Kit.Tex(card, C.gold, "BORDER")
	edge:SetPoint("TOPLEFT")
	edge:SetPoint("BOTTOMLEFT")
	edge:SetWidth(2)

	-- The wordmark carries the name, so no title text.
	local mark = card:CreateTexture(nil, "ARTWORK")
	mark:SetTexture(ns.MEDIA .. "wordmark")
	mark:SetTexCoord(0, 442 / 512, 0, 1)
	mark:SetSize(MARK_W, MARK_H)
	mark:SetPoint("TOPLEFT", NOTE_PAD - 4, -4)
	local headH = 4 + MARK_H + 3

	local rule = Fade(card, C.gold, 0.55, "ARTWORK")
	rule:SetHeight(1)
	rule:SetPoint("TOPLEFT", NOTE_PAD, -headH)
	rule:SetPoint("TOPRIGHT", -NOTE_PAD, -headH)

	local close = CreateFrame("Button", nil, card)
	close:SetSize(28, 28) -- the X stays small; the click area is the whole corner
	close:SetPoint("TOPRIGHT", 0, 0)
	local x = close:CreateTexture(nil, "ARTWORK")
	x:SetTexture(Kit.MEDIA .. "close")
	x:SetSize(8, 8)
	x:SetPoint("CENTER", 1, 1)
	Hover(close, x)
	close:SetScript("OnClick", onClose)

	return card, headH, wash
end

-- The shell of a card with a title: the game's own window look, as our settings have it. A metal
-- frame around a brown panel, the title in gold on top, the red X. No name of ours on it. Returns
-- the frame, the panel its texts and buttons go on, and the title.
local TITLE_H = 34
local function TitledShell(name, onClose)
	local C = Kit.COLORS
	local card = CardFrame(name)
	Kit.DressWindow(card, C)
	local body = CreateFrame("Frame", nil, card)
	body:SetPoint("TOPLEFT", 4, -4)
	body:SetPoint("BOTTOMRIGHT", -4, 4)
	Kit.DressInset(body, C, 0)
	local title = Kit.Text(body, 14, C.gold)
	title:SetWordWrap(false)
	title:SetPoint("TOP", 0, -11)
	local rule = Kit.Tex(body, { C.border[1], C.border[2], C.border[3], 0.8 }, "ARTWORK")
	rule:SetHeight(1)
	rule:SetPoint("TOPLEFT", 10, -TITLE_H)
	rule:SetPoint("TOPRIGHT", -10, -TITLE_H)
	local close = CreateFrame("Button", nil, body)
	close:SetSize(24, 24)
	close:SetPoint("TOPRIGHT", -5, -5)
	Kit.DressClose(close, C, 10)
	close:SetScript("OnClick", onClose)
	return card, body, title
end

-- The what's-new card, top to bottom: the painted name on a soft green wash with a gold left
-- edge, a gold hairline that fades out to the right, one line per point, a quiet settings link.
-- No buttons: a small X (with a roomy click area) or Escape closes it.
local function BuildNotes(all)
	local C = Kit.COLORS
	local headH, wash
	notes, headH, wash = CardShell("BagsNastyNotes", CloseNotes)

	-- The card is as wide as its longest line.
	local y, widest = headH + 10, NOTE_PAD + MARK_W + 90
	for _, entry in ipairs(Welcome.NoteLines(all)) do
		-- A detail line sits further in, with a smaller, dimmer dot and softer text.
		local sub = entry.sub
		local left = NOTE_PAD + (sub and 14 or 0) + (entry.inset or 0)
		local right
		if entry.url then
			right = left + CopyBox(notes, entry.url, left, y)
		else
			local dot = notes:CreateTexture(nil, "ARTWORK")
			dot:SetTexture(Kit.MEDIA .. "dot")
			local tint = sub and C.dim or C.accent
			dot:SetVertexColor(tint[1], tint[2], tint[3])
			dot:SetSize(sub and 3 or 5, sub and 3 or 5)
			dot:SetPoint("CENTER", notes, "TOPLEFT", left + 3, -(y + 6))
			local line = Kit.Text(notes, sub and 10 or 11, sub and NOTE_SOFT or C.text)
			line:SetWordWrap(false)
			if sub then
				pcall(line.SetFont, line, ITALIC, ITALIC_SIZE, "") -- keeps the game's font if it fails
			end
			line:SetPoint("TOPLEFT", left + 13, -y)
			line:SetText(entry.text)
			right = left + 13 + math.ceil(tonumber((line:GetStringWidth())) or 300)
		end
		widest = math.max(widest, right + NOTE_PAD + 4)
		y = y + (entry.url and NOTE_LINE + 3 or sub and NOTE_LINE - 2 or NOTE_LINE + 1) + (entry.gap or 0)
	end

	local settings = CreateFrame("Button", nil, notes)
	local label = Kit.Text(settings, 10, C.dim)
	label:SetPoint("CENTER")
	label:SetText(L["open settings"])
	settings:SetSize(math.ceil(tonumber((label:GetStringWidth())) or 70) + 4, 14)
	settings:SetPoint("BOTTOMRIGHT", -NOTE_PAD + 2, 7)
	Hover(settings, label)
	settings:SetScript("OnClick", function()
		notes:Hide()
		ns.Options.Open("display")
	end)

	notes:SetSize(widest, y + 2 + 14 + 7)
	wash:SetWidth(math.floor(widest * 0.8))

	fadeIn = Alpha(notes, 0, 1, 0.4, "OUT", function()
		notes:SetAlpha(1)
	end)
	fadeOut = Alpha(notes, 1, 0, 0.3, "IN", function()
		notes:Hide()
		notes:SetAlpha(1)
	end)
	notes:Hide()
end

local made = {} -- cards from Welcome.Card, by name
local fades = {} -- their fades, by name: { into, out }, for cards that fade

-- A small card in the what's-new look, for a one-time word from a part of BagsNasty (the built-in
-- FullSend's first Send Mail tab). opts: { name = global frame name, lines = { text, ... } (one
-- line each, never wrapped), links = { { label, onClick }, ... } (quiet words at the bottom right,
-- left to right, none louder than the other), title = a title line: then the card has the game's own
-- window look and red buttons, without our name (TitledShell), fade = true to fade in and out }. Builds it once per
-- name, shows it, and returns the frame (frame.lines, frame.links, frame.Close).
function Welcome.Card(opts)
	local C = Kit.COLORS
	local card = made[opts.name]
	if not card then
		local headH, wash, title
		local function OnClose()
			made[opts.name].Close()
		end
		local on -- what the texts and links go on
		if opts.title then
			card, on, title = TitledShell(opts.name, OnClose)
			headH = TITLE_H
			title:SetText(opts.title)
			card.title = title
			Kit.footers[on] = true -- its links are the game's red buttons
		else
			card, headH, wash = CardShell(opts.name, OnClose)
			on = card
		end
		made[opts.name] = card
		card:SetFrameStrata("DIALOG") -- over the window it speaks about (the mail window)
		card.lines = {}
		local y, widest = headH + 10, NOTE_PAD + MARK_W + 90
		if title then
			widest = math.ceil(tonumber((title:GetStringWidth())) or 300) + 2 * 36 -- clear of the X
		end
		for i, text in ipairs(opts.lines or {}) do
			local dot = on:CreateTexture(nil, "ARTWORK")
			local tint = title and C.gold or C.accent
			dot:SetTexture(Kit.MEDIA .. "dot")
			dot:SetVertexColor(tint[1], tint[2], tint[3])
			dot:SetSize(5, 5)
			dot:SetPoint("CENTER", on, "TOPLEFT", NOTE_PAD + 3, -(y + 6))
			local line = Kit.Text(on, title and 12 or 11, C.text)
			line:SetWordWrap(false)
			line:SetPoint("TOPLEFT", NOTE_PAD + 13, -y)
			line:SetText(text)
			card.lines[i] = line
			widest = math.max(widest, NOTE_PAD + 13 + math.ceil(tonumber((line:GetStringWidth())) or 300) + NOTE_PAD + 4)
			y = y + NOTE_LINE + 1
		end
		-- The foot: quiet words, right to left, with a thin bar between neighbours.
		local foot = title and 38 or 2 + 14 + 7
		card.links = {}
		local previous
		for i = #(opts.links or {}), 1, -1 do
			local link = Kit.TextLink(on, opts.links[i][1], opts.links[i][2])
			if previous then
				local bar = Kit.Bar(on)
				bar:SetPoint("RIGHT", previous, "LEFT", -6, 0)
				link:SetPoint("RIGHT", bar, "LEFT", -6, 0)
			else
				link:SetPoint("BOTTOMRIGHT", -NOTE_PAD + 2, title and 9 or 6)
			end
			card.links[i] = link
			previous = link
		end
		card:SetSize(widest + (title and 8 or 0), y + foot + (title and 8 or 0))
		if wash then
			wash:SetWidth(math.floor(widest * 0.8))
		end
		if opts.fade then
			local fade = {}
			fades[opts.name] = fade
			fade.into = Alpha(card, 0, 1, 0.4, "OUT", function()
				card:SetAlpha(1)
			end)
			fade.out = Alpha(card, 1, 0, 0.3, "IN", function()
				card:Hide()
				card:SetAlpha(1)
			end)
		end
		-- Closes the card, fading out when it fades.
		card.Close = function()
			local fade = fades[opts.name]
			if fade and fade.out then
				fade.out:Play()
			else
				card:Hide()
			end
		end
		card:Hide()
	end
	local fade = fades[opts.name] or {}
	if fade.out then
		fade.out:Stop()
	end
	card:Show()
	if fade.into then
		card:SetAlpha(0)
		fade.into:Play()
	end
	return card
end

local builtAll -- the card was built naming every addon (/bn notes), not only missing ones

-- Shows the what's-new card and marks it as seen. False when there are no notes. all: name
-- every addon the card is about, even those the player has (/bn notes asks for that).
function Welcome.ShowNotes(all)
	all = all and true or false
	if not Welcome.HasNotes(all) then
		return false
	end
	if ns.db then
		ns.db.notesSeen = Welcome.NOTES.version
	end
	if notes and builtAll ~= all then
		notes:Hide() -- built for the other list: build it again
		notes, Welcome.copyBoxes = nil, {}
	end
	if not notes then
		BuildNotes(all)
		builtAll = all
	end
	if fadeOut then
		fadeOut:Stop()
	end
	notes:Show()
	if fadeIn then
		notes:SetAlpha(0)
		fadeIn:Play()
	end
	return true
end

-- True while the tour or the what's-new card is on screen, so another card can wait its turn.
function Welcome.Showing()
	local tour = cards.welcome
	return (tour ~= nil and tour:IsShown() == true) or (notes ~= nil and notes:IsShown() == true)
end

-- True when this player has never seen the tour (the setting is account-wide). Any earlier
-- value (true, or a tour version number from older builds) counts as seen.
function Welcome.Due()
	return ns.db ~= nil and not ns.db.welcomed
end

-- True when there are patch notes this player has not seen.
function Welcome.NotesDue()
	return ns.db ~= nil and Welcome.HasNotes() and (tonumber(ns.db.notesSeen) or 0) < Welcome.NOTES.version
end

-- The card due now, if any: the tour for new players, else unseen patch notes.
local function ShowDue()
	if Welcome.Due() then
		Welcome.Show()
	elseif Welcome.NotesDue() then
		Welcome.ShowNotes()
	end
end

-- After login settles, never in combat: the tour once ever, or patch notes once per version.
function Welcome.Setup()
	-- Notes raised for this player but with nothing to show (they have every addon the card
	-- names): count them as seen, so the card never turns up later out of the blue.
	if ns.db and not Welcome.Due() and not Welcome.HasNotes()
		and (tonumber(ns.db.notesSeen) or 0) < Welcome.NOTES.version then
		ns.db.notesSeen = Welcome.NOTES.version
	end
	if not Welcome.Due() and not Welcome.NotesDue() then
		return
	end
	C_Timer.After(DELAY, function()
		if ns.InCombat() then
			ns.On("PLAYER_REGEN_ENABLED", ShowDue)
			return
		end
		ShowDue()
	end)
end
