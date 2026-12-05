-- Report: a short, copyable report on one item, for a GitHub issue when a verdict looks wrong.
-- Addons cannot send anything out of the game, so the player pastes it. It lists what Bags
-- Nasty read about the item and why it decided, plus every "always keep" mark (each one is a
-- place where the player disagreed). No character name or realm.

local _, ns = ...

local Report = {}
ns.Report = Report

Report.ISSUES = "https://github.com/setalias/BagsNasty/issues/new"

local function Text(value)
	if value == nil then
		return "?"
	end
	return ns.EscapeText(tostring(value))
end

local function Label(action)
	return action and (ns.Assess.LABELS[action] or action) or "none"
end

-- The stack the player carries, if any (bound state and count come from the bag).
local function Carried(itemID)
	local snap = ns.snapshot
	for _, groups in ipairs({ snap and snap.groups or {}, snap and snap.bank and snap.bank.groups or {} }) do
		for _, group in ipairs(groups) do
			if group.itemID == itemID then
				return group
			end
		end
	end
	return nil
end

-- Every mark as "Name (id): was Trash (QUEST_COMPLETED)".
function Report.MarkLines()
	local lines = {}
	local ids = {}
	for id in pairs(ns.Assess.Marks()) do
		ids[#ids + 1] = id
	end
	table.sort(ids)
	for _, id in ipairs(ids) do
		local m = ns.Assess.Marks()[id]
		lines[#lines + 1] = ("  %s (%d): Bags Nasty said %s%s"):format(Text(m.name or "?"), id, Label(m.was),
			m.why and (" (" .. m.why .. ")") or "")
	end
	return lines
end

-- The report as text. itemID nil: only the header and the marks.
function Report.Build(itemID)
	local snap = ns.snapshot or {}
	local lines = ns.Export.Header(snap, "item report")
	lines[#lines + 1] = ""
	if itemID then
		local facts = ns.Compat.ItemFacts(itemID) or {}
		local group = Carried(itemID)
		local result = ns.Assess.ForItem(itemID)
		lines[#lines + 1] = ("Item: %s (%d)"):format(Text(facts.name), itemID)
		lines[#lines + 1] = ("Type: %s/%s (class %s, subclass %s), quality %s, stack %s"):format(
			Text(facts.typeName), Text(facts.subtypeName), Text(facts.classID), Text(facts.subclassID),
			Text(facts.quality), Text(facts.maxStack))
		local bound = group and group.stacks and group.stacks[1] and group.stacks[1].isBound
		lines[#lines + 1] = ("Carried: %s, bound %s, vendor price %s"):format(
			group and ("x" .. tostring(group.count or "?")) or "no",
			bound == true and "yes" or (bound == false and "no" or "?"),
			ns.Export.Money(facts.sellPrice))
		local tip = ns.Compat.TooltipFacts(itemID)
		if tip then
			lines[#lines + 1] = ("Tooltip: use %s, classes %s, conjured %s, known %s"):format(
				tip.use and ("\"" .. Text(tip.use) .. "\"") or "none", Text(tip.classes or "any"),
				tip.conjured and "yes" or "no", tip.known and "yes" or "no")
		end
		if result then
			local info = ns.Assess.Explain(result, snap, true)
			lines[#lines + 1] = ("Verdict: %s (%s)%s"):format(
				result.unplaced and "none" or Label(result.action),
				Text(result.decidedBy or (result.reasons and result.reasons[1]) or "-"),
				result.auction and ", sell on auction" or "")
			if result.marked then
				lines[#lines + 1] = ("You marked it to always keep. Bags Nasty said %s (%s)."):format(
					Label(result.marked.action), Text(result.marked.decidedBy or "-"))
			end
			lines[#lines + 1] = "Why: " .. ns.Assess.OneLine(info.why)
			for _, extra in ipairs(info.lines) do
				lines[#lines + 1] = "  " .. extra
			end
			if result.reasons and #result.reasons > 1 then
				lines[#lines + 1] = "Reasons: " .. table.concat(result.reasons, ", ")
			end
			for _, q in ipairs(result.quests or {}) do
				lines[#lines + 1] = ("Quest %s: %s, %s, %s%s"):format(Text(q.questID), Text(q.name), Text(q.role),
					Text(q.state), q.questLevel and (", level " .. q.questLevel) or "")
			end
		else
			lines[#lines + 1] = "Verdict: none (Bags Nasty has nothing to say about it)"
		end
		lines[#lines + 1] = ""
		lines[#lines + 1] = "What should it say instead? (write here)"
		lines[#lines + 1] = ""
	end
	local marks = Report.MarkLines()
	if #marks > 0 then
		lines[#lines + 1] = ("Items you marked to always keep (%d):"):format(#marks)
		for _, line in ipairs(marks) do
			lines[#lines + 1] = line
		end
		lines[#lines + 1] = ""
	end
	lines[#lines + 1] = "Paste this into a new issue: " .. Report.ISSUES
	return table.concat(lines, "\n")
end

-- itemID nil: the last item hovered.
function Report.Show(itemID)
	itemID = itemID or (ns.Tooltip and ns.Tooltip.lastItemID)
	if not itemID and next(ns.Assess.Marks()) == nil then
		ns.Print("Hover an item first, then /bn report.")
		return
	end
	ns.Window.Show("Bags Nasty: Report", Report.Build(itemID))
end
