-- LootFun: the extras of the loot key's popup. Seasonal markers, a burst in the color of a rare drop,
-- holidays, a gold "!" over corpses that can drop a quest item, a crown for rares and elites, flames for a kill
-- streak, and sounds. Each has its own switch in the settings.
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
local RARE, EPIC = 3, 4
local ROLL = 2 -- seconds the die for epic loot stays
local FRESH = 1.5 -- seconds after the popup last stood on a corpse that a loot window still counts as its
local SEASON_LOOTS = 10 -- corpses a holiday's marker shows for, then the player's own is back
local QUIET = 0.8 -- seconds between two sounds

local SEASON_MARK = { hallow = "bats", winter = "snow", newyear = "fireworks", love = "hearts",
	patrick = "shamrocks", easter = "eggs", july = "sparklers", thanks = "feathers" }

local streak = 0
local here = { at = -100 } -- the corpse the popup stood on last: { guid, plate, at }
local left = {} -- [corpse ID] = the best quality still on a corpse that was opened
local window -- the open loot window: { guid, slots = { [slot] = quality } }
local burst -- the burst's frame, built on first use
local roll -- the die that rolls for epic loot, also
local drops = {} -- [creature ID] = true or false: can it drop something a quest still needs
local dropsOf -- the snapshot those answers are for
local rang, rangFor = -100, nil

-- ---------------------------------------------------------------- seasons

-- Days from one fixed day to another, so dates can be compared across months.
local function DayNumber(year, month, day)
	local a = math.floor((14 - month) / 12)
	local y, m = year + 4800 - a, month + 12 * a - 3
	return day + math.floor((153 * m + 2) / 5) + 365 * y
		+ math.floor(y / 4) - math.floor(y / 100) + math.floor(y / 400) - 32045
end

-- Easter Sunday of a year: its month and day (the usual rule for the western calendar).
function Fun.Easter(year)
	local a, b, c = year % 19, math.floor(year / 100), year % 100
	local d = (19 * a + b - math.floor(b / 4) - math.floor((b - math.floor((b + 8) / 25) + 1) / 3) + 15) % 30
	local e = (32 + 2 * (b % 4) + 2 * math.floor(c / 4) - d - c % 4) % 7
	local f = d + e - 7 * math.floor((a + 11 * d + 22 * e) / 451) + 114
	return math.floor(f / 31), f % 31 + 1
end

local HOLIDAYS = { [214] = "love", [317] = "patrick", [704] = "july", [1031] = "hallow", [1225] = "winter",
	[1231] = "newyear" } -- month * 100 + day

-- The holiday of a day, or nil. Each is one day: the holiday itself.
function Fun.SeasonOn(month, day, year)
	year = year or 2026
	if HOLIDAYS[month * 100 + day] then
		return HOLIDAYS[month * 100 + day]
	end
	local easterMonth, easterDay = Fun.Easter(year)
	if month == easterMonth and day == easterDay then
		return "easter"
	end
	-- The fourth Thursday of November. Day numbers that divide by 7 are Mondays.
	local thanks = 1 + (3 - DayNumber(year, 11, 1)) % 7 + 21
	return month == 11 and day == thanks and "thanks" or nil
end

-- Today's holiday and a name for this year's round of it, or nil. Today is the player's own day, by the clock
-- of their computer, not the server's.
local function Season()
	local ok, today = pcall(_G.date, "*t")
	if not ok or type(today) ~= "table" or not (tonumber(today.month) and tonumber(today.day)) then
		return nil
	end
	local year = tonumber(today.year) or 2026
	local season = Fun.SeasonOn(today.month, today.day, year)
	return season, season and season .. year
end

-- The marker to show: the holiday's for the day's first corpses, unless that is turned off, the player is
-- new to the key (SettleIn in LootKey.lua), wants no marker, or picked another one since the season began.
function Fun.Style()
	return Fun.Theme() or ns.db.lootKeyMark
end

-- The holiday's marker while it is the one that shows, and the name of this year's round of it. Or snow, on
-- any day, for the few corpses a new player gets to see it (SettleIn in LootKey.lua). Else nil.
function Fun.Theme()
	local db = ns.db
	if not db.lootKeySeason or db.lootKeyMark == "none" or not (db.lootKeySettled or db.lootKeySnow) then
		return nil
	end
	local season, round = Season()
	if season and db.lootKeySeasonPick ~= round
		and (db.lootKeySeasonRound ~= round or (tonumber(db.lootKeySeasonLoots) or 0) < SEASON_LOOTS) then
		return SEASON_MARK[season], round
	end
	return db.lootKeySnow and "snow" or nil
end

-- A corpse was looted: counts it when the holiday's marker is the one that shows. True when that was the last
-- one, and the player's own marker is back.
function Fun.CountSeason()
	local db = ns.db
	local _, round = Fun.Theme()
	if not round then
		return false
	end
	if db.lootKeySeasonRound ~= round then
		db.lootKeySeasonRound, db.lootKeySeasonLoots = round, 0
	end
	db.lootKeySeasonLoots = (tonumber(db.lootKeySeasonLoots) or 0) + 1
	return db.lootKeySeasonLoots >= SEASON_LOOTS
end

-- The player picked a marker: it holds for the rest of the season too.
function Fun.Pick(mark)
	local _, round = Season()
	ns.db.lootKeyMark, ns.db.lootKeySeasonPick, ns.db.lootKeySnow = mark, round or "", nil
end

-- The player turned the seasonal markers on or off. On again: this season's comes back.
function Fun.ChooseSeason(on)
	ns.db.lootKeySeason, ns.db.lootKeySeasonPick = on and true or false, ""
	ns.db.lootKeySnow, ns.db.lootKeySeasonRound, ns.db.lootKeySeasonLoots = nil, nil, nil
	ns.db.lootKeyThemeSeen = true -- the player knows the page: no second card about it
	if on then
		ns.db.lootKeySettled = true -- asked for: no need to wait
	end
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
-- turned on): { quest, crown, heat, color, epic }.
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
		epic = guid and (left[guid] or 0) >= EPIC or false,
	}
end

-- ---------------------------------------------------------------- sounds

-- Plays the picked sound. big: the louder one.
function Fun.Ring(big)
	local sound = ns.db.lootKeySound
	if (sound == "chime" or sound == "coin" or sound == "bling") and type(_G.PlaySoundFile) == "function" then
		pcall(_G.PlaySoundFile, ns.MEDIA .. "loot-" .. sound .. (big and "-big" or "") .. ".ogg", "SFX")
	end
end

-- The popup stands on a corpse. Called every frame; each corpse rings once.
function Fun.Stand(unit, plate)
	local now = GetTime()
	local guid = IdOf(unit)
	local new = now - here.at > QUIET or guid ~= here.guid
	here.guid, here.plate, here.at = guid, plate, now
	ns.LootKill.End(guid) -- the marker takes over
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

-- With the D20 marker, a die rolls a 20 for epic loot, whatever the rarity colors are set to.
local function RollTwenty(frame, dy)
	if not roll then
		roll = Popup.NewMark(UIParent)
		roll:SetFrameStrata("MEDIUM")
		roll:SetScript("OnUpdate", function()
			local age = GetTime() - roll.rollAt
			roll:SetAlpha(math.max(0, math.min(1, (ROLL - age) * 2)))
			Popup.DrawMark(roll, GetTime())
			if age >= ROLL then
				roll:Hide()
			end
		end)
	end
	roll:ClearAllPoints()
	roll:SetPoint("BOTTOM", frame, "CENTER", 0, dy)
	Popup.StartRoll(roll, Popup.Number("lootKeyMarkSize", 50, 200) / 100)
end

-- A rare drop to look at, for the settings page.
function Fun.Sample(frame)
	if Fun.Style() == "d20" then
		RollTwenty(frame, -110)
	end
	ns.LootKill.Sample(frame)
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
			Burst(best, plate, 30 - ns.LootKey.Drop("kill") * ns.LootKey.Zoom())
		elseif _G.BagsNastyLootKey then
			Burst(best, _G.BagsNastyLootKey, 0)
		end
	end
	if best >= EPIC and Fun.Style() == "d20" and here.plate then
		RollTwenty(here.plate, -ns.LootKey.Drop() * ns.LootKey.Zoom())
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

-- ---------------------------------------------------------------- Questie

-- Questie puts a small bag or sword on the nameplate of creatures a quest needs, dead ones too, and
-- beside our marker that looks like one more loot sign. While this is on its nameplates get none. Its
-- target frame icon stays, and none of Questie's own settings change: only its question "which icon?"
-- is answered with none.
local questie, onTarget

-- True when Questie's nameplate icons are to go. Until the player chooses: only beside EllesmereUI's
-- nameplates, which mark quest creatures themselves.
function Fun.NoQuestie()
	local how = ns.db.lootKeyQuestie
	if how == "auto" then
		return ns.Compat.IsAddOnLoaded("EllesmereUINameplates")
	end
	return how == "hide"
end

local function HookQuestie()
	local loader = _G.QuestieLoader
	if questie or type(loader) ~= "table" or type(loader.ImportModule) ~= "function" then
		return
	end
	local ok, module = pcall(loader.ImportModule, loader, "QuestieNameplate")
	if not ok or type(module) ~= "table" or type(module.GetIcon) ~= "function"
		or type(module.DrawTargetFrame) ~= "function" then
		return
	end
	questie = module
	local icon, draw = module.GetIcon, module.DrawTargetFrame
	module.GetIcon = function(...)
		if not onTarget and Fun.NoQuestie() and ns.LootKey.IsOn() then
			return nil
		end
		return icon(...)
	end
	module.DrawTargetFrame = function(...)
		onTarget = true
		local fine, err = pcall(draw, ...)
		onTarget = nil
		if not fine then
			error(err, 0) -- Questie's own error, passed on
		end
	end
end

-- The setting changed: the icons that are up go. Turned off, they come back with the next nameplate.
function Fun.Questie()
	HookQuestie()
	if questie and type(questie.UpdateNameplate) == "function" then
		pcall(questie.UpdateNameplate, questie)
	end
end

-- True when Questie runs and can be asked to leave its nameplate icons out.
function Fun.HasQuestie()
	HookQuestie()
	return questie ~= nil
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
