-- FullSend's settings window (the kit's), its minimap button and its place in the other Forever
-- addons' switcher. One heading, "FullSend", with a power button that turns the mail list off.

local _, top = ...
local ns = top.FullSend or top -- its own table when built into BagsNasty (Core.lua)
local L = ns.L
local Kit = LibStub("ForeverKit-1")

local Settings = {}
ns.Settings = Settings

-- The part of media/banner.tga (1024x256) the art uses; cut by ForeverKit's tools/make-banner.py.
local BANNER_W, BANNER_H = 697, 256

-- ----------------------------------------------------------------- pages

-- Redraws the mail list when it is open.
local function Redraw()
	if ns.MailPanel.IsShown() then
		ns.MailPanel.Refresh()
	end
end

-- A picture for each kind of item on the Mail list page.
local ICONS = "Interface\\Icons\\"
local PICTURES = { HERB = "INV_Misc_Flower_02", ORE = "INV_Ore_Copper_01", CLOTH = "INV_Fabric_Linen_01",
	LEATHER = "INV_Misc_LeatherScrap_02", ENCHANT = "INV_Enchant_DustStrange", GEM = "INV_Misc_Gem_Ruby_01",
	ELEMENTAL = "Spell_Fire_Volcano", COOKING = "INV_Misc_Food_14", PARTS = "INV_Misc_Gear_01",
	OTHER = "INV_Crate_01", RECIPE = "INV_Scroll_03", GREEN = "INV_Chest_Leather_04", BLUE = "INV_Sword_27",
	POTION = "INV_Potion_54", FOOD = "INV_Drink_05", CONSUMABLE = "INV_Misc_Bandage_12", AUCTION = "INV_Misc_Coin_01",
	GEAR = "INV_Helmet_03", MISC = "INV_Misc_Bag_07", JUNK = "INV_Misc_Bone_01", KEPT = "INV_Misc_Key_03" }

-- The Mail list page: when it opens, how it works, and which kinds it offers.
local function BuildMail(page)
	page:Buttons({
		{ L["Open mail list"], 140, function()
			ns.MailPanel.Show()
		end },
	})
	page:Section(L["Mail list"])
	page:Toggle("mailOpen", L["Open the mail list at the Send Mail tab"],
		L["Only when there's something to mail. Pick who gets it, select what goes."])
	if ns.ownButton then -- not built into BagsNasty, nor beside one that has the only button
		page:Check(L["Show the minimap button"], nil, function()
			return not ns.db.minimapHide
		end, function(v)
			ns.db.minimapHide = not v
			Settings.UpdateMinimap()
		end)
	end
	-- Only with EllesmereUI or NaowhForever installed: their mail helpers open where the list does.
	local others = ns.Others.Present()
	if #others > 0 then
		page:Toggle("takeOver", (L["Turn off %s"]):format(table.concat(others, ", ")),
			L["It opens where the mail list does. Turn this off to bring it back."], function()
				ns.Others.Apply()
				Redraw()
			end)
	end
	page:Section(L["Categories"])
	local tiles = {}
	for i, def in ipairs(ns.Mail.CATEGORIES) do
		local key = def.key
		tiles[i] = { def.label, icon = ICONS .. PICTURES[key],
			note = key == "KEPT" and L["Quest items, and anything you may still need."] or nil,
			get = function()
				return not ns.Mail.DB().hidden[key]
			end,
			set = function(on)
				ns.Mail.DB().hidden[key] = (not on) or nil
				Redraw()
			end }
	end
	page:CheckGrid(tiles)
end

-- The Help page: every command, then how the mail list's less obvious parts work.
local function BuildHelp(page)
	page:Section(L["Commands"])
	local rows = {}
	for i, line in ipairs(ns.Help()) do
		local command, does = line:match("^(/.-) %- (.+)$")
		rows[i] = { command or line, does or "" }
	end
	page:Table(rows)
	page:Section(L["Mail list"])
	page:Text(L["Type in the search box to look through alts, favorites, friends and guild at once. Enter picks the first name."]) -- luacheck: no max line length
	page:Text(L["The Gold line sends money along. Click it and type the amount. For one of your alts you can also pick keep, and the rest goes."]) -- luacheck: no max line length
	page:Text(L["Right-click an item in the mail list and type a number. Pick keep to hold that many on hand, or send to mail that many."]) -- luacheck: no max line length
	page:Text(L["Right-click a section to always send it to the character picked above. Shift + right-click does the same for one item. One Send then mails everyone their share."]) -- luacheck: no max line length
end

local PAGES = {
	{ group = "FullSend", power = {
		get = function()
			return ns.db.mailEnabled ~= false
		end,
		set = function(on)
			ns.db.mailEnabled = on and true or false
			if not on then
				ns.MailPanel.Hide()
			end
			ns.Others.Apply() -- off: the other addons' mail helpers come back; on: they make way again
		end,
	} },
	{ key = "mail", icon = Kit.MEDIA .. "mail",
		label = L["Mail list"], subtitle = L["The mail list, and the kinds of things it offers."],
		build = BuildMail, reset = false },
	{ key = "help", icon = Kit.MEDIA .. "help",
		label = L["Help"], subtitle = L["Every command, and tips for the mail list."], build = BuildHelp },
}

-- ----------------------------------------------------------------- the window

local win -- the kit window, made on first use

-- The window, made on first use.
function Settings.Window()
	if not win then
		win = Kit.NewSettings({
			name = "FullSendSettings",
			db = function()
				return ns.db
			end,
			-- The banner ships with the addon of its own; the copy inside BagsNasty has none.
			header = ns.builtIn and { text = "FullSend" } or { texture = ns.MEDIA .. "banner", width = BANNER_W,
				height = BANNER_H, texWidth = 1024, texHeight = 256 },
			pages = PAGES,
			onError = ns.Fault,
			version = Kit.Version(ns.ADDON),
			suite = "FullSend",
			boxes = true,
		})
		Settings.pages = win.pages -- for tests
	end
	return win
end

-- Opens the window on page key (or the last page shown).
-- With BagsNasty running, FullSend's pages sit in its menu (one window for the bag addons).
function Settings.Open(key)
	if Kit.OpenHosted("FullSend", key) then
		return
	end
	Settings.Window():Open(key)
end

-- True while the window is open.
function Settings.IsShown()
	return win ~= nil and win:IsShown()
end

-- Opens or closes the window.
function Settings.Toggle()
	if Kit.ToggleHosted("FullSend") then
		return
	elseif Settings.IsShown() then
		win:Close()
	else
		Settings.Open()
	end
end

-- ----------------------------------------------------------------- minimap button

-- The minimap tooltip.
local function FillTooltip(tooltip)
	tooltip:AddLine("FullSend")
	tooltip:AddLine(L["Left-click: settings"], 0.7, 0.7, 0.7)
	tooltip:AddLine(L["Right-click: the mail list"], 0.7, 0.7, 0.7)
end

-- Left-click opens or closes settings, right-click the mail list.
function Settings.Click(button)
	if button == "RightButton" then
		ns.COMMANDS.mail()
	else
		Settings.Toggle()
	end
end

-- Shows or hides the minimap button per the setting.
function Settings.UpdateMinimap()
	if Settings.minimap then
		Settings.minimap:Update()
	end
end

-- At login: the switcher entry and the minimap button. Nothing for a blocked player.
function Settings.Setup()
	if Kit.IsBlocked() then
		return
	end
	-- With BagsNasty running, its window lists FullSend's pages under their own heading (host,
	-- pages), and FullSend opens that window instead of its own.
	Kit.RegisterSuite({ key = "FullSend", title = "FullSend", icon = ns.ICON, open = function()
		Settings.Open()
	end, window = function()
		return Settings.Window()
	end, host = "BagsNasty", pages = PAGES, db = function()
		return ns.db
	end })
	if not ns.ownButton then
		return -- BagsNasty's button is the one door
	end
	Settings.minimap = Kit.NewMinimapButton({
		name = "FullSend",
		icon = ns.ICON,
		db = function()
			return ns.db
		end,
		onClick = Settings.Click,
		tooltip = FillTooltip,
	})
end
