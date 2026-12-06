-- Welcome: a short tour shown once, a few seconds after the first login with this version of
-- the tour, out of combat. /bn welcome or the Welcome tour button in Settings shows it again.

local _, ns = ...

local Welcome = {}
ns.Welcome = Welcome

-- Raise to show the tour again to everyone after big new features.
Welcome.VERSION = 1
local NAME = "BagsNastyWelcome"
local WIDTH = 500
local DELAY = 6 -- seconds after login

-- { icon, text }: the things worth knowing on day one.
Welcome.POINTS = {
	{ ns.MEDIA .. "keep",
		"Hover any quest item. BagsNasty says |cff66d966Keep|r, |cff59bfffUse|r, |cffffd100Maybe|r, "
			.. "|cffd9a666Sell|r or |cffff6666Trash|r, and why: the quest, who takes it in and where." },
	{ ns.MEDIA .. "sell",
		"Sell and Trash items get a coin or a red X right on their bag slot, and a yellow ? shows what you "
			.. "can hand in nearby, so you can spot them without hovering." },
	{ ns.MEDIA .. "use",
		"It catches what the game misses: soulbound leftovers from finished quests, outgrown quest gear, "
			.. "letters that start quests." },
	{ "Interface\\Icons\\INV_Misc_Bag_08",
		"Right-click the minimap button for the verdict list: everything judged, most urgent first, and "
			.. "how many slots you can free. It opens on its own at vendors." },
	{ "Interface\\Icons\\INV_Misc_Map_01",
		"Pick a waypoint key in Settings, then press it while hovering a quest item to get a waypoint to "
			.. "whoever takes it in." },
	{ ns.MEDIA .. "maybe",
		"Disagree? Right-click the item in the list to always keep it. /bn report makes a short bug report "
			.. "to paste on GitHub." },
}
Welcome.FOOTER = "BagsNasty never moves your items. It sells or deletes only when you press the button."

local frame

-- Creates the welcome window: logo, one line per verdict, and the first steps.
local function Build()
	frame = CreateFrame("Frame", NAME, UIParent, "ButtonFrameTemplate")
	frame:SetWidth(WIDTH)
	frame:SetPoint("CENTER", 0, 60)
	frame:SetFrameStrata("DIALOG")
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
		frame:SetTitle("Welcome to BagsNasty")
	end

	local logo = frame:CreateTexture(nil, "ARTWORK")
	logo:SetTexture(ns.MEDIA .. "icon")
	logo:SetSize(48, 48)
	logo:SetPoint("TOPLEFT", 18, -32)
	local intro = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
	intro:SetPoint("LEFT", logo, "RIGHT", 12, 0)
	intro:SetPoint("RIGHT", -18, 0)
	intro:SetJustifyH("LEFT")
	intro:SetText("Your bags, judged. Here is what it does:")

	local y = -92
	for _, point in ipairs(Welcome.POINTS) do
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
	local footer = frame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	footer:SetPoint("TOPLEFT", 22, y - 4)
	footer:SetWidth(WIDTH - 44)
	footer:SetJustifyH("LEFT")
	footer:SetText(Welcome.FOOTER)
	y = y - 4 - footer:GetStringHeight() - 16

	local list = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	list:SetSize(170, 24)
	list:SetPoint("BOTTOMLEFT", 16, 12)
	list:SetText("Show my verdicts")
	list:SetScript("OnClick", function()
		frame:Hide()
		ns.Verdicts.Show()
	end)
	local settings = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	settings:SetSize(110, 24)
	settings:SetPoint("LEFT", list, "RIGHT", 8, 0)
	settings:SetText("Settings")
	settings:SetScript("OnClick", function()
		frame:Hide()
		ns.Options.Open()
	end)
	local done = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	done:SetSize(100, 24)
	done:SetPoint("BOTTOMRIGHT", -16, 12)
	done:SetText("Got it")
	done:SetScript("OnClick", function()
		frame:Hide()
	end)
	frame:SetHeight(-y + 44)
end

-- Shows the tour and marks this version of it as seen.
function Welcome.Show()
	if not frame then
		Build()
	end
	if ns.db then
		ns.db.welcomed = Welcome.VERSION
	end
	frame:Show()
end

-- True when this version of the tour has not been shown yet (the setting is account-wide).
function Welcome.Due()
	return ns.db ~= nil and (tonumber(ns.db.welcomed) or 0) < Welcome.VERSION
end

-- Once per tour version, after login settles, never in combat.
function Welcome.Setup()
	if not Welcome.Due() then
		return
	end
	C_Timer.After(DELAY, function()
		if not Welcome.Due() then
			return
		end
		if ns.InCombat() then
			ns.On("PLAYER_REGEN_ENABLED", function()
				if Welcome.Due() then
					Welcome.Show()
				end
			end)
			return
		end
		Welcome.Show()
	end)
end
