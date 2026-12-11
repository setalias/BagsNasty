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
		L["Click the minimap button for the verdict list: everything judged, most urgent first, and how many slots you can free. It opens on its own at vendors, where a right-click sells a row."] }, -- luacheck: no max line length
	{ ns.MEDIA .. "sell",
		L["Sell and Trash items get a coin or a red X right on their bag slot. A ? marks what you can hand in now: yellow when the NPC is in your zone, grey when they are elsewhere."] }, -- luacheck: no max line length
}

-- What's new: a small card shown once per account after an update that carries notes. Leave
-- version alone for quiet releases; to announce one, write the points and raise version by one.
-- New players never get it (they get the tour), and /bn notes shows it again.
-- One short line per point, never wrapped. GOLD marks the words the eye should land on.
local GOLD = "|cfff2c259"
-- For later cards: GREY = "|cff9a9a9a"; the bag slot's ? inline = "|T" .. ns.MEDIA .. "turnin:13:13:0:-1|t".
local SUB = "\1" -- first character of a detail line in NOTES.points
Welcome.NOTES = {
	version = 2,
	-- A point that starts with SUB is a detail under the point above it: indented and quieter.
	points = {
		L["%sOne of a kind items|r are now tracked and marked as %sKeep|r"]:format(GOLD, GOLD),
		SUB .. L["Quest rewards you only get once: %s"]:format(GOLD .. "Luffa|r, " .. GOLD .. "Carrot on a Stick|r, "
			.. GOLD .. "Linken's Boomerang|r"),
		SUB .. L["Rare drops: %s"]:format(GOLD .. "Tidal Charm|r, " .. GOLD .. "Orb of Deception|r, "
			.. GOLD .. "Piccolo of the Flaming Fire|r"),
		SUB .. L["Fishing prizes, PvP insignias, dungeon keys, the Philosopher's Stone"],
		SUB .. L["Tooltip gives succinct details of why"],
	},
}

local cards = {}

-- Builds a card: a kit panel with the logo, an intro line, one line per point (icon + text) and
-- buttons along the bottom ({ text, width, onClick }; the last one sits on the right, where the
-- panel's Close would be).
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
	local done = Kit.FlatButton(panel.footer, last[1], last[2], last[3])
	done:SetHeight(24)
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
			end },
			{ L["Settings"], 110, function()
				ns.Options.Open()
			end },
			{ L["Got it"], 100 },
		})
	end)
end

-- True when there are patch notes at all.
function Welcome.HasNotes()
	return Welcome.NOTES.version > 0 and #Welcome.NOTES.points > 0
end

local MARK_W, MARK_H = 104, 30 -- media/wordmark on the card (it uses 442x128 of 512x128)
local NOTE_PAD, NOTE_LINE = 14, 17
local NOTE_SOFT = { 0.8, 0.78, 0.74 } -- detail lines: between the text and the dim color
local NOTE_BG, NOTE_WASH = { 0.045, 0.05, 0.045, 0.97 }, { 0.16, 0.62, 0.2 }
local notes, fadeIn, fadeOut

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

-- The what's-new card, top to bottom: the painted name on a soft green wash with a gold left
-- edge, a gold hairline that fades out to the right, one line per point, a quiet settings link.
-- No buttons: a small X (with a roomy click area) or Escape closes it.
local function BuildNotes()
	local C = Kit.COLORS
	notes = CreateFrame("Frame", "BagsNastyNotes", UIParent)
	notes:SetPoint("TOP", UIParent, "TOP", 0, -140)
	notes:SetFrameStrata("MEDIUM")
	notes:SetClampedToScreen(true)
	notes:SetMovable(true)
	notes:EnableMouse(true)
	notes:RegisterForDrag("LeftButton")
	notes:SetScript("OnDragStart", notes.StartMoving)
	notes:SetScript("OnDragStop", notes.StopMovingOrSizing)
	if UISpecialFrames then
		table.insert(UISpecialFrames, "BagsNastyNotes")
	end
	-- A darker, more neutral ground than the settings window's leather, so the green wash stays
	-- green (on the brown it read olive) and sits cleanly against the gold.
	Kit.Tex(notes, NOTE_BG):SetAllPoints()
	Kit.Outline(notes, { C.border[1], C.border[2], C.border[3], 0.6 })

	local wash = Fade(notes, NOTE_WASH, 0.2)
	wash:SetPoint("TOPLEFT", 1, -1)
	wash:SetPoint("BOTTOMLEFT", 1, 1)
	local edge = Kit.Tex(notes, C.gold, "BORDER")
	edge:SetPoint("TOPLEFT")
	edge:SetPoint("BOTTOMLEFT")
	edge:SetWidth(2)

	-- The wordmark carries the name, so no title text.
	local mark = notes:CreateTexture(nil, "ARTWORK")
	mark:SetTexture(ns.MEDIA .. "wordmark")
	mark:SetTexCoord(0, 442 / 512, 0, 1)
	mark:SetSize(MARK_W, MARK_H)
	mark:SetPoint("TOPLEFT", NOTE_PAD - 4, -4)
	local headH = 4 + MARK_H + 3

	local rule = Fade(notes, C.gold, 0.55, "ARTWORK")
	rule:SetHeight(1)
	rule:SetPoint("TOPLEFT", NOTE_PAD, -headH)
	rule:SetPoint("TOPRIGHT", -NOTE_PAD, -headH)

	local close = CreateFrame("Button", nil, notes)
	close:SetSize(28, 28) -- the X stays small; the click area is the whole corner
	close:SetPoint("TOPRIGHT", 0, 0)
	local x = close:CreateTexture(nil, "ARTWORK")
	x:SetTexture(Kit.MEDIA .. "close")
	x:SetSize(8, 8)
	x:SetPoint("CENTER", 1, 1)
	Hover(close, x)
	close:SetScript("OnClick", CloseNotes)

	-- The card is as wide as its longest line.
	local y, widest = headH + 10, NOTE_PAD + MARK_W + 90
	for _, point in ipairs(Welcome.NOTES.points) do
		-- A detail line sits further in, with a smaller, dimmer dot and softer text.
		local sub = point:sub(1, 1) == SUB
		local left = NOTE_PAD + (sub and 14 or 0)
		local dot = notes:CreateTexture(nil, "ARTWORK")
		dot:SetTexture(Kit.MEDIA .. "dot")
		local tint = sub and C.dim or C.accent
		dot:SetVertexColor(tint[1], tint[2], tint[3])
		dot:SetSize(sub and 3 or 5, sub and 3 or 5)
		dot:SetPoint("CENTER", notes, "TOPLEFT", left + 3, -(y + 6))
		local line = Kit.Text(notes, sub and 10 or 11, sub and NOTE_SOFT or C.text)
		line:SetWordWrap(false)
		line:SetPoint("TOPLEFT", left + 13, -y)
		line:SetText(sub and point:sub(2) or point)
		local width = tonumber((line:GetStringWidth())) or 300
		widest = math.max(widest, left + 13 + math.ceil(width) + NOTE_PAD + 4)
		y = y + (sub and NOTE_LINE - 2 or NOTE_LINE + 1)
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

-- Shows the what's-new card and marks it as seen. False when there are no notes.
function Welcome.ShowNotes()
	if not Welcome.HasNotes() then
		return false
	end
	if ns.db then
		ns.db.notesSeen = Welcome.NOTES.version
	end
	if not notes then
		BuildNotes()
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
