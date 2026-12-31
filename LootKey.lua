-- LootKey: walk up to a lootable corpse, press one key (F by default) and it is looted, in a fight
-- too. The first times a small popup says when the key is ready, then the marker does.
--
-- How it works. The game keeps track of the nearest thing you could interact with (the unit
-- "softinteract"). While that is a corpse with loot, the player's key is lent to the game's own
-- "Interact with target" binding; the rest of the time it does whatever it always did.
--
-- Out of a fight plain code lends the key (Poll). In a fight only the game's secure code may
-- change a binding, so the header frame below does it by itself, from macro conditions. Those
-- know "a corpse is close", not "it has loot", so in a fight the key is lent near any corpse.
--
-- One press loots, as far as the game allows, see below. With lootKeyTwice it takes two in a fight: the first
-- targets the corpse, or does nothing when it is the target already, and the second loots it. That is off by
-- default: the game ends a fight a moment after the last kill, and players press the key before that.
--
-- "Interact with target" goes to your target first. With a living enemy targeted it would hit
-- that enemy, and with a friend it would keep a healer from healing in a fight, so then the key stays
-- yours. With an enemy: when the game itself says it would go to the corpse (the unit "anyinteract"; the enemy is
-- too far off, for example), or the mouse is on a corpse, one press loots. Else (out of a fight with lootKeyPast)
-- a macro targets the corpse, then clicks the interact button of the game's own gamepad action
-- bar, which goes to a dead target with loot (see Button). Where that button can't be used, the first press
-- targets the corpse and the second one loots it.
--
-- LootScooper is this key as an addon of its own. It runs the same files, copied by its
-- tools/sync-from-bagsnasty.sh: Keys.lua and Loot*.lua. Change them here. What they need from the addon around
-- them: ns.db, ns.DEFAULTS, ns.On, ns.InCombat, ns.MEDIA, ns.Compat, ns.Settings, ns.Options, ns.Welcome.Card
-- and ns.QuestData. ns.LootElsewhere() is true where the other addon has the key: then this one rests.

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")
local Compat = ns.Compat
local Popup = ns.LootPopup

local LootKey = {}
ns.LootKey = LootKey

local SOFT = "softinteract"
local PICK = "BagsNastyLootPick" -- the hidden button whose click targets the corpse
local BACK_BUTTON = "BagsNastyLootBack" -- the one whose click brings the last target back
local FETCH = "BagsNastyLootFetch" -- the one whose click targets the last kill where the game can't point at it
-- The game's own "last target" is that kill, see Fallen. Should it be anything alive, it is let go again.
local FETCH_MACRO = "/targetlasttarget [noexists]\n/cleartarget [nodead]"
-- The same with a living enemy targeted, whom the game targeted after that kill. Should the last target be alive
-- too, the enemy is the target again.
local FETCH_PAST_MACRO = "/targetlasttarget\n/targetlasttarget [nodead]"
local SWAP = "BagsNastyLootSwap" -- the one whose click targets the corpse and loots it at once
local SWAP_MACRO = "/target [@softinteract,dead]"
-- What makes one press of those: with a corpse as the target now, the press and the release of the game's button.
local PRESS_MACRO = "%s\n/stopmacro [nodead]\n/click %s LeftButton 1\n/click %s LeftButton 0"
local FETCH_AFTER, FETCH_FOR = 0.5, 30 -- seconds after its death from which, and until when, the key offers that
local BACK, HOLD = 2.5, 5 -- seconds the key offers that; see After
local SPARE = 1.7 -- times as many looks as BACK needs: in a fight events make the game look more often
-- Which of the first two finds the living enemy is up to the game, so each is tried until one does.
local BACK_MACRO = "/targetlastenemy\n/targetlasttarget [noexists][dead]\n"
	.. "/targetlasttarget [dead]\n/cleartarget [dead]"
local REPAINT = 0.1 -- seconds between repaints while nothing changed; the look around is every frame
local FADE_IN, FADE_OUT = 0.05, 0.15 -- seconds
local DRIVER_PERIOD, GAME_PERIOD = 0.05, 0.2 -- seconds between the game's looks at macro conditions
local AFTER_FIGHT = 3 -- seconds the corpse nameplates stay on after a fight, for the last kill
local PREVIEW = 4 -- seconds a preview stays
local LOW_SLOTS = 4 -- free bag slots at which the popup starts to say so
local GRID = 8
local PLATE = "SoftTargetNameplateInteract" -- the game setting that puts a nameplate on the corpse
local PLATE_WAIT = 0.25 -- seconds the popup waits for that nameplate before it uses its own spot

LootKey.SAMPLE = "Gravelgut the Hungry" -- the made-up corpse
LootKey.DEFAULT_SPOT = { "CENTER", "CENTER", 0, -140 }
-- "Target last" stands over the player's character: lower down it is lost among action bars and cooldowns.
local BACK_SPOT = { "CENTER", "CENTER", 0, 130 }
local owner -- holds the key out of a fight
local header -- holds it in a fight (secure)
local taken = false -- the player has a spell, item or macro on the key; see Taken
local lent = false -- what the key does now, out of a fight: "loot", "pick" or false
local SAMPLE = 5 -- seconds "Target last" shows while its size is being set
local sampleBack = 0 -- until when it does
local step, backUntil = nil, nil -- see After, out of a fight; until when "back" is offered
local first -- the ID of the enemy that was the target before the first press; nil when hidden
local aimedAt, opened = 0, false -- when that press was; true once a corpse was opened after it
local AIM = 0.5 -- seconds that press has to bring the corpse into target
local looting = false -- the loot window is up
local hint -- the small "Target last" popup
local f -- the popup, built on first use
local unlocked, previewUntil = false, nil
local slots -- free bag slots, counted out of a fight; nil: count again
local lootOf = false -- what the popup shows: "loot", "pick" or false
local alpha = 0 -- the popup's fade
local pinned, waiting = nil, nil -- the nameplate the popup stands on; since when it waits for one
local shownUnit, paintedAt = nil, 0 -- whose name the popup holds, and since when
local seen = false -- another addon lends a key beside corpses, see Watch
local platesUntil = 0 -- until when the nameplates of the fight that just ended stay on

-- ---------------------------------------------------------------- pure logic

-- What the key should do. fact:
--   targetAlive   a living enemy is targeted
--   targetFallen  a dead player is: the key may be the one that brings them back
--   targetLoot    a corpse with loot is, up close; targetBody: at any distance
--   softLoot      the game points at a corpse with loot
--   anySoft       "Interact with target" would go to that corpse in spite of the target
--   mouseLoot     the mouse is on a corpse with loot
--   fallen        the last kill has loot, but the game can't point at it: see Fallen
--   free          the key casts nothing of the player's
--   fight         in a fight
--   past          the player wants to loot past a living target out of fights
--   armed         in a fight, the first of two presses was made
--   object        out of fights, the key would go to a quest object or chest: see ObjectKind
--   button        the game's button for doing that with one press can be used
-- twice: in a fight it takes two presses.
-- Returns "loot", "over" (loot what the mouse is on), "swap" (target the corpse and loot it), "pick" (target
-- the corpse first), "arm" (the corpse is the target already: the first press only counts), "fetch" (the last
-- kill: target it, and loot it at once with the button), "use" (the quest object or chest) or false, and the
-- unit it is about. A corpse always goes before an object.
function LootKey.Decide(fact, twice)
	if fact.fight and twice then
		if fact.targetFallen then
			return false
		elseif fact.armed and not fact.targetAlive and (fact.targetBody or fact.softLoot) then
			return "loot", fact.targetBody and "target" or SOFT
		elseif fact.softLoot then
			return "pick", SOFT
		elseif fact.targetBody then
			return "arm", "target"
		end
		return false
	end
	if fact.targetAlive then
		local past = fact.free and (fact.fight or fact.past)
		if fact.free and fact.mouseLoot then
			return "over", "mouseover"
		elseif past and fact.softLoot and fact.button then
			return "swap", SOFT
		elseif fact.free and fact.softLoot and fact.anySoft then
			return "loot", SOFT
		elseif past and fact.softLoot then
			return "pick", SOFT
		elseif past and fact.fallen and not fact.fight then
			return "fetch", "target"
		elseif fact.object then
			return "use", SOFT
		end
		return false
	elseif fact.targetFallen then
		return false
	end
	if fact.targetLoot then
		return "loot", "target"
	elseif fact.softLoot then
		return "loot", SOFT
	elseif fact.mouseLoot then
		return "over", "mouseover"
	elseif fact.targetBody then
		return "loot", "target"
	elseif fact.fallen then
		return "fetch", "target"
	elseif fact.object then
		return "use", SOFT
	end
	return false
end

-- The same choice for the secure header, which only knows the macro conditions below.
LootKey.DRIVERS = {
	fight = "[combat] on; off",
	target = "[@target,help] friend; [@target,harm,nodead] alive; [@target,dead] dead; none",
	corpse = "[@softinteract,help] off; [@softinteract,dead] on; off",
	any = "[@anyinteract,help] off; [@anyinteract,dead] on; off", -- what "Interact with target" would go to
	mouse = "[@mouseover,help] off; [@mouseover,dead] on; off",
	look = "1", -- see After
}
LootKey.SNIPPET = [[
	local key = self:GetAttribute("lootkey")
	local target = self:GetAttribute("state-target")
	local fight = self:GetAttribute("state-fight") == "on"
	local step = self:GetAttribute("lootstep")
	if step == "aim" then
		if target ~= "alive" then
			step = target == "dead" and "loot" or nil
		elseif tostring(self:GetAttribute("state-look")) == "1" then
			local looked = (self:GetAttribute("lootlooked") or 0) + 1
			self:SetAttribute("lootlooked", looked)
			if looked >= (self:GetAttribute("lootlooks") or 0) then
				step = nil
			end
		end
	elseif step == "loot" and target ~= "dead" then
		step = "back"
		self:SetAttribute("lootlooked", 0)
	end
	-- Two presses with no living enemy targeted: "arm" (the first was made), "armed" (the corpse is the target).
	if step == "arm" then
		if target == "dead" then
			step = "armed"
		elseif tostring(self:GetAttribute("state-look")) == "1" then
			local looked = (self:GetAttribute("lootlooked") or 0) + 1
			self:SetAttribute("lootlooked", looked)
			if looked >= (self:GetAttribute("lootlooks") or 0) then
				step = nil
			end
		end
	elseif step == "armed" and target ~= "dead" then
		step = nil
	end
	local corpse = self:GetAttribute("state-corpse") == "on"
	if step == "back" and (target == "dead" or target == "friend" or target == "alive" and corpse) then
		step = nil
	end
	if step == "back" and tostring(self:GetAttribute("state-look")) == "1" then
		local looked = (self:GetAttribute("lootlooked") or 0) + 1
		self:SetAttribute("lootlooked", looked)
		local most = self:GetAttribute(target == "none" and not corpse and "loothold" or "lootlooks") or 0
		if looked >= most or not fight then
			step = nil
		end
	end
	self:SetAttribute("lootstep", step)
	local act = "none"
	local mouse = self:GetAttribute("state-mouse") == "on"
	if key and fight then
		if step == "back" then
			act = "back"
		elseif target == "friend" then
			act = "none"
		elseif self:GetAttribute("loottwice") then
			if target == "dead" and (step == "loot" or step == "armed") then
				act = "loot"
			elseif corpse then
				act = "pick"
			elseif target == "dead" then
				act = "arm"
			end
		elseif target == "dead" then
			act = "loot"
		elseif target == "alive" then
			if not self:GetAttribute("lootfree") then
				act = "none"
			elseif mouse then
				act = "over"
			elseif corpse then
				act = self:GetAttribute("lootswap") and "swap" or self:GetAttribute("state-any") == "on" and "loot" or "pick"
			end
		elseif corpse then
			act = "loot"
		elseif mouse then
			act = "over"
		end
	end
	if self:GetAttribute("lootwait") then
		-- A living enemy as the target changes nothing here: the player's own F, the game's Assist Target,
		-- would swap targets while they wait for the loot. Unless it is the key of a spell: see Configure.
		local free = target ~= "friend" and (target ~= "alive" or self:GetAttribute("lootwait") == "always")
		act = key and fight and free and (corpse or target == "dead") and "wait" or "none"
	end
	if act ~= self:GetAttribute("lootact") then
		self:SetAttribute("lootact", act)
		self:ClearBindings()
		if act == "loot" then
			self:SetBinding(true, key, "INTERACTTARGET")
		elseif act == "over" then
			self:SetBinding(true, key, "INTERACTMOUSEOVER")
		elseif act == "pick" then
			self:SetBindingClick(true, key, "BagsNastyLootPick", "LeftButton")
		elseif act == "back" then
			self:SetBindingClick(true, key, "BagsNastyLootBack", "LeftButton")
		elseif act == "swap" then
			self:SetBindingClick(true, key, "BagsNastyLootSwap", "LeftButton")
		elseif act == "wait" or act == "arm" then
			self:SetBindingClick(true, key, "BagsNastyLootWait", "LeftButton")
		end
	end
	if (step == "back" or step == "aim" or step == "arm") and tostring(self:GetAttribute("state-look")) == "1" then
		self:SetAttribute("state-look", 0)
	end
]]

-- Pressing twice costs the player their target, so for BACK seconds after the loot a third press
-- brings it back. now: "aim" (the first press was made), "loot" (the corpse is the target), "back"
-- (looted: the game let go of the corpse) or nil. target: "alive", "dead" or "none". corpse: true when
-- another one is near. Returns the step now.
--
-- In a fight the game targets whatever attacks the player within half a second, before a third press.
-- That may be another enemy, so the key is held then too: it would be the player's own F otherwise, the
-- game's Assist Target, which targets whoever the enemy fights. With only a corpse to go back to, the
-- macro returns to the attacker. The popup goes when the first enemy is the target again.
--
-- Pressing the key quickly many times is no reason for it: the first press must have found a living enemy
-- targeted, a corpse must have been opened since, and that enemy must still be there (see Worth).
--
-- The snippet above does the same. It has no clock, so it counts its looks around: the state "look" is
-- always 1, and setting it to 0 makes the game set it again at its next look. It can't see the loot
-- window either, so with no target and nothing else to loot it holds the key for HOLD seconds.
function LootKey.After(now, target, corpse)
	if now == "aim" and target ~= "alive" then
		return target == "dead" and "loot" or nil
	elseif now == "loot" and target ~= "dead" then
		now = "back"
	end
	if now == "back" and (target == "dead" or target == "alive" and corpse) then
		return nil
	end
	return now
end

-- ---------------------------------------------------------------- reading the game

-- True only for a plain true: a hidden (secret) answer counts as no.
local function Yes(fn, ...)
	if type(fn) ~= "function" then
		return false
	end
	local ok, value = pcall(fn, ...)
	return ok and not Kit.IsSecret(value) and value == true
end

-- A unit's ID, or nil when there is none or the game hides it, as a dungeon may.
local function IdOf(unit)
	local ok, guid = pcall(_G.UnitGUID, unit)
	return ok and not Kit.IsSecret(guid) and type(guid) == "string" and guid or nil
end

-- True when the enemy that was the target before the first press is the target again.
local function IsFirst()
	return first ~= nil and IdOf("target") == first
end

-- True while that enemy is alive and in sight, which only its nameplate tells. With hidden IDs any living enemy
-- will do.
local function IsNear()
	for i = 1, 40 do
		local unit = "nameplate" .. i
		if Yes(_G.UnitExists, unit) and not Yes(_G.UnitIsDead, unit) and Yes(_G.UnitCanAttack, "player", unit)
			and (first == nil or IdOf(unit) == first) then
			return true
		end
	end
	return false
end

-- True while the last target is worth offering: a corpse was opened since the first press, and that enemy is
-- there. In a fight only its nameplate tells. Out of one it was alive a moment ago, and the player may have run
-- off or turned away from it to the body, which takes the nameplate away: so it counts for OFFER seconds.
local OFFER = 30
local function Worth(fight)
	return opened and (IsNear() or not fight and first ~= nil and GetTime() - aimedAt < OFFER)
end

-- Out of fights: the ID of the living enemy, when a press just took the player from it to a body, whichever way
-- the game did it. Else nil.
local lastAlive -- the ID of the living enemy that was the target a frame ago
local function Left(alive)
	local id = IdOf("target")
	local from = lastAlive
	lastAlive = alive and id or nil
	return from and lent and id and id ~= from and Yes(_G.UnitIsDead, "target") and from or nil
end

-- True when the game says a corpse holds loot for you.
local function CanLoot(unit)
	local guid = IdOf(unit)
	return guid ~= nil and Yes(_G.CanLootUnit, guid)
end

-- True for a dead creature with loot on it for you. Two ways to ask, either will do: the first may
-- only answer up close, the second needs the corpse's ID.
local function HasLoot(unit)
	return Yes(_G.UnitIsDead, unit) and not Yes(_G.UnitIsPlayer, unit)
		and (Yes(_G.UnitHasLootInteraction, unit) or CanLoot(unit))
end

-- The last living enemy that was the target: { id, name, at (when it was last seen alive), last (the ID of the
-- last target of any kind), x, y (where the player stood then) }. before: the same for the one targeted
-- right before that.
local kill, before = {}, nil
local function Remember(alive)
	local id = IdOf("target")
	if alive and id and kill.id and kill.id ~= id then
		before = kill.last == kill.id and kill or nil
		kill = {}
	end
	kill.last = id or not Yes(_G.UnitExists, "target") and kill.last or nil
	if alive and id then
		local ok, name = pcall(_G.UnitName, "target")
		kill.x, kill.y = LootKey.Where()
		kill.id, kill.at = id, GetTime()
		kill.name = ok and not Kit.IsSecret(name) and type(name) == "string" and name or ""
	end
end

-- Where the player stands, in yards; nil when the game doesn't say (in dungeons).
function LootKey.Where()
	local ok, x, y = pcall(_G.UnitPosition, "player")
	if ok and not Kit.IsSecret(x) and not Kit.IsSecret(y) and type(x) == "number" and type(y) == "number" then
		return x, y
	end
	return nil, nil
end

-- How far away a body may be, in yards: the player's setting.
local RANGE_LOW, RANGE_HIGH = 10, 30
LootKey.RANGE_LOW, LootKey.RANGE_HIGH = RANGE_LOW, RANGE_HIGH
function LootKey.Range()
	return math.max(RANGE_LOW, math.min(RANGE_HIGH, math.floor(tonumber(ns.db.lootKeyRange) or RANGE_HIGH)))
end

-- The last kill, when it lies dead with loot on it and the game does not point at it: behind the player, off
-- the screen or behind something. The game only points at what it can show, but it still answers for the ID,
-- and its "last target" brings the body back into target. Out of fights only, with nothing targeted, or with
-- the living enemy that was targeted right after it. How far off the body is the game doesn't say, so it is
-- measured from where the player stood when it was last seen alive.
local function Fallen(alive)
	local body = kill
	if alive then
		body = before
	elseif Yes(_G.UnitExists, "target") or kill.last ~= kill.id then
		return nil
	end
	local age = body and body.at and GetTime() - body.at
	if not age or age <= FETCH_AFTER or age >= FETCH_FOR or ns.InCombat() or not Yes(_G.CanLootUnit, body.id) then
		return nil
	end
	local x, y = LootKey.Where()
	if x and body.x and (x - body.x) ^ 2 + (y - body.y) ^ 2 > LootKey.Range() ^ 2 then
		return nil
	end
	return body
end

-- The interact button of the game's gamepad action bar, by its name, or nil when it can't be used. It is there
-- without a gamepad too, only hidden. Its click goes to what the game points at when that is close, else to the
-- target, and unlike "Interact with target" it comes from a click, so a macro can do it right after targeting
-- the corpse. It reads one saved value first; had an addon changed that, the game would refuse the click.
local refused = false -- the game did refuse it once: not again until the next login
function LootKey.Button()
	local bar = _G.GamepadMainActionBarFrame
	if refused or type(bar) ~= "table" or type(_G.issecurevariable) ~= "function" then
		return nil
	end
	local ok, name = pcall(function()
		local button = bar.PageUnit.actionBars.topBar.Right.ActionButton1
		return button:IsEnabled() and _G.issecurevariable(bar, "autoLootOnTap") and button:GetName() or nil
	end)
	return ok and type(name) == "string" and _G[name] ~= nil and name or nil
end

-- True when HarvestMate has a key of its own for chests.
local function OtherChests()
	local saved = _G.HarvestMateDB
	local opt = type(saved) == "table" and saved.opt
	return type(opt) == "table" and Compat.IsAddOnLoaded("HarvestMate")
		and opt.enabled and opt.nearby and opt.gatherKey and opt.chests and true or false
end

-- What the thing beside you is, by the mouse cursor the game has for it: "quest" (a quest object), "chest" or
-- nil. Herbs and ore are left alone, and so are mailboxes, chairs and doors. The game says "unable" when it is
-- out of reach, which the key can walk to, but also when it is locked: near and "unable" is nothing for the key.
-- name: the cursor's, near: true when it is in reach.
function LootKey.CursorKind(name, near)
	if type(name) ~= "string" then
		return nil
	end
	name = name:lower()
	if near and name:find("unable", 1, true) then
		return nil
	elseif name:find("questinteract", 1, true) then
		return "quest"
	elseif name:find("loot", 1, true) or name:find("pickup", 1, true) then
		return "chest"
	end
	return nil
end

-- The name of the mouse cursor for what the game points at, when that is an object and not a creature. nil
-- when the game hides it, as in dungeons.
local probe -- never shown, the game paints the cursor on it
local function ObjectCursor()
	if not Yes(_G.UnitIsGameObject, SOFT) or type(_G.SetUnitCursorTexture) ~= "function" then
		return nil
	end
	probe = probe or CreateFrame("Frame"):CreateTexture()
	local ok, name = pcall(function()
		local has = _G.SetUnitCursorTexture(probe, SOFT, nil, true)
		return not Kit.IsSecret(has) and has and probe:GetAtlas() or nil
	end)
	return ok and not Kit.IsSecret(name) and name or nil
end

-- "quest" or "chest" when the key would go to one now, else nil. Out of fights only, and with something targeted
-- only when "Interact with target" would not go to that. Not while channeling: a fishing bobber is an object too.
local function ObjectKind()
	if not ns.db.lootKeyObjects or ns.InCombat() then
		return nil
	end
	local kind = LootKey.CursorKind(ObjectCursor(), Yes(_G.UnitIsInInteractRange, SOFT))
	if not kind or kind == "chest" and OtherChests()
		or Yes(_G.UnitExists, "target") and not Yes(_G.UnitIsUnit, "anyinteract", SOFT) then
		return nil
	end
	local ok, channel = pcall(_G.UnitChannelInfo, "player")
	return ok and not Kit.IsSecret(channel) and channel == nil and kind or nil
end

-- What is around: see Decide. One table, filled again every frame.
local around = {}
local function Look()
	around.targetAlive = Yes(_G.UnitExists, "target") and not Yes(_G.UnitIsDead, "target")
		and Yes(_G.UnitCanAttack, "player", "target")
	around.targetFallen = Yes(_G.UnitIsDead, "target") and Yes(_G.UnitIsPlayer, "target")
	around.targetBody = HasLoot("target")
	around.targetLoot = around.targetBody and Yes(_G.UnitIsInInteractRange, "target")
	around.softLoot = HasLoot(SOFT)
	around.anySoft = around.softLoot and Yes(_G.UnitIsUnit, "anyinteract", SOFT)
	around.mouseLoot = HasLoot("mouseover")
	around.fight = ns.InCombat()
	Remember(around.targetAlive)
	around.fallen = not around.softLoot and Fallen(around.targetAlive) or nil
	around.past = ns.db.lootKeyPast ~= false
	around.object = ObjectKind()
	around.button = LootKey.Button()
	return around
end

-- True when another addon loots corpses with a key out of fights already (HarvestMate, or one
-- caught doing it, see Watch): then ours only works in fights, so
-- the two never hold the same key or the same game setting at once.
function LootKey.OtherLoots()
	if seen then
		return true
	end
	local saved = _G.HarvestMateDB
	local opt = type(saved) == "table" and saved.opt
	if type(opt) ~= "table" or not Compat.IsAddOnLoaded("HarvestMate") then
		return false
	end
	return opt.enabled and opt.nearby and opt.gatherKey and opt.lootCorpses and true or false
end

-- Free slots in the ordinary bags. Counted out of fights only; nil when unknown.
local function FreeSlots()
	if ns.InCombat() then
		return nil
	end
	if not slots then
		local n
		for bag = 0, 4 do
			local free, family = Compat.FreeSlots(bag)
			if free and (family or 0) == 0 then
				n = (n or 0) + free
			end
		end
		slots = n
	end
	return slots
end

-- The popup's word on bag space, or "" while there is room.
function LootKey.SlotText(free)
	if not free or free > LOW_SLOTS then
		return ""
	elseif free == 0 then
		return L["Bags full"]
	end
	return (free == 1 and L["%d free slot"] or L["%d free slots"]):format(free)
end

-- ---------------------------------------------------------------- game settings, borrowed

-- Reads a game setting (nil when it can't be read).
local function Get(name)
	local ok, value = pcall(C_CVar.GetCVar, name)
	if ok and not Kit.IsSecret(value) then
		return value
	end
	return nil
end

-- Changes a game setting. True when it took.
local function Set(name, value)
	local ok, done = pcall(C_CVar.SetCVar, name, value)
	local now = Get(name)
	return ok and done ~= false and (now == value or now ~= nil and tonumber(now) == tonumber(value))
end

local BORROWED = { "autoInteract", "autoLootDefault" }

-- Click-to-move and auto loot are on only while the key would loot. The values from before are
-- kept in the saved settings, so a crash can't leave them changed.
local function Borrow(name, on)
	local kept = ns.db.lootKeyKept
	if on then
		local now = Get(name)
		if kept[name] == nil and now and now ~= "1" and Set(name, "1") then
			kept[name] = now
		end
	elseif kept[name] ~= nil and Set(name, kept[name]) then
		kept[name] = nil
	end
end

-- Gives every borrowed setting back.
local function GiveBack()
	for _, name in ipairs(BORROWED) do
		Borrow(name, false)
	end
end

-- What the game needs to notice a corpse. It looks for things to interact with only when its Interact Key
-- option is on (3), and then only at what is straight ahead or very near: a body a little to the side is
-- missed, and so is everything more than 10 yards off. With the arc at 2 it looks at everything on the screen.
-- 30 yards is as far as most spells go. The game may stop short of it by itself.
-- The range is the player's setting. At its highest, a larger one from elsewhere is left alone.
local RANGE = "SoftTargetInteractRange"
local NEEDS = { SoftTargetInteract = "3", SoftTargetInteractArc = "2", [RANGE] = "30" }

-- Those are set with the loot key and put back when the loot key is turned off. Called after every fight
-- too, in case another addon (a fishing one, say) left its own values.
local function SoftTargeting(on)
	if ns.InCombat() then
		return
	end
	local kept = ns.db.lootKeyKept
	for name, value in pairs(NEEDS) do
		local now = Get(name)
		if name == RANGE then
			local own = tonumber(kept[name] or now) or 0
			value = LootKey.Range()
			value = tostring(value == RANGE_HIGH and own > value and own or value)
		end
		if not on then
			Borrow(name, false)
		elseif now and tonumber(now) ~= tonumber(value) and Set(name, value) and kept[name] == nil then
			kept[name] = now
		end
	end
end

-- ---------------------------------------------------------------- the popup

-- Pins a popup by its middle, on the grid, and saves the spot under that name.
local function Settle(frame, name)
	local x, y = frame:GetCenter()
	local ux, uy = UIParent:GetCenter()
	if not (x and y and ux and uy) then
		return
	end
	local scale = frame:GetScale() or 1
	x = math.floor((x - ux / scale) / GRID + 0.5) * GRID
	y = math.floor((y - uy / scale) / GRID + 0.5) * GRID
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
	Kit.SavePoint(ns.db, frame, name)
end

-- Puts the popup at its saved spot, or the default one.
local function Place()
	if not Kit.RestorePoint(ns.db, f, "lootKeyPoint") then
		local p = LootKey.DEFAULT_SPOT
		f:ClearAllPoints()
		f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	end
end

-- Builds the popup once.
local function Build()
	if f then
		return f
	end
	local gold = Kit.COLORS.gold
	f = Popup.New(UIParent, "BagsNastyLootKey")
	f:Hide()
	f:SetFrameStrata("MEDIUM")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(false) -- clicks pass through until it is unlocked
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self)
		if unlocked then
			self:StartMoving()
		end
	end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		Settle(self, "lootKeyPoint")
	end)
	f:SetScript("OnMouseUp", ns.Settings.LockOnRight)
	f.label = Popup.Text(f)
	f.label:SetPoint("BOTTOM", f, "TOP", 0, 5)
	f.label:SetTextColor(gold[1], gold[2], gold[3])
	f.label:SetText(L["Loot key"])
	f.label:Hide()
	Place()
	return f
end

-- The nameplate over the corpse, the only thing that tells an addon where in the world it lies.
-- nil when the game shows none.
local function PlateOf(unit)
	local get = C_NamePlate and C_NamePlate.GetNamePlateForUnit
	if type(get) ~= "function" then
		return nil
	end
	local ok, plate = pcall(get, unit)
	if ok and type(plate) == "table" and Yes(plate.IsVisible, plate) then
		return plate
	elseif unit ~= SOFT and Yes(_G.UnitIsUnit, unit, SOFT) then
		return PlateOf(SOFT)
	end
	return nil
end

-- How far the popup stands above the corpse's nameplate.
local function Above()
	return Popup.Number("lootKeyHeight", 10, 120)
end

-- How big things look where the corpse is, against a camera ZOOM_AT yards back: the farther the
-- camera, the smaller. The game doesn't say how far off a corpse is, so it is taken as AWAY yards.
local ZOOM_AT, AWAY = 15, 8
function LootKey.Zoom()
	local ok, back = pcall(_G.GetCameraZoom)
	if not ok or Kit.IsSecret(back) or type(back) ~= "number" then
		return 1
	end
	return math.max(0.5, math.min(2, (ZOOM_AT + AWAY) / (math.max(0, back) + AWAY)))
end

LootKey.GROUND = 160 -- pixels from the nameplate of a corpse to the ground, about: the game doesn't say
LootKey.DROP_LOW, LootKey.DROP_HIGH = -100, 250

-- How far below the nameplate a marker's foot stands, in pixels, at the usual camera distance: the player's
-- setting. mark: the one that shows when left out.
function LootKey.Drop(mark)
	mark = mark or ns.LootFun.Style()
	return mark ~= "none" and Popup.Number("lootKey_" .. mark .. "_Drop", LootKey.DROP_LOW, LootKey.DROP_HIGH) or 0
end

-- Hides the game's own icon (a loot bag) over a corpse's nameplate, and shows the last one hidden
-- again: the game uses the nameplate for something else next. Only its see-through setting changes,
-- so the game stays in charge of the icon itself.
-- The picture is hidden as well as the frame around it: nameplate addons take that frame over and show
-- it again.
local bagHidden -- the icon hidden now
local function SeeBag(icon, see)
	pcall(icon.SetAlpha, icon, see)
	local picture = icon.Icon
	if type(picture) == "table" and type(picture.SetAlpha) == "function" then
		pcall(picture.SetAlpha, picture, see)
	end
end

-- True while the game's icon is the skinning knife, which stays. When the game does not say: false.
local function IsKnife(icon)
	local picture = icon and icon.Icon
	if type(picture) ~= "table" or type(picture.GetAtlas) ~= "function" then
		return false
	end
	local ok, name = pcall(picture.GetAtlas, picture)
	return ok and not Kit.IsSecret(name) and type(name) == "string" and name:lower():find("skin", 1, true) ~= nil
end

local function HideBag(plate)
	local unitFrame = plate and plate.UnitFrame
	local icon = type(unitFrame) == "table" and unitFrame.SoftTargetFrame
	icon = type(icon) == "table" and type(icon.SetAlpha) == "function" and icon or nil
	if bagHidden and bagHidden ~= icon then
		SeeBag(bagHidden, 1)
	end
	bagHidden = icon
	if icon then
		SeeBag(icon, 0)
	end
end

-- Stands the popup on a nameplate, or (nil) puts it back at its own spot on the screen.
local function StandOn(plate)
	if plate == pinned then
		return
	end
	pinned = plate
	if plate then
		f:ClearAllPoints()
		f:SetPoint("BOTTOM", plate, "CENTER", 0, Above())
	else
		Place()
	end
end

-- Paints the popup. act: what the key does. The marker needs to know where the corpse is, so it
-- only shows on a nameplate, or with a made-up corpse. The nameplate floats where the creature's
-- head was; the body lies LootKey.Drop below it.
local function Paint(name, act, unit)
	Build()
	local space = ns.db.lootKeySlots and (unlocked and L["%d free slots"]:format(2)
		or LootKey.SlotText(FreeSlots())) or ""
	local zoom = pinned and LootKey.Zoom() or 1
	local reach
	if pinned or ns.db.lootKeyPin and previewUntil then -- never the marker while unlocked: it goes with the corpse
		reach = Above() + LootKey.Drop() * zoom
	end
	local twice = act == "pick" or act == "arm" or act == "fetch" and not LootKey.Quick()
	local word = twice and L["Press twice to loot"] or act == "use" and around.object == "quest" and L["Use"] or L["Loot"]
	Popup.Paint(f, name, word, space, reach, zoom, ns.LootFun.Extras(unit))
end

-- ---------------------------------------------------------------- the one-time card

local GOLD = "|cfff2c259"
local QUIET_AFTER = 3 -- corpses looted before the popup goes and only the marker stays
local QUIET_FIREFLIES = 90 -- the fireflies' opacity from then on
local TIP_AFTER = 6 -- corpses looted before the card comes
local SNOW_AFTER, SNOW_FOR = 10, 5 -- corpses looted after the card before the marker is snow, and how many it is
local LOOK_AFTER = 50 -- corpses looted before the second card, for who never changed anything
local TIP_X, TIP_Y = 390, 25 -- where the card stands, from the middle of the screen
local TIP_DELAY = 1.5 -- seconds after the popup went, so the looting is over
local STOOD = 2 -- seconds after the popup went in which the loot window still belongs to its corpse
local tip, lookCard, tipWaiting, countedFor
local freeCard -- see ShowFree
local stoodFor, stoodAt -- the corpse the popup stood on last (nil when the game hides it), and when

local freeing -- the player's keybind on the loot key: "due" from the first corpse of a session, "done" when settled

-- Notes the corpse the popup stands on.
local function Stood(unit)
	local ok, guid = pcall(_G.UnitGUID, unit)
	stoodFor = ok and not Kit.IsSecret(guid) and type(guid) == "string" and guid or nil
	stoodAt = GetTime()
end

-- The loot window opened: counts the popup's corpse, once, however often it is opened.
local function Count()
	local db = ns.db
	if not stoodAt or GetTime() - stoodAt > STOOD
		or stoodFor and stoodFor == countedFor then
		return
	end
	countedFor, stoodAt = stoodFor, nil
	freeing = freeing or "due"
	db.lootKeyCount = (tonumber(db.lootKeyCount) or 0) + 1
	if ns.LootFun.CountSeason() then
		ns.Settings.Refresh() -- the page shows the player's own marker again
	end
end

-- After the first few corpses the player knows the key: the popup goes and the marker stays, a little
-- brighter. Once, and never over a popup the player selected or where there is no marker.
local function Quieten()
	local db, normal = ns.db, ns.DEFAULTS
	if db.lootKeyQuiet or (tonumber(db.lootKeyCount) or 0) < QUIET_AFTER then
		return
	end
	db.lootKeyQuiet = true
	if db.lootKeyLookChosen or db.lootKeyLook ~= normal.lootKeyLook or db.lootKeyMark == "none" or not db.lootKeyPin then
		return
	end
	db.lootKeyLook = "none"
	if db.lootKey_fireflies_Opacity == normal.lootKey_fireflies_Opacity then
		db.lootKey_fireflies_Opacity = QUIET_FIREFLIES
	end
	ns.Settings.Refresh()
end

-- True when two saved values are the same; colors are compared number by number.
local function Same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for i = 1, 3 do
		if math.abs((tonumber(a[i]) or 0) - (tonumber(b[i]) or 0)) > 0.001 then
			return false
		end
	end
	return true
end

-- True when the player changed anything on the loot key's page. What Quieten did by itself, and
-- turning the key on beside another addon, are no changes.
local function Changed()
	local db = ns.db
	if db.lootKeyLookChosen then
		return true
	end
	for key, value in pairs(ns.DEFAULTS) do
		if key:find("^lootKey") and key ~= "lootKeyLook" and key ~= "lootKeyChosen" and not Same(db[key], value)
			and not (key == "lootKey_fireflies_Opacity" and db[key] == QUIET_FIREFLIES) then
			return true
		end
	end
	return false
end

-- True when the player set up the snow: its colors, opacity or height.
local function SnowChanged()
	for key, value in pairs(ns.DEFAULTS) do
		if key:find("^lootKey_snow_") and not Same(ns.db[key], value) then
			return true
		end
	end
	return false
end

-- After the card: some more corpses with the fireflies, a few with snow, to show that there is more, and the
-- fireflies are back. Then the player is settled in, and from then on each holiday brings its own marker. Who
-- changed something is settled at once: no snow, and the holiday markers are off but stay a choice.
local function SettleIn()
	local db = ns.db
	if db.lootKeySettled or not db.lootKeyTipSeen then
		return
	end
	local n = (tonumber(db.lootKeyCount) or 0) - (tonumber(db.lootKeyTipAt) or TIP_AFTER)
	if n < SNOW_AFTER then
		return
	end
	if db.lootKeySnow and SnowChanged() then
		ns.LootFun.Pick("snow") -- the player wants to keep it
	end
	if Changed() then
		db.lootKeySeason, db.lootKeySnow, db.lootKeySettled = false, nil, true
	elseif n < SNOW_AFTER + SNOW_FOR then
		db.lootKeySnow = true
	else
		db.lootKeySnow, db.lootKeySettled = nil, true
	end
	ns.Settings.Refresh()
end

-- The card: what the key does, and the way to its settings. Once per account.
function LootKey.ShowTip()
	ns.db.lootKeyTipSeen = true
	ns.db.lootKeyTipAt = ns.db.lootKeyTipAt or math.max(TIP_AFTER, tonumber(ns.db.lootKeyCount) or 0)
	local key = ns.Keys.Label(ns.db.lootKeyBind or "F")
	local lines = {
		L["New: tap %s to autoloot nearby corpses"]:format(GOLD .. key .. "|r"),
		L["Change keybind/look, or turn it off, in settings"],
	}
	tip = ns.Welcome.Card({ name = "BagsNastyLootTip", plain = true, lines = lines, fade = true, links = {
		{ L["Open settings"], function()
			tip:Hide()
			ns.Options.Open("lootkey")
		end },
	} })
	for i, text in ipairs(lines) do
		tip.lines[i]:SetText(text) -- the keybind may have changed since the card was built
	end
	-- Beside the player's character, near the middle, where the corpses are being looted.
	tip:ClearAllPoints()
	tip:SetPoint("CENTER", UIParent, "CENTER", TIP_X, TIP_Y)
end

-- The second card: there is more to select. Like the first one, once per account.
function LootKey.ShowLookCard()
	ns.db.lootKeyThemeSeen = true
	if tip then
		tip:Hide() -- never closed since: the two stand at the same spot
	end
	lookCard = ns.Welcome.Card({ name = "BagsNastyLookCard", plain = true, fade = true, lines = {
		L["Want a different look? Select from %d loot markers"]:format(#Popup.MARKS - 1), -- without None
		L["Change colors, size and height, or turn it off, in settings"],
	}, links = {
		{ L["Open settings"], function()
			lookCard:Hide()
			ns.Options.Open("marker")
		end },
	} })
	lookCard:ClearAllPoints()
	lookCard:SetPoint("CENTER", UIParent, "CENTER", TIP_X, TIP_Y)
end

-- True when the second card is wanted. Who changed something knows the page, and never gets it.
local function LookDue()
	local db = ns.db
	if db.lootKeyThemeSeen or (tonumber(db.lootKeyCount) or 0) < LOOK_AFTER then
		return false
	end
	if Changed() then
		db.lootKeyThemeSeen = true
		return false
	end
	return true
end

-- ---------------------------------------------------------------- the player's own keybind on the loot key

-- What to do about the player's own keybind on the loot key, which the key is again away from corpses. bound(key)
-- gives the keybind on a key, "" for none. Returns how, its action and the key it can go to. "move": it is the
-- game's own default, Assist Target on F, and Shift+F is free, so it just moves. "offer": the player is asked.
-- nil: nothing there, or nowhere to go; no key that has a keybind is ever used.
function LootKey.Spare(key, bound)
	if type(key) ~= "string" or key:find("%-.") or key:find("^MOUSEWHEEL") then -- the wheel goes on zooming
		return nil
	end
	local action = bound(key)
	if action == "" or action == "INTERACTTARGET" then
		return nil
	end
	for _, with in ipairs({ "SHIFT-", "CTRL-", "ALT-" }) do
		if bound(with .. key) == "" then
			return key == "F" and with == "SHIFT-" and action == "ASSISTTARGET" and "move" or "offer", action, with .. key
		end
	end
	return nil
end

-- The player's own keybind on a key, without what addons lend. nil when the game does not say.
local function Bound(key)
	local ok, action = pcall(_G.GetBindingAction, key, false)
	return ok and type(action) == "string" and not Kit.IsSecret(action) and action or nil
end

-- What the game calls a keybind: "Assist Target", the spell on it, or "something else".
local function ActionName(action)
	local ok, name = pcall(_G.GetBindingName, action)
	name = ok and Kit.String(name) or nil
	if name and name ~= action then
		return name
	end
	return action:match("^SPELL (.+)") or action:match("^MACRO (.+)") or action:match("^ITEM (.+)")
		or Kit.String(_G["BINDING_NAME_" .. action]) or L["something else"]
end

-- Moves a keybind from one key to another and saves it, if the first still has it and the other is still free.
local function MoveBinding(action, from, to)
	if ns.InCombat() or Bound(from) ~= action or Bound(to) ~= "" then
		return false
	end
	local ok, done = pcall(_G.SetBinding, to, action)
	if not ok or not done then
		return false
	end
	pcall(_G.SetBinding, from)
	pcall(function()
		_G.SaveBindings(_G.GetCurrentBindingSet())
	end)
	LootKey.Apply()
	return Bound(to) == action
end

-- Whose keybinds these are: the account's, or this character's own.
local function BindingsOf()
	local ok, set = pcall(_G.GetCurrentBindingSet)
	return ok and set == 1 and "account" or ns.Compat.CharacterKey() or "account"
end

-- The plan from Spare, once per set of keybinds. Only after a corpse was looted: right after the login the
-- player's keybinds may not have come from the server yet, and it means nothing to them then either.
local function FreePlan()
	if freeing ~= "due" or not Bound(ns.db.lootKeyBind) then
		return nil
	end
	local freed = ns.db.lootKeyFreed
	local how, action, to
	if type(freed) ~= "table" or not freed[BindingsOf()] then
		how, action, to = LootKey.Spare(ns.db.lootKeyBind, Bound)
	end
	if not how then
		freeing = "done"
	end
	return how, action, to
end

-- Moves the game's Assist Target off F and says so, or offers to move what else is there. Once.
function LootKey.ShowFree()
	local how, action, to = FreePlan()
	if not how then
		return
	end
	local from = ns.db.lootKeyBind
	freeing = "done"
	ns.db.lootKeyFreed = type(ns.db.lootKeyFreed) == "table" and ns.db.lootKeyFreed or {}
	ns.db.lootKeyFreed[BindingsOf()] = true
	local name, short, long = ActionName(action), ns.Keys.Label(from), ns.Keys.Label(to)
	local lines, links
	if how == "move" then
		if not MoveBinding(action, from, to) then
			return
		end
		lines = { L["%s moved to %s, so %s only loots"]:format(name, GOLD .. long .. "|r", GOLD .. short .. "|r") }
		links = { { L["Undo"], function()
			freeCard:Hide()
			MoveBinding(action, to, from)
		end } }
	else
		lines = {
			L["Your loot key %s is also set to: %s"]:format(GOLD .. short .. "|r", name),
			L["Move that to %s, so %s only loots?"]:format(GOLD .. long .. "|r", GOLD .. short .. "|r"),
		}
		links = { { L["Move it"], function()
			freeCard:Hide()
			MoveBinding(action, from, to)
		end }, { L["Keep it"], function()
			freeCard.Close()
		end } }
	end
	freeCard = ns.Welcome.Card({ name = "BagsNastyFreeCard", plain = true, fade = true, lines = lines, links = links })
	freeCard:ClearAllPoints()
	freeCard:SetPoint("CENTER", UIParent, "CENTER", TIP_X, TIP_Y)
end

-- True while that card is up.
local function Up(card)
	return card ~= nil and card:IsShown() == true
end

-- The card that may come now, as the function that shows it, or nil: never shown, and nothing else going on.
local function TipDue()
	local loot = _G.LootFrame
	local show = FreePlan() and LootKey.ShowFree
		or not ns.db.lootKeyTipSeen and (tonumber(ns.db.lootKeyCount) or 0) >= TIP_AFTER and LootKey.ShowTip
		or ns.db.lootKeyTipSeen and LookDue() and LootKey.ShowLookCard or nil
	return show and not lootOf and not unlocked and not previewUntil and not ns.InCombat() and not ns.Welcome.Showing()
		and not (type(loot) == "table" and Yes(loot.IsShown, loot)) and not Up(freeCard)
		and not (show == LootKey.ShowFree and (Up(tip) or Up(lookCard))) and show or nil
end

-- Shows the card a moment after the popup went, if it is still due then.
local function OfferTip()
	if tipWaiting or not TipDue() then
		return
	end
	tipWaiting = true
	C_Timer.After(TIP_DELAY, function()
		tipWaiting = nil
		local show = TipDue()
		if show then
			show()
		end
	end)
end

-- Shows the popup for a corpse, or lets it fade.
local function Show(act, unit)
	if unlocked or previewUntil then
		return
	end
	local stoodOn = pinned
	if act and ns.db.lootKeyPin then
		Build()
		local plate = PlateOf(unit)
		if plate then
			waiting = nil
		else
			-- The nameplate comes up a moment after it is asked for.
			waiting = waiting or GetTime()
			if GetTime() - waiting < PLATE_WAIT then
				return
			end
		end
		StandOn(plate)
	else
		waiting = nil
		if act and f then
			StandOn(nil)
		end
	end
	local now = GetTime()
	local same = act == lootOf and unit == shownUnit and pinned == stoodOn and now - paintedAt < REPAINT
	if act and act ~= "fetch" and act ~= "use" then -- those are no corpse to count or ring for
		Stood(unit)
		ns.LootFun.Stand(unit, pinned)
	end
	lootOf, shownUnit = act, unit
	if act and not same then
		paintedAt = now
		local ok, name = pcall(_G.UnitName, unit)
		if act == "fetch" then
			name = around.fallen and around.fallen.name or ""
		elseif not ok or (not Kit.IsSecret(name) and name == nil) then
			name = ""
		end
		Paint(name, act, unit)
		f:Show()
	end
end

-- Shows a made-up corpse.
local function ShowSample()
	Build()
	StandOn(nil)
	Paint(LootKey.SAMPLE, "loot")
	f:SetFrameStrata("FULLSCREEN_DIALOG") -- over the settings window it is being set from
	f:SetAlpha(1)
	f:Show()
end

-- The sample goes; the popup is back to real corpses.
local function DropSample()
	previewUntil, lootOf = nil, false
	if f then
		f:SetFrameStrata("MEDIUM")
		StandOn(nil)
		f:Hide()
	end
end

-- Moves the popup's fade along by dt seconds.
local function Fade(dt)
	if not f or not f:IsShown() or unlocked or previewUntil then
		return
	end
	alpha = math.max(0, math.min(1, alpha + (lootOf and dt / FADE_IN or -dt / FADE_OUT)))
	f:SetAlpha(alpha)
	if alpha == 0 and not lootOf then
		StandOn(nil)
		f:Hide()
	end
end

-- ---------------------------------------------------------------- the key

-- True when one press loots the last kill: the game's button can be used, and it would not go to something else
-- that is close by, which comes first there.
function LootKey.Quick()
	return around.button ~= nil and not Yes(_G.UnitIsInInteractRange, SOFT)
end

-- Writes the macro behind the key for what it does next.
function LootKey.Arm(act)
	local macro = SWAP_MACRO
	if act == "fetch" then
		macro = around.targetAlive and FETCH_PAST_MACRO or FETCH_MACRO
	end
	if act == "swap" or LootKey.Quick() then
		macro = PRESS_MACRO:format(macro, around.button or "", around.button or "")
	end
	local button = _G[act == "swap" and SWAP or FETCH]
	if button:GetAttribute("macrotext") ~= macro then
		button:SetAttribute("macrotext", macro)
	end
end

-- Lends the key out of a fight: "loot", "use", "over", "swap", "pick", "fetch", "back" or false (the key is the
-- player's again).
local function Lend(act)
	if act == lent or ns.InCombat() then
		if act == "fetch" and not ns.InCombat() then
			LootKey.Arm(act) -- what else is close by may have changed
		end
		return
	end
	lent = act
	ClearOverrideBindings(owner)
	if act == "swap" or act == "fetch" then
		LootKey.Arm(act)
	end
	if act == "loot" or act == "use" then
		SetOverrideBinding(owner, true, ns.db.lootKeyBind, "INTERACTTARGET")
	elseif act == "over" then
		SetOverrideBinding(owner, true, ns.db.lootKeyBind, "INTERACTMOUSEOVER")
	elseif act == "swap" then
		SetOverrideBindingClick(owner, true, ns.db.lootKeyBind, SWAP, "LeftButton")
	elseif act == "pick" then
		SetOverrideBindingClick(owner, true, ns.db.lootKeyBind, PICK, "LeftButton")
	elseif act == "fetch" then
		SetOverrideBindingClick(owner, true, ns.db.lootKeyBind, FETCH, "LeftButton")
	elseif act == "back" then
		SetOverrideBindingClick(owner, true, ns.db.lootKeyBind, BACK_BUTTON, "LeftButton")
	end
end

-- True when another of our addons has the loot key.
function LootKey.Elsewhere()
	return ns.LootElsewhere ~= nil and ns.LootElsewhere() == true
end

-- True while the loot key is switched on and has a key.
local function On()
	return ns.db.lootKey == true and not LootKey.Elsewhere() and type(ns.db.lootKeyBind) == "string"
		and (ns.db.lootKeyChosen == true or not LootKey.OtherLoots())
end

-- Hides the game's loot bag over the corpse beside you, also while our popup is not there: in a fight
-- with the key off, before the popup comes, or after the loot is gone, when the game draws it on until
-- you look elsewhere.
local function KeepBagAway()
	local plate = On() and ns.db.lootKeyNoIcon and PlateOf(SOFT) or nil
	local icon = plate and type(plate.UnitFrame) == "table" and plate.UnitFrame.SoftTargetFrame
	if plate and not HasLoot(SOFT) and (not Yes(_G.UnitIsDead, SOFT) or Yes(_G.UnitIsPlayer, SOFT) or IsKnife(icon)) then
		plate = nil
	end
	HideBag(plate)
end

-- True while the loot key works. On by default, but it stays off beside an addon that does the
-- same, until the player turns it on (Choose).
function LootKey.IsOn()
	return ns.db.lootKey == true and not LootKey.Elsewhere() and (ns.db.lootKeyChosen == true or not LootKey.OtherLoots())
end

-- The player turned the loot key on or off.
function LootKey.Choose(on)
	ns.db.lootKey, ns.db.lootKeyChosen = on and true or false, true
	LootKey.Apply()
end

-- True while the loot key works in fights. It takes the key near any corpse there, whatever the player
-- has on it, except while a living enemy is targeted.
function LootKey.InFights()
	return LootKey.Wants("lootKeyCombat")
end

-- True when the player's key already casts or uses something: an action button (an empty one counts too),
-- another addon's button, or a spell, macro or item. Read only while the key is not lent; else the last answer.
local function Taken()
	local key = ns.db.lootKeyBind
	if not lent and not ns.InCombat() and type(key) == "string" then
		taken = false
		for _, override in ipairs({ false, true }) do
			local ok, action = pcall(_G.GetBindingAction, key, override)
			action = ok and type(action) == "string" and action or ""
			for _, kind in ipairs({ "ACTIONBUTTON", "MULTIACTIONBAR", "SHAPESHIFTBUTTON", "BONUSACTIONBUTTON", "CLICK ",
				"SPELL ", "MACRO ", "ITEM " }) do
				-- Our own buttons don't count: right after a fight the secure side may still hold the key.
				taken = taken or action:sub(1, #kind) == kind and not action:find("BagsNastyLoot", 1, true)
			end
		end
	end
	return taken
end

-- What lootKeyCombat, lootKeyWait or lootKeyTwice comes to. Until the player chooses, the first two are on
-- ("auto"), except for a key that already casts something: that one stays the player's.
function LootKey.Wants(setting)
	local how = ns.db[setting]
	if how == "auto" then
		return not Taken()
	end
	return how == "on"
end

-- The player turned one of those on or off.
function LootKey.ChooseWants(setting, on)
	ns.db[setting] = on and "on" or "off"
	LootKey.Apply()
end

-- True while the loot key does not work in fights but is kept ready there: near a corpse the key does
-- nothing until the fight ends, and corpses have their nameplates already. Without that the popup waits
-- up to PLATE_WAIT for one after the fight.
function LootKey.Waits()
	return not LootKey.InFights() and LootKey.Wants("lootKeyWait")
end

-- The player turned the loot key on or off for fights.
function LootKey.ChooseCombat(on)
	LootKey.ChooseWants("lootKeyCombat", on)
end

-- Notices any other addon that lends a key to "Interact with target" beside a corpse with loot.
-- HarvestMate is asked directly instead, and a fishing addon does this for its bobber. Once can be chance,
-- and would turn this key off until the next login, so it takes three corpses.
local CAUGHT = 3
local function Watch()
	if type(hooksecurefunc) ~= "function" then
		return
	end
	local caught, last = 0, nil
	hooksecurefunc("SetOverrideBinding", function(who, _, _, command)
		if seen or who == owner or ns.LootOurs ~= nil and ns.LootOurs()
			or command ~= "INTERACTTARGET" or ns.InCombat() or Compat.IsAddOnLoaded("HarvestMate")
			or not HasLoot(SOFT) then
			return
		end
		local ok, channel = pcall(_G.UnitChannelInfo, "player")
		if ok and (Kit.IsSecret(channel) or channel ~= nil) then
			return
		end
		local id = IdOf(SOFT)
		if id and id == last then
			return
		end
		caught, last = caught + 1, id
		if caught < CAUGHT then
			return
		end
		seen = true
		C_Timer.After(0, function()
			LootKey.Apply()
		end)
	end)
end

--@do-not-package@
-- Test builds only: notes what the game answers near a corpse, once per change, in the saved
-- settings (lootProbe, the last 60), so a test can be read afterwards.
local lastNote
local function Say(fn, ...)
	if type(fn) ~= "function" then
		return "missing"
	end
	local ok, v = pcall(fn, ...)
	return not ok and "error" or Kit.IsSecret(v) and "secret" or tostring(v)
end
local presses = 0 -- how often the third press was made
local foe -- the ID of the last living enemy that was the target
local function Note(act)
	if around.targetAlive then
		foe = IdOf("target") or foe
	end
	local has, may = nil, nil
	if foe and type(_G.CanLootUnit) == "function" then
		local ok, a, b = pcall(_G.CanLootUnit, foe)
		if ok and not Kit.IsSecret(a) and not Kit.IsSecret(b) then
			has, may = a, b
		end
	end
	local parts = { "fight " .. tostring(ns.InCombat()), "act " .. tostring(act) }
	for _, unit in ipairs({ SOFT, "target" }) do
		parts[#parts + 1] = ("%s: exists %s dead %s enemy %s loot %s canloot %s near %s"):format(unit,
			Say(_G.UnitExists, unit), Say(_G.UnitIsDead, unit), Say(_G.UnitCanAttack, "player", unit),
			Say(_G.UnitHasLootInteraction, unit), tostring(CanLoot(unit)), Say(_G.UnitIsInInteractRange, unit))
	end
	parts[#parts + 1] = "secure " .. (header and ("%s/%s/%s/%s"):format(Say(header.GetAttribute, header, "state-fight"),
		Say(header.GetAttribute, header, "state-target"), Say(header.GetAttribute, header, "state-corpse"),
		Say(header.GetAttribute, header, "lootact")) or "none")
	parts[#parts + 1] = "window " .. tostring(looting) .. " offer " .. tostring(backUntil ~= nil)
	local ok, name = pcall(_G.UnitGUID, "target")
	parts[#parts + 1] = ("first target %s id %s was %s third presses %d"):format(tostring(IsFirst()),
		not ok and "error" or Kit.IsSecret(name) and "secret" or tostring(name):sub(-10), tostring(first):sub(-10),
		presses)
	parts[#parts + 1] = ("opened %s sight %s"):format(tostring(opened), tostring(IsNear()))
	parts[#parts + 1] = ("hint up %s seen %s alpha %s at %s %s"):format(hint and Say(hint.IsShown, hint) or "none",
		hint and Say(hint.IsVisible, hint) or "", hint and Say(hint.GetEffectiveAlpha, hint) or "",
		hint and Say(hint.GetCenter, hint) or "", hint and Say(hint.GetWidth, hint) or "")
	parts[#parts + 1] = ("object %s cursor %s kind %s on %s"):format(Say(_G.UnitIsGameObject, SOFT),
		tostring(ObjectCursor()), tostring(around.object), tostring(ns.db.lootKeyObjects))
	parts[#parts + 1] = "step " .. tostring(step) .. "/"
		.. (header and Say(header.GetAttribute, header, "lootstep") or "none")
	parts[#parts + 1] = ("plate soft %s target %s set %s"):format(tostring(PlateOf(SOFT) ~= nil),
		tostring(PlateOf("target") ~= nil), tostring(Get(PLATE)))
	parts[#parts + 1] = "key " .. Say(_G.GetBindingAction, ns.db.lootKeyBind or "F", true)
	-- Point at a body the key misses, and this tells what the game knows about it.
	parts[#parts + 1] = ("mouse: dead %s loot %s canloot %s near %s same %s"):format(Say(_G.UnitIsDead, "mouseover"),
		Say(_G.UnitHasLootInteraction, "mouseover"), tostring(CanLoot("mouseover")),
		Say(_G.UnitIsInInteractRange, "mouseover"), Say(_G.UnitIsUnit, "mouseover", SOFT))
	parts[#parts + 1] = ("soft %s arc %s range %s walk %s auto %s other %s"):format(
		tostring(Get("SoftTargetInteract")), tostring(Get("SoftTargetInteractArc")),
		tostring(Get("SoftTargetInteractRange")),
		tostring(Get("autoInteract")), tostring(Get("autoLootDefault")), tostring(LootKey.OtherLoots()))
	parts[#parts + 1] = ("any: exists %s dead %s same %s range %s"):format(Say(_G.UnitExists, "anyinteract"),
		Say(_G.UnitIsDead, "anyinteract"), Say(_G.UnitIsUnit, "anyinteract", SOFT),
		header and Say(header.GetAttribute, header, "state-any") or "none")
	local bar = _G.GamepadMainActionBarFrame
	parts[#parts + 1] = ("button %s bar %s safe %s refused %s loose %s back %s"):format(tostring(around.button),
		type(bar), bar and Say(_G.issecurevariable, bar, "autoLootOnTap") or "none", tostring(refused),
		Say(_G.IsTargetLoose), tostring(around.fallen and around.fallen.name))
	parts[#parts + 1] = ("last foe has loot %s may loot %s is soft %s"):format(tostring(has), tostring(may),
		tostring(foe ~= nil and IdOf(SOFT) == foe))
	local note = table.concat(parts, " | ")
	if note ~= lastNote then
		lastNote = note
		local list = type(ns.db.lootProbe) == "table" and ns.db.lootProbe or {}
		ns.db.lootProbe = list
		list[#list + 1] = ("%.1f %s"):format(GetTime(), note)
		if #list > 60 then
			table.remove(list, 1)
		end
		-- A body with loot, or one the mouse is on, and the key does nothing: kept apart, so later notes don't push
		-- it out.
		if not act and not looting and (has == true or Yes(_G.UnitIsDead, "mouseover")) then
			local missed = type(ns.db.lootMissed) == "table" and ns.db.lootMissed or {}
			ns.db.lootMissed = missed
			missed[#missed + 1] = list[#list]
			if #missed > 80 then
				table.remove(missed, 1)
			end
		end
	end
end
--@end-do-not-package@

-- Puts "Target last" at the spot it was dragged to, or the default one.
local function PlaceBack()
	if not Kit.RestorePoint(ns.db, hint, "lootKeyBackPoint") then
		local p = BACK_SPOT
		hint:ClearAllPoints()
		hint:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	end
end

-- "Target last" goes over the settings window while it is being set from there.
local function RaiseBack()
	local over = unlocked or sampleBack > GetTime()
	hint:SetFrameStrata(over and "FULLSCREEN_DIALOG" or "DIALOG")
end

-- Shows how long the key still brings the last target back. left: from 1 down to 0, or nil. Unlocked it stays up
-- and can be dragged.
local function ShowBack(left)
	if unlocked then
		left = 0.7
	end
	if left and not hint then
		hint = Popup.NewHint(UIParent)
		hint:SetClampedToScreen(true)
		hint:SetMovable(true)
		hint:RegisterForDrag("LeftButton")
		hint:SetScript("OnDragStart", function(self)
			if unlocked then
				self:StartMoving()
			end
		end)
		hint:SetScript("OnDragStop", function(self)
			self:StopMovingOrSizing()
			Settle(self, "lootKeyBackPoint")
		end)
		hint:SetScript("OnMouseUp", ns.Settings.LockOnRight)
		PlaceBack()
	end
	if hint then
		hint:SetShown(left and true or false)
	end
	if left then
		RaiseBack()
		hint.Paint(L["Target last"], left)
	end
end

--@do-not-package@
-- Test builds only (/bn loot fresh, and once with test build 282): every setting of the page, the corpse
-- counter and the one-time card are as for a player who just got the update.
function LootKey.Fresh()
	local db = ns.db
	for key in pairs(db) do
		if type(key) == "string" and key:find("^lootKey") and key ~= "lootKeyKept" and not key:find("Moved$") then
			db[key] = nil
		end
	end
	for key, value in pairs(ns.DEFAULTS) do
		if key:find("^lootKey") then
			db[key] = value
		end
	end
	countedFor, stoodAt = nil, nil
	LootKey.Apply()
	LootKey.ResetSpot()
	ns.Settings.Refresh()
end
--@end-do-not-package@

-- Shows "Target last" for a few seconds, to judge its size by.
function LootKey.PreviewBack()
	if On() then
		sampleBack = GetTime() + SAMPLE
		LootKey.Poll()
	end
end

-- Moves the third press along (After). Returns true while the key is held for it, and how much of the
-- offer's time is left, from 1 to 0; nil when there is nothing to offer (now). The time starts when the
-- loot window is gone.
local function Back(fight)
	local target = around.targetAlive and "alive" or Yes(_G.UnitExists, "target") and Yes(_G.UnitIsDead, "target")
		and "dead" or "none"
	local held
	if fight then
		held = header and header:GetAttribute("lootact") == "back"
	else
		local from = Left(around.targetAlive)
		if from and step ~= "aim" then
			first, aimedAt, opened, step = from, GetTime(), false, "loot"
		end
		if step == "aim" and GetTime() - aimedAt > AIM then
			step = nil -- it never came into target
		end
		if step == "back" and around.targetBody then
			step = "loot" -- the next body
		end
		step = LootKey.After(step, target, around.softLoot)
		if step == "back" and not looting and not Worth(fight) then
			step = nil
		end
		held = step == "back"
	end
	if not held then
		backUntil = nil
		return false, nil
	end
	if looting then
		return true, nil
	end
	backUntil = backUntil or GetTime() + BACK
	local left = (backUntil - GetTime()) / BACK
	if left <= 0 then
		if not fight then
			step, backUntil = nil, nil
			return false, nil
		end
		return true, nil
	end
	return true, not IsFirst() and Worth(fight) and left or nil
end

-- Looks around and sets the key, the popup and the borrowed settings to match.
function LootKey.Poll()
	local fight = ns.InCombat()
	local act, unit, held, left = false, nil, false, nil
	if On() and (fight and LootKey.InFights() or not fight and not LootKey.OtherLoots()) then
		local fact = Look()
		fact.free = not Taken()
		local made = fight and header and header:GetAttribute("lootstep")
		fact.armed = made == "loot" or made == "armed"
		act, unit = LootKey.Decide(fact, LootKey.Wants("lootKeyTwice"))
		held, left = Back(fight)
		if held and act and act ~= "use" and not fight then
			held, left, backUntil = false, nil, nil -- another body goes first; the last target is offered after it
		elseif held then
			act, unit = false, nil
		end
	end
	if fight then
		-- The popup never promises a key the secure side has not lent.
		if act and (not header or header:GetAttribute("lootact") ~= act) then
			act = false
		end
	else
		Lend(held and "back" or act)
	end
	Show(act, unit)
	KeepBagAway()
	if not left and sampleBack > GetTime() then
		left = (sampleBack - GetTime()) / SAMPLE
	end
	ShowBack(left) -- whatever the popup's look: this one says what a third press does
	OfferTip()
	local loots = act == "loot" or act == "use" or act == "over" or act == "swap" or act == "fetch" and LootKey.Quick()
	Borrow("autoInteract", loots) -- the game's click-to-move: walks to the corpse
	Borrow("autoLootDefault", loots)
	if not fight then
		local want = act or On() and GetTime() < platesUntil
		Borrow(PLATE, want and ns.db.lootKeyPin and true or false)
	end
	--@do-not-package@
	Note(act)
	--@end-do-not-package@
end

-- How soon the secure side notices a kill. The game looks at macro conditions five times a second,
-- and an enemy's death is not among the events that make it look at once, so the key could come a
-- fifth of a second late. With the loot key on in fights the game is told to look at once when the
-- target's health or state changes or another corpse is closest, and twenty times a second anyway.
-- This is shared by every addon, so it goes back when the loot key is turned off.
local hurried = false
local function Hurry(on)
	local manager = _G.SecureStateDriverManager
	if on == hurried or not manager or ns.InCombat() then
		return
	end
	hurried = on
	local period = tonumber(manager:GetAttribute("updatetime")) or GAME_PERIOD
	if on then
		if period > DRIVER_PERIOD then
			manager:SetAttribute("updatetime", DRIVER_PERIOD)
		end
		pcall(manager.RegisterEvent, manager, "PLAYER_SOFT_INTERACT_CHANGED")
		pcall(manager.RegisterUnitEvent, manager, "UNIT_HEALTH", "target")
		pcall(manager.RegisterUnitEvent, manager, "UNIT_FLAGS", "target")
	else
		if period == DRIVER_PERIOD then
			manager:SetAttribute("updatetime", GAME_PERIOD)
		end
		for _, event in ipairs({ "PLAYER_SOFT_INTERACT_CHANGED", "UNIT_HEALTH", "UNIT_FLAGS" }) do
			pcall(manager.UnregisterEvent, manager, event)
		end
	end
end

-- Tells the secure side about the settings. Only out of a fight; after one it is called again.
local function Configure()
	if ns.InCombat() or not header then
		return
	end
	local held = On() and (LootKey.InFights() or LootKey.Waits())
	header:SetAttribute("lootkey", held and ns.db.lootKeyBind or nil)
	-- A spell, item or macro on the key still works on a living enemy beside a corpse.
	header:SetAttribute("lootwait", LootKey.Waits() and (Taken() and "nofoe" or "always") or nil)
	header:SetAttribute("lootfree", not Taken() or nil)
	header:SetAttribute("loottwice", LootKey.Wants("lootKeyTwice") or nil)
	around.button = LootKey.Button()
	if around.button then
		LootKey.Arm("swap")
	end
	header:SetAttribute("lootswap", around.button and true or nil)
	header:SetAttribute("lootstep", step)
	-- The game looks around between two frames only.
	local ok, rate = pcall(_G.GetFramerate)
	local frame = 1 / math.max(10, ok and not Kit.IsSecret(rate) and tonumber(rate) or 60)
	local look = math.ceil(DRIVER_PERIOD / frame) * frame
	header:SetAttribute("lootlooks", math.ceil(BACK * SPARE / look))
	header:SetAttribute("loothold", math.ceil(HOLD / look))
	Hurry(On() and LootKey.InFights() and true or false)
end

-- A setting changed. preview: show what the popup looks like now.
function LootKey.Apply(preview)
	if not owner then
		return
	end
	ns.LootKill.Apply()
	ns.LootFun.Questie()
	if not ns.InCombat() then
		lent = nil
		Lend(false)
		Configure()
		SoftTargeting(On())
	end
	if not On() then
		GiveBack()
		Borrow(PLATE, false)
		if hint then
			hint:Hide()
		end
	end
	KeepBagAway()
	paintedAt = 0
	if pinned then -- a new height: stand on the nameplate again
		local plate = pinned
		pinned = nil
		StandOn(plate)
	end
	owner:SetShown(On() or unlocked or previewUntil ~= nil)
	if unlocked then
		ShowSample()
	elseif preview then
		LootKey.Preview()
	elseif not On() and not previewUntil then
		DropSample()
	end
end

-- Unlocked: a made-up corpse stays up and the popup can be dragged.
function LootKey.SetUnlocked(on)
	unlocked = on and true or false
	previewUntil = nil
	if unlocked then
		ShowSample()
	else
		DropSample()
	end
	if f then
		f:EnableMouse(unlocked)
		f.label:SetShown(unlocked)
	end
	ShowBack(nil)
	if hint then
		hint:EnableMouse(unlocked)
	end
	owner:SetShown(On() or unlocked)
end

-- True while the popup is unlocked.
function LootKey.IsUnlocked()
	return unlocked
end

-- Shows a made-up corpse for a few seconds.
function LootKey.Preview()
	if unlocked then
		return
	end
	previewUntil = GetTime() + PREVIEW
	ShowSample()
	ns.LootFun.Sample(f)
	owner:Show()
end

-- Back to the default spot.
function LootKey.ResetSpot()
	ns.db.lootKeyPoint, ns.db.lootKeyBackPoint = nil, nil
	if hint then
		PlaceBack()
	end
	if f then
		Place()
	end
end

-- Runs every frame while the loot key is on, so the key is there the moment a corpse has loot.
function LootKey.Tick(dt)
	if previewUntil and GetTime() >= previewUntil then
		DropSample()
		owner:SetShown(On())
	end
	LootKey.Poll()
	Fade(dt)
	if f and f:IsShown() then
		Popup.DrawMark(f.mark, GetTime())
	end
end

-- At login: the frames, and any game setting left over from last time goes back.
function LootKey.Setup()
	if type(ns.db.lootKeyKept) ~= "table" then
		ns.db.lootKeyKept = {}
	end
	--@do-not-package@
	local tested = ns.db.lootKeyQuietMoved -- an earlier test build ran here
	-- Test builds 233 to 235 saved the default marker of then.
	if ns.db.lootKeyMarkMoved ~= 236 then
		local old = ns.db.lootKeyMarkMoved and "pin" or "beam"
		ns.db.lootKeyMarkMoved = 236
		if ns.db.lootKeyMark == old then
			ns.db.lootKeyMark = ns.DEFAULTS.lootKeyMark
		end
	end
	-- Until test build 244 all markers shared their colors and opacity.
	local color, see = ns.db.lootKeyMarkColor, ns.db.lootKeyMarkOpacity
	ns.db.lootKeyMarkColor, ns.db.lootKeyMarkOpacity, ns.db.lootKeySparkColor = nil, nil, nil
	for _, mark in ipairs({ "line", "pin", "beam", "ring", "sparkles", "fireflies" }) do
		if type(color) == "table" and tonumber(color[3]) and mark ~= "sparkles" and mark ~= "fireflies" then
			ns.db["lootKey_" .. mark .. "_Color1"] = { color[1], color[2], color[3] }
		end
		ns.db["lootKey_" .. mark .. "_Opacity"] = tonumber(see) or ns.db["lootKey_" .. mark .. "_Opacity"]
	end
	-- Test builds up to 252 kept the key out of fights for some.
	if not ns.db.lootKeyCombatMoved then
		ns.db.lootKeyCombatMoved, ns.db.lootKeyCombat = true, ns.DEFAULTS.lootKeyCombat
		ns.db.lootKeyCombatChosen = nil
	end
	-- Test builds 249 to 254 started with fireflies at 100%, and with the corpse's name.
	if not ns.db.lootKeyDimMoved then
		ns.db.lootKeyDimMoved = true
		if ns.db.lootKey_fireflies_Opacity == 100 then
			ns.db.lootKey_fireflies_Opacity = ns.DEFAULTS.lootKey_fireflies_Opacity
		end
		if ns.db.lootKeyLook == "name" then
			ns.db.lootKeyLook = ns.DEFAULTS.lootKeyLook
		end
	end
	-- Test builds up to 263 counted corpses the popup stood on, and always kept the popup.
	if not ns.db.lootKeyQuietMoved then
		ns.db.lootKeyQuietMoved = true
		if ns.db.lootKeyLook == "key" or ns.db.lootKeyLook == "none" then
			ns.db.lootKeyLook, ns.db.lootKeyCount, ns.db.lootKeyTipSeen = "key", 0, nil
			ns.db.lootKey_fireflies_Opacity = ns.DEFAULTS.lootKey_fireflies_Opacity
		end
	end
	-- Test builds 264 and 265 set the fireflies to 75% when the popup went.
	if not ns.db.lootKeyGlowMoved then
		ns.db.lootKeyGlowMoved = true
		if ns.db.lootKeyQuiet and ns.db.lootKey_fireflies_Opacity == 75 then
			ns.db.lootKey_fireflies_Opacity = QUIET_FIREFLIES
		end
	end
	-- Test builds up to 260 looted in fights.
	if not ns.db.lootKeyWaitMoved then
		ns.db.lootKeyWaitMoved = true
		ns.db.lootKeyCombat, ns.db.lootKeyWait = ns.DEFAULTS.lootKeyCombat, ns.DEFAULTS.lootKeyWait
	end
	-- Test builds up to 252 had a stronger sparkle on a kill.
	if not ns.db.lootKeyKillMoved then
		ns.db.lootKeyKillMoved, ns.db.lootKey_kill_Opacity = true, ns.DEFAULTS.lootKey_kill_Opacity
	end
	-- Test builds up to 249 had the quest mark on.
	if not ns.db.lootKeyQuestMoved then
		ns.db.lootKeyQuestMoved, ns.db.lootKeyQuest = true, ns.DEFAULTS.lootKeyQuest
	end
	-- Test builds up to 248 saved the default marker and opacities of then.
	if not ns.db.lootKeyFireMoved then
		ns.db.lootKeyFireMoved = true
		if ns.db.lootKeyMark == "line" then
			ns.db.lootKeyMark = ns.DEFAULTS.lootKeyMark
		end
		for _, key in ipairs({ "lootKey_sparkles_Opacity", "lootKey_fireflies_Opacity" }) do
			if ns.db[key] == 50 then
				ns.db[key] = ns.DEFAULTS[key]
			end
		end
	end
	-- Test builds 245 to 247 saved snow's first colors.
	if not ns.db.lootKeySnowMoved then
		ns.db.lootKeySnowMoved = true
		ns.db.lootKey_snow_Colors, ns.db.lootKey_snow_Color3 = 3, ns.DEFAULTS.lootKey_snow_Color3
	end
	-- Test builds 232 to 234 saved the default size of then.
	if not ns.db.lootKeySizeMoved then
		ns.db.lootKeySizeMoved = true
		if ns.db.lootKeyFontSize == 16 then
			ns.db.lootKeyFontSize = ns.DEFAULTS.lootKeyFontSize
		end
	end
	-- Test builds before test232 saved the old default font and size: move those to the new ones, once.
	if not ns.db.lootKeyFontMoved then
		ns.db.lootKeyFontMoved = true
		if ns.db.lootKeyFont == "alegreya" and ns.db.lootKeyFontSize == 20 then
			ns.db.lootKeyFont, ns.db.lootKeyFontSize = ns.DEFAULTS.lootKeyFont, ns.DEFAULTS.lootKeyFontSize
		end
	end
	--@end-do-not-package@
	-- 2.20 had the snow at 90%.
	if not ns.db.lootKeySnowDimMoved then
		ns.db.lootKeySnowDimMoved = true
		if ns.db.lootKey_snow_Opacity == 90 and ns.db.lootKeyMark ~= "snow" then
			ns.db.lootKey_snow_Opacity = ns.DEFAULTS.lootKey_snow_Opacity
		end
	end
	if ns.db.lootKeyTwice == "auto" then -- 2.20.0 started with it on
		ns.db.lootKeyTwice = "off"
	end
	--@do-not-package@
	-- Test builds 295 and 296 had it on.
	if not ns.db.lootKeyTwiceOffMoved then
		ns.db.lootKeyTwiceOffMoved, ns.db.lootKeyTwiceAutoMoved = true, nil
		if ns.db.lootKeyTwiceMoved then -- only on a PC that ran test builds
			ns.db.lootKeyTwice = "off"
		end
	end
	--@end-do-not-package@
	owner = CreateFrame("Frame", nil, UIParent)
	owner:Hide()
	owner:SetScript("OnUpdate", function(_, dt)
		LootKey.Tick(dt or 0)
	end)

	local pick = CreateFrame("Button", PICK, UIParent, "SecureActionButtonTemplate")
	pick:SetAttribute("type", "target")
	pick:SetAttribute("unit", SOFT)
	pick:SetAttribute("useOnKeyDown", true) -- acts on the press, not the release
	pick:RegisterForClicks("AnyDown", "AnyUp")
	-- From here on the last target is offered back, see After.
	local function Aimed(_, _, down)
		if down and aimedAt == GetTime() and not ns.InCombat() then
			step = "aim"
		end
	end
	pick:SetScript("PostClick", Aimed)

	local last = CreateFrame("Button", BACK_BUTTON, UIParent, "SecureActionButtonTemplate")
	last:SetAttribute("type", "macro")
	last:SetAttribute("macrotext", BACK_MACRO)
	last:SetAttribute("useOnKeyDown", true)
	last:RegisterForClicks("AnyDown", "AnyUp")
	local function Aim(_, _, down)
		-- Pressed again before the key changed, the corpse is the target already.
		if down and Look().targetAlive then
			first, aimedAt, opened = IdOf("target"), GetTime(), false
		end
	end
	pick:SetScript("PreClick", Aim)
	--@do-not-package@
	last:SetScript("PostClick", function(_, _, down)
		presses = presses + (down and 1 or 0)
	end)
	--@end-do-not-package@

	local fetch = CreateFrame("Button", FETCH, UIParent, "SecureActionButtonTemplate")
	fetch:SetAttribute("type", "macro")
	fetch:SetAttribute("macrotext", FETCH_MACRO)
	fetch:SetAttribute("useOnKeyDown", true)
	fetch:RegisterForClicks("AnyDown", "AnyUp")
	local swap = CreateFrame("Button", SWAP, UIParent, "SecureActionButtonTemplate")
	swap:SetAttribute("type", "macro")
	swap:SetAttribute("useOnKeyDown", true)
	swap:RegisterForClicks("AnyDown", "AnyUp")
	for _, button in ipairs({ fetch, swap }) do
		button:SetScript("PreClick", Aim)
		button:SetScript("PostClick", Aimed)
	end

	-- Does nothing: see Waits, and "arm" in Decide.
	local wait = CreateFrame("Button", "BagsNastyLootWait", UIParent, "SecureActionButtonTemplate")
	wait:RegisterForClicks("AnyDown", "AnyUp")

	-- A /reload in a fight: the secure side is set up when it ends.
	local function Secure()
		if header or ns.InCombat() or type(RegisterStateDriver) ~= "function" then
			return
		end
		header = CreateFrame("Frame", "BagsNastyLootHeader", UIParent, "SecureHandlerStateTemplate")
		if type(_G.SecureHandlerWrapScript) == "function" then
			for _, button in ipairs({ pick, swap, wait }) do
				pcall(_G.SecureHandlerWrapScript, button, "OnClick", header, [[
					local act = owner:GetAttribute("lootact")
					if down and (act == "pick" or act == "swap" or act == "arm") then
						owner:SetAttribute("lootstep", owner:GetAttribute("state-target") == "alive" and "aim" or "arm")
						owner:SetAttribute("lootlooked", 0)
						owner:SetAttribute("state-look", 0)
					end
				]])
			end
		end
		for state, conditions in pairs(LootKey.DRIVERS) do
			header:SetAttribute("_onstate-" .. state, LootKey.SNIPPET)
			RegisterStateDriver(header, state, conditions)
		end
	end
	Secure()
	Watch()
	ns.LootFun.Setup()
	ns.LootKill.Setup()
	GiveBack()
	Borrow(PLATE, false)
	--@do-not-package@
	if ns.db.lootKeyFreshMoved ~= 282 then
		ns.db.lootKeyFreshMoved = 282
		if tested then
			LootKey.Fresh()
		end
	end
	--@end-do-not-package@
	LootKey.Apply()

	ns.On("PLAYER_REGEN_DISABLED", function()
		-- The last moment plain code may touch the key: hand it over to the secure side.
		Lend(false)
		Configure()
		GiveBack()
		-- Nameplate settings may be locked in a fight, so this one stays on for all of it.
		Borrow(PLATE, On() and (LootKey.InFights() or LootKey.Waits()) and ns.db.lootKeyPin
			or ns.LootKill.NeedsPlates())
		for _, card in pairs({ tip or false, lookCard or false, freeCard or false }) do
			if card and card:IsShown() then
				card:Hide()
			end
		end
		if unlocked then
			LootKey.SetUnlocked(false)
			ns.Options.refresh()
		end
	end)
	ns.On("PLAYER_REGEN_ENABLED", function()
		step, backUntil = nil, nil
		GiveBack() -- before HarvestMate reads the same settings
		if LootKey.OtherLoots() then
			Borrow(PLATE, false)
		else
			platesUntil = GetTime() + AFTER_FIGHT
		end
		Secure()
		LootKey.Apply()
		LootKey.Poll() -- the kill that ended the fight: no gap between the two ways of lending
	end)
	-- The game refused one of our presses: two presses from now on.
	local function Refused(_, who, what)
		if who == ns.ADDON and type(what) == "string" and what:find("Interact", 1, true) then
			refused = true
			--@do-not-package@
			ns.db.lootRefused = what
			--@end-do-not-package@
		end
	end
	ns.On("ADDON_ACTION_BLOCKED", Refused)
	ns.On("ADDON_ACTION_FORBIDDEN", Refused)
	ns.On("LOOT_OPENED", function()
		Count()
		looting, opened = true, true
	end)
	ns.On("LOOT_CLOSED", function()
		Quieten()
		SettleIn()
		looting = false
	end)
	ns.On("BAG_UPDATE_DELAYED", function()
		slots = nil
	end)
	ns.On("PLAYER_LOGOUT", function()
		GiveBack()
		Borrow(PLATE, false)
		SoftTargeting(false) -- taken again at login, so nothing stays changed when the addon is removed
	end)
end
