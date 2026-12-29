-- Waypoint: points you at the NPC (or the summoned creature) the hovered item's tooltip names.
--   The waypoint key (Settings > Waypoint): press it while an item tooltip is showing. It only
--   listens while you hover an item, out of combat; the rest of the time the key does its usual
--   job, because every other key press is passed on to the game.
--   /bn way: the same for the last item you hovered (works in a macro).
--   The first time an item is hovered that can be handed in right here, a small card names the
--   key, once per account (/bn tip shows it again).
-- Uses TomTom's arrow when TomTom is installed, otherwise the game's own map pin.

local _, ns = ...
local L = ns.L

local Waypoint = {}
ns.Waypoint = Waypoint


-- Where the item's tooltip points: { title, zone, zoneID, x, y } or nil, plus why not.
function Waypoint.Target(itemID)
	local result = itemID and ns.Assess.ForItem(itemID)
	if not result or not result.action then
		return nil, L["BagsNasty has no location for that item."]
	end
	-- Who takes it in, unless the item only leads to the quest (a piece or a summoning item).
	local t = ns.QuestData.Here(result.turnin)
	if t and t.name and ns.Assess.TurninLine(result) then
		if not (t.x and t.zoneID) then
			return nil, L["%s has no map location (inside an instance?)."]:format(t.name)
		end
		return { title = t.name, zone = t.zone, zoneID = t.zoneID, x = t.x, y = t.y, place = t }
	end
	-- What it summons, or what the item it makes summons.
	local QD = ns.QuestData
	local summon = QD.Summon(itemID) or QD.Summon(QD.Product(itemID) or 0)
	local who = summon and summon.npc and QD.Here(QD.Creature(summon.npc))
	if who then
		if not (who.x and who.zoneID) then
			return nil, L["%s has no map location (inside an instance?)."]:format(who.name)
		end
		return { title = who.name, zone = who.zone, zoneID = who.zoneID, x = who.x, y = who.y, place = who }
	end
	return nil, L["BagsNasty has no location for that item."]
end

-- Sets the game's own map pin and tracks it. Returns true when it worked.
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

-- Sets a TomTom waypoint. Returns true when it worked.
local function WithTomTom(mapID, x, y, title)
	local tt = _G.TomTom
	if type(tt) ~= "table" or type(tt.AddWaypoint) ~= "function" then
		return false
	end
	return (pcall(tt.AddWaypoint, tt, mapID, x / 100, y / 100, { title = title, from = "BagsNasty" }))
end

-- What to know about the point, after the chat line: it walks, it stands in several spots or
-- several zones. "" when the point is exact.
function Waypoint.Hint(t)
	local out = ""
	if type(t) ~= "table" then
		return out
	end
	if t.patrols then
		out = out .. " " .. L["It walks a path, so this is the middle of it: look around."]
	end
	if t.spotCount and not t.nearest then
		out = out .. " " .. L["It stands in %d spots: this is one. Set it again in %s for the nearest."]
			:format(t.spotCount, ns.EscapeText(t.zone or L["that zone"]))
	end
	if t.alsoIn then
		out = out .. " " .. L["It is also in %s."]:format(ns.EscapeText(t.alsoIn))
	elseif (t.alsoCount or 0) > 1 then
		out = out .. " " .. L["It is also in %d other zones: set it again there for that one."]:format(t.alsoCount)
	end
	return out
end

-- Set a waypoint for an item. Returns true when one was set; says what happened in chat.
function Waypoint.ForItem(itemID)
	if ns.InCombat() then
		ns.Print(L["Waypoints wait until combat ends."])
		return false
	end
	if not itemID then
		ns.Print(L["Hover an item first."])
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
		ns.Print(L["No map for %s. Head there yourself."]:format(ns.EscapeText(place)))
		return false
	end
	local how = WithTomTom(mapID, target.x, target.y, target.title) and "TomTom"
		or Native(mapID, target.x, target.y) and L["map pin"]
	if not how then
		ns.Print(L["The game would not take a waypoint for %s."]:format(ns.EscapeText(place)))
		return false
	end
	ns.Print(L["Waypoint set (%s): %s.%s"]:format(how, ns.EscapeText(place), Waypoint.Hint(target.place)))
	Waypoint.CloseTip() -- they know how now
	return true
end

-- /bn way: the item under the mouse, or the last one hovered.
function BagsNasty_Waypoint()
	Waypoint.ForItem(ns.Tooltip and ns.Tooltip.lastItemID)
end

-- ----------------------------------------------------------------- the waypoint key

local MODIFIERS = { LALT = "ALT", RALT = "ALT", LCTRL = "CTRL", RCTRL = "CTRL", LSHIFT = "SHIFT", RSHIFT = "SHIFT" }
local NAMES = { ALT = L["Alt"], CTRL = L["Ctrl"], SHIFT = L["Shift"],
	BUTTON1 = L["Left click"], BUTTON2 = L["Right click"], BUTTON3 = L["Middle click"],
	MOUSEWHEELUP = L["Wheel up"], MOUSEWHEELDOWN = L["Wheel down"] }
Waypoint.MODIFIERS = MODIFIERS

-- Mouse buttons, as click handlers and GLOBAL_MOUSE_DOWN name them, to binding names.
local BUTTONS = { LeftButton = "BUTTON1", RightButton = "BUTTON2", MiddleButton = "BUTTON3" }
Waypoint.BUTTONS = BUTTONS

-- Mouse buttons and the wheel by themselves, for a key that may be one: "BUTTON4", "SHIFT-MOUSEWHEELUP". The left
-- and right button are never one. what: the button as click handlers name it, or 1 or -1 for the wheel.
function Waypoint.MouseCombo(what)
	if type(what) == "number" then
		return Waypoint.Combo(what > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
	end
	local n = what == "MiddleButton" and "3" or type(what) == "string" and what:match("^Button(%d+)$")
	return n and Waypoint.Combo("BUTTON" .. n) or nil
end

-- A mouse click as a combo, only with a modifier held ("ALT-BUTTON1"). A bare click is never a key.
function Waypoint.ClickCombo(button)
	local name = BUTTONS[button]
	if not name then
		return nil
	end
	local combo = Waypoint.Combo(name)
	if combo == name then
		return nil
	end
	return combo
end

-- True for a mouse combo ("ALT-BUTTON1").
local function IsClick(combo)
	return type(combo) == "string" and combo:find("BUTTON%d$") ~= nil
end
Waypoint.IsClick = IsClick

-- True when a modifier check (IsAltKeyDown...) says the key is held.
local function Down(fn)
	return type(fn) == "function" and fn() == true
end

-- A key press as one name: "W", "ALT-W", "CTRL-SHIFT-Q", or a modifier on its own ("ALT").
function Waypoint.Combo(key)
	if MODIFIERS[key] then
		return MODIFIERS[key]
	end
	local prefix = ""
	if Down(IsAltKeyDown) then
		prefix = prefix .. "ALT-"
	end
	if Down(IsControlKeyDown) then
		prefix = prefix .. "CTRL-"
	end
	if Down(IsShiftKeyDown) then
		prefix = prefix .. "SHIFT-"
	end
	return prefix .. key
end

-- "Alt + W" for people; "Off" when there is no key.
function Waypoint.Label(combo)
	if type(combo) ~= "string" or combo == "" then
		return L["Off"]
	end
	local parts = {}
	for part in combo:gmatch("[^-]+") do
		local side = part:match("^BUTTON(%d+)$")
		parts[#parts + 1] = NAMES[part] or side and L["Mouse %d"]:format(tonumber(side)) or part
	end
	return table.concat(parts, " + ")
end

-- Keys that cannot be the waypoint key: Escape closes things, and the rest are not real keys.
Waypoint.REFUSED = { ESCAPE = true, PRINTSCREEN = true, UNKNOWN = true }

local listener
local hooked = {}

-- Stops listening for the key: the tooltip is gone.
local function Stop()
	if listener then
		listener.itemID = nil
		listener.tooltip = nil
		listener:EnableKeyboard(false)
		listener:UnregisterEvent("GLOBAL_MOUSE_DOWN")
		listener:Hide()
	end
end
Waypoint.Stop = Stop

-- True while the waypoint key is being listened for on this item (its tooltip is up), so a
-- click with that key is already taken care of.
function Waypoint.Armed(itemID)
	return listener ~= nil and listener.itemID ~= nil and listener.itemID == itemID and listener:IsShown() == true
end

-- The item a tooltip shows right now, or nil once it shows something else.
local function ShownItem(tooltip)
	if type(tooltip.GetItem) ~= "function" then
		return listener and listener.itemID
	end
	local ok, _, link, id = pcall(tooltip.GetItem, tooltip)
	if not ok then
		return nil
	end
	id = ns.Number(id)
	if not id and type(link) == "string" then
		id = tonumber(link:match("item:(%d+)"))
	end
	return id
end

-- ----------------------------------------------------------------- the one-time tip

local GOLD = "|cfff2c259"
local TIP_DELAY = 0.4 -- seconds the mouse rests on the item first, so sweeping the bags shows nothing
local tip, tipWaiting

-- The tip's two lines, naming the player's own waypoint key.
function Waypoint.TipLines()
	local key = ns.db.wayKey or ns.DEFAULTS.wayKey
	local how = IsClick(key) and L["%s it to mark the spot on your map"]
		or L["Press %s while hovering it to mark the spot on your map"]
	return {
		L["You can %sturn in|r this quest item in this zone"]:format(GOLD),
		how:format(GOLD .. Waypoint.Label(key) .. "|r"),
	}
end

-- Shows the tip and remembers it was seen (account-wide).
function Waypoint.ShowTip()
	ns.db.wayTipSeen = true
	local lines = Waypoint.TipLines()
	tip = ns.Welcome.Card({ name = "BagsNastyWaypointTip", lines = lines, fade = true, links = {
		{ L["open settings"], function()
			tip:Hide()
			ns.Options.Open("turnins")
		end },
	} })
	for i, text in ipairs(lines) do
		tip.lines[i]:SetText(text) -- the key may have changed since the card was built
	end
end

-- Closes the tip if it is up.
function Waypoint.CloseTip()
	if tip and tip:IsShown() then
		tip.Close()
	end
end

-- True when hovering this item should show the tip: never seen, the key is on, the item can be
-- handed in now in this zone, and the key would really mark that NPC.
function Waypoint.TipDue(itemID)
	local db = ns.db
	if not db or db.wayTipSeen or not db.wayKey or ns.InCombat() or ns.Welcome.Showing() then
		return false
	end
	local a = ns.snapshot and ns.snapshot.assessment
	local result = a and a.byItem[itemID]
	if not result or result.readyTurnin == nil or result.readyTurnin.fromBank
		or not ns.Overlay.ReadyHere(result) or not ns.Assess.TurninReady(result) then
		return false
	end
	local target = Waypoint.Target(itemID)
	return target ~= nil and ns.QuestData.UiMapID(target.zoneID) ~= nil
end

-- An item is hovered: shows the tip if it is due and the mouse is still there a moment later.
local function OfferTip(itemID)
	if tipWaiting or ns.db.wayTipSeen or not Waypoint.TipDue(itemID) then
		return
	end
	tipWaiting = true
	C_Timer.After(TIP_DELAY, function()
		tipWaiting = nil
		if Waypoint.Armed(itemID) and Waypoint.TipDue(itemID) then
			Waypoint.ShowTip()
		end
	end)
end

-- Called for every item tooltip, from any addon's tooltip (bag addons do not all use GameTooltip).
-- Listens for the waypoint key while that tooltip stays up on an item.
function Waypoint.Watch(tooltip, itemID)
	local key = ns.db and ns.db.wayKey
	if not key or not listener or type(tooltip) ~= "table" then
		return
	end
	if ns.InCombat() or tooltip == _G.ItemRefTooltip then
		return
	end
	if not hooked[tooltip] and type(tooltip.HookScript) == "function" then
		hooked[tooltip] = true
		tooltip:HookScript("OnHide", function(self)
			if listener and listener.tooltip == self then
				Stop()
			end
		end)
	end
	if listener.itemID ~= itemID then
		ns.Debug(("Waypoint key armed for item %s (%s)."):format(tostring(itemID), Waypoint.Label(key)))
	end
	listener.itemID = itemID
	listener.tooltip = tooltip
	listener.elapsed = 0
	listener:Show()
	if IsClick(key) then
		-- The click still reaches whatever is under the mouse; we only hear about it.
		listener:RegisterEvent("GLOBAL_MOUSE_DOWN")
	else
		listener:EnableKeyboard(true)
	end
	OfferTip(itemID)
end

-- Checks the hovered tooltip a few times a second: gone, in combat, or no longer an item stops.
local CHECK_EVERY = 0.1

-- Keeps listening only while an item tooltip is up and out of combat.
function Waypoint.Check()
	local tooltip = listener and listener.tooltip
	if not tooltip or ns.InCombat() or type(tooltip.IsShown) ~= "function" or not tooltip:IsShown() then
		Stop()
		return
	end
	local id = ShownItem(tooltip)
	if not id then
		Stop()
	elseif id ~= listener.itemID then
		listener.itemID = id
	end
end

-- At login: the hidden frame that hears the waypoint key while a tooltip is up.
function Waypoint.Setup()
	if listener or type(CreateFrame) ~= "function" then
		return
	end
	listener = CreateFrame("Frame", "BagsNastyWaypointKey", UIParent)
	-- Keys reach higher frames first; sit above bag windows so the key is heard.
	listener:SetFrameStrata("FULLSCREEN_DIALOG")
	listener:Hide()
	listener:SetScript("OnKeyDown", function(self, key)
		local combo = Waypoint.Combo(key)
		local hit = self.itemID and not ns.InCombat() and combo == ns.db.wayKey
		if not ns.InCombat() then
			-- restricted-ok: only out of combat; every key but the waypoint key goes on to the game.
			self:SetPropagateKeyboardInput(not hit)
		end
		ns.Debug(("Waypoint key heard %s, want %s."):format(combo, tostring(ns.db.wayKey)))
		if hit then
			Waypoint.ForItem(self.itemID)
		end
	end)
	listener:SetScript("OnEvent", function(self, _, button)
		local combo = Waypoint.ClickCombo(button)
		ns.Debug(("Waypoint click heard %s, want %s."):format(tostring(combo), tostring(ns.db.wayKey)))
		if self.itemID and not ns.InCombat() and combo == ns.db.wayKey then
			Waypoint.ForItem(self.itemID)
		end
	end)
	-- Setting a key script turns keyboard input on. Keep it off until an item is hovered.
	Stop()
	listener:SetScript("OnUpdate", function(self, elapsed)
		self.elapsed = (self.elapsed or 0) + (elapsed or 0)
		if self.elapsed >= CHECK_EVERY then
			self.elapsed = 0
			Waypoint.Check()
		end
	end)
	ns.On("PLAYER_REGEN_DISABLED", Stop)
end
