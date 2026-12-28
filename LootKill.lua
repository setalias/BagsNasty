-- LootKill: a sparkle over something the moment it dies, before the game says whether it has loot. It
-- looks unlike the loot marker (LootMarks.lua, "kill") and goes when that one stands on the corpse.
--
-- The only way to know where a creature is on the screen is its nameplate. That goes soon after the
-- death; from then on the sparkle keeps its last spot for a moment and fades.

local _, ns = ...
local Kit = LibStub("ForeverKit-1")
local Popup = ns.LootPopup

local Kill = {}
ns.LootKill = Kill

local LIFE = 4 -- seconds a sparkle lives while the nameplate is there
local ALONE = 1.2 -- ...and once it is gone
local FADE, HANDOVER = 0.5, 0.25 -- seconds it takes to fade; ...when the loot marker takes over
local MOST = 6 -- sparkles at once
local HIGH = 95

local pool = {} -- the sparkles, each a marker with { live, guid, unit, since, ends, fade }
local alive = {} -- [nameplate unit] = the ID of the living creature on it
local done = {} -- [creature's ID] = true once it sparkled
local driver

-- A unit's ID, or nil when there is none or the game hides it.
local function IdOf(unit)
	local ok, guid = pcall(_G.UnitGUID, unit)
	return ok and not Kit.IsSecret(guid) and type(guid) == "string" and guid or nil
end

-- True when a check on a unit says yes. Hidden or failing: no.
local function Yes(check, ...)
	if type(check) ~= "function" then
		return false
	end
	local ok, answer = pcall(check, ...)
	return ok and not Kit.IsSecret(answer) and answer == true
end

-- A unit's nameplate, or nil.
local function PlateOf(unit)
	local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
	return ok and plate or nil
end

-- True while the feature is on.
local function On()
	return ns.db.lootKey and ns.db.lootKeyKill
end

-- True when the player can expect loot from a dead unit: an enemy creature nobody else tapped.
local function Ours(unit)
	return Yes(_G.UnitIsDead, unit) and Yes(_G.UnitCanAttack, "player", unit) and not Yes(_G.UnitIsPlayer, unit)
		and not Yes(_G.UnitIsTapDenied, unit)
end

-- Puts a sparkle's foot on the body below a nameplate. False when the game hides where that is.
local function PutOn(s, plate)
	local drop = Popup.Number("lootKeyDrop", 0, 250) * ns.LootKey.Zoom()
	local ok, x, y = pcall(plate.GetCenter, plate)
	local fine, scale = pcall(plate.GetEffectiveScale, plate)
	if not ok or Kit.IsSecret(x) or type(x) ~= "number" or type(y) ~= "number"
		or not fine or Kit.IsSecret(scale) or type(scale) ~= "number" then
		return false
	end
	local k = scale / UIParent:GetEffectiveScale()
	s:ClearAllPoints()
	s:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", x * k, y * k - drop)
	return true
end

-- Moves the sparkles along. Runs every frame while there is one.
local function Draw()
	local now, any = GetTime(), false
	for _, s in ipairs(pool) do
		if s.live then
			local plate = s.unit and PlateOf(s.unit)
			if s.unit and not (plate and IdOf(s.unit) == s.guid and PutOn(s, plate)) then
				s.unit, s.ends = nil, math.min(s.ends, now + ALONE)
			end
			if now >= s.ends then
				s.live = false
				s:Hide()
			else
				any = true
				s:SetAlpha(Popup.Number("lootKey_kill_Opacity", 10, 100) / 100 * math.min(1, (s.ends - now) / s.fade))
				Popup.DrawMark(s, now - s.since)
			end
		end
	end
	driver:SetShown(any)
end

-- A free sparkle, set up and ready to be placed; nil when all are in use.
local function Take()
	for i = 1, MOST do
		local s = pool[i]
		if not s then
			s = Popup.NewMark(UIParent)
			s.live = false
			pool[i] = s
		end
		if not s.live then
			s:SetFrameStrata("LOW")
			local scale = Popup.Number("lootKeyMarkSize", 50, 200) / 100 * ns.LootKey.Zoom()
			Popup.SetMark(s, "kill", scale, Popup.KILL_LIGHTS, HIGH * scale)
			return s
		end
	end
	return nil
end

-- Starts a sparkle that Take gave.
local function Start(s, guid, unit)
	s.live, s.guid, s.unit = true, guid, unit
	s.since, s.ends, s.fade = GetTime(), GetTime() + LIFE, FADE
	s:Show()
	driver:Show()
	Draw()
end

-- A unit died: sparkle over it, once.
local function Died(unit)
	local guid = IdOf(unit)
	if not guid or done[guid] or not Ours(unit) then
		return
	end
	local plate = PlateOf(unit)
	local s = plate and Take()
	if s and PutOn(s, plate) then
		done[guid] = true
		Start(s, guid, unit)
	end
end

-- The loot marker stands on a corpse: its sparkle hands over to it.
function Kill.End(guid)
	for _, s in ipairs(pool) do
		if s.live and guid and s.guid == guid and s.fade ~= HANDOVER then
			s.fade, s.ends = HANDOVER, math.min(s.ends, GetTime() + HANDOVER)
		end
	end
end

-- A sparkle to look at, below frame.
function Kill.Sample(frame)
	local s = ns.db.lootKeyKill and Take()
	if s then
		s:SetFrameStrata("FULLSCREEN_DIALOG")
		s:ClearAllPoints()
		s:SetPoint("BOTTOM", frame, "CENTER", 0, -Popup.Number("lootKeyDrop", 0, 250))
		Start(s, nil, nil)
	end
end

-- At login.
function Kill.Setup()
	driver = CreateFrame("Frame", nil, UIParent)
	driver:Hide()
	driver:SetScript("OnUpdate", Draw)
	-- The unit that carries an ID now, if it has a nameplate.
	local function UnitOf(guid)
		if Kit.IsSecret(guid) or type(guid) ~= "string" then
			return nil
		end
		for unit, id in pairs(alive) do
			if id == guid then
				return unit
			end
		end
		return IdOf("target") == guid and "target" or nil
	end
	ns.On("UNIT_DIED", function(_, guid)
		local unit = On() and UnitOf(guid)
		if unit then
			Died(unit)
		end
	end)
	ns.On("PARTY_KILL", function(_, _, guid)
		local unit = On() and UnitOf(guid)
		if unit then
			Died(unit)
		end
	end)
	-- Only creatures seen alive count, or walking away from an old corpse would light it up.
	ns.On("NAME_PLATE_UNIT_ADDED", function(_, unit)
		alive[unit] = not Yes(_G.UnitIsDead, unit) and IdOf(unit) or nil
	end)
	ns.On("NAME_PLATE_UNIT_REMOVED", function(_, unit)
		if On() and alive[unit] and alive[unit] == IdOf(unit) then
			Died(unit) -- the nameplate may go before the game says that it died
		end
		alive[unit] = nil
	end)
	ns.On("PLAYER_ENTERING_WORLD", function()
		alive, done = {}, {}
	end)
end
