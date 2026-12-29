-- Slash commands. Each command has one job.
--   /bn            the settings window (/bn options does the same)
--   /bn summary    short summary of your bags and quest log
--   /bn export     verdicts, inventory, bank and quest log as copyable text
--   /bn diag       what the client and optional addons answered (dev builds only)
--   /bn log        swaps, sales and errors as copyable text (/bn log clear)
--   /bn way        waypoint to the NPC of the last item hovered
--   /bn keep       always keep the last item hovered (again to undo)
--   /bn sell       always sell the last item hovered (again to undo)
--   /bn welcome    the welcome tour
--   /bn notes      the latest patch notes
--   /bn tip        the waypoint tip again
--   /bn rolls      the loot roll popup's settings
--   /bn loot       the loot key's settings (/bn loot tip: its one-time card again)
--   /bn debug on|off
--   /bn help

local _, ns = ...
local L = ns.L

local Commands = {}
ns.Commands = Commands

-- A fresh scan, or the last one while in combat (nil before the first).
local function Snapshot()
	return ns.ScanNow("command") or ns.snapshot
end

-- Says the bags will be read after combat.
local function CombatNotice()
	ns.Print(L["Waiting for combat to end before reading your bags."])
end

-- /bn summary: bag space, quest log, verdict counts and the payoff, in chat.
function Commands.Summary()
	local snap = Snapshot()
	if not snap then
		CombatNotice()
		return
	end
	local cap = snap.capacity
	local quests = snap.questLog and #snap.questLog.quests or 0
	ns.Print(L["%d of %d bag slots used, %d free. %d different items. %d quests in your log."]:format(
		cap.used,
		cap.total,
		cap.free,
		#snap.groups,
		quests
	))
	local bank = snap.bank
	if bank and bank.status ~= "unseen" then
		ns.Print((bank.status == "live" and L["Bank: %d stacks."] or L["Bank: %d stacks as last seen."]):format(#bank.stacks))
	else
		ns.Print(L["Bank: not seen yet. Open your bank once and BagsNasty will remember it."])
	end
	if snap.pendingItems > 0 then
		ns.Print(L["Still loading details for %d items."]:format(snap.pendingItems))
	end
	local counts = ns.Assess.CountsText(snap)
	if counts then
		ns.Print(L["Verdicts: %s. Hover an item for why, or /bn list for the list."]:format(counts))
		local payoff = ns.Assess.PayoffText(snap)
		if payoff then
			ns.Print(payoff:sub(1, 1):upper() .. payoff:sub(2) .. ".")
		end
	else
		ns.Print(L["No verdicts yet. This version judges quest items and grey junk."])
	end
end

-- /bn export: every verdict, then bags, bank and quests, in the copyable window.
function Commands.Export()
	local snap = Snapshot()
	if not snap then
		CombatNotice()
		return
	end
	ns.Window.Show("BagsNasty: Export", ns.Export.Full(snap))
end

-- /bn gear: what the character wears, then gear in the bags and bank, with SimulationCraft
-- lines, in the copyable window. Equipped items read fine in combat; bags and bank come from the
-- last scan then.
function Commands.Gear()
	local snap = Snapshot() or ns.snapshot or {}
	local Compat = ns.Compat
	local equipped = Compat.EquippedGear()
	for _, piece in ipairs(equipped) do
		piece.item = Compat.ItemFacts(piece.link)
		piece.ilvl = Compat.ItemLevel(piece.link)
	end
	local gear = { name = Compat.PlayerName(), equipped = equipped }
	ns.Window.Show(L["BagsNasty: Gear"], ns.Export.Gear(snap, gear, { Level = Compat.ItemLevel, Gem = Compat.GemName }))
end

-- /bn quests: every quest the character has turned in, by zone, in the copyable window.
function Commands.Quests()
	local snap = Snapshot() or ns.snapshot or {}
	ns.Window.Show(L["BagsNasty: Completed quests"], ns.Export.Completed(snap, ns.QuestData.Completed()))
end

-- /bn diag: what the client and the optional addons answered, in the copyable window.
function Commands.Diag()
	-- Diagnostics still open in combat, from the last scan.
	local snap = ns.ScanNow("diagnostics") or ns.snapshot
	ns.Window.Show("BagsNasty: Diagnostics", ns.Diagnostics.Report(snap))
end

-- /bn log: swaps, sales and errors (at most ns.LOG_MAX lines), in the copyable window.
-- /bn log clear empties it.
function Commands.Log(arg)
	if arg == "clear" then
		ns.db.log, ns.db.logLast = {}, nil
		ns.Print(L["Log cleared."])
		return
	end
	local log = type(ns.db.log) == "table" and ns.db.log or {}
	local text = #log > 0 and table.concat(log, "\n") or L["Nothing logged yet."]
	ns.Window.Show(L["BagsNasty: Log (%d of %d lines)"]:format(#log, ns.LOG_MAX), text)
end

-- /bn debug on|off: extra chat lines for troubleshooting (toggles without an argument).
function Commands.Debug(arg)
	if arg == "on" then
		ns.db.debug = true
	elseif arg == "off" then
		ns.db.debug = false
	else
		ns.db.debug = not ns.db.debug
	end
	ns.Print(ns.db.debug and L["Debug messages on."] or L["Debug messages off."])
end

-- /bn tooltip on|off: verdict lines on item tooltips (toggles without an argument).
function Commands.Tooltip(arg)
	if arg == "on" then
		ns.db.tooltips = true
	elseif arg == "off" then
		ns.db.tooltips = false
	else
		ns.db.tooltips = not ns.db.tooltips
	end
	ns.Print(ns.db.tooltips and L["Tooltip verdicts on."] or L["Tooltip verdicts off."])
end

-- /bn spec              show both spec slots
-- /bn spec 1 resto      name a slot
-- /bn spec 2 clear      forget a slot's name and go back to the talents read
function Commands.Spec(arg)
	local snap = ns.snapshot
	local record = ns.CharRecord(snap and snap.characterKey)
	local group, name = (arg or ""):match("^([12])%s+(.+)$")
	if group then
		if not record then
			ns.Print(L["Your character is not read yet. Try again in a moment."])
			return
		end
		group = tonumber(group)
		record.specNames = record.specNames or {}
		if name == "clear" then
			record.specNames[group] = nil
		else
			record.specNames[group] = name:sub(1, 1):upper() .. name:sub(2)
		end
	elseif arg and arg ~= "" then
		ns.Print(L["Usage: /bn spec 1 resto, /bn spec 2 enhancement, or /bn spec 2 clear"])
		return
	end
	local spec = snap and snap.character and snap.character.specialization
	local active = type(spec) == "table" and spec.group or nil
	for g = 1, 2 do
		local specName, source = ns.SpecName(g, snap)
		ns.Print(L["Spec %d%s: %s%s"]:format(
			g,
			g == active and L[" (active)"] or "",
			specName and ns.EscapeText(specName) or L["unknown"],
			source == "talents" and L[" (from your talents)"] or ""
		))
	end
end

-- Always keep the last item hovered, or stop.
function Commands.Keep()
	local itemID = ns.Tooltip and ns.Tooltip.lastItemID
	if not itemID then
		ns.Print(L["Hover an item first, then /bn keep."])
		return
	end
	local facts = ns.Compat.ItemFacts(itemID)
	ns.Print(ns.Verdicts.ToggleMark(itemID, ns.Assess.ForItem(itemID), facts and facts.name))
end

-- Always sell the last item hovered, or stop. Only items a vendor pays for.
function Commands.Sell()
	local itemID = ns.Tooltip and ns.Tooltip.lastItemID
	if not itemID then
		ns.Print(L["Hover an item first, then /bn sell."])
		return
	end
	local facts = ns.Compat.ItemFacts(itemID)
	local name = facts and facts.name
	if not ns.Assess.SellMarked(itemID) and (not facts or (facts.sellPrice or 0) <= 0) then
		ns.Print((L["Vendors pay nothing for %s."]):format(ns.EscapeText(name or L["item %d"]:format(itemID))))
		return
	end
	ns.Print(ns.Verdicts.ToggleSellMark(itemID, ns.Assess.ForItem(itemID), name))
end

-- /bn minimap: shows or hides the minimap button.
function Commands.Minimap()
	ns.db.minimapHide = not ns.db.minimapHide
	ns.Options.UpdateMinimap()
	ns.Print(ns.db.minimapHide and L["Minimap button hidden."] or L["Minimap button shown."])
end

-- /bn help: every command, in chat.
function Commands.Help()
	ns.Print(L["version %s. Commands:"]:format(ns.Version()))
	ns.Print(L["/bn - settings window (also click the minimap button)"])
	ns.Print(L["/bn summary - summary of your bags, quest log and verdicts"])
	ns.Print(L["/bn list - the verdict list (also the minimap button)"])
	ns.Print(L["/bn export - every verdict, then your bags, bank and quests, as text you can copy"])
	ns.Print(L["/bn quests - every quest you have completed, by zone, as text you can copy"])
	ns.Print(L["/bn gear - your equipped gear, then gear in your bags and bank, as text you can copy"])
	ns.Print(L["/bn way - waypoint for the last item you hovered (or set a key in Settings > Turn-ins)"])
	ns.Print(L["/bn keep - always keep the last item you hovered (again to undo)"])
	ns.Print(L["/bn sell - always sell the last item you hovered (again to undo)"])
	ns.Print(L["/bn welcome - the welcome tour again"])
	ns.Print(L["/bn notes - the latest patch notes"])
	ns.Print(L["/bn tip - the waypoint tip again"])
	ns.Print(L["/bn rolls - the loot roll popup's settings"])
	ns.Print(L["/bn loot - the loot key's settings"])
	ns.Print(L["/bn tooltip on|off - verdict lines on item tooltips"])
	ns.Print(L["/bn spec 1 resto - name a spec slot (/bn spec 2 clear forgets it)"])
	ns.Print(L["/bn minimap - show or hide the minimap button"])
	ns.Print(L["/bn log - swaps, sales and errors, as text you can copy (/bn log clear empties it)"])
	ns.Print(L["/bn debug on|off - extra chat messages for troubleshooting"])
end

-- Key Bindings > AddOns > BagsNasty: "PackYerBags: Delete & Loot" (Bindings.xml). A key press
-- counts as the player's own action, like the button.
BINDING_HEADER_BAGSNASTY = "BagsNasty"
BINDING_NAME_BAGSNASTY_PACKCONFIRM = L["PackYerBags: Delete & Loot"]

-- The key binding in Bindings.xml: press Delete & Loot in the PackYerBags window.
function BagsNasty_PackConfirm()
	local P = ns.PackYerBags()
	if P and P.IsShown() then
		P.Confirm()
	end
end

local ROUTES = {
	[""] = function()
		ns.Options.Open()
	end,
	summary = Commands.Summary,
	export = Commands.Export,
	quests = Commands.Quests,
	completed = Commands.Quests,
	gear = Commands.Gear,
	diag = ns.Diagnostics and Commands.Diag, -- dev builds only: Diagnostics.lua is not packaged
	log = Commands.Log,
	diagnostics = ns.Diagnostics and Commands.Diag,
	debug = Commands.Debug,
	tooltip = Commands.Tooltip,
	spec = Commands.Spec,
	tooltips = Commands.Tooltip,
	harvest = ns.Harvest and ns.Harvest.Command, -- dev builds only: Harvest.lua is not packaged
	options = function()
		ns.Options.Open()
	end,
	config = function()
		ns.Options.Open()
	end,
	minimap = Commands.Minimap,
	list = function()
		ns.Verdicts.Show()
	end,
	way = function()
		BagsNasty_Waypoint()
	end,
	keep = Commands.Keep,
	sell = Commands.Sell,
	welcome = function()
		ns.Welcome.Show()
	end,
	rolls = function()
		ns.Options.Open("rolls")
	end,
	loot = function(rest)
		if rest == "tip" then
			ns.LootKey.ShowTip()
			return
		end
		--@do-not-package@
		if rest == "last" then
			ns.LootKey.PreviewBack()
			return
		end
		if rest == "snow" then
			ns.LootKey.ShowLookCard()
			return
		end
		if rest == "fresh" then
			ns.LootKey.Fresh()
			return
		end
		--@end-do-not-package@
		ns.Options.Open("lootkey")
	end,
	notes = function()
		if not ns.Welcome.ShowNotes(true) then
			ns.Print(L["No patch notes right now."])
		end
	end,
	tip = function()
		ns.Waypoint.ShowTip()
	end,
	help = Commands.Help,
}

-- Runs a /bn command line: the first word picks the command, the rest is its argument.
function Commands.Run(input)
	if LibStub("ForeverKit-1").IsBlocked() then
		return
	end
	local command, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
	command = (command or ""):lower()
	local route = ROUTES[command]
	if not route then
		ns.Print(L["Unknown command \"%s\"."]:format(ns.EscapeText(command)))
		Commands.Help()
		return
	end
	route(rest ~= "" and rest:lower() or nil)
end

SLASH_BAGSNASTY1 = "/bn"
SLASH_BAGSNASTY2 = "/bagsnasty"
SlashCmdList.BAGSNASTY = Commands.Run

-- Addon compartment (the addons button by the minimap) opens the export.
