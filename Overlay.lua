-- Overlay: a small icon on the bag slot of every item BagsNasty says to Sell or Trash, so bags
-- can be read at a glance. Keep, Use and Maybe get no icon, except a quest "?": green
-- with a glow when the item can be handed in now in this zone, light green when it can be
-- handed in now elsewhere, yellow while its quest is in the log but not done, grey when a quest
-- the player does not have wants it (not started, repeatable, seasonal). The tooltip leads with
-- the same "?" (Tooltip.LinesFor), so slot and tooltip always say the same.
-- Works with the game's own bags and the
-- bag addons people use on Forever: EllesmereUI Bags (overlay API), Baganator (corner widgets),
-- Bagnon and Combuctor (their item class), BetterBags (its item messages) and ArkInventory (its
-- item frame hook). Each hook is guarded: a missing or changed addon is simply skipped.
-- Each painted button is remembered with its item, so a new scan repaints the icons without
-- asking the bag addon to redraw.
-- When something else already puts a junk coin on the slot (the game's own coin, Scrap, the
-- EllesmereUI Bags Junk Marker, Baganator's junk plugins), our coin stays off: one coin is enough.
-- Our red X and quest marks still show, since they say something else.

local _, ns = ...

local Overlay = {}
ns.Overlay = Overlay

local MEDIA = ns.MEDIA
Overlay.TEXTURES = {
	VENDOR = MEDIA .. "sell", -- gold coin
	DISCARD = MEDIA .. "trash", -- red X
	READY = MEDIA .. "ready", -- bright green ? with its glow (tools/make-questmarks.py)
	QUEST = MEDIA .. "away", -- light green ?
	PROGRESS = MEDIA .. "turnin", -- yellow ?
	WANTED = MEDIA .. "unknown", -- grey ?
}
local SIZE = 12

-- texture -> itemID it was last painted for (weak keys: buttons can go away).
local painted = setmetatable({}, { __mode = "k" })
-- texture -> true when another addon puts its own junk coin on that slot.
local coinElsewhere = setmetatable({}, { __mode = "k" })
-- button -> our texture.
local textures = setmetatable({}, { __mode = "k" })

-- True when Sell and Trash marks are on.
function Overlay.Enabled()
	return ns.db ~= nil and ns.db.bagIcons ~= false
end

-- True when quest "?" marks are on.
function Overlay.ZoneEnabled()
	return ns.db ~= nil and ns.db.zoneIcons ~= false
end

-- Quest states that mean a quest item is still wanted beyond the log: repeatable, seasonal, or
-- a quest still ahead. Never a reward: nothing is handed in.
local WANTED = { REPEATABLE = true, SEASONAL = true, OPEN = true }

-- True when a quest still wants the item, though it cannot be handed in yet: a quest in the log
-- (linked, or an objective that names the item, for Forever's own quests QuestieDB does not
-- know), an item that starts a quest, or any other item (not GOODS) a repeatable, seasonal or
-- later quest takes. Ordinary goods (gear, bars, herbs, gems) only count for quests in the log: any
-- of them fits some writ or supply crate turn-in, and marking them all would mark everything.
-- Ordinary goods by the game's item class: consumables, containers, weapons, gems, armor,
-- projectiles, trade goods, quivers, glyphs and the like. Library books and other delivery
-- pieces are filed under Quest or Reagent, and the Shen'dralar librams under Recipe, so those
-- classes are not in here.
local GOODS = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [6] = true, [7] = true,
	[11] = true, [16] = true, [19] = true }

local function Counts(result, q)
	return q.state == "ACTIVE" or (q.state == "OPEN" and q.role == "starts")
		or (not GOODS[result.classID] and WANTED[q.state]) or false
end

-- "ACTIVE" when a quest in the log wants the item, "WANTED" when only one the player does not have
-- does (Counts), else nil. Ready or not.
local function InProgress(result)
	if result.logQuest then
		return "ACTIVE"
	end
	local state
	for _, q in ipairs(result.quests or {}) do
		-- q.tool: kept for its own use, the quest never takes it.
		if q.state == "ACTIVE" and not q.tool then
			return "ACTIVE"
		elseif not q.tool and Counts(result, q) then
			state = "WANTED"
		end
	end
	return state
end

-- True when the item can be handed in now. Goods only for a quest in the log: a writ that would
-- take a pair of gloves you happen to carry does not count.
local function Ready(result)
	local t = result.readyTurnin
	if t == nil then
		return false
	elseif not GOODS[result.classID] then
		return true
	end
	for _, q in ipairs(result.quests or {}) do
		if q.questID == t.questID then
			return q.state == "ACTIVE"
		end
	end
	return true -- a quest only the log knows
end

-- How far an item's quest is, which picks its mark (a key of STATE_TEXTURES): HERE when it can be
-- handed in now (Engine.ReadyTurnin, never a guess) to an NPC in the player's zone, AWAY when that
-- NPC is elsewhere or their zone is not known, ACTIVE while its quest is in the log but not done,
-- WANTED when the player does not have the quest. nil: no mark. Never for Sell or Trash.
function Overlay.QuestState(result)
	if not result or result.action == "VENDOR" or result.action == "DISCARD" then
		return nil
	end
	return Ready(result) and Overlay.ReadyState(result) or InProgress(result)
end

-- HERE or AWAY, for an item that can be handed in now: is its NPC in the player's zone?
function Overlay.ReadyState(result)
	return ns.Assess.TurninHere(result) and "HERE" or "AWAY"
end

-- True when the item can be handed in now to an NPC in the player's zone (for the
-- waypoint tip), whether or not the marks are turned on.
function Overlay.ReadyHere(result)
	return result ~= nil and Ready(result) and ns.Assess.TurninHere(result) == true
end

local STATE_TEXTURES = { HERE = "READY", AWAY = "QUEST", ACTIVE = "PROGRESS", WANTED = "WANTED" }

-- The texture of a quest mark by its state (HERE, AWAY, ACTIVE, WANTED), for the verdict list.
function Overlay.StateTexture(state)
	return Overlay.TEXTURES[STATE_TEXTURES[state]]
end

-- Which icon an item gets: a texture path, or nil for none. The second value is the state of a
-- quest mark (Overlay.QuestState).
function Overlay.TextureFor(itemID)
	if not itemID then
		return nil
	end
	local a = ns.snapshot and ns.snapshot.assessment
	local result = a and a.byItem[itemID]
	if not result then
		return nil
	end
	local path = Overlay.Enabled() and Overlay.TEXTURES[result.action] or nil
	local state = not path and Overlay.ZoneEnabled() and Overlay.QuestState(result)
	if state then
		return Overlay.TEXTURES[STATE_TEXTURES[state]], state
	end
	return path
end

-- True when the item's bag slot carries a quest mark, whichever it is.
function Overlay.QuestMarked(itemID)
	local _, tint = Overlay.TextureFor(itemID)
	return tint ~= nil
end

-- How solid the quest "?" marks are, in percent (a slider on the Turn-ins page).
Overlay.MIN_OPACITY = 50
function Overlay.Opacity()
	local value = tonumber(ns.db and ns.db.zoneIconsOpacity) or 100
	return math.min(math.max(value, Overlay.MIN_OPACITY), 100)
end

-- The glowing "?" fills half of its picture: drawn this much bigger, it matches the others.
local GLOW = 2
-- texture -> the button whose top right corner it sits on; none where a bag addon places it.
local homes = setmetatable({}, { __mode = "kv" })

-- Draws a mark from TextureFor (path, state) at a size. Our textures are reused between items, so
-- size and opacity are always set. anchor, x, y: the top right corner to sit on; the glow reaches
-- past it, so the "?" itself stays where the other marks are.
function Overlay.Draw(texture, path, state, size, anchor, x, y)
	texture:SetTexture(path)
	texture:SetAlpha(state and Overlay.Opacity() / 100 or 1) -- the coin and the red X stay solid
	local extra = state == "HERE" and size * (GLOW - 1) or 0
	texture:SetSize(size + extra, size + extra)
	if anchor then
		texture:ClearAllPoints()
		texture:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", x + extra / 2, y + extra / 2)
	end
end

-- Shows or hides a slot's icon for the item in it, and remembers the pair for Refresh.
-- otherCoin: another addon already shows a junk coin there, so ours stays off.
-- Returns true when an icon shows.
local function Paint(texture, itemID, otherCoin)
	painted[texture] = itemID or false
	coinElsewhere[texture] = otherCoin or nil
	local path, tint = Overlay.TextureFor(itemID)
	if path == Overlay.TEXTURES.VENDOR and otherCoin then
		path = nil
	end
	if path then
		Overlay.Draw(texture, path, tint, SIZE, homes[texture], -1, -1)
		texture:Show()
	else
		texture:Hide()
	end
	return path ~= nil
end

-- The icon texture on a bag button, created on first use (top right corner).
local function TextureOn(button, parent)
	local texture = textures[button]
	if not texture then
		texture = (parent or button):CreateTexture(nil, "OVERLAY", nil, 7)
		homes[texture] = button -- Draw places it
		texture:Hide()
		textures[button] = texture
	end
	return texture
end

-- The icon texture BagsNasty put on a button, or nil (for tests and diagnostics).
function Overlay.TextureOf(button)
	return textures[button]
end

-- Every known icon again, for the items they were painted for (after a scan or a mark).
function Overlay.Refresh()
	for texture, itemID in pairs(painted) do
		Paint(texture, itemID or nil, coinElsewhere[texture])
	end
end

-- ----------------------------------------------------------------- other junk coins

-- True when the game's own junk coin shows on a bag button (the item button template has one;
-- Bagnon and Combuctor buttons too).
local function GameCoin(button)
	local icon = type(button) == "table" and button.JunkIcon
	return type(icon) == "table" and type(icon.IsShown) == "function" and icon:IsShown() == true
end

-- True when Scrap puts its coin on this slot of the game's bags (its icons setting is on and it
-- calls the item junk). Scrap draws on the game's bags only, and not with Bagnon installed.
local function ScrapCoin(itemID, bag, slot)
	local scrap = _G.Scrap
	if not itemID or type(scrap) ~= "table" or type(scrap.IsJunk) ~= "function" or _G.Bagnon or _G.Bagnonium then
		return false
	end
	if type(scrap.sets) ~= "table" or not scrap.sets.icons then
		return false
	end
	local ok, junk = pcall(scrap.IsJunk, scrap, itemID, bag, slot)
	return ok and junk and true or false
end

-- True when EllesmereUI Bags puts its Junk Marker coin on the item (marker on, the item is junk
-- to it, and Show Coin Icon or its mark mode is on).
local function EllesmereCoin(itemID, quality)
	local cm = _G.EUI_CategoryManager
	if not itemID or type(cm) ~= "table" or type(cm.IsJunk) ~= "function" then
		return false
	end
	local ok, junk = pcall(cm.IsJunk, cm, itemID, quality or 1)
	if not ok or not junk then
		return false
	end
	local eui = _G.EllesmereUI
	local db = type(eui) == "table" and eui._bagsDB
	local profile = type(db) == "table" and db.profile
	local bags = _G.EUI_Bags
	return (type(profile) == "table" and profile.bagShowJunkCoin == true)
		or (type(bags) == "table" and bags._junkMode and true) or false
end

-- ----------------------------------------------------------------- the game's bags

-- Paints one slot of the game's own bag window.
local function PaintBlizzardButton(frame, button)
	if not button or not button.IsShown or not button:IsShown() then
		return
	end
	local bag = button.bagID or (button.GetBagID and button:GetBagID()) or (frame.GetID and frame:GetID())
	local slot = button.GetID and button:GetID()
	local itemID = ns.Compat.ItemIDAt(bag, slot)
	Paint(TextureOn(button), itemID, GameCoin(button) or ScrapCoin(itemID, bag, slot))
end

-- Paints every slot of one of the game's bag windows.
local function PaintBlizzardFrame(frame)
	if not frame then
		return
	end
	if type(frame.Items) == "table" then
		for _, button in ipairs(frame.Items) do
			PaintBlizzardButton(frame, button)
		end
		return
	end
	local name = frame.GetName and frame:GetName()
	local i = 1
	while name and _G[name .. "Item" .. i] do
		PaintBlizzardButton(frame, _G[name .. "Item" .. i])
		i = i + 1
	end
end

-- Repaints the game's bag windows whenever they update. Returns true when hooked.
local function HookBlizzard()
	if type(hooksecurefunc) ~= "function" then
		return false
	end
	local hooked = false
	local function Hook(frame)
		if frame and type(frame.Update) == "function" then
			hooksecurefunc(frame, "Update", PaintBlizzardFrame)
			hooked = true
		end
	end
	Hook(_G.ContainerFrameCombinedBags)
	local i = 1
	while _G["ContainerFrame" .. i] do
		Hook(_G["ContainerFrame" .. i])
		i = i + 1
	end
	return hooked
end

-- ----------------------------------------------------------------- EllesmereUI Bags

-- Its public overlay API: our painter runs for every slot it draws, bags and bank alike.
-- data = { bag, slot, info, itemLink }, valid during the call only.
local function HookEllesmere()
	local EUI = _G.EUI_Bags
	if type(EUI) ~= "table" or type(EUI.RegisterItemOverlayIcon) ~= "function" then
		return false
	end
	EUI.RegisterItemOverlayIcon("BagsNasty", function(button, data)
		local itemID = data and type(data.info) == "table" and ns.Number(data.info.itemID) or nil
		if not itemID and data and data.bag and data.slot and data.slot > 0 then
			itemID = ns.Compat.ItemIDAt(data.bag, data.slot)
		end
		local quality = data and type(data.info) == "table" and ns.Number(data.info.quality) or nil
		Paint(TextureOn(button, button._textOverlay), itemID, EllesmereCoin(itemID, quality))
	end)
	return true
end

-- EllesmereUI Bags files an item by the game's item class, so quest items the game does not flag
-- end up under Miscellaneous, Trade Goods and the like. Items with our "?" go to its Quest Items
-- category instead. Nothing is saved on its side: an item whose "?" goes away is filed as before.

-- Its category manager, when it has the parts used here.
local function EllesmereCategories()
	local cm = _G.EUI_CategoryManager
	if type(cm) == "table" and type(cm.ClassifyItem) == "function" and type(cm.GetCategories) == "function"
		and type(cm.GetAssignment) == "function" then
		return cm
	end
	return nil
end

-- The index of the category quest items go to: its own Quest Items, or, while that one is turned
-- off, a category the player made with the same name. nil when there is neither, or the item is on
-- that category's blacklist.
local function QuestCategory(cm, itemID)
	local eui = _G.EllesmereUI
	local db = type(eui) == "table" and eui._bagsDB
	local profile = type(db) == "table" and type(db.profile) == "table" and db.profile or {}
	local cats = cm:GetCategories()
	local function On(cat)
		return type(cm.IsCategoryOff) ~= "function" or not cm:IsCategoryOff(cat, profile.bagDisabledCategories)
	end
	local function Name(cat)
		return type(cat.name) == "string" and cat.name:match("^%s*(.-)%s*$"):lower() or ""
	end
	local names = { ["quest items"] = true }
	local found
	for i, cat in ipairs(cats) do
		if cat._defaultName == "Quest Items" then
			names[Name(cat)] = true -- the name in the player's language
			found = On(cat) and i or nil
			break
		end
	end
	if not found then
		for i, cat in ipairs(cats) do
			if cat.isUserCreated and names[Name(cat)] and On(cat) then
				found = i
				break
			end
		end
	end
	local blocked = found and type(profile.bagCategoryBlock) == "table"
		and profile.bagCategoryBlock[cats[found]._defaultName]
	if type(blocked) == "table" and blocked[itemID] then
		return nil
	end
	return found
end

-- Where an item belongs instead of the category EllesmereUI chose (index), or nil to leave it.
-- What the player set up wins: items filed by hand, their own categories with rules, other
-- addons' categories. So do categories that are really bags (reagents, quivers, keys), and Junk:
-- what is in there gets sold with the greys, and hiding that would cost the item.
local function Refile(cm, index, itemID)
	if not index or not itemID or ns.db.questCategory == false or not Overlay.QuestMarked(itemID) then
		return nil
	end
	local cat = cm:GetCategories()[index]
	if not cat or cat.isUserCreated or cat.isVirtual or cat.isJunk or cat.isReagentBag or cat.isSpecialBag
		or cat.isKeyring or cm:GetAssignment(itemID) then
		return nil
	end
	return QuestCategory(cm, itemID)
end

-- Puts Refile behind its classifier. bag is nil for another character's items, which our verdicts
-- (this character's quests) say nothing about. Returns true when hooked.
local function HookEllesmereCategories()
	local cm = EllesmereCategories()
	if not cm then
		return false
	end
	local classify = cm.ClassifyItem
	cm.ClassifyItem = function(self, itemLink, itemID, bag, ...)
		local index = classify(self, itemLink, itemID, bag, ...)
		if bag == nil then
			return index
		end
		local ok, quest = pcall(Refile, self, index, ns.Number(itemID))
		return ok and quest or index
	end
	return true
end

-- The marked items its windows were last sorted for, as one string.
local sortedFor

-- Asks its open bag and bank windows to sort again when the set of "?" items changed. Closed
-- windows sort when they open.
function Overlay.SortEllesmere()
	if not (Overlay.hooks and Overlay.hooks.ellesmereCategories) then
		return
	end
	local ids = {}
	local a = ns.snapshot and ns.snapshot.assessment
	if a and ns.db.questCategory ~= false then
		for itemID in pairs(a.byItem) do
			if Overlay.QuestMarked(itemID) then
				ids[#ids + 1] = itemID
			end
		end
	end
	table.sort(ids)
	local key = table.concat(ids, ",")
	if key == sortedFor then
		return
	end
	sortedFor = key
	local bags, bank = _G.EUI_Bags, _G.EUI_BankFrame
	if type(bags) == "table" and type(bags.RefreshInventory) == "function" then
		pcall(bags.RefreshInventory, bags)
	end
	if type(bank) == "table" and type(bank.RefreshBank) == "function" then
		pcall(bank.RefreshBank, bank)
	end
end

-- ----------------------------------------------------------------- Baganator

-- Its corner widget API: onInit makes our texture for a button, onUpdate shows it or not.
local function HookBaganator()
	local B = _G.Baganator
	local api = type(B) == "table" and B.API
	if type(api) ~= "table" or type(api.RegisterCornerWidget) ~= "function" then
		return false
	end
	local ok = pcall(api.RegisterCornerWidget, ns.L["BagsNasty: Sell or Trash"], "bagsnasty", function(texture, details)
		local itemID = details and ns.Number(details.itemID)
		if not itemID and details and type(details.itemLink) == "string" then
			itemID = tonumber(details.itemLink:match("item:(%d+)"))
		end
		-- isJunk: one of Baganator's junk plugins (Scrap, Peddler...) calls it junk, and its own
		-- junk corner coin shows it.
		return Paint(texture, itemID, details and details.isJunk == true)
	end, function(button)
		local texture = button:CreateTexture(nil, "OVERLAY")
		texture:SetSize(SIZE, SIZE)
		return texture
	end, { corner = "top_right", priority = 1 })
	Overlay.baganator = ok
	return ok
end

-- ----------------------------------------------------------------- Bagnon and Combuctor

-- Both are built on the same item class (BagBrother): every slot redraws its border in
-- UpdateBorder, with the item in self.info. Returns the names hooked.
local function HookBagBrother()
	if type(hooksecurefunc) ~= "function" then
		return false
	end
	local hooked = false
	for _, name in ipairs({ "Bagnon", "Combuctor", "Bagnonium" }) do
		local addon = _G[name]
		local Item = type(addon) == "table" and addon.Item
		if type(Item) == "table" and type(Item.UpdateBorder) == "function" then
			hooksecurefunc(Item, "UpdateBorder", function(button)
				local info = type(button) == "table" and button.info
				Paint(TextureOn(button), type(info) == "table" and ns.Number(info.itemID) or nil, GameCoin(button))
			end)
			hooked = true
		end
	end
	return hooked
end

-- ----------------------------------------------------------------- BetterBags

-- Its item messages: item/Updated for every drawn slot (free slots too), item/Clearing when a
-- button is emptied. The icon goes on the visible button (decoration).
local function HookBetterBags()
	local ace = type(LibStub) == "table" and LibStub("AceAddon-3.0", true)
	local addon = ace and ace:GetAddon("BetterBags", true)
	local events = addon and type(addon.GetModule) == "function" and addon:GetModule("Events", true)
	if type(events) ~= "table" or type(events.RegisterMessage) ~= "function" then
		return false
	end
	local function ItemOf(item)
		if type(item) ~= "table" or item.isFreeSlot or type(item.GetItemData) ~= "function" then
			return nil
		end
		local ok, data = pcall(item.GetItemData, item)
		local info = ok and type(data) == "table" and not data.isItemEmpty and data.itemInfo
		return type(info) == "table" and ns.Number(info.itemID) or nil
	end
	events:RegisterMessage("item/Updated", function(_, item, decoration)
		local button = decoration or (type(item) == "table" and item.button)
		if button then
			Paint(TextureOn(button), ItemOf(item), GameCoin(button))
		end
	end)
	events:RegisterMessage("item/Clearing", function(_, item, decoration)
		local button = decoration or (type(item) == "table" and item.button)
		if button and textures[button] then
			Paint(textures[button], nil)
		end
	end)
	return true
end

-- ----------------------------------------------------------------- ArkInventory

-- Its API hook ItemFrameUpdated(frame, loc_id, bag_id, slot_id) runs for every slot it draws.
-- Its bag numbers are its own: turned into the game's with its converter.
local function HookArkInventory()
	local ark = _G.ArkInventory
	local api = type(ark) == "table" and ark.API
	if type(api) ~= "table" or type(api.ItemFrameUpdated) ~= "function" or type(hooksecurefunc) ~= "function" then
		return false
	end
	local convert = api.InternalIdToBlizzardBagId or ark.InternalIdToBlizzardBagId
	hooksecurefunc(api, "ItemFrameUpdated", function(frame, locID, bagID, slotID)
		if type(frame) ~= "table" then
			return
		end
		local itemID
		if type(api.ItemFrameItemTableGet) == "function" then
			local ok, item = pcall(api.ItemFrameItemTableGet, frame)
			local link = ok and type(item) == "table" and item.h
			itemID = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
		end
		if not itemID and type(convert) == "function" and slotID then
			local ok, bag = pcall(convert, locID, bagID)
			if ok and bag then
				itemID = ns.Compat.ItemIDAt(bag, slotID)
			end
		end
		Paint(TextureOn(frame), itemID)
	end)
	return true
end

-- ----------------------------------------------------------------- setup

-- At login: hooks every bag addon found, and repaints after each scan and on zone changes.
function Overlay.Setup()
	Overlay.hooks = {
		blizzard = HookBlizzard(),
		ellesmere = HookEllesmere(),
		ellesmereCategories = HookEllesmereCategories(),
		baganator = HookBaganator(),
		bagbrother = HookBagBrother(),
		betterbags = HookBetterBags(),
		arkinventory = HookArkInventory(),
	}
	local function RefreshAll()
		Overlay.Refresh()
		Overlay.SortEllesmere()
		local B = _G.Baganator
		if Overlay.baganator and type(B) == "table" and type(B.API) == "table"
			and type(B.API.RequestItemButtonsRefresh) == "function" then
			pcall(B.API.RequestItemButtonsRefresh)
		end
	end
	-- A new zone can put a turn-in NPC nearby (or take it away).
	ns.On("ZONE_CHANGED_NEW_AREA", RefreshAll)
	ns.On("PLAYER_ENTERING_WORLD", RefreshAll)
	ns.Listen("SNAPSHOT_UPDATED", RefreshAll)
end
