-- LootDefaults: the settings of the loot key, its popup and its markers, and what each starts with. Added to the
-- addon's own (ns.DEFAULTS), before the saved settings are read at login. Shared with LootScooper, see LootKey.lua.

local _, ns = ...
local DEFAULTS = ns.DEFAULTS

for key, value in pairs({
	lootKey = true, -- one key loots the corpse beside you (LootKey.lua, 2026-12-28)
	lootKeyChosen = false, -- the player set lootKey: then it holds even beside an addon that does the same
	lootKeyBind = "F", -- ...the key; false = none
	lootKeyCombat = "auto", -- ...works in fights: on, off, or auto = on unless the key already casts something
	lootKeyWait = "auto", -- ...not in fights, but the key is kept near a corpse there and does nothing: on, off, or
	-- auto = on unless the key already casts something (LootKey.Wants)
	lootKeyPast = true, -- ...out of fights it loots a body even with a living enemy targeted
	lootKeyObjects = false, -- ...out of fights it also uses quest objects and chests
	lootKeyRange = 30, -- ...how far away a body may be, in yards
	lootKeyBackSize = 12, -- ...the font size of "Target last"
	lootKeyTwice = "off", -- ...in fights the first press targets the corpse, the second loots: on or off
	lootKeySlots = true, -- ...the popup says when bags are nearly full
	lootKeyPin = true, -- ...the popup stands over the corpse on a pin; off: at its own spot
	lootKeyHeight = 34, -- ...how far above it
	lootKeyLook = "key", -- ...the popup's look: LootPopup.LOOKS
	lootKeyMark = "fireflies", -- ...the marker on the body: LootPopup.MARKS
	lootKeyMarkSize = 100, -- ...in percent
	lootKeySeason = true, -- ...events bring their own marker (LootFun.lua)
	lootKeySeasonPick = "", -- ...the event ("winter2026") the player picked another marker in
	lootKeyRarity = false, -- ...a burst in the color of a rare, epic or legendary drop
	lootKeyQuest = false, -- ...a gold "!" over what can drop an item a quest in the log needs
	lootKeyCrown = true, -- ...a crown over rares and elites
	lootKeyStreak = false, -- ...flames for a kill streak
	lootKeyNoIcon = true, -- ...the game's own loot bag icon over corpses is hidden
	lootKeyQuestie = "auto", -- ...Questie's quest icons on nameplates: hide, show, or auto (LootFun.NoQuestie)
	lootKeyKill = false, -- ...a sparkle over what just died, before the loot is ready (LootKill.lua)
	lootKeyStripes = false, -- ...the marker's colors as stripes on the plaque
	lootKeySound = "off", -- ...its sound: off, chime, coin or bling
	lootKeySoundCorpse = true, -- ...when a corpse is ready
	lootKeySoundRare = true, -- ...louder, for rare drops, rares and elites
	lootKeyMarkCount = 6, -- ...how many small lights or butterflies it has
	lootKeyNameColor = { 1, 1, 1 },
	lootKeyCapColor = { 1, 0.80, 0.30 },
	lootKeyBackColor = { 0.10, 0.07, 0.14 }, -- ...behind the Plaque and Ribbon looks
	lootKeyBack = 85, -- ...in percent
	lootKeyFont = "game", -- ...its font: LootPopup.FONTS
	lootKeyFontSize = 12, -- ...the size of the name; the rest follows
}) do
	DEFAULTS[key] = value
end

-- Every marker keeps its own colors and opacity, so each looks right the first time it is picked:
-- { how many colors it uses (0: none, plain white), opacity in percent, its three colors }.
local GOLD, WARM, SKY = { 1, 0.80, 0.30 }, { 1, 0.96, 0.85 }, { 0.40, 0.68, 1 }
local EMBER, ROSE = { 1, 0.42, 0.20 }, { 0.95, 0.48, 0.78 }
for mark, def in pairs({
	line = { 1, 50, GOLD, EMBER, ROSE },
	pin = { 1, 50, GOLD, EMBER, ROSE },
	ring = { 1, 50, GOLD, EMBER, ROSE },
	beam = { 2, 50, GOLD, WARM, SKY },
	sparkles = { 1, 100, WARM, GOLD, SKY },
	fireflies = { 1, 50, WARM, GOLD, SKY },
	butterflies = { 3, 90, { 1, 0.55, 0.15 }, SKY, ROSE },
	ghosts = { 2, 80, { 0.55, 0.95, 0.90 }, { 0.68, 0.72, 1 }, { 0.80, 1, 0.72 } },
	wisps = { 2, 80, { 0.60, 0.85, 1 }, { 0.80, 0.70, 1 }, { 0.70, 1, 0.85 } },
	moths = { 3, 90, { 1, 0.82, 0.45 }, { 0.86, 0.76, 0.60 }, { 0.70, 0.62, 0.56 } },
	frogs = { 2, 95, { 0.45, 0.85, 0.32 }, { 0.30, 0.72, 0.62 }, { 0.95, 0.68, 0.25 } },
	snow = { 3, 75, { 0.90, 0.96, 1 }, { 0.62, 0.82, 1 }, { 0.318, 0.510, 1 } }, -- the third is 5182FF
	aurora = { 3, 85, { 0.22, 1, 0.52 }, { 0.20, 0.72, 0.95 }, { 0.66, 0.32, 1 } },
	hearts = { 2, 90, { 1, 0.30, 0.42 }, { 1, 0.60, 0.75 }, { 1, 0.90, 0.92 } },
	bats = { 3, 90, { 1, 0.48, 0.10 }, { 0.50, 0.36, 0.72 }, { 0.40, 0.38, 0.46 } },
	fireworks = { 3, 90, GOLD, { 1, 0.28, 0.28 }, SKY },
	coin = { 1, 95, { 1, 0.82, 0.25 }, { 0.85, 0.88, 0.95 }, { 0.90, 0.55, 0.30 } },
	bang = { 1, 95, { 1, 0.80, 0.12 }, EMBER, ROSE },
	glitch = { 1, 80, { 0.25, 1, 0.95 }, { 0.70, 1, 0.30 }, { 1, 0.40, 0.90 } },
	d20 = { 1, 95, { 0.86, 0.20, 0.26 }, SKY, GOLD },
	felfire = { 2, 80, { 0.30, 1, 0.12 }, { 0.72, 1, 0.20 }, { 0.10, 0.85, 0.35 } },
	runes = { 2, 80, { 0.62, 0.42, 1 }, { 0.35, 0.62, 1 }, { 0.95, 0.50, 1 } },
	spirit = { 1, 85, { 0.62, 0.80, 1 }, { 0.72, 0.62, 1 }, { 0.60, 1, 0.85 } },
	shadow = { 2, 90, { 0.50, 0.16, 0.85 }, { 0.07, 0.03, 0.12 }, { 0.16, 0.05, 0.26 } },
	snail = { 1, 95, { 0.98, 0.78, 0.52 }, { 0.72, 0.85, 0.62 }, ROSE },
	bubbles = { 3, 90, { 0.78, 0.92, 1 }, { 1, 0.80, 0.95 }, { 0.80, 1, 0.88 } },
	confetti = { 3, 95, { 0.95, 0.25, 0.30 }, { 1, 0.80, 0.18 }, { 0.22, 0.60, 1 } },
	spotlight = { 2, 70, { 1, 0.96, 0.85 }, { 0.70, 0.84, 1 }, GOLD },
	sparklers = { 3, 90, { 1, 0.35, 0.30 }, { 1, 0.95, 0.85 }, { 0.40, 0.58, 1 } },
	shamrocks = { 2, 90, { 0.28, 0.80, 0.32 }, { 0.14, 0.62, 0.28 }, GOLD },
	eggs = { 3, 90, { 1, 0.66, 0.82 }, { 0.60, 0.82, 1 }, { 1, 0.90, 0.48 } },
	feathers = { 3, 90, { 0.78, 0.40, 0.18 }, { 0.92, 0.64, 0.24 }, { 0.62, 0.22, 0.14 } },
	kill = { 1, 50, { 0.62, 0.80, 1 }, { 0.80, 0.66, 1 }, WARM }, -- not a marker: something just died
}) do
	local key = "lootKey_" .. mark
	DEFAULTS[key .. "_Colors"], DEFAULTS[key .. "_Opacity"] = def[1], def[2]
	for i = 1, 3 do
		DEFAULTS[key .. "_Color" .. i] = def[2 + i]
	end
end

-- How far below the corpse's nameplate each marker's foot stands, in pixels. What stands on the ground is at 160.
for mark, drop in pairs({
	beam = 160, line = 160, pin = 160, ring = 160, runes = 160, coin = 160, bang = 160, d20 = 160, frogs = 160,
	snail = 160, eggs = 160, shadow = 160, felfire = 160, spotlight = 160, confetti = 160,
	-- Around the body, or rising out of it.
	sparkles = 110, fireflies = 110, butterflies = 110, moths = 110, bats = 110, spirit = 110, glitch = 110,
	sparklers = 110, ghosts = 110, wisps = 110, hearts = 110, bubbles = 110, shamrocks = 110, fireworks = 110,
	kill = 110,
	-- Falling, and the sky.
	snow = 55, feathers = 55, aurora = 0,
}) do
	DEFAULTS["lootKey_" .. mark .. "_Drop"] = drop
end
