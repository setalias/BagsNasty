-- QuestClick: right-click a quest item in your bags and its quest opens in the quest log.
--   An item that starts a quest you have not taken: the game offers the quest, as always.
--   An item a quest in your log asks for (the starter you already used, a piece, a turn-in for
--   a repeatable quest you have taken): the quest log opens on that quest.
-- Items you use (a Use: spell) are left alone: using them is what the click is for. Nothing
-- happens in combat or while a vendor, bank, mailbox or other NPC window is open, where
-- right-click sells, stores or attaches the item.
-- Listens after the game's own C_Container.UseContainerItem, so it works with any bag addon
-- that uses the game's click, and never changes what the click does.

local _, ns = ...

local QuestClick = {}
ns.QuestClick = QuestClick

-- The order the tooltip speaks in, so the quest that opens is the one the tooltip names.
local STATE_ORDER = { "ACTIVE", "SEASONAL", "REPEATABLE", "OPEN", "OUTLEVELED" }

-- True when the item starts one of its quests.
local function Starts(result)
	for _, q in ipairs(result.quests or {}) do
		if q.role == "starts" then
			return true
		end
	end
	return false
end

-- The quest to open for a verdict: the first linked quest in the log, or the log quest whose
-- objective names the item. nil when none is in the log, or when the item has a Use: spell
-- and starts nothing (the click used it). inLog(questID) says whether a quest is in the log.
function QuestClick.QuestFor(result, inLog, hasSpell)
	if type(result) ~= "table" then
		return nil
	end
	if hasSpell and not Starts(result) then
		return nil
	end
	-- The quest itself, then the quest it is a step of (a repeatable hand-in that counts towards
	-- a quest in the log, like the Gorilla Fangs for Stranglethorn Fever).
	local seen = {}
	local function Logged(q)
		for _, id in ipairs({ q.questID, q.stepOf and q.stepOf.questID }) do
			if not seen[id] then
				seen[id] = true
				if inLog(id) then
					return id
				end
			end
		end
		return nil
	end
	for _, wanted in ipairs(STATE_ORDER) do
		for _, q in ipairs(result.quests or {}) do
			local id = q.state == wanted and Logged(q)
			if id then
				return id
			end
		end
	end
	for _, q in ipairs(result.quests or {}) do
		local id = Logged(q)
		if id then
			return id
		end
	end
	local logged = result.logQuest
	if type(logged) == "table" and logged.questID and inLog(logged.questID) then
		return logged.questID
	end
	return nil
end

-- Opens the quest log on a quest. Returns true when it did.
function QuestClick.Open(questID)
	local open = _G.QuestMapFrame_OpenToQuestDetails
	if type(open) == "function" then
		return (pcall(open, questID))
	end
	return false
end

-- NPC windows open now (vendor, bank, mailbox, trade, auction house...), by interaction type.
local interacting = {}

-- True when an NPC window is open, where right-click does something else with the item.
local function Interacting()
	return next(interacting) ~= nil
end

-- True when the game just offered the item's quest (its quest window is up).
local function Offering()
	local f = _G.QuestFrame
	return type(f) == "table" and f.IsShown and f:IsShown() or false
end

-- After the game used the item in bag, slot: opens its quest when that is what the click meant.
function QuestClick.AfterUse(bag, slot)
	if not ns.db or ns.InCombat() or Interacting() then
		return
	end
	local slotItem = ns.Compat.SlotItem(bag, slot)
	local itemID = slotItem and slotItem.itemID
	local result = itemID and ns.Assess.ForItem(itemID)
	if not result then
		return
	end
	local questID = QuestClick.QuestFor(result, ns.Compat.QuestActive, ns.Compat.ItemSpell(itemID) ~= nil)
	if not questID then
		return
	end
	-- Next frame: the click finishes first, and a quest the game just offered stays on top.
	C_Timer.After(0, function()
		if not ns.InCombat() and not Offering() then
			QuestClick.Open(questID)
		end
	end)
end

-- Hooks the game's item use and tracks NPC windows. Called once at login.
function QuestClick.Setup()
	ns.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(_, kind)
		interacting[kind or 0] = true
	end)
	ns.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(_, kind)
		interacting[kind or 0] = nil
	end)
	-- Leaving the world closes every window without always saying so.
	ns.On("PLAYER_ENTERING_WORLD", function()
		wipe(interacting)
	end)
	if type(hooksecurefunc) ~= "function" or type(C_Container) ~= "table"
		or type(C_Container.UseContainerItem) ~= "function" then
		return
	end
	hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
		local ok, err = pcall(QuestClick.AfterUse, bag, slot)
		if not ok then
			ns.Fault("quest click: " .. tostring(err))
		end
	end)
end
