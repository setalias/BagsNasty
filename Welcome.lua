-- Welcome: a short tour shown once, a few seconds after a player's very first login with
-- BagsNasty, out of combat. Updates never show it again; /bn welcome or the Welcome tour button
-- in Settings does. Patch notes are a separate card, shown once per notes version, only for
-- releases where we choose to raise Welcome.NOTES.version.

local _, ns = ...

local Welcome = {}
ns.Welcome = Welcome

local WIDTH = 500
local DELAY = 6 -- seconds after login

-- { icon, text }: the things worth knowing on day one.
Welcome.POINTS = {
	{ ns.MEDIA .. "keep",
		"Hover any quest item and BagsNasty returns a verdict and explanation, along with who takes it "
			.. "in and where." },
	{ "Interface\\Icons\\INV_Misc_Map_01",
		"Alt + right-click a quest item to get a waypoint to whoever takes it in. Change the key in "
			.. "Settings." },
	{ "Interface\\Icons\\INV_Misc_Bag_08",
		"Right-click the minimap button for the verdict list: everything judged, most urgent first, and "
			.. "how many slots you can free. It opens on its own at vendors." },
	{ ns.MEDIA .. "sell",
		"Sell and Trash items get a coin or a red X right on their bag slot, and a yellow ? shows what you "
			.. "can hand in nearby, so you can spot them without hovering." },
}

-- Patch notes that pop up once after an update. Leave version alone for quiet releases; to pop
-- notes up, write the points and raise version by one. New players never get them (they get the
-- tour), and /bn notes shows the latest ones again.
Welcome.NOTES = {
	version = 0,
	title = "What's new in BagsNasty",
	intro = "",
	points = {}, -- { icon, text }
}


local cards = {}

-- Builds a card: a window with the logo, an intro line, one line per point (icon + text) and
-- buttons along the bottom ({ text, width, onClick }; the last one sits on the right).
local function Card(name, title, intro, points, buttons)
	local frame = CreateFrame("Frame", name, UIParent, "ButtonFrameTemplate")
	frame:SetWidth(WIDTH)
	frame:SetPoint("CENTER", 0, 60)
	frame:SetFrameStrata("FULLSCREEN_DIALOG") -- above the settings window (DIALOG)
	frame:SetToplevel(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:SetClampedToScreen(true)
	frame:Hide()
	table.insert(UISpecialFrames, name)
	if type(ButtonFrameTemplate_HidePortrait) == "function" then
		pcall(ButtonFrameTemplate_HidePortrait, frame)
	end
	if frame.SetTitle then
		frame:SetTitle(title)
	end

	local logo = frame:CreateTexture(nil, "ARTWORK")
	logo:SetTexture(ns.MEDIA .. "icon")
	logo:SetSize(48, 48)
	logo:SetPoint("TOPLEFT", 18, -32)
	local lead = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
	lead:SetPoint("LEFT", logo, "RIGHT", 12, 0)
	lead:SetPoint("RIGHT", -18, 0)
	lead:SetJustifyH("LEFT")
	lead:SetText(intro)

	local y = -92
	for _, point in ipairs(points) do
		local icon = frame:CreateTexture(nil, "ARTWORK")
		icon:SetTexture(point[1])
		icon:SetSize(18, 18)
		icon:SetPoint("TOPLEFT", 22, y)
		local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		fs:SetPoint("TOPLEFT", 50, y)
		fs:SetWidth(WIDTH - 72)
		fs:SetJustifyH("LEFT")
		fs:SetText(point[2])
		y = y - math.max(fs:GetStringHeight(), 18) - 12
	end
	y = y - 6

	local previous
	for i, spec in ipairs(buttons) do
		local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
		button:SetSize(spec[2], 24)
		if i == #buttons then
			button:SetPoint("BOTTOMRIGHT", -16, 12)
		elseif previous then
			button:SetPoint("LEFT", previous, "RIGHT", 8, 0)
		else
			button:SetPoint("BOTTOMLEFT", 16, 12)
		end
		button:SetText(spec[1])
		button:SetScript("OnClick", function()
			frame:Hide()
			if spec[3] then
				spec[3]()
			end
		end)
		previous = button
	end
	frame:SetHeight(-y + 44)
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
		return Card("BagsNastyWelcome", "Welcome to BagsNasty", "Your bags, judged.", Welcome.POINTS, {
			{ "Show my verdicts", 170, function()
				ns.Verdicts.Show()
			end },
			{ "Settings", 110, function()
				ns.Options.Open()
			end },
			{ "Got it", 100 },
		})
	end)
end

-- True when there are patch notes at all.
function Welcome.HasNotes()
	return Welcome.NOTES.version > 0 and #Welcome.NOTES.points > 0
end

-- Shows the latest patch notes and marks them as seen. False when there are none.
function Welcome.ShowNotes()
	if not Welcome.HasNotes() then
		return false
	end
	if ns.db then
		ns.db.notesSeen = Welcome.NOTES.version
	end
	local notes = Welcome.NOTES
	ShowCard("notes", function()
		return Card("BagsNastyNotes", notes.title, notes.intro, notes.points, { { "Got it", 100 } })
	end)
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
