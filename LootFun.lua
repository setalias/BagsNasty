-- LootFun: the extras of the loot key's popup. Seasonal markers, a burst in the color of a rare drop,
-- a gold "!" over corpses that can drop a quest item, a crown for rares and elites, flames for a kill
-- streak, and sounds. Each has its own switch on the Autoloot Popup page.
--
-- The game never tells an addon what lies on a corpse before it is opened. So the colors come with
-- the looting (or on a corpse that was opened and still holds something), and the "!" says that the
-- creature can drop the item, not that this one did.

local _, ns = ...
local Kit = LibStub("ForeverKit-1")
local Popup = ns.LootPopup

local Fun = {}
ns.LootFun = Fun

Fun.HEAT = { 5, 10, 20 } -- kills in a row for gold, orange and blue flames
Fun.QUALITY = { [3] = { 0.20, 0.55, 1 }, [4] = { 0.72, 0.35, 1 }, [5] = { 1, 0.50, 0.08 } }
local RARE = 3
local FRESH = 1.5 -- seconds after the popup last stood on a corpse that a loot window still counts as its
local QUIET = 0.8 -- seconds between two sounds

local SEASON_MARK = { hallow = "bats", winter = "snow", newyear = "fireworks", love = "hearts" }

local streak = 0
local here = { at = -100 } -- the corpse the popup stood on last: { guid, plate, at }
local left = {} -- [corpse ID] = the best quality still on a corpse that was opened
local window -- the open loot window: { guid, slots = { [slot] = quality } }
local burst -- the burst's frame, built on first use
local drops = {} -- [creature ID] = true or false: can it drop something a quest still needs
local dropsOf -- the snapshot those answers are for
local rang, rangFor = -100, nil

-- ---------------------------------------------------------------- seasons

-- The event of a day, or nil. The game's dates move a little from year to year; these are the usual ones.
function Fun.SeasonOn(month, day)
	local d = month * 100 + day
	if d == 1231 or d == 101 then
		return "newyear"
	elseif d >= 1215 or d <= 102 then
		return "winter"
	elseif d >= 209 and d <= 223 then
		return "love"
	elseif d >= 1018 and d <= 1101 then
		return "hallow"
	end
	return nil
end

-- Today's event and a name for this year's round of it, or nil.
local function Season()
	local ok, today = pcall(C_DateAndTime.GetCurrentCalendarTime)
	if not ok or type(today) ~= "table" or not (tonumber(today.month) and tonumber(today.monthDay)) then
		return nil
	end
	local season = Fun.SeasonOn(today.month, today.monthDay)
	return season, season and season .. (tonumber(today.year) or 0)
end

-- The marker to show: the season's, unless that is turned off, the player wants no marker, or picked
-- another one since the season began.
function Fun.Style()
	local db = ns.db
	if db.lootKeySeason and db.lootKeyMark ~= "none" then
		local season, round = Season()
		if season and db.lootKeySeasonPick ~= round then
			return SEASON_MARK[season]
		end
	end
	return db.lootKeyMark
end

-- The player picked a marker: it holds for the rest of the season too.
function Fun.Pick(mark)
	local _, round = Season()
	ns.db.lootKeyMark, ns.db.lootKeySeasonPick = mark, round or ""
end

-- The player turned the seasonal markers on or off. On again: this season's comes back.
function Fun.ChooseSeason(on)
	ns.db.lootKeySeason, ns.db.lootKeySeasonPick = on and true or false, ""
end

-- ---------------------------------------------------------------- what a corpse is

-- A unit's ID, or nil when there is none or the game hides it.
local function IdOf(unit)
	local ok, guid = pcall(_G.UnitGUID, unit)
	return ok and not Kit.IsSecret(guid) and type(guid) == "string" and guid or nil
end

-- True when a creature can drop an item that a quest in the log still needs. From QuestieDB and the
-- quest log of the last bag scan, so nothing is read in a fight.
local function DropsForQuest(npcID)
	local snapshot = ns.snapshot
	if dropsOf ~= snapshot then
		drops, dropsOf = {}, snapshot
	end
	if drops[npcID] == nil then
		drops[npcID] = false
		for _, quest in ipairs(snapshot and snapshot.questLog and snapshot.questLog.quests or {}) do
			if not quest.isComplete and ns.QuestData.Drops(quest, npcID) then
				drops[npcID] = true
			end
		end
	end
	return drops[npcID]
end

-- The creature ID in a corpse's ID ("Creature-0-1-2-3-<creature>-<spawn>").
local function CreatureOf(guid)
	return guid and tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
end

-- True for a rare, a world boss, or an elite outside dungeons and raids (inside, everything is one).
local function Crowned(unit)
	local ok, rank = pcall(_G.UnitClassification, unit)
	if not ok or Kit.IsSecret(rank) then
		return false
	elseif rank == "elite" then
		local known, inside = pcall(_G.IsInInstance)
		return known and not inside
	end
	return rank == "rare" or rank == "rareelite" or rank == "worldboss"
end

-- How hot the kill streak burns: 0 to 3.
function Fun.Heat()
	local heat = 0
	for i, kills in ipairs(Fun.HEAT) do
		heat = ns.db.lootKeyStreak and streak >= kills and i or heat
	end
	return heat
end

-- What the popup shows beside the name and key for a corpse (nil: a made-up one, everything that is
-- turned on): { quest, crown, heat, color }.
function Fun.Extras(unit)
	local db = ns.db
	if not unit then
		return { quest = db.lootKeyQuest, crown = db.lootKeyCrown, heat = db.lootKeyStreak and 1 or 0 }
	end
	local guid = IdOf(unit)
	local npcID = CreatureOf(guid)
	return {
		quest = db.lootKeyQuest and npcID ~= nil and DropsForQuest(npcID),
		crown = db.lootKeyCrown and Crowned(unit),
		heat = Fun.Heat(),
		color = db.lootKeyRarity and guid and Fun.QUALITY[left[guid]] or nil,
	}
end

-- ---------------------------------------------------------------- sounds

-- Plays the picked sound. big: the louder one.
function Fun.Ring(big)
	local sound = ns.db.lootKeySound
	if (sound == "chime" or sound == "coin") and type(_G.PlaySoundFile) == "function" then
		pcall(_G.PlaySoundFile, ns.MEDIA .. "loot-" .. sound .. (big and "-big" or "") .. ".ogg", "SFX")
	end
end

-- The popup stands on a corpse. Called every frame; each corpse rings once.
function Fun.Stand(unit, plate)
	local now = GetTime()
	local guid = IdOf(unit)
	local new = now - here.at > QUIET or guid ~= here.guid
	here.guid, here.plate, here.at = guid, plate, now
	if new and now - rang > QUIET and (not guid or guid ~= rangFor) then
		local crowned = Crowned(unit)
		if crowned and ns.db.lootKeySoundRare or ns.db.lootKeySoundCorpse then
			rang, rangFor = now, guid
			Fun.Ring(crowned and ns.db.lootKeySoundRare)
		end
	end
end

-- ---------------------------------------------------------------- the burst

-- Lights a burst in the color of a quality, over frame, dy above its middle. Quieter in a dungeon or
-- raid, where rare drops come often.
local function Burst(quality, frame, dy)
	burst = burst or Popup.NewBurst()
	burst:ClearAllPoints()
	burst:SetPoint("CENTER", frame, "CENTER", 0, dy)
	local ok, inside = pcall(_G.IsInInstance)
	Popup.StartBurst(burst, Fun.QUALITY[quality], quality, ok and inside and true or false)
end

-- A rare drop to look at, for the settings page.
function Fun.Sample(frame)
	if ns.db.lootKeyRarity then
		Burst(RARE + 1, frame, -40)
	end
	Fun.Ring(true)
end

-- ---------------------------------------------------------------- the loot window

-- The quality of an item in the loot window, or nil (money, nothing, or hidden by the game).
local function QualityOf(slot)
	local ok, _, _, _, currency, quality = pcall(_G.GetLootSlotInfo, slot)
	if not ok or Kit.IsSecret(quality) or type(quality) ~= "number" or not Kit.IsSecret(currency) and currency then
		return nil
	end
	return math.min(quality, 5)
end

-- The loot window opened on the corpse beside the player: its best item lights up.
local function Opened()
	if window or GetTime() - here.at > FRESH or type(_G.GetNumLootItems) ~= "function" then
		return
	end
	local ok, n = pcall(_G.GetNumLootItems)
	if not ok or Kit.IsSecret(n) or (tonumber(n) or 0) == 0 then
		return
	end
	window = { guid = here.guid, slots = {} }
	local best = 0
	for slot = 1, n do
		local quality = QualityOf(slot)
		window.slots[slot] = quality
		best = math.max(best, quality or 0)
	end
	if best >= RARE and ns.db.lootKeyRarity then
		local plate = here.plate
		if plate then
			Burst(best, plate, 30 - Popup.Number("lootKeyDrop", 0, 250))
		elseif _G.BagsNastyLootKey then
			Burst(best, _G.BagsNastyLootKey, 0)
		end
	end
	if best >= RARE and ns.db.lootKeySoundRare then
		rang = GetTime()
		Fun.Ring(true)
	end
end

-- The loot window closed: what was not taken colors the marker while the corpse lies there.
local function Closed()
	if window and window.guid then
		local best
		for _, quality in pairs(window.slots) do
			best = math.max(best or 0, quality)
		end
		left[window.guid] = best
	end
	window = nil
end

-- ---------------------------------------------------------------- kills

-- A kill by the player, the pet or the group. Where the game hides who did it, it counts.
local function Killed(_, killer)
	if not Kit.IsSecret(killer) and killer ~= IdOf("player") and killer ~= IdOf("pet") then
		return
	end
	streak = streak + 1
end

-- At login.
function Fun.Setup()
	ns.On("LOOT_READY", Opened)
	ns.On("LOOT_OPENED", Opened)
	ns.On("LOOT_SLOT_CLEARED", function(_, slot)
		if window and not Kit.IsSecret(slot) and slot then
			window.slots[slot] = nil
		end
	end)
	ns.On("LOOT_CLOSED", Closed)
	ns.On("PARTY_KILL", Killed)
	ns.On("PLAYER_DEAD", function()
		streak = 0
	end)
end
