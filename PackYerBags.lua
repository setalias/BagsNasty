-- Pack Yer Bags: when your bags are full and you try to loot something, a small window offers
-- the cheapest junk in your bags, with what each is worth. The cheapest is picked for you when it
-- is worth less than the loot; when everything is worth more, the window says so and picks
-- nothing. Press Delete & Loot: that one item is deleted and the loot is picked up. Cancel leaves
-- the loot.
--
-- Nothing is ever deleted without that button press. The player picks what can be offered
-- (Pack.Categories): weapons and armor by quality (grey and white by default, never epic or
-- better), white trade goods and cooking materials, white consumables, and grey junk plus items
-- BagsNasty itself judged Trash or Sell. Never: gear Pawn calls an upgrade, equipment set pieces,
-- looks not yet collected, materials that still give skill points, bags, gems, recipes, quivers,
-- keys, pets, mounts, holiday items, locked items, items with no vendor price, anything
-- BagsNasty says to Keep, Use or Maybe, anything marked to always keep, and anything on the
-- never-offer list (right-click an item in the window).
--
-- The rules live in plain functions (Pack.Eligible, Pack.Value, Pack.Choices) that tests drive
-- without frames. The window is built the first time it is needed.

local _, ns = ...

local Pack = {}
ns.Pack = Pack

Pack.NAME = "PackYerBags"
Pack.CHOICES = 3 -- how many bag items the window offers
Pack.AUCTION_DAYS = 7 -- Auctionator prices older than this are ignored
Pack.AUCTION_CUT = 0.95 -- what an auction pays after the house's cut
Pack.WAIT = 3 -- seconds to wait for the game to confirm a delete
Pack.SCALE_MIN, Pack.SCALE_MAX = 0.5, 1.5

local Number, String = ns.Number, ns.String

-- Item classes that are never offered, whatever their quality.
local NEVER_CLASS = {
	[1] = true, -- containers (bags)
	[3] = true, -- gems
	[9] = true, -- recipes
	[11] = true, -- quivers and ammo pouches
	[13] = true, -- keys
	[17] = true, -- battle pets
}
-- Miscellaneous subclasses that are never offered: companion pets, holiday items, mounts.
local NEVER_MISC = { [2] = true, [3] = true, [5] = true }
local CLASS_TRADE_GOODS = 7
local CLASS_CONSUMABLE = 0
local CLASS_QUEST = 12
local CLASS_MISC = 15

-- BagsNasty verdicts that mean "get rid of it".
local DUMP = { DISCARD = true, VENDOR = true }
-- Verdicts that mean "hold on to it": never offered.
local HOLD = { KEEP = true, USE = true, REVIEW = true }

-- -------------------------------------------------------------------- settings

-- True when the swap window may be offered (the setting is on).
function Pack.Enabled()
	return ns.db ~= nil and ns.db.pack ~= false
end

-- db.packNever[itemID] = item name: items the player said never to offer.
function Pack.Never()
	local db = ns.db
	if not db then
		return {}
	end
	if type(db.packNever) ~= "table" then
		db.packNever = {}
	end
	return db.packNever
end

-- -------------------------------------------------------------------- rules

local IsGear = ns.Engine.Equippable -- loaded before this file

-- What the player lets Pack Yer Bags offer (Settings > PackYerBags > What can be offered):
-- { gear = { [quality] = true }, gearDungeon, tradeGoods, consumables, dump }. overrides, when
-- given, replace single fields (for tests and previews).
function Pack.Categories(overrides)
	local db = ns.db or {}
	local cats = {
		gear = {
			[0] = db.packGear0 ~= false,
			[1] = db.packGear1 ~= false,
			[2] = db.packGear2 == true,
			[3] = db.packGear3 == true,
		},
		gearDungeon = db.packGearDungeon == true,
		tradeGoods = db.packTradeGoods ~= false,
		consumables = db.packConsumables ~= false,
		dump = db.packDump ~= false,
	}
	for k, v in pairs(overrides or {}) do
		cats[k] = v
	end
	return cats
end

-- Gear that is never offered, whatever its quality: something Pawn calls an upgrade, a piece of
-- an equipment set, or a look the player has not collected yet. Returns a reason or nil.
local function KeptGear(slot, bag, slotIndex)
	if bag and slotIndex and ns.Compat.InEquipmentSet(bag, slotIndex) then
		return "equipment set"
	end
	if Pack.UpgradeFor(slot.link) then
		return "gear upgrade"
	end
	if ns.Compat.NewAppearance(slot.link) then
		return "look not collected"
	end
	return nil
end

-- May this bag item be offered for deletion? `slot` is Compat.SlotItem's answer for bag, slotIndex,
-- `facts` Compat.ItemFacts', `verdict` BagsNasty's result for the item (or nil), `cats`
-- Pack.Categories() (read from the settings when left out). Returns true, or false and a short
-- reason (for tests and debug).
function Pack.Eligible(slot, facts, verdict, cats, bag, slotIndex)
	if not slot or not facts then
		return false, "unknown item"
	end
	cats = cats or Pack.Categories()
	local itemID = slot.itemID
	if slot.isLocked then
		return false, "locked"
	end
	if Pack.Never()[itemID] then
		return false, "never offer"
	end
	if ns.Assess and ns.Assess.Marked(itemID) then
		return false, "always keep"
	end
	local action = verdict and verdict.action
	if HOLD[action] then
		return false, "BagsNasty says " .. action
	end
	if NEVER_CLASS[facts.classID] or (facts.classID == CLASS_MISC and NEVER_MISC[facts.subclassID or -1]) then
		return false, "protected kind of item"
	end
	local quality = slot.quality or facts.quality
	if quality and quality >= 4 then
		return false, "epic or better"
	end
	-- No vendor price: odd items (event tokens, quest leftovers) are only offered when BagsNasty
	-- itself judged them Trash or Sell.
	if (facts.sellPrice or 0) <= 0 and not DUMP[action] then
		return false, "no vendor price"
	end
	if IsGear(facts) then
		if not cats.gear[quality or -1] then
			return false, "gear of this quality is off"
		end
		if cats.gearDungeon and ns.Compat.InInstance() ~= true then
			return false, "gear only in dungeons"
		end
		local kept = KeptGear(slot, bag, slotIndex)
		if kept then
			return false, kept
		end
		return true
	end
	if quality == 0 then
		if facts.classID == CLASS_QUEST and not DUMP[action] then
			return false, "quest item"
		end
		if not cats.dump then
			return false, "junk is off"
		end
		return true
	end
	-- Materials (cloth, herbs, meat, fish...) by the trade goods setting, whatever BagsNasty says:
	-- a finished quest does not make a crafting material junk. On Forever many cooking
	-- ingredients (Stringy Wolf Meat, Meaty Bat Wing) are filed as white stackable Miscellaneous
	-- junk, so those count as materials too.
	local misc = facts.classID == CLASS_MISC and (facts.subclassID or 0) == 0 and (facts.maxStack or 1) > 1
	if facts.classID == CLASS_TRADE_GOODS or facts.isCraftingReagent == true or misc then
		if not cats.tradeGoods or quality ~= 1 or slot.isBound then
			return false, "trade goods"
		end
		if Pack.SkillMaterial(itemID, facts) then
			return false, "still gives skill points"
		end
		return true
	end
	-- Food, drink, potions, scrolls: everyday white ones only, by the consumables setting.
	if facts.classID == CLASS_CONSUMABLE then
		if not cats.consumables or (quality or 1) > 1 then
			return false, "consumable"
		end
		return true
	end
	if DUMP[action] then
		if not cats.dump then
			return false, "Sell and Trash items are off"
		end
		return true
	end
	return false, "not junk"
end

-- What a stack is worth in copper: the better of its vendor price and a recent auction price
-- after the house's cut (bound items cannot be listed). nil when neither is known.
function Pack.Value(itemID, count, facts, bound)
	local unit = facts and facts.sellPrice or nil
	if not bound and ns.Compat then
		local price, age = ns.Compat.AuctionPrice(itemID)
		if price and (age == nil or age <= Pack.AUCTION_DAYS) then
			local auction = math.floor(price * Pack.AUCTION_CUT)
			if not unit or auction > unit then
				unit = auction
			end
		end
	end
	if not unit then
		return nil
	end
	return unit * math.max(count or 1, 1)
end

-- Can freeing a slot in a bag of this family make room for an item of this family? Family 0
-- bags hold anything; profession bags (herbs, ore, enchanting...) only hold their own kind.
function Pack.Fits(bagFamily, itemFamily)
	if not bagFamily or bagFamily == 0 then
		return true
	end
	if not itemFamily or itemFamily == 0 then
		return false
	end
	local band = type(bit) == "table" and bit.band
	return band ~= nil and band(bagFamily, itemFamily) ~= 0
end

-- The unique ID of the item in a bag slot, so a delete can check it is still the same item.
local function ItemGUID(bag, slot)
	local C = C_Item
	if type(ItemLocation) ~= "table" or type(C) ~= "table" or type(C.GetItemGUID) ~= "function" then
		return nil
	end
	local ok, guid = pcall(function()
		return C.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag, slot))
	end)
	return ok and String(guid) or nil
end

-- True when that exact item is still in the bags, false when gone, nil when the game will not say.
local function GUIDInBags(guid)
	local C = C_Item
	if type(C) == "table" and type(C.IsItemGUIDInInventory) == "function" then
		local ok, inBags = pcall(C.IsItemGUIDInInventory, guid)
		if ok then
			return inBags == true
		end
	end
	return nil
end

-- -------------------------------------------------------------------- skill-up materials

-- Materials that still give profession skill points are never offered, even with trade goods on.
-- Opening a profession window records the reagents of every learned recipe that is not grey yet
-- (per character, per profession). Until a profession's window has been opened, every material of
-- its kind is kept instead: herbs for Alchemy, cloth for Tailoring, and so on.
local MATERIAL_KINDS = { -- skill line -> trade goods subclasses it uses
	[171] = { [9] = true, [10] = true }, -- Alchemy: herbs, elemental
	[164] = { [7] = true, [10] = true }, -- Blacksmithing: metal and stone, elemental
	[202] = { [1] = true, [7] = true, [10] = true }, -- Engineering: parts, metal and stone, elemental
	[197] = { [5] = true, [10] = true }, -- Tailoring: cloth, elemental
	[165] = { [6] = true, [10] = true }, -- Leatherworking: leather, elemental
	[333] = { [12] = true, [10] = true }, -- Enchanting
	[185] = { [8] = true }, -- Cooking: meat and fish
	[129] = { [5] = true }, -- First Aid: cloth
}

-- This character's saved list of trade goods that still give skill points.
local function SkillRecord()
	local record = ns.CharRecord(ns.Compat.CharacterKey and ns.Compat.CharacterKey() or nil)
	if not record then
		return nil
	end
	record.skillMats = type(record.skillMats) == "table" and record.skillMats or {}
	return record.skillMats
end

-- Does this material still give skill points in one of the character's professions?
function Pack.SkillMaterial(itemID, facts)
	local mats = SkillRecord() or {}
	for skillLine in pairs(ns.Compat.Skills()) do
		local scanned = mats[skillLine]
		if type(scanned) == "table" then
			if scanned[itemID] then
				return true
			end
		else
			local kinds = MATERIAL_KINDS[skillLine]
			if kinds and facts and facts.classID == CLASS_TRADE_GOODS and kinds[facts.subclassID] then
				return true
			end
		end
	end
	return false
end

-- Records the reagents of learned, not yet grey recipes in the open profession window.
function Pack.ScanProfession()
	local T = C_TradeSkillUI
	if type(T) ~= "table" or ns.InCombat() then
		return
	end
	for _, name in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting" }) do
		if type(T[name]) == "function" and T[name]() then
			return -- someone else's profession
		end
	end
	local base = type(T.GetBaseProfessionInfo) == "function" and T.GetBaseProfessionInfo()
	local skillLine = type(base) == "table" and Number(base.professionID)
	local ids = (type(T.GetAllRecipeIDs) == "function" and T.GetAllRecipeIDs())
		or (type(T.GetFilteredRecipeIDs) == "function" and T.GetFilteredRecipeIDs())
	if not skillLine or type(ids) ~= "table" or #ids == 0 then
		return
	end
	local found = {}
	for _, id in ipairs(ids) do
		local info = T.GetRecipeInfo(id)
		local difficulty = type(info) == "table" and Number(info.relativeDifficulty)
		if info and info.learned ~= false and difficulty and difficulty < 3 then -- 3 = trivial (grey)
			local schematic = T.GetRecipeSchematic(id, false)
			for _, reagentSlot in ipairs(type(schematic) == "table" and schematic.reagentSlotSchematics or {}) do
				for _, reagent in ipairs(reagentSlot.reagents or {}) do
					local itemID = Number(reagent.itemID)
					if itemID then
						found[itemID] = true
					end
				end
			end
		end
	end
	local mats = SkillRecord()
	if mats then
		mats[skillLine] = found
	end
end

-- -------------------------------------------------------------------- gear upgrades (Pawn)

-- Inventory slots an item can go in, by its equip location.
local SLOTS = {
	INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 },
	INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 },
	INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
	INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 },
	INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 },
	INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
	INVTYPE_RELIC = { 18 },
}

-- True when Pawn is loaded and ready to compare gear.
local function PawnReady()
	local ready = _G.PawnIsReady
	if type(ready) ~= "function" then
		return false
	end
	local ok, yes = pcall(ready)
	return ok and yes == true and type(_G.PawnGetAllScalesEx) == "function"
		and type(_G.PawnGetItemData) == "function" and type(_G.PawnGetSingleValueFromItem) == "function"
end
Pack.PawnReady = PawnReady

-- Pawn's scales as { { name, label } }, visible ones first, or an empty list without Pawn.
function Pack.PawnScales()
	local out = {}
	if not PawnReady() then
		return out
	end
	local ok, list = pcall(_G.PawnGetAllScalesEx)
	for _, s in ipairs(ok and type(list) == "table" and list or {}) do
		out[#out + 1] = { name = s.Name, label = s.LocalizedName or s.Name, visible = s.IsVisible }
	end
	return out
end

-- A Pawn scale's display name.
local function ScaleLabel(name)
	for _, s in ipairs(Pack.PawnScales()) do
		if s.name == name then
			return s.label
		end
	end
	return name
end
Pack.ScaleLabel = ScaleLabel

-- The scales to judge loot with: the one or two picked in Settings, else Pawn's visible scales.
function Pack.UpgradeScales()
	local picked = {}
	for _, key in ipairs({ "packPawn1", "packPawn2" }) do
		local name = ns.db and ns.db[key]
		if type(name) == "string" and name ~= "" then
			picked[#picked + 1] = name
		end
	end
	if #picked > 0 then
		return picked
	end
	for _, s in ipairs(Pack.PawnScales()) do
		if s.visible then
			picked[#picked + 1] = s.name
		end
	end
	return picked
end

-- Is this item an upgrade over what the character wears, on one of the chosen Pawn scales?
-- Returns { scale = label, percent = 0.08 } for the best scale, or nil.
function Pack.UpgradeFor(link)
	if not link or not PawnReady() or not (ns.db and ns.db.packUpgrades ~= false) then
		return nil
	end
	local ok, item = pcall(_G.PawnGetItemData, link)
	if not ok or type(item) ~= "table" then
		return nil
	end
	local slots = SLOTS[item.InvType or ""]
	if not slots then
		return nil
	end
	if type(_G.PawnIsArmorBestTypeForPlayer) == "function" and not _G.PawnIsArmorBestTypeForPlayer(item) then
		return nil
	end
	local best
	for _, scale in ipairs(Pack.UpgradeScales()) do
		local okNew, new = pcall(_G.PawnGetSingleValueFromItem, item, scale)
		new = okNew and Number(new) or 0
		if new > 0 then
			local current
			for _, slot in ipairs(slots) do
				local worn = type(_G.PawnGetItemDataForInventorySlot) == "function"
					and select(2, pcall(_G.PawnGetItemDataForInventorySlot, slot)) or nil
				local value = 0
				if type(worn) == "table" then
					local okOld, old = pcall(_G.PawnGetSingleValueFromItem, worn, scale)
					value = okOld and Number(old) or 0
				end
				if current == nil or value < current then
					current = value -- two slots (rings, trinkets): beat the weaker one
				end
			end
			current = current or 0
			if new > current then
				local percent = current > 0 and (new - current) / current or 1
				if not best or percent > best.percent then
					best = { scale = ScaleLabel(scale), percent = percent }
				end
			end
		end
	end
	return best
end

-- BagsNasty's verdict for an item from the last scan, or nil.
local function VerdictFor(itemID)
	local a = ns.snapshot and ns.snapshot.assessment
	return a and a.byItem and a.byItem[itemID] or nil
end

-- Every bag item that may be offered to make room for `loot` ({ itemID, family }), cheapest
-- first: { bag, slot, itemID, link, name, icon, count, value, guid }.
function Pack.Candidates(loot)
	local C = ns.Compat
	local cats = Pack.Categories()
	local out = {}
	for _, bag in ipairs(C.CarriedBags()) do
		local _, family = C.FreeSlots(bag)
		if Pack.Fits(family, loot.family) then
			for slotIndex = 1, C.NumSlots(bag) do
				local slot = C.SlotItem(bag, slotIndex)
				if slot and slot.itemID ~= loot.itemID then
					local facts = C.ItemFacts(slot.itemID)
					if Pack.Eligible(slot, facts, VerdictFor(slot.itemID), cats, bag, slotIndex) then
						local value = Pack.Value(slot.itemID, slot.count, facts, slot.isBound)
						if value then
							out[#out + 1] = {
								bag = bag,
								slot = slotIndex,
								itemID = slot.itemID,
								link = slot.link,
								name = facts.name,
								icon = slot.icon,
								count = slot.count or 1,
								value = value,
							}
						end
					end
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if a.value ~= b.value then
			return a.value < b.value
		end
		if a.count ~= b.count then
			return a.count < b.count
		end
		if a.bag ~= b.bag then
			return a.bag < b.bag
		end
		return a.slot < b.slot
	end)
	return out
end

-- The cheapest candidates, at most Pack.CHOICES, whatever they are worth: the window shows
-- them even when they are all worth more than the loot (then nothing is picked for the player).
function Pack.Choices(loot)
	local out = {}
	for _, c in ipairs(Pack.Candidates(loot)) do
		out[#out + 1] = c
		if #out == Pack.CHOICES then
			break
		end
	end
	return out
end

-- The first choice is picked for the player only when it is worth less than the loot.
-- Loot needed for a quest, a gear upgrade, or "make room" (no loot) picks the cheapest anyway.
function Pack.DefaultPick(loot, choices)
	if choices[1] and (loot.priority or loot.makeRoom or choices[1].value < loot.value) then
		return 1
	end
	return nil
end

-- -------------------------------------------------------------------- loot window

local lootOpen, lastLootSlot = false, nil

-- The loot window slot as { slot, itemID, link, name, icon, count, value, family }, or nil when
-- it holds no item (money, currency, already taken) or its value cannot be worked out.
function Pack.LootItem(slot)
	if not slot or type(GetLootSlotLink) ~= "function" or type(GetLootSlotInfo) ~= "function" then
		return nil
	end
	if type(GetNumLootItems) == "function" and slot > (Number(GetNumLootItems()) or 0) then
		return nil
	end
	local link = String(GetLootSlotLink(slot))
	local itemID = link and tonumber(link:match("item:(%d+)"))
	if not itemID then
		return nil
	end
	local icon, name, count, _, _, _, isQuestItem, questID = GetLootSlotInfo(slot)
	local facts = ns.Compat.ItemFacts(itemID)
	local value = facts and Pack.Value(itemID, Number(count), facts, facts.bindType == 1)
	if not value then
		return nil
	end
	local loot = {
		slot = slot,
		itemID = itemID,
		link = link,
		name = String(name) or facts.name,
		icon = icon,
		count = Number(count) or 1,
		value = value,
		family = ns.Compat.ItemFamily(itemID),
	}
	-- A quest in the log wants it: worth taking whatever its price.
	if ns.Known(isQuestItem) == true then
		questID = Number(questID)
		local title = questID and ns.Compat.QuestTitle(questID)
		loot.priority = "Needed for " .. (title and ("|cffffd100" .. ns.EscapeText(title) .. "|r") or "a quest")
	else
		local upgrade = Pack.UpgradeFor(link)
		if upgrade then
			loot.priority = ("|cff40ff40Upgrade: +%d%% %s|r"):format(math.floor(upgrade.percent * 100 + 0.5),
				ns.EscapeText(upgrade.scale))
		end
	end
	return loot
end

-- The loot slot the player just tried to take: the one clicked last if it still holds an item,
-- otherwise the first item left in the window (autoloot takes items without a click).
function Pack.StuckSlot()
	if lastLootSlot and Pack.LootItem(lastLootSlot) then
		return lastLootSlot
	end
	local n = type(GetNumLootItems) == "function" and Number(GetNumLootItems()) or 0
	for slot = 1, n do
		if Pack.LootItem(slot) then
			return slot
		end
	end
	return nil
end

-- The loot window's slots that hold an item Pack Yer Bags can weigh, in order.
function Pack.LootSlots()
	local slots = {}
	local n = type(GetNumLootItems) == "function" and Number(GetNumLootItems()) or 0
	for slot = 1, n do
		if Pack.LootItem(slot) then
			slots[#slots + 1] = slot
		end
	end
	return slots
end

-- -------------------------------------------------------------------- money text

-- Money with the game's coin icons where the client offers them, else "1g 2s 3c".
local function Money(copper)
	local C = C_CurrencyInfo
	local fn = (type(C) == "table" and C.GetCoinTextureString) or GetCoinTextureString
	if type(fn) == "function" then
		local ok, text = pcall(fn, copper)
		if ok and type(text) == "string" and text ~= "" then
			return text
		end
	end
	return ns.Export.Money(copper)
end
Pack.Money = Money

-- "2s 48c", or "2s 48c (62c each)" for a stack.
local function Worth(item)
	local text = Money(item.value)
	if (item.count or 1) > 1 then
		text = text .. " (" .. Money(math.floor(item.value / item.count + 0.5)) .. " each)"
	end
	return text
end

-- An item's link (or escaped name), with " x5" for a stack.
local function Label(item)
	local text = item.link or ns.EscapeText(item.name or ("item " .. item.itemID))
	if (item.count or 1) > 1 then
		text = text .. " x" .. item.count
	end
	return text
end

-- -------------------------------------------------------------------- window

local frame
local state = { loot = nil, choices = {}, selected = nil, pending = nil }
Pack.state = state -- for tests

local Render, SwapLine -- forward

-- The window's size as a scale, 0.5 to 1.5 (the Settings slider or the corner grip).
function Pack.Scale()
	local v = tonumber(ns.db and ns.db.packScale) or 1
	return math.max(Pack.SCALE_MIN, math.min(Pack.SCALE_MAX, v))
end

-- Saves the window size (steps of 5%, within SCALE_MIN and SCALE_MAX) and applies it.
function Pack.SetScale(value)
	value = math.floor((tonumber(value) or 1) * 20 + 0.5) / 20 -- steps of 5%
	ns.db.packScale = math.max(Pack.SCALE_MIN, math.min(Pack.SCALE_MAX, value))
	if frame then
		frame:SetScale(Pack.Scale())
	end
end

-- Pins the window's top-left corner at a screen spot (in pixels), whatever its scale.
local function PinTopLeft(f, left, top)
	local es = f:GetEffectiveScale()
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / es, top / es)
end

-- Bottom-right grip: drag it to scale the whole window evenly (same as the Settings slider).
-- The top-left corner stays put; the new size and place are remembered.
function Pack.ScaleGrip(f)
	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(14, 14)
	grip:SetPoint("BOTTOMRIGHT", -2, 2)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	local drag
	grip:SetScript("OnMouseDown", function(self)
		local es = f:GetEffectiveScale()
		local left, top, right, bottom = f:GetLeft(), f:GetTop(), f:GetRight(), f:GetBottom()
		if not (left and top and right and bottom) then
			return
		end
		drag = { left = left * es, top = top * es, w = (right - left) * es, h = (top - bottom) * es,
			scale = Pack.Scale(), now = Pack.Scale() }
		PinTopLeft(f, drag.left, drag.top)
		self:SetScript("OnUpdate", function()
			local x, y = GetCursorPosition()
			local grow = math.max((x - drag.left) / drag.w, (drag.top - y) / drag.h)
			drag.now = math.max(Pack.SCALE_MIN, math.min(Pack.SCALE_MAX, drag.scale * grow))
			f:SetScale(drag.now)
			PinTopLeft(f, drag.left, drag.top)
		end)
	end)
	grip:SetScript("OnMouseUp", function(self)
		self:SetScript("OnUpdate", nil)
		if not drag then
			return
		end
		Pack.SetScale(drag.now) -- rounds to 5% and saves
		PinTopLeft(f, drag.left, drag.top)
		ns.SavePoint(f, "packPoint")
		drag = nil
		if ns.Options and ns.Options.refresh then
			ns.Options.refresh()
		end
	end)
	return grip
end

-- Where the player last dragged the window, or just above the middle of the screen.
local function RestorePosition()
	if not ns.RestorePoint(frame, "packPoint") then
		frame:ClearAllPoints()
		frame:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
	end
end

-- Right-click on a choice: never offer that item again; the next cheapest takes its place.
function Pack.NeverOffer(itemID, name)
	Pack.Never()[itemID] = name or ("item " .. itemID)
	ns.Log(("%s: never offering %s again."):format(Pack.NAME,
		ns.EscapeText(name or ("item " .. itemID))))
	if ns.Options and ns.Options.refresh then
		ns.Options.refresh()
	end
	if frame and frame:IsShown() then
		Pack.Refresh()
	end
end

-- Right-click menu on a choice: never offer this item again.
local function ChoiceMenu(row)
	local c = row.choice
	if not c then
		return
	end
	local M = _G.MenuUtil
	if type(M) ~= "table" or type(M.CreateContextMenu) ~= "function" then
		Pack.NeverOffer(c.itemID, c.name) -- no menus on this client: right-click is the action
		return
	end
	M.CreateContextMenu(row, function(_, root)
		root:CreateTitle(c.name or ("item " .. c.itemID))
		root:CreateButton("Never offer this item", function()
			Pack.NeverOffer(c.itemID, c.name)
		end)
	end)
end

-- A plain, compact panel: the loot on top, the three choices under it, the note and two buttons.
-- No title bar or close button: Cancel (or Esc) closes it.
local PAD, WIDTH = 8, 330
local ROW_W, ROW_H = WIDTH - PAD * 2, 30
local ROWS_TOP = 50 -- below the loot row and its divider
local HEIGHT = 240
local SWAP_ICON = 22

-- Icon, name (left) and value (right) on one line; used for the loot and for each choice.
local function ItemLine(parent, size)
	local icon = parent:CreateTexture(nil, "ARTWORK")
	icon:SetSize(size, size)
	icon:SetPoint("LEFT", 2, 0)
	local value = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	value:SetPoint("RIGHT", -4, 0)
	value:SetJustifyH("RIGHT")
	local name = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	name:SetPoint("LEFT", icon, "RIGHT", 6, 0)
	name:SetPoint("RIGHT", value, "LEFT", -6, 0)
	name:SetJustifyH("LEFT")
	name:SetWordWrap(false)
	return icon, name, value
end

local moving, movedAt -- a row drag in progress / when the last one ended

-- Lets the window be dragged from a row too. A drag never counts as a click on the row.
local function DragsWindow(row)
	row:RegisterForDrag("LeftButton")
	row:SetScript("OnDragStart", function()
		moving = true
		frame:StartMoving()
	end)
	row:SetScript("OnDragStop", function()
		frame:StopMovingOrSizing()
		ns.SavePoint(frame, "packPoint")
		moving, movedAt = nil, GetTime()
	end)
end

-- True right after a drag, so the mouse-up that ends it is not taken as a click.
local function JustDragged()
	return moving or (movedAt ~= nil and GetTime() - movedAt < 0.2)
end

-- The i-th choice row, created on first use.
local function ChoiceRow(i)
	local row = frame.rows[i]
	if row then
		return row
	end
	row = CreateFrame("Button", nil, frame)
	row:SetSize(ROW_W, ROW_H)
	row:SetPoint("TOPLEFT", PAD, -ROWS_TOP - (i - 1) * (ROW_H + 2))
	row.selected = row:CreateTexture(nil, "BACKGROUND")
	row.selected:SetAllPoints()
	row.selected:SetColorTexture(1, 0.82, 0, 0.22)
	row.icon, row.name, row.value = ItemLine(row, 26)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	DragsWindow(row)
	row:SetScript("OnClick", function(self, button)
		if JustDragged() then
			return
		end
		if button == "RightButton" then
			ChoiceMenu(self)
		else
			state.selected = self.index
			Render()
		end
	end)
	row:SetScript("OnEnter", function(self)
		local c = self.choice
		if c then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetBagItem(c.bag, c.slot)
			GameTooltip:AddLine("Right-click: never offer this item", 0.6, 0.6, 0.6)
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	frame.rows[i] = row
	return row
end

-- One side of the swap line: an icon with its value under it. Hover shows the item.
local function SwapSide(parent, anchor, x)
	local side = CreateFrame("Button", nil, parent)
	side:SetSize(SWAP_ICON, SWAP_ICON)
	side:SetPoint(anchor, parent, "TOP", x, 0)
	side.icon = side:CreateTexture(nil, "ARTWORK")
	side.icon:SetAllPoints()
	side.value = side:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	side.value:SetPoint("TOP", side, "BOTTOM", 0, -2)
	side:SetScript("OnEnter", function(self)
		if self.ShowItem then
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			self.ShowItem()
			GameTooltip:Show()
		end
	end)
	side:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	return side
end

-- What Delete & Loot will do, as pictures: the bag item (tinted red, with a red X) on the left,
-- an arrow, the loot on the right, each with its value under it. Freeing a slot shows an empty
-- bag slot on the right instead.
function SwapLine(parent)
	local swap = CreateFrame("Frame", nil, parent)
	swap:SetSize(ROW_W, SWAP_ICON + 16)
	swap:SetPoint("BOTTOM", 0, 36)
	swap.out = SwapSide(swap, "TOPRIGHT", -20)
	swap.out.icon:SetDesaturated(true)
	swap.out.icon:SetVertexColor(1, 0.45, 0.45)
	local x = swap.out:CreateTexture(nil, "OVERLAY")
	x:SetTexture(ns.MEDIA .. "trash")
	x:SetSize(12, 12)
	x:SetPoint("BOTTOMRIGHT", 3, -3)
	swap.out.value:SetTextColor(1, 0.4, 0.4)
	swap["in"] = SwapSide(swap, "TOPLEFT", 20)
	swap["in"].value:SetTextColor(0.45, 0.9, 0.45)
	local arrow = swap:CreateTexture(nil, "ARTWORK")
	arrow:SetTexture(ns.MEDIA .. "arrow")
	arrow:SetSize(20, 20)
	arrow:SetPoint("TOP", 0, -1)
	arrow:SetVertexColor(1, 0.82, 0)
	swap.arrow = arrow
	swap:Hide()
	return swap
end

-- Fills the swap line for the picked bag item and the loot (or a free slot).
local function ShowSwap(pick, loot, room)
	local swap = frame.swap
	swap.out.icon:SetTexture(pick.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
	swap.out.value:SetText(Worth(pick))
	swap.out.ShowItem = function()
		GameTooltip:SetBagItem(pick.bag, pick.slot)
		GameTooltip:AddLine("Deleted", 1, 0.4, 0.4)
	end
	local gain = swap["in"]
	if room then
		gain.icon:SetTexture("Interface\\PaperDoll\\UI-Backpack-EmptySlot")
		gain.value:SetText("Free slot")
		gain.ShowItem = nil
	else
		gain.icon:SetTexture(loot.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
		gain.value:SetText(Worth(loot))
		gain.ShowItem = function()
			if loot.slot then
				GameTooltip:SetLootItem(loot.slot)
			else
				GameTooltip:SetBagItem(loot.bag, loot.bagSlot)
			end
		end
	end
	swap.pick, swap.loot = pick, loot -- for tests
	swap:Show()
end

-- Creates the window: the loot line, the choice rows, the swap line and the Delete & Loot and
-- Cancel buttons. Movable, remembers where it was.
local function BuildFrame()
	local NAME = "BagsNastyPackYerBags"
	frame = CreateFrame("Frame", NAME, UIParent, "BackdropTemplate")
	frame:SetSize(WIDTH, HEIGHT)
	if frame.SetBackdrop then
		frame:SetBackdrop({
			bgFile = "Interface\\Buttons\\WHITE8X8",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		frame:SetBackdropColor(0.05, 0.05, 0.05, 0.92)
		frame:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
	end
	frame:SetFrameStrata("DIALOG")
	frame:SetToplevel(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		ns.SavePoint(self, "packPoint")
	end)
	frame:SetClampedToScreen(true)
	frame:Hide()
	table.insert(UISpecialFrames, NAME)
	frame.rows = {}

	-- Top: the loot. Hover for its tooltip.
	local lootRow = CreateFrame("Button", nil, frame)
	lootRow:SetSize(ROW_W, 36)
	lootRow:SetPoint("TOPLEFT", PAD, -PAD)
	lootRow.icon, lootRow.name, lootRow.value = ItemLine(lootRow, 32)
	lootRow.name:ClearAllPoints()
	lootRow.name:SetPoint("TOPLEFT", lootRow.icon, "TOPRIGHT", 6, -2)
	lootRow.name:SetPoint("RIGHT", lootRow.value, "LEFT", -6, 0)
	local why = lootRow:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	why:SetPoint("BOTTOMLEFT", lootRow.icon, "BOTTOMRIGHT", 6, 2)
	why:SetPoint("RIGHT", -4, 0)
	why:SetJustifyH("LEFT")
	why:SetWordWrap(false)
	lootRow:SetScript("OnEnter", function(self)
		local loot = state.loot
		if loot and not loot.makeRoom then
			GameTooltip:SetOwner(self, "ANCHOR_LEFT")
			if loot.slot then
				GameTooltip:SetLootItem(loot.slot)
			else
				GameTooltip:SetBagItem(loot.bag, loot.bagSlot) -- preview
			end
			GameTooltip:Show()
		end
	end)
	lootRow:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	DragsWindow(lootRow)
	lootRow:SetScript("OnClick", function()
		if not JustDragged() then
			Pack.NextLoot()
		end
	end)
	frame.lootButton = lootRow
	frame.lootName, frame.lootValue, frame.lootWhy = lootRow.name, lootRow.value, why

	local divider = frame:CreateTexture(nil, "ARTWORK")
	divider:SetColorTexture(1, 1, 1, 0.15)
	divider:SetHeight(1)
	divider:SetPoint("TOPLEFT", PAD, -ROWS_TOP + 4)
	divider:SetPoint("TOPRIGHT", -PAD, -ROWS_TOP + 4)

	-- Shown in place of the choices when nothing can be offered.
	local empty = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	empty:SetPoint("TOPLEFT", PAD + 4, -ROWS_TOP - 6)
	empty:SetWidth(ROW_W - 8)
	empty:SetJustifyH("LEFT")
	empty:SetText("Nothing in your bags is eligible for swapping.")
	frame.empty = empty

	-- A warning when everything on offer is worth more than the loot.
	local warn = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	warn:SetPoint("BOTTOMLEFT", PAD, 78)
	warn:SetPoint("RIGHT", -PAD, 0)
	warn:SetJustifyH("CENTER")
	warn:SetTextColor(1, 0.4, 0.4)
	frame.warn = warn

	-- A hint where the swap shows when nothing is picked yet.
	local note = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	note:SetPoint("BOTTOMLEFT", PAD, 50)
	note:SetPoint("RIGHT", -PAD, 0)
	note:SetJustifyH("CENTER")
	note:SetWordWrap(false)
	frame.note = note
	frame.swap = SwapLine(frame)

	local ok = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	ok:SetSize(120, 22)
	ok:SetPoint("BOTTOM", 0, PAD + 2)
	ok:SetText("Delete & Loot")
	ok:SetScript("OnClick", function()
		Pack.Confirm()
	end)
	frame.ok = ok
	local cancel = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	cancel:SetSize(70, 22)
	cancel:SetPoint("BOTTOMRIGHT", -PAD - 10, PAD + 2)
	cancel:SetText("Cancel")
	cancel:SetScript("OnClick", function()
		Pack.Cancel()
	end)
	frame.grip = Pack.ScaleGrip(frame)
	frame:SetScript("OnHide", function()
		if not state.pending then
			state.loot = nil
		end
	end)
	frame:SetScale(Pack.Scale())
	RestorePosition()
end

Render = function()
	local loot = state.loot
	local room = loot.makeRoom
	frame.ok:SetText(room and "Delete" or "Delete & Loot")
	frame.lootButton.icon:SetTexture(loot.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
	frame.lootName:SetText(room and "No room in your bags" or Label(loot))
	frame.lootValue:SetText(room and "" or Worth(loot))
	local switch = ""
	if not room and loot.slot and not state.preview then
		local slots, at = Pack.LootSlots(), 1
		for i, s in ipairs(slots) do
			if s == loot.slot then
				at = i
			end
		end
		if #slots > 1 then
			switch = ("|cff999999Item %d of %d, click to switch|r"):format(at, #slots)
		end
	end
	frame.lootWhy:SetText(room and "A quest reward, mail or purchase did not fit. Free a slot:"
		or loot.priority or switch)
	for i, c in ipairs(state.choices) do
		local row = ChoiceRow(i)
		row.index, row.choice = i, c
		row.icon:SetTexture(c.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
		row.name:SetText(Label(c))
		-- Red when deleting it would lose money.
		local losing = not room and not loot.priority and c.value >= loot.value
		row.value:SetText(losing and ("|cffff6060" .. Worth(c) .. "|r") or Worth(c))
		if i == state.selected then
			row.selected:Show()
		else
			row.selected:Hide()
		end
		row:Show()
	end
	for i = #state.choices + 1, #frame.rows do
		frame.rows[i]:Hide()
		frame.rows[i].choice = nil
	end
	local n = #state.choices
	if n == 0 then
		frame.empty:Show()
	else
		frame.empty:Hide()
	end
	if n > 0 and not room and not loot.priority and state.choices[1].value >= loot.value then
		frame.warn:SetText("All worth more than the loot. Pick one only if you mean it.")
	else
		frame.warn:SetText("")
	end
	local pick = state.selected and state.choices[state.selected]
	frame.note:SetText(not pick and n > 0 and "Click an item to pick it." or "")
	if pick then
		ShowSwap(pick, loot, room)
	else
		frame.swap:Hide()
	end
	if state.preview then
		frame.warn:SetText("|cffaaaaaaPreview: nothing is deleted. Close it with Cancel.|r")
		frame.ok:Disable()
	elseif pick then
		frame.ok:Enable()
	else
		frame.ok:Disable()
	end
end

-- Works out the choices again (bags changed, an item was set to never offer). Closes the window
-- only when the loot is gone.
function Pack.Refresh()
	if state.preview then
		return
	end
	local loot = state.loot
	if loot and not loot.makeRoom then
		loot = Pack.LootItem(loot.slot)
	end
	if not loot or loot.link ~= state.loot.link then
		Pack.Close()
		return
	end
	local keep = state.choices[state.selected]
	state.loot = loot
	state.choices = Pack.Choices(loot)
	state.selected = Pack.DefaultPick(loot, state.choices)
	-- Keep the player's pick if it is still on offer.
	for i, c in ipairs(state.choices) do
		if keep and c.bag == keep.bag and c.slot == keep.slot and c.itemID == keep.itemID then
			state.selected = i
		end
	end
	Render()
end

-- Click on the loot row: weigh the next item in the loot window instead (wraps around), so the
-- player can pick the loot from Pack Yer Bags itself.
function Pack.NextLoot()
	local loot = state.loot
	if not loot or not loot.slot or state.pending or state.preview then
		return
	end
	local slots = Pack.LootSlots()
	if #slots < 2 then
		return
	end
	local nextSlot = slots[1]
	for i, s in ipairs(slots) do
		if s == loot.slot then
			nextSlot = slots[i % #slots + 1]
		end
	end
	Pack.Offer(nextSlot)
end

-- Opens the window for one loot slot. Returns true when it opened.
function Pack.Offer(slot)
	local loot = Pack.LootItem(slot)
	if not loot then
		return false
	end
	local choices = Pack.Choices(loot)
	if not frame then
		BuildFrame()
	end
	state.preview = false
	state.loot, state.choices, state.selected = loot, choices, Pack.DefaultPick(loot, choices)
	Render()
	frame:Show()
	return true
end

-- Bags full outside a loot window (quest reward, mail, purchase, craft): offer to delete the
-- cheapest junk to free one normal bag slot. Nothing is looted afterwards; the player tries again.
function Pack.MakeRoom()
	local room = { makeRoom = true, value = 0, family = 0, icon = "Interface\\Icons\\INV_Misc_Bag_08" }
	if not frame then
		BuildFrame()
	end
	state.preview = false
	state.loot, state.choices = room, Pack.Choices(room)
	state.selected = Pack.DefaultPick(room, state.choices)
	Render()
	frame:Show()
end

-- Shows the window as it would look, using the most valuable item in your bags as the loot.
-- Nothing can be deleted from it.
function Pack.Preview()
	local C = ns.Compat
	local best
	for _, bag in ipairs(C.CarriedBags()) do
		for slotIndex = 1, C.NumSlots(bag) do
			local slot = C.SlotItem(bag, slotIndex)
			local facts = slot and C.ItemFacts(slot.itemID)
			local value = facts and Pack.Value(slot.itemID, slot.count, facts, slot.isBound)
			if value and (not best or value > best.value) then
				best = { bag = bag, bagSlot = slotIndex, itemID = slot.itemID, link = slot.link, name = facts.name,
					icon = slot.icon, count = slot.count or 1, value = value, family = ns.Compat.ItemFamily(slot.itemID) }
			end
		end
	end
	if not best then
		ns.Print(("%s: put something in your bags to preview the window."):format(Pack.NAME))
		return
	end
	if not frame then
		BuildFrame()
	end
	state.preview = true
	state.loot, state.choices = best, Pack.Choices(best)
	state.selected = Pack.DefaultPick(best, state.choices)
	Render()
	frame:Show()
end

-- The Cancel button: closes the window, and the game's loot window with it when the window was
-- for loot, so one Cancel leaves the corpse.
function Pack.Cancel()
	local fromLoot = state.loot ~= nil and not state.loot.makeRoom and not state.preview
	Pack.Close()
	if fromLoot and lootOpen and type(CloseLoot) == "function" then
		pcall(CloseLoot)
	end
end

-- Closes the window and forgets the loot it was for.
function Pack.Close()
	state.preview = false
	state.loot = nil
	if frame then
		frame:Hide()
	end
end

-- True while the window is open.
function Pack.IsShown()
	return frame ~= nil and frame:IsShown()
end

-- -------------------------------------------------------------------- delete, then loot

-- Reports why a swap did not happen and shows the window's current state again.
-- The reason goes to the log, and to the window's note line while the window is open.
local function Fail(message)
	state.pending = nil
	ns.Log(("%s: %s"):format(Pack.NAME, message))
	if Pack.IsShown() and state.loot then
		Render()
		frame.warn:SetText("|cffff6060" .. message:gsub("^%l", string.upper) .. "|r")
	end
end

-- The Delete & Loot button. Checks once more that the bag slot still holds the same item and
-- the loot is still there, deletes that exact item (by its unique id, so a bag that shifted can
-- never cost a different item), then loots once the game confirms the delete.
function Pack.Confirm()
	local loot, pick = state.loot, state.choices[state.selected]
	if state.pending or state.preview or not loot or not pick then
		return
	end
	if not loot.makeRoom then
		local now = Pack.LootItem(loot.slot)
		if not now or now.link ~= loot.link then
			Pack.Close()
			Fail("the loot is gone, nothing was deleted.")
			return
		end
	end
	local slot = ns.Compat.SlotItem(pick.bag, pick.slot)
	local guid = ItemGUID(pick.bag, pick.slot)
	if not slot or slot.itemID ~= pick.itemID or (slot.count or 1) ~= pick.count or not guid then
		Fail("your bags changed, have another look.")
		Pack.Refresh()
		return
	end
	local C = C_Item
	-- restricted-ok: only checks that the function exists.
	if type(C) ~= "table" or type(C.DeleteItem) ~= "function" then
		Fail("this game client does not let addons delete items.")
		return
	end
	state.pending = { guid = guid, pick = pick, loot = loot, started = GetTime() }
	-- If the game blocks the delete (in combat, say), ADDON_ACTION_BLOCKED or the timeout reports it.
	-- restricted-ok: only ever runs from the Delete & Loot button, the player's own click.
	local ok, err = pcall(C.DeleteItem, guid)
	if not ok then
		Fail("the game refused the delete (" .. tostring(err) .. "). Nothing was deleted.")
		return
	end
	frame.ok:Disable()
	C_Timer.After(Pack.WAIT, function()
		if state.pending and state.pending.guid == guid then
			Fail(("the game did not delete %s. Nothing was deleted."):format(Label(pick)))
			if frame:IsShown() then
				Pack.Refresh()
			end
		end
	end)
end

-- Bags changed. If a delete is waiting and the item is gone, loot.
function Pack.OnBagsChanged()
	local p = state.pending
	if not p then
		if Pack.IsShown() then
			Pack.Refresh()
		end
		return
	end
	local inBags = GUIDInBags(p.guid)
	if inBags == nil then
		local slot = ns.Compat.SlotItem(p.pick.bag, p.pick.slot)
		inBags = slot ~= nil and slot.itemID == p.pick.itemID
	end
	if inBags then
		return
	end
	state.pending = nil
	if p.loot.makeRoom then
		ns.Log(("%s: deleted %s (%s). One slot free: try again."):format(Pack.NAME, Label(p.pick),
			ns.Export.Money(p.pick.value)))
		Pack.Close()
		return
	end
	local stillThere = Pack.LootItem(p.loot.slot)
	if stillThere and stillThere.link == p.loot.link then
		LootSlot(p.loot.slot)
		ns.Log(("%s: deleted %s (%s), looting %s (%s)."):format(Pack.NAME, Label(p.pick),
			ns.Export.Money(p.pick.value), Label(p.loot), ns.Export.Money(p.loot.value)))
	else
		ns.Log(("%s: deleted %s, but the loot window closed before %s could be looted."):format(
			Pack.NAME, Label(p.pick), Label(p.loot)))
	end
	Pack.Close()
end

-- -------------------------------------------------------------------- the game's loot window

-- The game's loot window (LootFrame, "Items"): drag it by its title or edges and it opens there
-- every time after, also with "Open loot window at mouse" on. Its setting, or turning Pack Yer
-- Bags off, turns it off; then the game places it again (Edit Mode or at the mouse).
function Pack.SetupLootWindow()
	local lf = _G.LootFrame
	if type(lf) ~= "table" or type(lf.HookScript) ~= "function" or type(hooksecurefunc) ~= "function" then
		return
	end
	-- Only while Pack Yer Bags is on: turning it off turns this off too.
	local function On()
		return Pack.Enabled() and ns.db.lootMove ~= false
	end
	lf:SetMovable(true)
	lf:RegisterForDrag("LeftButton")
	lf:HookScript("OnDragStart", function(self)
		if On() then
			self:StartMoving()
		end
	end)
	lf:HookScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		if self.SetUserPlaced then
			self:SetUserPlaced(false) -- our saved spot, not the game's layout cache
		end
		if On() then
			ns.SavePoint(self, "lootPoint")
		end
	end)
	if type(lf.Open) == "function" then
		hooksecurefunc(lf, "Open", function(self)
			if On() then
				ns.RestorePoint(self, "lootPoint")
			end
		end)
	end
end

-- -------------------------------------------------------------------- events

-- At login: remembers which loot slot was clicked, and offers the window when the game says
-- the bags are full.
function Pack.Setup()
	pcall(Pack.SetupLootWindow)
	if type(hooksecurefunc) == "function" and type(LootSlot) == "function" then
		hooksecurefunc("LootSlot", function(slot)
			lastLootSlot = slot
		end)
	end
	ns.On("LOOT_OPENED", function()
		lootOpen, lastLootSlot = true, nil
	end)
	ns.On("LOOT_CLOSED", function()
		lootOpen, lastLootSlot = false, nil
		if not state.pending then
			Pack.Close()
		end
	end)
	ns.On("UI_ERROR_MESSAGE", function(_, _, message)
		if not Pack.Enabled() or state.pending or message ~= ERR_INV_FULL then
			return
		end
		if not lootOpen then
			if ns.db.packMakeRoom ~= false and not Pack.IsShown() then
				Pack.MakeRoom()
			end
			return
		end
		local slot = Pack.StuckSlot()
		if slot and not (Pack.IsShown() and state.loot and state.loot.slot == slot) then
			Pack.Offer(slot)
		end
	end)
	ns.On("BAG_UPDATE_DELAYED", function()
		Pack.OnBagsChanged()
	end)
	for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE" }) do
		ns.On(event, function()
			pcall(Pack.ScanProfession)
		end)
	end
	ns.On("ADDON_ACTION_BLOCKED", function(_, addon, what)
		if addon == ns.ADDON and state.pending then
			Fail(("the game blocked the delete (%s). Nothing was deleted."):format(tostring(what)))
		end
	end)
	ns.On("ADDON_ACTION_FORBIDDEN", function(_, addon, what)
		if addon == ns.ADDON and state.pending then
			Fail(("the game blocked the delete (%s). Nothing was deleted."):format(tostring(what)))
		end
	end)
end

-- Key Bindings > AddOns > BagsNasty: "PackYerBags: Delete & Loot" (Bindings.xml). A key press
-- counts as the player's own action, like the button.
BINDING_HEADER_BAGSNASTY = "BagsNasty"
BINDING_NAME_BAGSNASTY_PACKCONFIRM = "PackYerBags: Delete & Loot"
-- The key binding in Bindings.xml: press Delete & Loot.
function BagsNasty_PackConfirm()
	if Pack.IsShown() then
		Pack.Confirm()
	end
end
