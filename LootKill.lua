-- LootKill: a sparkle over something the moment it dies, before the game says whether it has loot. It
-- looks unlike the loot marker (LootMarks.lua, "kill") and goes when that one stands on the corpse.
--
-- The only way to know where a creature is on the screen is its nameplate. That goes a moment after
-- the death. Then the game's own pick of the closest corpse ("softinteract") brings one back, for one
-- corpse at a time: in a fight the sparkle stays on that one until it is looted.

local _, ns = ...
local Kit = LibStub("ForeverKit-1")
local Popup = ns.LootPopup

local Kill = {}
ns.LootKill = Kill

local SOFT = "softinteract"
local HIDDEN = "?" -- stands for the ID of a corpse when the game hides it
local LIFE = 4 -- seconds a sparkle lives while a nameplate is there; with loot on the corpse, until looted
local ALONE = 1.2 -- ...and once no nameplate is there
local FADE, HANDOVER = 0.5, 0.25 -- seconds it takes to fade; ...when the loot marker takes over
local MOST = 6 -- sparkles at once
local HIGH = 95
local LOOK = 0.05 -- seconds between two looks at who died

local pool = {} -- the sparkles, each a marker with { live, guid, unit, plate, spot, since, ends, fade }
local alive = {} -- [nameplate unit] = the ID of the living creature on it
local done = {} -- [creature's ID] = true once it sparkled
local marked, markedAt = nil, -100 -- the corpse the loot marker stood on last, and when
local driver, watch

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
	return ok and type(plate) == "table" and Yes(plate.IsVisible, plate) and plate or nil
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

-- Puts a sparkle's foot on the body below a nameplate, and remembers where on the screen that is, if
-- the game says so.
local function PutOn(s, plate)
	local drop = Popup.Number("lootKeyDrop", 0, 250) * ns.LootKey.Zoom()
	if s.plate ~= plate then
		s.plate = plate
		s:ClearAllPoints()
		s:SetPoint("BOTTOM", plate, "CENTER", 0, -drop)
	end
	local ok, x, y = pcall(plate.GetCenter, plate)
	local fine, scale = pcall(plate.GetEffectiveScale, plate)
	if ok and not Kit.IsSecret(x) and type(x) == "number" and not Kit.IsSecret(y) and type(y) == "number"
		and fine and not Kit.IsSecret(scale) and type(scale) == "number" then
		local k = scale / UIParent:GetEffectiveScale()
		s.spot = { x * k, y * k - drop }
	end
end

-- The nameplate of a sparkle's corpse now, or nil.
local function PlateNow(s)
	for _, unit in ipairs({ s.unit or SOFT, SOFT }) do
		local plate = PlateOf(unit)
		if plate and (IdOf(unit) or HIDDEN) == s.guid then
			return plate, unit
		end
	end
	return nil
end

-- Moves the sparkles along. Runs every frame while there is one.
local function Draw()
	local now, any = GetTime(), false
	for _, s in ipairs(pool) do
		if s.live and s.guid then
			local plate, unit = PlateNow(s)
			if plate then
				PutOn(s, plate)
				if s.fade ~= HANDOVER then
					-- Loot on it: it stays. Else it lives out its time.
					s.ends = Yes(_G.UnitHasLootInteraction, unit) and now + ALONE or math.min(s.ends, s.since + LIFE)
				end
			elseif s.plate then
				-- The nameplate went: the last spot, for a moment.
				s.plate, s.unit, s.ends = false, nil, math.min(s.ends, now + ALONE)
				s:ClearAllPoints()
				if s.spot then
					s:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", s.spot[1], s.spot[2])
				end
			end
		end
		if s.live then
			if now >= s.ends then
				s.live = false
				s:Hide()
			else
				any = true
				-- Without a nameplate or a known spot there is nowhere to show it, until a nameplate comes back.
				local seen = s.plate or s.spot
				s:SetAlpha(seen and Popup.Number("lootKey_kill_Opacity", 10, 100) / 100
					* math.min(1, (s.ends - now) / s.fade) or 0)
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

-- Starts a sparkle that Take gave. ago: how many seconds of it are over already.
local function Start(s, guid, unit, ago)
	s.live, s.guid, s.unit = true, guid, unit
	s.since, s.ends, s.fade = GetTime() - (ago or 0), GetTime() + LIFE, FADE
	s:Show()
	driver:Show()
	Draw()
end

-- True when a corpse sparkles now.
local function Sparkling(guid)
	for _, s in ipairs(pool) do
		if s.live and s.guid == guid then
			return true
		end
	end
	return false
end

-- A unit died: sparkle over it, once.
local function Died(unit)
	local guid = IdOf(unit)
	if not guid or done[guid] or not Ours(unit) then
		return
	end
	local plate = PlateOf(unit)
	local s = plate and Take()
	if s then
		done[guid] = true
		s.plate, s.spot = false, false
		PutOn(s, plate)
		Start(s, guid, unit)
	end
end

-- In a fight, the closest corpse with loot sparkles too when it did before, unless the loot marker is on it.
local function Closest()
	local plate = ns.InCombat() and PlateOf(SOFT)
	if not plate or not Yes(_G.UnitHasLootInteraction, SOFT) or not Ours(SOFT) then
		return
	end
	local guid = IdOf(SOFT) or HIDDEN
	if Sparkling(guid) or marked == guid and GetTime() - markedAt < HANDOVER then
		return
	end
	local s = Take()
	if s then
		s.plate, s.spot = false, false
		PutOn(s, plate)
		Start(s, guid, nil, done[guid] and 1 or 0) -- the ring runs out only once
		done[guid] = guid ~= HIDDEN or nil
	end
end

-- Looks for deaths. The events alone won't do: the game may name a death before the unit counts as dead.
local function Look()
	for unit in pairs(alive) do
		if Yes(_G.UnitIsDead, unit) then
			Died(unit)
			alive[unit] = nil
		end
	end
	Closest()
end

-- The loot marker stands on a corpse: its sparkle hands over to it. guid: nil when hidden.
function Kill.End(guid)
	marked, markedAt = guid or HIDDEN, GetTime()
	for _, s in ipairs(pool) do
		if s.live and s.guid == marked and s.fade ~= HANDOVER then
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
		s.plate, s.spot = false, true
		Start(s, false, nil)
	end
end

-- The setting changed.
function Kill.Apply()
	if watch then
		watch:SetShown(On() and true or false)
	end
end

-- True while corpses need nameplates in a fight for this.
function Kill.NeedsPlates()
	return On() and true or false
end

--@do-not-package@
-- Test builds only: notes what the game answers at each death in the saved settings (killProbe, the
-- last 30), so a test can be read afterwards.
local function Note(event, unit)
	local list = type(ns.db.killProbe) == "table" and ns.db.killProbe or {}
	ns.db.killProbe = list
	local plate = unit and PlateOf(unit)
	local ok, x
	if plate then
		ok, x = pcall(plate.GetCenter, plate)
	end
	list[#list + 1] = ("%.2f %s unit %s fight %s dead %s attack %s tapped %s id %s plate %s center %s soft %s"):format(
		GetTime(), event, tostring(unit), tostring(ns.InCombat()), tostring(unit and Yes(_G.UnitIsDead, unit)),
		tostring(unit and Yes(_G.UnitCanAttack, "player", unit)), tostring(unit and Yes(_G.UnitIsTapDenied, unit)),
		tostring(unit and IdOf(unit) ~= nil), tostring(plate ~= nil),
		not plate and "none" or not ok and "error" or Kit.IsSecret(x) and "secret" or tostring(x),
		tostring(PlateOf(SOFT) ~= nil))
	if #list > 30 then
		table.remove(list, 1)
	end
end
--@end-do-not-package@

-- At login.
function Kill.Setup()
	driver = CreateFrame("Frame", nil, UIParent)
	driver:Hide()
	driver:SetScript("OnUpdate", Draw)
	watch = CreateFrame("Frame", nil, UIParent)
	local wait = 0
	watch:SetScript("OnUpdate", function(_, dt)
		wait = wait - (dt or 0)
		if wait <= 0 then
			wait = LOOK
			Look()
		end
	end)
	Kill.Apply()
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
	-- An event that names the dead.
	local function Named(event, guid)
		local unit = On() and UnitOf(guid)
		--@do-not-package@
		if On() then
			Note(event, unit)
		end
		--@end-do-not-package@
		if unit then
			Died(unit)
		end
	end
	ns.On("UNIT_DIED", function(event, guid)
		Named(event, guid)
	end)
	ns.On("PARTY_KILL", function(event, _, guid)
		Named(event, guid)
	end)
	-- Only creatures seen alive count, or walking away from an old corpse would light it up.
	ns.On("NAME_PLATE_UNIT_ADDED", function(_, unit)
		alive[unit] = not Yes(_G.UnitIsDead, unit) and IdOf(unit) or nil
	end)
	ns.On("NAME_PLATE_UNIT_REMOVED", function(event, unit)
		if On() and alive[unit] and alive[unit] == IdOf(unit) then
			--@do-not-package@
			if Yes(_G.UnitIsDead, unit) then
				Note(event, unit)
			end
			--@end-do-not-package@
			Died(unit) -- the nameplate may go before the game says that it died
		end
		alive[unit] = nil
	end)
	ns.On("PLAYER_ENTERING_WORLD", function()
		alive, done = {}, {}
	end)
end
