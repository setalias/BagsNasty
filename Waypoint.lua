-- Waypoint: points you at the NPC (or the summoned creature) the hovered item's tooltip names.
--   Key Bindings > AddOns > Bags Nasty: press the key while hovering an item.
--   /bn way: the same for the last item you hovered (works in a macro).
-- Uses TomTom's arrow when TomTom is installed, otherwise the game's own map pin.

local _, ns = ...

local Waypoint = {}
ns.Waypoint = Waypoint

BINDING_HEADER_BAGSNASTY = "Bags Nasty"
BINDING_NAME_BAGSNASTY_WAYPOINT = "Waypoint to the hovered item's NPC"

local function InCombat()
	return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

-- Where the item's tooltip points: { title, zone, zoneID, x, y } or nil, plus why not.
function Waypoint.Target(itemID)
	local result = itemID and ns.Assess.ForItem(itemID)
	if not result or not result.action then
		return nil, "Bags Nasty has no location for that item."
	end
	-- Who takes it in, unless the item only leads to the quest (a piece or a summoning item).
	local t = result.turnin
	if t and t.name and ns.Assess.TurninLine(result) then
		if not (t.x and t.zoneID) then
			return nil, ("%s has no map location (inside an instance?)."):format(t.name)
		end
		return { title = t.name, zone = t.zone, zoneID = t.zoneID, x = t.x, y = t.y }
	end
	-- What it summons, or what the item it makes summons.
	local QD = ns.QuestData
	local summon = QD.Summon(itemID) or QD.Summon(QD.Product(itemID) or 0)
	local who = summon and summon.npc and QD.Creature(summon.npc)
	if who then
		if not (who.x and who.zoneID) then
			return nil, ("%s has no map location (inside an instance?)."):format(who.name)
		end
		return { title = who.name, zone = who.zone, zoneID = who.zoneID, x = who.x, y = who.y }
	end
	return nil, "Bags Nasty has no location for that item."
end

local function Native(mapID, x, y)
	local M, S, P = C_Map, C_SuperTrack, UiMapPoint
	if type(M) ~= "table" or type(M.SetUserWaypoint) ~= "function" or type(P) ~= "table" then
		return false
	end
	if type(M.CanSetUserWaypointOnMap) == "function" and not M.CanSetUserWaypointOnMap(mapID) then
		return false
	end
	local ok = pcall(function()
		M.SetUserWaypoint(P.CreateFromCoordinates(mapID, x / 100, y / 100))
		if type(S) == "table" and type(S.SetSuperTrackedUserWaypoint) == "function" then
			S.SetSuperTrackedUserWaypoint(true)
		end
	end)
	return ok
end

local function WithTomTom(mapID, x, y, title)
	local tt = _G.TomTom
	if type(tt) ~= "table" or type(tt.AddWaypoint) ~= "function" then
		return false
	end
	return (pcall(tt.AddWaypoint, tt, mapID, x / 100, y / 100, { title = title, from = "Bags Nasty" }))
end

-- Set a waypoint for an item. Returns true when one was set; says what happened in chat.
function Waypoint.ForItem(itemID)
	if InCombat() then
		ns.Print("Waypoints wait until combat ends.")
		return false
	end
	if not itemID then
		ns.Print("Hover an item first.")
		return false
	end
	local target, why = Waypoint.Target(itemID)
	if not target then
		ns.Print(why)
		return false
	end
	local mapID = ns.QuestData.UiMapID(target.zoneID)
	local place = ("%s, %s %.1f, %.1f"):format(target.title, target.zone or "?", target.x, target.y)
	if not mapID then
		ns.Print(("No map for %s. Head there yourself."):format(ns.EscapeText(place)))
		return false
	end
	local how = WithTomTom(mapID, target.x, target.y, target.title) and "TomTom"
		or Native(mapID, target.x, target.y) and "map pin"
	if not how then
		ns.Print(("The game would not take a waypoint for %s."):format(ns.EscapeText(place)))
		return false
	end
	ns.Print(("Waypoint set (%s): %s"):format(how, ns.EscapeText(place)))
	return true
end

-- The key binding (Bindings.xml) and /bn way: the item under the mouse, or the last one hovered.
function BagsNasty_Waypoint()
	Waypoint.ForItem(ns.Tooltip and ns.Tooltip.lastItemID)
end
