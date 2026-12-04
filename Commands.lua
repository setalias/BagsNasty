-- Slash commands. Each command has one job.
--   /bn            short summary of your bags and quest log
--   /bn export     inventory and quest log as copyable text
--   /bn diag       what the client and optional addons answered
--   /bn debug on|off
--   /bn help

local _, ns = ...

local Commands = {}
ns.Commands = Commands

local function Snapshot()
	return ns.ScanNow("command") or ns.snapshot
end

local function CombatNotice()
	ns.Print("Waiting for combat to end before reading your bags.")
end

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
		ns.Print("Bank: not seen yet. Open your bank once and Bags Nasty will remember it.")
	end
	if snap.pendingItems > 0 then
		ns.Print(("Still loading details for %d items."):format(snap.pendingItems))
	end
	ns.Print("Recommendations are coming in a later version. Type /bn help for commands.")
end

function Commands.Export()
	local snap = Snapshot()
	if not snap then
		CombatNotice()
		return
	end
	ns.Window.Show("Bags Nasty: Export", ns.Export.Full(snap))
end

function Commands.Diag()
	-- Diagnostics still open in combat, from the last scan.
	local snap = ns.ScanNow("diagnostics") or ns.snapshot
	ns.Window.Show("Bags Nasty: Diagnostics", ns.Diagnostics.Report(snap))
end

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

function Commands.Help()
	ns.Print(("version %s. Commands:"):format(ns.Version()))
	ns.Print("/bn - summary of your bags and quest log")
	ns.Print("/bn export - copyable list of your bags, bank and quests")
	ns.Print("/bn diag - what the game and your other addons report, for bug reports")
	ns.Print("/bn debug on|off - extra chat messages for troubleshooting")
end

local ROUTES = {
	[""] = Commands.Summary,
	export = Commands.Export,
	diag = Commands.Diag,
	diagnostics = Commands.Diag,
	debug = Commands.Debug,
	help = Commands.Help,
}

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
function BagsNasty_OnCompartmentClick()
	if ns.db then
		Commands.Export()
	end
end
