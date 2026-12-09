-- Slash commands. Each command has one job.
--   /bn            short summary of your bags and quest log
--   /bn export     verdicts, inventory, bank and quest log as copyable text
--   /bn diag       what the client and optional addons answered
--   /bn log        swaps, sales and errors as copyable text (/bn log clear)
--   /bn way        waypoint to the NPC of the last item hovered
--   /bn keep       always keep the last item hovered (again to undo)
--   /bn report     a short report on the last item hovered, to paste into a bug report
--   /bn welcome    the welcome tour
--   /bn notes      the latest patch notes
--   /bn pack on|off   PackYerBags: offer a swap when bags are full while looting
--   /bn debug on|off
--   /bn help

local _, ns = ...

local Commands = {}
ns.Commands = Commands

-- A fresh scan, or the last one while in combat (nil before the first).
local function Snapshot()
	return ns.ScanNow("command") or ns.snapshot
end

-- Says the bags will be read after combat.
local function CombatNotice()
	ns.Print("Waiting for combat to end before reading your bags.")
end

-- /bn: bag space, quest log, verdict counts and the payoff, in chat.
function Commands.Summary()
	local snap = Snapshot()
	if not snap then
		CombatNotice()
		return
	end
	local cap = snap.capacity
	local quests = snap.questLog and #snap.questLog.quests or 0
	ns.Print(("%d of %d bag slots used, %d free. %d different items. %d quests in your log."):format(
		cap.used,
		cap.total,
		cap.free,
		#snap.groups,
		quests
	))
	local bank = snap.bank
	if bank and bank.status ~= "unseen" then
		ns.Print(("Bank: %d stacks%s."):format(#bank.stacks, bank.status == "live" and "" or " as last seen"))
	else
		ns.Print("Bank: not seen yet. Open your bank once and BagsNasty will remember it.")
	end
	if snap.pendingItems > 0 then
		ns.Print(("Still loading details for %d items."):format(snap.pendingItems))
	end
	local counts = ns.Assess.CountsText(snap)
	if counts then
		ns.Print(("Verdicts: %s. Hover an item for why, or /bn list for the list."):format(counts))
		local payoff = ns.Assess.PayoffText(snap)
		if payoff then
			ns.Print(payoff:sub(1, 1):upper() .. payoff:sub(2) .. ".")
		end
	else
		ns.Print("No verdicts yet. This version judges quest items and grey junk.")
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

-- /bn quests: every quest the character has turned in, by zone, in the copyable window.
function Commands.Quests()
	local snap = Snapshot() or ns.snapshot or {}
	ns.Window.Show("BagsNasty: Completed quests", ns.Export.Completed(snap, ns.QuestData.Completed()))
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
		ns.Print("Log cleared.")
		return
	end
	local log = type(ns.db.log) == "table" and ns.db.log or {}
	local text = #log > 0 and table.concat(log, "\n") or "Nothing logged yet."
	ns.Window.Show(("BagsNasty: Log (%d of %d lines)"):format(#log, ns.LOG_MAX), text)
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
	ns.Print("Debug messages " .. (ns.db.debug and "on." or "off."))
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
	ns.Print("Tooltip verdicts " .. (ns.db.tooltips and "on." or "off."))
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
			ns.Print("Your character is not read yet. Try again in a moment.")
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
		ns.Print("Usage: /bn spec 1 resto, /bn spec 2 enhancement, or /bn spec 2 clear")
		return
	end
	local spec = snap and snap.character and snap.character.specialization
	local active = type(spec) == "table" and spec.group or nil
	for g = 1, 2 do
		local specName, source = ns.SpecName(g, snap)
		ns.Print(("Spec %d%s: %s%s"):format(
			g,
			g == active and " (active)" or "",
			specName and ns.EscapeText(specName) or "unknown",
			source == "talents" and " (from your talents)" or ""
		))
	end
end

-- Always keep the last item hovered, or stop.
function Commands.Keep()
	local itemID = ns.Tooltip and ns.Tooltip.lastItemID
	if not itemID then
		ns.Print("Hover an item first, then /bn keep.")
		return
	end
	local facts = ns.Compat.ItemFacts(itemID)
	ns.Print(ns.Verdicts.ToggleMark(itemID, ns.Assess.ForItem(itemID), facts and facts.name))
end

-- /bn minimap: shows or hides the minimap button.
function Commands.Minimap()
	ns.db.minimapHide = not ns.db.minimapHide
	ns.Options.UpdateMinimap()
	ns.Print("Minimap button " .. (ns.db.minimapHide and "hidden." or "shown."))
end

-- /bn help: every command, in chat.
function Commands.Help()
	ns.Print(("version %s. Commands:"):format(ns.Version()))
	ns.Print("/bn - summary of your bags, quest log and verdicts")
	ns.Print("/bn options - settings window (also right-click the minimap button)")
	ns.Print("/bn list - the verdict list (also the minimap button)")
	ns.Print("/bn export - every verdict, then your bags, bank and quests, as text you can copy")
	ns.Print("/bn quests - every quest you have completed, by zone, as text you can copy")
	ns.Print("/bn way - waypoint for the last item you hovered (or set a key in Settings > Waypoint)")
	ns.Print("/bn keep - always keep the last item you hovered (again to undo)")
	ns.Print("/bn report - a short report on the last item you hovered, to paste into a bug report")
	ns.Print("/bn welcome - the welcome tour again")
	ns.Print("/bn notes - the latest patch notes")
	ns.Print("/bn pack on|off - PackYerBags: offer a swap when your bags are full while looting")
	ns.Print("/bn tooltip on|off - verdict lines on item tooltips")
	ns.Print("/bn spec 1 resto - name a spec slot (/bn spec 2 clear forgets it)")
	ns.Print("/bn minimap - show or hide the minimap button")
	ns.Print("/bn diag - what the game and your other addons report, for bug reports")
	ns.Print("/bn log - swaps, sales and errors, as text you can copy (/bn log clear empties it)")
	ns.Print("/bn debug on|off - extra chat messages for troubleshooting")
end

-- /bn pack on|off: PackYerBags (bundled, or the standalone addon), the full-bags swap window.
function Commands.Pack(arg)
	local P = ns.PackYerBags()
	if not P then
		ns.Print("PackYerBags isn't running.")
		return
	end
	if arg == "on" or arg == "off" then
		P.SetEnabled(arg == "on")
	end
	ns.Print(("PackYerBags is %s. /bn pack on|off changes it."):format(P.Enabled() and "on" or "off"))
end

-- Key Bindings > AddOns > BagsNasty: "PackYerBags: Delete & Loot" (Bindings.xml). A key press
-- counts as the player's own action, like the button.
BINDING_HEADER_BAGSNASTY = "BagsNasty"
BINDING_NAME_BAGSNASTY_PACKCONFIRM = "PackYerBags: Delete & Loot"

-- The key binding in Bindings.xml: press Delete & Loot in the PackYerBags window.
function BagsNasty_PackConfirm()
	local P = ns.PackYerBags()
	if P and P.IsShown() then
		P.Confirm()
	end
end

local ROUTES = {
	[""] = Commands.Summary,
	export = Commands.Export,
	quests = Commands.Quests,
	completed = Commands.Quests,
	diag = Commands.Diag,
	log = Commands.Log,
	diagnostics = Commands.Diag,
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
	pack = Commands.Pack,
	report = function()
		ns.Report.Show()
	end,
	welcome = function()
		ns.Welcome.Show()
	end,
	notes = function()
		if not ns.Welcome.ShowNotes() then
			ns.Print("No patch notes right now.")
		end
	end,
	help = Commands.Help,
}

-- Runs a /bn command line: the first word picks the command, the rest is its argument.
function Commands.Run(input)
	local command, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
	command = (command or ""):lower()
	local route = ROUTES[command]
	if not route then
		ns.Print(("Unknown command \"%s\"."):format(ns.EscapeText(command)))
		Commands.Help()
		return
	end
	route(rest ~= "" and rest:lower() or nil)
end

SLASH_BAGSNASTY1 = "/bn"
SLASH_BAGSNASTY2 = "/bagsnasty"
SlashCmdList.BAGSNASTY = Commands.Run

-- Addon compartment (the addons button by the minimap) opens the export.
