-- Options: the minimap button, the AddOn Compartment entry and a small page under Options >
-- AddOns. All three open BagsNasty's own settings window (Settings.lua). Also the status lines
-- shown on its Help page.

local _, ns = ...
local Kit = LibStub("ForeverKit-1")
local L = ns.L

local Options = {}
ns.Options = Options

-- The addon's painted icon from the kit, the same on the minimap, in the compartment and in the
-- other addons' menus.
local ICON = Kit.BadgeIcon("BagsNasty") or (ns.MEDIA .. "icon")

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
	lines[#lines + 1] = ok and L["QuestieDB: ready, quest verdicts on"]
		or L["QuestieDB: |cffff6060%s|r Quest items read Maybe until it is installed."]:format(L[why or "missing."])
	local auctionator = type(Auctionator) == "table" and type(Auctionator.API) == "table"
	lines[#lines + 1] = auctionator and L["Auctionator: found, prices used for Sell on auction"]
		or L["Auctionator: not installed, Sell always means vendor"]
	local counts = ns.Assess.CountsText(ns.snapshot)
	lines[#lines + 1] = L["Your bags: %s"]:format(counts or L["nothing judged yet"])
	lines[#lines + 1] = L["Version %s"]:format(ns.Version())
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
	info:SetText(L["Settings have their own window. Also on the minimap button and /bn."])
	local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	open:SetSize(160, 26)
	open:SetPoint("TOPLEFT", info, "BOTTOMLEFT", 0, -14)
	open:SetText(L["Open settings"])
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
	ns.Picker.Refresh()
end

-- New verdicts after marks were removed, in the verdict list too if it is open.
function Options.AfterUnmark()
	if ns.Verdicts.IsShown() then
		ns.Verdicts.Show(true)
	else
		ns.ScanNow("unmark")
	end
	ns.Picker.Refresh() -- in combat no scan follows
end

-- Opens BagsNasty's settings window, on page key or the last page shown.
function Options.Open(key)
	ns.Settings.Open(key)
end

-- ----------------------------------------------------------------- minimap button

-- Shows or hides the minimap button per the setting.
function Options.UpdateMinimap()
	if Options.minimap then
		Options.minimap:Update()
	end
end

-- The minimap and AddOn Compartment tooltip: counts, payoff and what each click does.
local function FillTooltip(tooltip)
	tooltip:AddLine("BagsNasty")
	local counts = ns.Assess.CountsText(ns.snapshot)
	tooltip:AddLine(counts and L["Your bags: %s"]:format(counts) or L["Nothing judged yet."], 1, 1, 1, true)
	local payoff = ns.Assess.PayoffText(ns.snapshot)
	if payoff then
		tooltip:AddLine(payoff:sub(1, 1):upper() .. payoff:sub(2) .. ".", 1, 0.82, 0, true)
	end
	tooltip:AddLine(" ")
	local listLeft = ns.db and ns.db.minimapListLeft
	tooltip:AddLine(listLeft and L["Left-click: verdict list"] or L["Left-click: settings"], 0.7, 0.7, 0.7)
	tooltip:AddLine(listLeft and L["Right-click: settings"] or L["Right-click: verdict list"], 0.7, 0.7, 0.7)
end
Options.FillTooltip = FillTooltip

-- A click on the minimap button or the AddOn Compartment entry: left the settings,
-- right the verdict list. The "Swap the minimap button's clicks" setting turns
-- them around. The same click again closes what it opened.
local function Click(button)
	local list = button == "RightButton"
	if ns.db and ns.db.minimapListLeft then
		list = not list
	end
	if not list then
		ns.Settings.Toggle()
	elseif ns.Verdicts.IsShown() then
		ns.Verdicts.Hide()
	else
		ns.Verdicts.Show()
	end
end

-- Creates the minimap button with the kit (through LibDBIcon when another addon loaded it, so
-- button collectors pick it up; else its own round button, dragged around the minimap).
function Options.CreateMinimap()
	if Options.minimap then
		return
	end
	-- The other Forever addons' settings windows offer this one at the foot of their menu.
	Kit.RegisterSuite({ key = "BagsNasty", title = "BagsNasty", icon = ICON, open = function()
		ns.Settings.Open()
	end, window = function()
		return ns.Settings.Window()
	end, setUnlocked = function(on) -- LootScooper's popup is unlocked with ours, see Movable in Settings.lua
		ns.Settings.SetUnlocked(on)
	end, refresh = function()
		ns.Settings.Refresh()
	end })
	Options.minimap = Kit.NewMinimapButton({
		name = "BagsNasty",
		icon = ICON,
		db = function()
			return ns.db
		end,
		onClick = Click,
		tooltip = FillTooltip,
	})
end

-- ----------------------------------------------------------------- AddOn Compartment (TOC globals)

-- Same as the minimap button: left-click settings, right-click the verdict list.
function BagsNasty_OnCompartmentClick(_, button)
	if Kit.IsBlocked() then
		return
	end
	Click(button)
end

-- AddOn Compartment hover (named in the TOC).
function BagsNasty_OnCompartmentEnter(_, frame)
	if Kit.IsBlocked() then
		return
	end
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
