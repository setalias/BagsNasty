-- Welcome: a short tour shown once, a few seconds after a player's very first login with
-- BagsNasty, out of combat. Updates never show it again; /bn welcome or the Welcome tour button
-- in Settings does. Patch notes are a separate card, shown once per notes version, only for
-- releases where we choose to raise Welcome.NOTES.version.

local _, ns = ...
local Kit = LibStub("ForeverKit-1")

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
		"Click the minimap button for the verdict list: everything judged, most urgent first, and "
			.. "how many slots you can free. It opens on its own at vendors, where a right-click sells a row." },
	{ ns.MEDIA .. "sell",
		"Sell and Trash items get a coin or a red X right on their bag slot. A ? marks what you can hand "
			.. "in now: yellow when the NPC is in your zone, grey when they are elsewhere." },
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
