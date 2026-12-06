-- Options: the minimap button, the AddOn Compartment entry and a small page under Options >
-- AddOns. All three open BagsNasty's own settings window (Settings.lua). Also the status lines
-- shown on its Overview page.

local _, ns = ...

local Options = {}
ns.Options = Options

local ICON = ns.MEDIA .. "icon"

-- The game's Settings API, or nil on a client without canvas categories.
local function SettingsAPI()
	local S = _G.Settings
	if type(S) == "table" and type(S.RegisterCanvasLayoutCategory) == "function"
		and type(S.RegisterAddOnCategory) == "function" then
		return S
	end
	return nil
end

-- One line per fact about what BagsNasty can see right now.
function Options.StatusLines()
	local lines = {}
	local ok, why = ns.QuestData.Provider()
	lines[#lines + 1] = ok and "QuestieDB: ready, quest verdicts on"
		or ("QuestieDB: |cffff6060%s|r Quest items read Maybe until it is installed."):format(why or "missing.")
	local auctionator = type(Auctionator) == "table" and type(Auctionator.API) == "table"
	lines[#lines + 1] = auctionator and "Auctionator: found, prices used for Sell on auction"
		or "Auctionator: not installed, Sell always means vendor"
	local counts = ns.Assess.CountsText(ns.snapshot)
	lines[#lines + 1] = "Your bags: " .. (counts or "nothing judged yet")
	lines[#lines + 1] = ("Version %s"):format(ns.Version())
	return lines
end

-- ----------------------------------------------------------------- Options > AddOns entry

-- Registers a small page under Options > AddOns that opens BagsNasty's own window (Settings.lua).
-- Returns false on a client without the Settings API.
function Options.Create()
	local S = SettingsAPI()
	if not S then
		return false
	end
	local panel = CreateFrame("Frame")
	-- Created hidden: a frame starts shown, and then the first time the settings window shows it
	-- OnShow never fires.
	panel:Hide()
	panel.name = "BagsNasty"
	local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
	title:SetPoint("TOPLEFT", 16, -16)
	title:SetText("BagsNasty")
	local info = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	info:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
	info:SetText("Settings have their own window. Also on the minimap button and /bn options.")
	local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	open:SetSize(160, 26)
	open:SetPoint("TOPLEFT", info, "BOTTOMLEFT", 0, -14)
	open:SetText("Open settings")
	-- Closing the game's settings from addon code is blocked, so the window opens on top of it.
	open:SetScript("OnClick", function()
		ns.Settings.Open()
	end)
	Options.openButton = open -- for tests
	local category = S.RegisterCanvasLayoutCategory(panel, panel.name)
	S.RegisterAddOnCategory(category)
	Options.category = category
	return true
end

-- Reloads the settings window's page, if it is open (after a slash command changes a setting).
function Options.refresh()
	ns.Settings.Refresh()
end

-- New verdicts after marks were removed, in the verdict list too if it is open.
function Options.AfterUnmark()
	if ns.Verdicts.IsShown() then
		ns.Verdicts.Show(true)
	else
		ns.ScanNow("unmark")
	end
end

-- Opens BagsNasty's settings window, on page key or the last page shown.
function Options.Open(key)
	ns.Settings.Open(key)
end

-- ----------------------------------------------------------------- minimap button

-- Puts the minimap button at its saved angle around the minimap.
local function Place(button)
	local angle = math.rad(tonumber(ns.db.minimapAngle) or 200)
	local radius = (Minimap:GetWidth() / 2) + 5
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

-- Shows or hides the minimap button per the setting.
function Options.UpdateMinimap()
	local b = Options.minimapButton
	if not b then
		return
	end
	if ns.db.minimapHide then
		b:Hide()
	else
		Place(b)
		b:Show()
	end
end

-- The minimap and AddOn Compartment tooltip: counts, payoff and what each click does.
local function FillTooltip(tooltip)
	tooltip:AddLine("BagsNasty")
	local counts = ns.Assess.CountsText(ns.snapshot)
	tooltip:AddLine(counts and ("Your bags: " .. counts) or "Nothing judged yet.", 1, 1, 1, true)
	local payoff = ns.Assess.PayoffText(ns.snapshot)
	if payoff then
		tooltip:AddLine(payoff:sub(1, 1):upper() .. payoff:sub(2) .. ".", 1, 0.82, 0, true)
	end
	tooltip:AddLine(" ")
	tooltip:AddLine("Left-click: settings", 0.7, 0.7, 0.7)
	tooltip:AddLine("Right-click: verdict list", 0.7, 0.7, 0.7)
end
Options.FillTooltip = FillTooltip

-- Creates the minimap button: left-click settings, right-click the verdict list, drag to move.
function Options.CreateMinimap()
	if type(Minimap) ~= "table" or Options.minimapButton then
		return
	end
	local b = CreateFrame("Button", "BagsNastyMinimapButton", Minimap)
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	local border = b:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT")
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(ICON)
	icon:SetSize(20, 20)
	icon:SetPoint("TOPLEFT", 7, -6)
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	b:SetScript("OnClick", function(_, button)
		if button == "RightButton" then
			ns.Verdicts.Show()
		else
			Options.Open()
		end
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		FillTooltip(GameTooltip)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	b:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", function()
			local mx, my = Minimap:GetCenter()
			local px, py = GetCursorPosition()
			local scale = Minimap:GetEffectiveScale()
			ns.db.minimapAngle = math.deg(math.atan2(py / scale - my, px / scale - mx))
			Place(self)
		end)
	end)
	b:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	Options.minimapButton = b
	Options.UpdateMinimap()
end

-- ----------------------------------------------------------------- AddOn Compartment (TOC globals)

-- Same as the minimap button: left-click settings, right-click the verdict list.
function BagsNasty_OnCompartmentClick(_, button)
	if button == "RightButton" then
		ns.Verdicts.Show()
	else
		Options.Open()
	end
end

-- AddOn Compartment hover (named in the TOC).
function BagsNasty_OnCompartmentEnter(_, frame)
	GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
	FillTooltip(GameTooltip)
	GameTooltip:Show()
end

-- AddOn Compartment hover ends (named in the TOC).
function BagsNasty_OnCompartmentLeave()
	GameTooltip:Hide()
end

-- At login: the Options > AddOns page and the minimap button. A failure is recorded for /bn diag,
-- never thrown.
function Options.Setup()
	local ok, err = pcall(Options.Create)
	if not ok then
		ns.Fault("options: " .. tostring(err))
	end
	ok, err = pcall(Options.CreateMinimap)
	if not ok then
		ns.Fault("minimap: " .. tostring(err))
	end
end
