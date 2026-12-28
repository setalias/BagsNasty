-- LootKey: walk up to a lootable corpse, press one key (F by default) and it is looted, in a fight
-- too. A small popup says when the key is ready. Off until the player turns it on.
--
-- How it works. The game keeps track of the nearest thing you could interact with (the unit
-- "softinteract"). While that is a corpse with loot, the player's key is lent to the game's own
-- "Interact with target" binding; the rest of the time it does whatever it always did.
--
-- Out of a fight plain code lends the key (Poll). In a fight only the game's secure code may
-- change a binding, so the header frame below does it by itself, from macro conditions. Those
-- know "a corpse is close", not "it has loot", so in a fight the key is lent near any corpse.
--
-- "Interact with target" goes to your target first. With a living enemy targeted it would hit
-- that enemy, so then the key stays yours, or (lootKeyTwice) the first press targets the corpse
-- and the second one loots it.

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")
local Compat = ns.Compat

local LootKey = {}
ns.LootKey = LootKey

local SOFT = "softinteract"
local PICK = "BagsNastyLootPick" -- the hidden button whose click targets the corpse
local REPAINT = 0.1 -- seconds between repaints while nothing changed; the look around is every frame
local FADE_IN, FADE_OUT = 0.05, 0.15 -- seconds
local DRIVER_PERIOD, GAME_PERIOD = 0.05, 0.2 -- seconds between the game's looks at macro conditions
local AFTER_FIGHT = 3 -- seconds the corpse nameplates stay on after a fight, for the last kill
local PREVIEW = 4 -- seconds a preview stays
local LOW_SLOTS = 4 -- free bag slots at which the popup starts to say so
local GRID = 8
local PLATE = "SoftTargetNameplateInteract" -- the game setting that puts a nameplate on the corpse
local PLATE_WAIT = 0.25 -- seconds the popup waits for that nameplate before it uses its own spot

LootKey.DEFAULT_SPOT = { "CENTER", "CENTER", 0, -140 }
LootKey.LOOKS = { { "name", L["Name and key"] }, { "ribbon", L["Ribbon"] }, { "key", L["Just the key"] } }
LootKey.FONTS = {
	{ "game", L["The game's font"] },
	{ "alegreya", "Alegreya Sans" },
	{ "morpheus", "Morpheus" },
	{ "skurri", "Skurri" },
	{ "arial", "Arial Narrow" },
}
local FONT_FILES = {
	alegreya = ns.MEDIA .. "fonts\\AlegreyaSans-MediumItalic.ttf",
	game = _G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
	morpheus = "Fonts\\MORPHEUS.TTF",
	skurri = "Fonts\\skurri.ttf",
	arial = "Fonts\\ARIALN.TTF",
}

local owner -- holds the key out of a fight
local header -- holds it in a fight (secure)
local lent = false -- what the key does now, out of a fight: "loot", "pick" or false
local f -- the popup, built on first use
local unlocked, previewUntil = false, nil
local slots -- free bag slots, counted out of a fight; nil: count again
local lootOf = false -- what the popup shows: "loot", "pick" or false
local alpha = 0 -- the popup's fade
local ruler -- measures text; never touches a nameplate, so its answers are never hidden
local pinned, waiting = nil, nil -- the nameplate the popup stands on; since when it waits for one
local shownUnit, paintedAt = nil, 0 -- whose name the popup holds, and since when
local platesUntil = 0 -- until when the nameplates of the fight that just ended stay on

-- ---------------------------------------------------------------- pure logic

-- What the key should do. fact: { targetAlive (a living enemy is targeted), targetLoot, softLoot }.
-- Returns "loot", "pick" (target the corpse first) or false, and the corpse's unit.
function LootKey.Decide(fact, twice)
	if fact.targetAlive then
		if twice and fact.softLoot then
			return "pick", SOFT
		end
		return false
	end
	if fact.targetLoot then
		return "loot", "target"
	elseif fact.softLoot then
		return "loot", SOFT
	end
	return false
end

-- The same choice for the secure header, which only knows the macro conditions below.
LootKey.DRIVERS = {
	fight = "[combat] on; off",
	target = "[@target,harm,nodead] alive; [@target,help,dead] none; [@target,dead] dead; none",
	corpse = "[@softinteract,help] off; [@softinteract,dead] on; off",
}
LootKey.SNIPPET = [[
	local key = self:GetAttribute("lootkey")
	local target = self:GetAttribute("state-target")
	local act = "none"
	if key and self:GetAttribute("state-fight") == "on" then
		if target == "dead" then
			act = "loot"
		elseif self:GetAttribute("state-corpse") == "on" then
			if target ~= "alive" then
				act = "loot"
			elseif self:GetAttribute("loottwice") then
				act = "pick"
			end
		end
	end
	if act ~= self:GetAttribute("lootact") then
		self:SetAttribute("lootact", act)
		self:ClearBindings()
		if act == "loot" then
			self:SetBinding(true, key, "INTERACTTARGET")
		elseif act == "pick" then
			self:SetBindingClick(true, key, "BagsNastyLootPick", "LeftButton")
		end
	end
]]

-- ---------------------------------------------------------------- reading the game

-- True only for a plain true: a hidden (secret) answer counts as no.
local function Yes(fn, ...)
	if type(fn) ~= "function" then
		return false
	end
	local ok, value = pcall(fn, ...)
	return ok and not Kit.IsSecret(value) and value == true
end

-- True when the game says a corpse holds loot for you. Asked by its ID, which a dungeon may hide.
local function CanLoot(unit)
	local ok, guid = pcall(_G.UnitGUID, unit)
	if not ok or Kit.IsSecret(guid) or type(guid) ~= "string" then
		return false
	end
	return Yes(_G.CanLootUnit, guid)
end

-- True for a dead creature with loot on it for you. Two ways to ask, either will do: the first may
-- only answer up close, the second needs the corpse's ID.
local function HasLoot(unit)
	return Yes(_G.UnitIsDead, unit) and not Yes(_G.UnitIsPlayer, unit)
		and (Yes(_G.UnitHasLootInteraction, unit) or CanLoot(unit))
end

-- What is around: see Decide. One table, filled again every frame.
local around = {}
local function Look()
	around.targetAlive = Yes(_G.UnitExists, "target") and not Yes(_G.UnitIsDead, "target")
		and Yes(_G.UnitCanAttack, "player", "target")
	around.targetLoot = HasLoot("target") and Yes(_G.UnitIsInInteractRange, "target")
	around.softLoot = HasLoot(SOFT)
	return around
end

-- True when HarvestMate loots corpses out of fights already: then ours only works in fights, so
-- the two never hold the same key or the same game setting at once.
function LootKey.OtherLoots()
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
	return ok and done ~= false and Get(name) == value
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

-- The game looks for things to interact with only when its Interact Key option is on (3). It is
-- turned on with the loot key and put back when the loot key is turned off.
local function SoftTargeting(on)
	if ns.InCombat() then
		return
	end
	if on then
		local now = Get("SoftTargetInteract")
		if now and now ~= "3" and Set("SoftTargetInteract", "3") and ns.db.lootKeyKept.SoftTargetInteract == nil then
			ns.db.lootKeyKept.SoftTargetInteract = now
		end
	else
		Borrow("SoftTargetInteract", false)
	end
end

-- ---------------------------------------------------------------- the popup

-- A saved number within its limits, or the default.
local function Setting(key, low, high)
	local v = tonumber(ns.db[key]) or ns.DEFAULTS[key]
	return math.max(low, math.min(high, v))
end

-- Pins the popup by its middle, on the grid, and saves the spot.
local function Settle()
	local x, y = f:GetCenter()
	local ux, uy = UIParent:GetCenter()
	if not (x and y and ux and uy) then
		return
	end
	local scale = f:GetScale() or 1
	x = math.floor((x - ux / scale) / GRID + 0.5) * GRID
	y = math.floor((y - uy / scale) / GRID + 0.5) * GRID
	f:ClearAllPoints()
	f:SetPoint("CENTER", UIParent, "CENTER", x, y)
	Kit.SavePoint(ns.db, f, "lootKeyPoint")
end

-- Puts the popup at its saved spot, or the default one.
local function Place()
	if not Kit.RestorePoint(ns.db, f, "lootKeyPoint") then
		local p = LootKey.DEFAULT_SPOT
		f:ClearAllPoints()
		f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	end
end

-- A line of text with a soft dark shadow, readable over any ground.
local function Text(parent)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFont(FONT_FILES.game, 13, "")
	fs:SetShadowColor(0, 0, 0, 1)
	fs:SetShadowOffset(1, -1)
	fs:SetWordWrap(false)
	return fs
end

-- Builds the popup once: the ribbon's backing, the corpse's name, the key cap and its words.
local function Build()
	if f then
		return f
	end
	local C = Kit.COLORS
	f = CreateFrame("Frame", "BagsNastyLootKey", UIParent)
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
		Settle()
	end)

	-- The ribbon: a violet wash and a thin gold line that fade out to the right, a gold left edge.
	local wash = Kit.Tex(f, { 1, 1, 1, 1 }, "BACKGROUND")
	wash:SetAllPoints()
	wash:SetGradient("HORIZONTAL", CreateColor(0.13, 0.08, 0.19, 0.95), CreateColor(0.13, 0.08, 0.19, 0))
	local top = Kit.Tex(f, { 1, 1, 1, 1 }, "BORDER")
	top:SetPoint("TOPLEFT")
	top:SetPoint("TOPRIGHT")
	top:SetHeight(1)
	top:SetGradient("HORIZONTAL", CreateColor(C.gold[1], C.gold[2], C.gold[3], 0.9),
		CreateColor(C.gold[1], C.gold[2], C.gold[3], 0))
	local edge = Kit.Tex(f, C.gold, "BORDER")
	edge:SetPoint("TOPLEFT")
	edge:SetPoint("BOTTOMLEFT")
	edge:SetWidth(2)
	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetTexture(ns.MEDIA .. "icon")
	f.ribbon = { wash, top, edge, f.icon }

	f.name = Text(f)
	f.row = CreateFrame("Frame", nil, f)
	f.cap = CreateFrame("Frame", nil, f.row)
	f.cap:SetPoint("LEFT")
	local face = Kit.Tex(f.cap, { 1, 1, 1, 1 }, "BACKGROUND")
	face:SetAllPoints()
	face:SetGradient("VERTICAL", CreateColor(0.10, 0.07, 0.04, 0.95), CreateColor(0.24, 0.18, 0.10, 0.95))
	Kit.Outline(f.cap, C.gold)
	f.key = Text(f.cap)
	f.key:SetPoint("CENTER")
	f.key:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
	f.word = Text(f.row)
	f.word:SetPoint("LEFT", f.cap, "RIGHT", 7, 0)
	f.space = Text(f.row)
	f.space:SetPoint("LEFT", f.word, "RIGHT", 9, 0)
	f.space:SetTextColor(C.dim[1], C.dim[2], C.dim[3])

	-- The pin: a gold stem from the popup down to a small dot on the corpse.
	f.stem = Kit.Tex(f, { 1, 1, 1, 1 }, "BORDER")
	f.stem:SetWidth(2)
	f.stem:SetPoint("TOP", f, "BOTTOM", 0, -3)
	f.stem:SetGradient("VERTICAL", CreateColor(C.gold[1], C.gold[2], C.gold[3], 1),
		CreateColor(C.gold[1], C.gold[2], C.gold[3], 0.15))
	f.dot = f:CreateTexture(nil, "ARTWORK")
	f.dot:SetTexture(Kit.MEDIA .. "dot")
	f.dot:SetSize(9, 9)
	f.dot:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
	f.dot:SetPoint("CENTER", f.stem, "BOTTOM")

	f.label = Text(f)
	f.label:SetPoint("BOTTOM", f, "TOP", 0, 5)
	f.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
	f.label:SetText(L["Loot key"])
	f.label:Hide()
	Place()
	return f
end

-- The width of a line of our own text. Never asked of the corpse's name: that may be hidden from
-- addons in a dungeon, and so would be its width.
local function WidthOf(text, file, size, fallback)
	ruler = ruler or Text(CreateFrame("Frame", nil, UIParent))
	ruler:SetFont(file, size, "")
	ruler:SetText(text)
	local w = ruler:GetStringWidth()
	return type(w) == "number" and not Kit.IsSecret(w) and w or fallback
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
	elseif unit == "target" and Yes(_G.UnitIsUnit, unit, SOFT) then
		return PlateOf(SOFT)
	end
	return nil
end

-- How far above the corpse the popup stands: the length of the stem.
local function StemLength()
	return Setting("lootKeyHeight", 10, 120)
end

-- Stands the popup on a nameplate, or (nil) puts it back at its own spot on the screen.
local function StandOn(plate)
	if plate == pinned then
		return
	end
	pinned = plate
	if plate then
		f:ClearAllPoints()
		f:SetPoint("BOTTOM", plate, "CENTER", 0, StemLength() + 3)
	else
		Place()
	end
end

-- Lays the popup out for the chosen look, font and size. name may be a hidden (secret) value: it
-- is handed to the game as it is.
local function Paint(name, act)
	Build()
	local look = ns.db.lootKeyLook
	local file = FONT_FILES[ns.db.lootKeyFont] or FONT_FILES.game
	local size = Setting("lootKeyFontSize", 10, 36)
	local small = math.max(10, math.floor(size * 0.72 + 0.5))
	local ribbon = look == "ribbon"
	f.name:SetFont(file, size, "")
	f.key:SetFont(FONT_FILES.game, small, "")
	f.word:SetFont(look == "key" and file or FONT_FILES.game, look == "key" and size or small, "")
	f.space:SetFont(FONT_FILES.game, small, "")

	local keyText = ns.Waypoint.Label(ns.db.lootKeyBind)
	local word = act == "pick" and L["Press twice to loot"] or L["Loot"]
	f.key:SetText(keyText)
	f.word:SetText(word)
	local space = ns.db.lootKeySlots and (unlocked and L["%d free slots"]:format(2)
		or LootKey.SlotText(FreeSlots())) or ""
	f.space:SetText(space)
	local capH = small + 9
	local capW = math.max(capH, WidthOf(keyText, FONT_FILES.game, small, small) + 12)
	f.cap:SetSize(capW, capH)
	local rowW = capW + 7 + WidthOf(word, look == "key" and file or FONT_FILES.game, look == "key" and size or small, 30)
	if space ~= "" then
		rowW = rowW + 9 + WidthOf(space, FONT_FILES.game, small, 70)
	end
	f.row:SetSize(rowW, capH)

	local pin = pinned ~= nil or (ns.db.lootKeyPin and (unlocked or previewUntil ~= nil))
	f.stem:SetHeight(StemLength())
	f.stem:SetShown(pin)
	f.dot:SetShown(pin)
	for _, part in ipairs(f.ribbon) do
		part:SetShown(ribbon)
	end
	f.name:SetShown(look ~= "key")
	f.name:ClearAllPoints()
	f.row:ClearAllPoints()
	if look == "key" then
		f:SetSize(rowW, capH)
		f.row:SetPoint("CENTER")
	else
		f.name:SetText(name)
		local h = size + 6 + capH
		if ribbon then
			local icon = h
			f.icon:SetSize(icon, icon)
			f.icon:ClearAllPoints()
			f.icon:SetPoint("LEFT", 12, 0)
			f:SetSize(icon + 24 + math.max(size * 11, rowW) + 30, h + 16)
			f.name:SetJustifyH("LEFT")
			f.name:SetPoint("TOPLEFT", icon + 24, -7)
			f.name:SetPoint("TOPRIGHT", -10, -7)
			f.row:SetPoint("BOTTOMLEFT", icon + 24, 8)
		else
			f:SetSize(math.max(size * 16, rowW), h)
			f.name:SetJustifyH("CENTER")
			f.name:SetPoint("TOPLEFT")
			f.name:SetPoint("TOPRIGHT")
			f.row:SetPoint("BOTTOM")
		end
	end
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
	lootOf, shownUnit = act, unit
	if act and not same then
		paintedAt = now
		local ok, name = pcall(_G.UnitName, unit)
		if not ok or (not Kit.IsSecret(name) and name == nil) then
			name = ""
		end
		Paint(name, act)
		f:Show()
	end
end

-- Shows a made-up corpse.
local function ShowSample()
	Build()
	StandOn(nil)
	Paint("Gravelgut the Hungry", "loot")
	f:SetFrameStrata("FULLSCREEN_DIALOG") -- over the settings window it is being set from
	f:SetAlpha(1)
	f:Show()
end

-- The sample goes; the popup is back to real corpses.
local function DropSample()
	previewUntil, lootOf = nil, false
	if f then
		f:SetFrameStrata("MEDIUM")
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
		f:Hide()
	end
end

-- ---------------------------------------------------------------- the key

-- Lends the key out of a fight: "loot", "pick" or false (the key is the player's again).
local function Lend(act)
	if act == lent or ns.InCombat() then
		return
	end
	lent = act
	ClearOverrideBindings(owner)
	if act == "loot" then
		SetOverrideBinding(owner, true, ns.db.lootKeyBind, "INTERACTTARGET")
	elseif act == "pick" then
		SetOverrideBindingClick(owner, true, ns.db.lootKeyBind, PICK, "LeftButton")
	end
end

-- True while the loot key is switched on and has a key.
local function On()
	return ns.db.lootKey == true and type(ns.db.lootKeyBind) == "string"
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
local function Note(act)
	local parts = { "fight " .. tostring(ns.InCombat()), "act " .. tostring(act) }
	for _, unit in ipairs({ SOFT, "target" }) do
		parts[#parts + 1] = ("%s: exists %s dead %s enemy %s loot %s canloot %s near %s"):format(unit,
			Say(_G.UnitExists, unit), Say(_G.UnitIsDead, unit), Say(_G.UnitCanAttack, "player", unit),
			Say(_G.UnitHasLootInteraction, unit), tostring(CanLoot(unit)), Say(_G.UnitIsInInteractRange, unit))
	end
	parts[#parts + 1] = "secure " .. (header and ("%s/%s/%s/%s"):format(Say(header.GetAttribute, header, "state-fight"),
		Say(header.GetAttribute, header, "state-target"), Say(header.GetAttribute, header, "state-corpse"),
		Say(header.GetAttribute, header, "lootact")) or "none")
	parts[#parts + 1] = ("plate soft %s target %s set %s"):format(tostring(PlateOf(SOFT) ~= nil),
		tostring(PlateOf("target") ~= nil), tostring(Get(PLATE)))
	parts[#parts + 1] = "key " .. Say(_G.GetBindingAction, ns.db.lootKeyBind or "F", true)
	parts[#parts + 1] = ("soft %s walk %s auto %s other %s"):format(tostring(Get("SoftTargetInteract")),
		tostring(Get("autoInteract")), tostring(Get("autoLootDefault")), tostring(LootKey.OtherLoots()))
	local note = table.concat(parts, " | ")
	if note ~= lastNote then
		lastNote = note
		local list = type(ns.db.lootProbe) == "table" and ns.db.lootProbe or {}
		ns.db.lootProbe = list
		list[#list + 1] = ("%.1f %s"):format(GetTime(), note)
		if #list > 60 then
			table.remove(list, 1)
		end
	end
end
--@end-do-not-package@

-- Looks around and sets the key, the popup and the borrowed settings to match.
function LootKey.Poll()
	local fight = ns.InCombat()
	local act, unit = false, nil
	if On() and (fight and ns.db.lootKeyCombat or not fight and not LootKey.OtherLoots()) then
		act, unit = LootKey.Decide(Look(), ns.db.lootKeyTwice)
	end
	if fight then
		-- The popup never promises a key the secure side has not lent.
		if act and (not header or header:GetAttribute("lootact") ~= act) then
			act = false
		end
	else
		Lend(act)
	end
	Show(act, unit)
	local walk = ns.db.lootKeyWalk and (not fight or ns.db.lootKeyWalkCombat)
	Borrow("autoInteract", act == "loot" and walk and true or false)
	Borrow("autoLootDefault", act == "loot")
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
	header:SetAttribute("lootkey", On() and ns.db.lootKeyCombat and ns.db.lootKeyBind or nil)
	header:SetAttribute("loottwice", ns.db.lootKeyTwice and true or nil)
	Hurry(On() and ns.db.lootKeyCombat and true or false)
end

-- A setting changed. preview: show what the popup looks like now.
function LootKey.Apply(preview)
	if not owner then
		return
	end
	if not ns.InCombat() then
		lent = nil
		Lend(false)
		Configure()
		SoftTargeting(On())
	end
	if not On() then
		GiveBack()
		Borrow(PLATE, false)
	end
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
	owner:Show()
end

-- Back to the default spot.
function LootKey.ResetSpot()
	ns.db.lootKeyPoint = nil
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
end

-- At login: the frames, and any game setting left over from last time goes back.
function LootKey.Setup()
	if type(ns.db.lootKeyKept) ~= "table" then
		ns.db.lootKeyKept = {}
	end
	--@do-not-package@
	-- Test builds before test232 saved the old default font and size: move those to the new ones, once.
	if not ns.db.lootKeyFontMoved then
		ns.db.lootKeyFontMoved = true
		if ns.db.lootKeyFont == "alegreya" and ns.db.lootKeyFontSize == 20 then
			ns.db.lootKeyFont, ns.db.lootKeyFontSize = ns.DEFAULTS.lootKeyFont, ns.DEFAULTS.lootKeyFontSize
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

	-- A /reload in a fight: the secure side is set up when it ends.
	local function Secure()
		if header or ns.InCombat() or type(RegisterStateDriver) ~= "function" then
			return
		end
		header = CreateFrame("Frame", "BagsNastyLootHeader", UIParent, "SecureHandlerStateTemplate")
		for state, conditions in pairs(LootKey.DRIVERS) do
			header:SetAttribute("_onstate-" .. state, LootKey.SNIPPET)
			RegisterStateDriver(header, state, conditions)
		end
	end
	Secure()
	GiveBack()
	Borrow(PLATE, false)
	LootKey.Apply()

	ns.On("PLAYER_REGEN_DISABLED", function()
		-- The last moment plain code may touch the key: hand it over to the secure side.
		Lend(false)
		GiveBack()
		-- Nameplate settings may be locked in a fight, so this one stays on for all of it.
		Borrow(PLATE, On() and ns.db.lootKeyCombat and ns.db.lootKeyPin and true or false)
		if unlocked then
			LootKey.SetUnlocked(false)
			ns.Options.refresh()
		end
	end)
	ns.On("PLAYER_REGEN_ENABLED", function()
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
	ns.On("BAG_UPDATE_DELAYED", function()
		slots = nil
	end)
	ns.On("PLAYER_LOGOUT", function()
		GiveBack()
		Borrow(PLATE, false)
	end)
end
