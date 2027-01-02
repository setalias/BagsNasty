-- MailPanel: the mail tool's window, a kit panel that opens beside the mailbox's Send Mail tab
-- (or with /fs mail). Top: who gets it. The Alts, Favorites, Friends and Guild tabs list names, a
-- search box narrows them, the star keeps anyone on the Favorites tab for all your characters, and the
-- starred alt used last is picked for you next time. A picked name
-- also lands in the game's own To: box. Under that: what goes. A right-click on a kind (Shift +
-- right-click on an item) routes it: it then always goes to the picked character, and one Send
-- mails every routed character their share.
-- Each kind of thing has a checkbox (ticked, half ticked or empty) and lists its items, unless
-- the arrow at its left folded it shut (remembered); a click
-- on an item marks it "don't send" or picks it alone out of an unticked kind, and that is
-- remembered for the recipient. A right-click on an item asks how many of it this character
-- keeps on hand: only what is over that number goes. The footer's button sends,
-- one letter of twelve after another. The List link beside it opens a small window
-- at the list's side that lists only what goes (remembered open or closed).
--
-- What is listed and what is held back is Mail.lua's call; reading people and sending is
-- MailBox.lua's.

local _, top = ...
local ns = top.FullSend or top -- its own table when built into BagsNasty (Core.lua)

local Kit = LibStub("ForeverKit-1")
local L = ns.L
local C = Kit.COLORS

local Panel = {}
ns.MailPanel = Panel

local NAME = "FullSendMail"
local WIDTH, HEIGHT = 340, 500
local MIN_W, MIN_H, MAX_W, MAX_H = 320, 380, 600, 1000 -- drag-resize limits
local ROW = 20 -- a list row's height at the standard text size; follows the text size (FitRows)
local BASE_ROW, BASE_FONT = 20, 11
local INDENT = 16 -- the fold arrow's column at the left of the items list
local PEOPLE_ROWS = 5 -- names in view before the list scrolls
local TAB_H, SEARCH_H, TO_H, NOTE_H, GAP = 22, 22, 20, 30, 6
local CONFIRM_FOR = 4 -- seconds the Send button waits for its second click (not your own alt)
local STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"
local TABS = {
	{ key = "favs", label = L["Favorites"] },
	{ key = "alts", label = L["Alts"] },
	{ key = "friends", label = L["Friends"] },
	{ key = "guild", label = L["Guild"] },
}

local panel, frame
-- What the window shows now. tab: the people list in view; to: the picked name; toTab: the list
-- it was picked from; search: the typed filter; armed: waiting for the second click.
local state = { tab = "alts" }
Panel.state = state

-- ----------------------------------------------------------------- what to show

-- Makes a text button as wide as its text, so its click area never reaches a neighbor.
local function FitWord(button)
	button:SetWidth(math.ceil(button.label:GetStringWidth() or 30) + 8)
end

-- The first tab, in tab order, that lists anybody (search ignored); Alts when none does.
function Panel.FirstFilledTab()
	local search = state.search
	state.search = nil
	local found
	for _, def in ipairs(TABS) do
		state.tab = def.key
		if #Panel.People() > 0 then
			found = def.key
			break
		end
	end
	state.search = search
	return found or "alts"
end

-- The names of the tab in view, filtered by the search box.
function Panel.People()
	local Box = ns.MailBox
	local lists = {
		alts = Box.Alts,
		-- Favorites: your starred alts first, then the starred friends and guild members.
		favs = function()
			local out, seen = {}, {}
			for _, alt in ipairs(Box.Alts()) do
				if alt.starred then
					out[#out + 1], seen[alt.name] = alt, true
				end
			end
			for _, person in ipairs(ns.Mail.Favorites(Box.Me())) do
				if not seen[person.name] then
					out[#out + 1] = person
				end
			end
			return out
		end,
		friends = Box.Friends,
		guild = Box.Guild,
	}
	local alts = {}
	for _, alt in ipairs(Box.Alts()) do
		alts[alt.name] = alt
	end
	local function From(tab)
		local list = lists[tab]()
		for _, person in ipairs(list) do
			person.tab = tab
			local alt = alts[person.name] -- one star per alt, whichever tab shows it
			if alt then
				person.isAlt, person.starred = true, alt.starred
			end
		end
		return list
	end
	if not state.search or state.search:gsub("%s", "") == "" then
		return From(lists[state.tab] and state.tab or "alts")
	end
	-- Typing searches everyone at once: favorites, then alts, friends and guild, each name once.
	local all, seen = {}, {}
	for _, def in ipairs(TABS) do
		for _, person in ipairs(From(def.key)) do
			if not seen[person.name] then
				seen[person.name] = true
				all[#all + 1] = person
			end
		end
	end
	local found = ns.Mail.Filter(all, state.search)
	if #found == 0 then
		-- Nobody listed matches: a full name typed out can still get mail, and a star keeps it
		-- on Favorites. (The game does not name a Battle.net friend's character while they are
		-- away, so this is how such a friend is reached.)
		local typed = ns.Mail.Typed(state.search, Box.Me())
		if typed then
			found[1] = { name = typed, tab = "favs", typed = true }
		end
	end
	return found
end

-- Enter in the search box: the first name found gets the mail.
function Panel.PickFirst()
	local first = Panel.People()[1]
	if first then
		Panel.PickRecipient(first.name, first.tab)
	end
end

-- True when the name (else the picked one) is one of your own characters.
function Panel.ToAlt(name)
	name = name or state.to
	for _, alt in ipairs(ns.MailBox.Alts()) do
		if alt.name == name then
			return true
		end
	end
	return false
end

-- The key the picked recipient's choices are saved under (Mail.RecipientKey).
local function RecipientKey()
	return ns.Mail.RecipientKey(state.to, ns.MailBox.Me())
end

-- The key this character's own selections are saved under.
local function MyKey()
	return ns.MailBox.Me().key
end

-- The selected kinds for the picked recipient (saved per character and recipient), or none
-- before a pick.
function Panel.Picks()
	if not state.to then
		return {}
	end
	return ns.Mail.PicksFor(RecipientKey(), MyKey())
end

-- The items left out for the picked recipient (saved per recipient).
function Panel.Skips()
	if not state.to then
		return {}
	end
	return ns.Mail.SkipsFor(RecipientKey(), MyKey())
end

-- The numbers this character set for the picked recipient (Mail.NumbersFor; saved per character
-- and recipient).
function Panel.Numbers()
	return ns.Mail.NumbersFor(state.to and RecipientKey() or nil, MyKey())
end

-- What this character keeps on hand when mailing the picked recipient: { [itemID] = n }.
function Panel.Keep()
	return Panel.Numbers().keep
end

-- How many of an item this character sends the picked recipient at a time: { [itemID] = n }.
function Panel.Send()
	return Panel.Numbers().send
end

-- Sets an item's number for this character (nothing, 0 or less: no limit). mode "send": that
-- many go and no more, and an item that was left out goes again. Otherwise that many stay on
-- hand. An item has one number or the other. Returns true when the item was left out before.
function Panel.SetKeep(itemID, n, mode)
	n = tonumber(n)
	n = (n and n >= 1) and math.floor(n) or nil
	if itemID then
		Panel.Keep()[itemID] = mode ~= "send" and n or nil
		Panel.Send()[itemID] = mode == "send" and n or nil
	end
	local added = n ~= nil and mode == "send" and Panel.PutIn(itemID)
	state.keeping, state.keepMode, state.armed = nil, nil, nil
	Panel.Refresh()
	return added
end

-- Selects an item for the picked recipient when it is not going yet. In a kind that is off, it
-- alone goes. An item with a route is left alone: it goes to its own character anyway. Returns
-- true when the item was added.
function Panel.PutIn(itemID)
	if not state.to or not itemID then
		return false
	end
	local found
	for _, cat in ipairs(Panel.Plan().categories) do
		for _, row in ipairs(cat.rows) do
			if row.itemID == itemID then
				if row.route or row.mine or (cat.picked and not row.skipped) then
					return false
				end
				found = found or cat
			end
		end
	end
	if not found then
		return false
	end
	local picks, skips = Panel.Picks(), Panel.Skips()
	if not found.picked then
		picks[found.key] = true
		for _, row in ipairs(found.rows) do
			skips[row.itemID] = true
		end
	end
	skips[itemID] = nil
	return true
end

-- True when the picked recipient is not one of your alts. Money for them is a one-time amount:
-- it is typed for one Send, never saved, and "keep this much, send the rest" is not offered.
function Panel.OneTimeGold()
	return state.to ~= nil and not Panel.ToAlt()
end

-- The money (copper) this character keeps when it mails one of your alts (the rest goes along),
-- or nil when no gold is sent.
function Panel.Gold()
	if Panel.OneTimeGold() then
		return nil
	end
	return MyKey() and tonumber(Panel.Numbers().gold) or nil
end

-- The money (copper) this character sends each time it mails one of your alts (no more than it
-- has), or nil when it keeps an amount instead or sends none. For anyone else: the amount typed
-- for the next Send.
function Panel.GoldSend()
	if Panel.OneTimeGold() then
		return state.gift
	end
	return MyKey() and tonumber(Panel.Numbers().goldSend) or nil
end

-- True when the Send click would also send gold: a recipient is picked and a number is set.
function Panel.SendsGold()
	return (Panel.Gold() ~= nil or Panel.GoldSend() ~= nil) and state.to ~= nil
		and ns.Mail.Complete(state.to, ns.MailBox.Me())
end

-- The money (copper, silver and copper count) that would go now, before postage: the set
-- amount, or what the character has over the kept amount.
function Panel.SpareGold()
	local keep, send, money = Panel.Gold(), Panel.GoldSend(), ns.MailBox.Money()
	if not money then
		return 0
	elseif send then
		return math.min(send, money)
	elseif not keep then
		return 0
	end
	return math.max(money - keep, 0)
end

-- Sets the money amount in copper (nil: no gold is sent). mode "send": that much goes (0:
-- none). Otherwise that much is kept and the rest goes (0: all of it goes). Only your alts take
-- a kept amount; for anyone else it sends nothing.
function Panel.SetGold(copper, mode)
	local n = tonumber(copper)
	if Panel.OneTimeGold() then
		state.gift = (mode == "send" and n and n >= 1) and math.floor(n) or nil
	elseif MyKey() then
		local numbers = Panel.Numbers()
		numbers.gold = (mode ~= "send" and n and n >= 0) and math.floor(n) or nil
		numbers.goldSend = (mode == "send" and n and n >= 1) and math.floor(n) or nil
	end
	state.keeping, state.keepMode, state.armed = nil, nil, nil
	Panel.Refresh()
end

-- A right-click on an item: its row shows a box for its number and the two words keep and send
-- beside it. The gold one says what the number means: keep (that many stay on hand) or send
-- (that many go). mode picks the word; without it, the one the saved number has, else send for
-- an item and keep for the money line. The same click again while the box is open switches the word.
function Panel.EditKeep(itemID, mode)
	if state.keeping and state.keeping ~= itemID then
		Panel.CommitTyping() -- the number being typed on another line is saved first
	end
	if state.keeping == itemID and not mode then
		Panel.SwitchMode() -- the same click again, while its box is open: the other word
		return
	end
	state.keeping = itemID
	if itemID == "gold" then
		state.keepMode = (Panel.OneTimeGold() and "send") or mode or (Panel.GoldSend() and "send") or "keep"
	else
		-- An item opens on send, unless it has a keep number (and no send number) saved.
		local keeps = Panel.Keep()[itemID] and not Panel.Send()[itemID]
		state.keepMode = mode or (keeps and "keep") or "send"
	end
	Panel.Refresh()
end

-- Saves the number still being typed in the box, as Enter would. The Send click does this first,
-- and so does a click elsewhere, so a number typed but not entered is never ignored. text: what
-- was typed (else the box is read). Returns true when a number was being typed.
function Panel.CommitTyping(text)
	local what = state.keeping
	if not what then
		return false
	end
	if what == "gold" then
		-- The three coin boxes (gold, silver, copper), or text such as "70s" or "1g 20s".
		local copper
		if text ~= nil then
			copper = ns.Mail.ParseMoney(text)
		elseif frame and frame.coins then
			copper = ns.Mail.CoinsCopper(frame.coins.g:GetText(), frame.coins.s:GetText(), frame.coins.c:GetText())
		end
		Panel.SetGold(copper, state.keepMode)
		return true
	end
	if text == nil and frame and frame.keepBox then
		text = frame.keepBox:GetText()
	end
	if Panel.SetKeep(what, tonumber(text or ""), state.keepMode) then
		state.added, state.addedAt = what, GetTime()
	end
	return true
end

-- True when a click on an item only finished typing its number: leaving the box has just added
-- the item, so the same click must not take it out again. Asked once per click.
function Panel.ClickAdded(itemID)
	local added = state.added == itemID and GetTime() - state.addedAt < 0.5
	state.added, state.addedAt = nil, nil
	return added
end

-- A click on keep or send beside the number box picks that word. Without a word (Tab in the
-- box): the other one.
function Panel.SwitchMode(mode)
	if state.keeping == "gold" and Panel.OneTimeGold() then
		return -- money for someone who is not your alt only knows send
	elseif state.keeping then
		state.keepMode = mode or (state.keepMode == "send" and "keep" or "send")
		Panel.Refresh()
	end
end

-- What would go now (Mail.Plan), from the last scan.
function Panel.Plan()
	local me = ns.MailBox.Me()
	return ns.Mail.Plan(ns.snapshot, Panel.Picks(), Panel.Skips(), ns.Mail.DB().hidden, Panel.Keep(),
		{ routes = ns.Mail.Routes(me), to = state.to, self = me.full or me.name, send = Panel.Send() })
end

-- A name as the window shows it ("First Surname" on Forever).
local function Shown(name)
	return ns.Mail.Display(name, ns.MailBox.Me())
end

-- Picks who gets the mail, and remembers it for this character.
function Panel.PickRecipient(name, tab)
	if state.keeping and name ~= state.to then
		Panel.CommitTyping() -- a number being typed belongs to the recipient it was typed for
	end
	if name ~= state.to then
		state.gift = nil -- one-time money was meant for the one picked before
	end
	state.to, state.toTab, state.armed = name, tab or state.tab, nil
	local me = ns.MailBox.Me()
	if me.key and name then
		ns.Mail.DB().last[me.key] = { name = name, tab = state.toTab }
	end
	-- The game's own To: box gets the name too, for a letter written by hand.
	local box = _G.SendMailNameEditBox
	if name and type(box) == "table" and box.SetText and ns.Mail.Complete(name, me) then
		box:SetText(ns.Mail.Display(name, me))
	end
	Panel.Refresh()
end

-- A right-click on a kind (key) or Shift + right-click on an item (itemID): from now on it
-- always goes to the picked character. The same click again takes the route off.
function Panel.Route(key, itemID)
	local me = ns.MailBox.Me()
	local routes = ns.Mail.Routes(me)
	local at = itemID and ns.Mail.RouteKey(itemID) or key
	if not at then
		return
	end
	if routes[at] ~= nil and (routes[at] == state.to or not state.to) then
		routes[at] = nil
	elseif state.to and ns.Mail.Complete(state.to, me) then
		routes[at] = ns.Mail.Display(state.to, me)
	end
	state.armed = nil
	Panel.Refresh()
end

-- The star on a friend, guild member or favorite: on or off the Favorites tab.
function Panel.FavClick(person)
	if type(person) == "table" and person.name then
		ns.Mail.ToggleFavorite(ns.MailBox.Me(), person)
		Panel.Refresh()
	end
end

-- Who is picked when the window opens: the starred alt used last, else whoever this character mailed last.
local function DefaultRecipient()
	local me = ns.MailBox.Me()
	local starred = ns.Mail.DefaultAlt(ns.MailBox.Alts(), me)
	if starred then
		state.to, state.toTab = starred.name, "alts"
		return
	end
	local last = me.key and ns.Mail.DB().last[me.key]
	if type(last) == "table" and type(last.name) == "string" then
		state.to, state.toTab = last.name, last.tab or "alts"
		-- Saved by first name only, before the surname was known: the alt's full name now.
		for _, alt in ipairs(ns.MailBox.Alts()) do
			if alt.first == last.name then
				state.to, state.toTab = alt.name, "alts"
			end
		end
	end
end

-- Stars an alt, or takes its star off. Who gets the mail stays as picked; with nobody picked yet,
-- the alt just starred is.
function Panel.StarClick(name)
	local first = name and name:match("^([^%s%-]+)") or name
	if ns.Mail.ToggleAlt(ns.MailBox.Me(), name, first) and not state.to then
		Panel.PickRecipient(name, "alts")
	else
		Panel.Refresh()
	end
end

-- The kind with this key in a plan, or nil.
local function Kind(plan, key)
	for _, cat in ipairs(plan.categories) do
		if cat.key == key then
			return cat
		end
	end
	return nil
end

-- A click on a kind's checkbox or line. Nothing going: tick it (items marked "don't send"
-- before stay out, so it may come back half ticked). Half ticked: everything goes. Everything
-- going: untick it.
function Panel.ToggleCategory(key)
	if not state.to then
		return
	end
	local picks, skips = Panel.Picks(), Panel.Skips()
	local cat = Kind(Panel.Plan(), key)
	if cat and cat.state == "some" then
		for _, row in ipairs(cat.rows) do
			skips[row.itemID] = nil
		end
	elseif cat and cat.picked and cat.state == "none" then
		-- Ticked, but every item was marked "don't send": a click sends them all again.
		for _, row in ipairs(cat.rows) do
			skips[row.itemID] = nil
		end
	else
		picks[key] = not picks[key]
	end
	state.armed = nil
	Panel.Refresh()
end

-- A click on a kind's arrow: folds its items away or shows them again. Remembered. A folded
-- kind still goes when it is ticked.
function Panel.ToggleFold(key)
	ns.Mail.SetFolded(key, not ns.Mail.Folded(key, MyKey()), MyKey())
	Panel.Refresh()
end

-- True when every kind in the list is folded shut (so the button over the list offers to open them).
function Panel.AllFolded(plan)
	for _, cat in ipairs((plan or Panel.Plan()).categories) do
		if not ns.Mail.Folded(cat.key, MyKey()) then
			return false
		end
	end
	return true
end

-- The button over the list: folds every kind shut, or opens them all when all are shut.
function Panel.FoldAll()
	local plan = Panel.Plan()
	local open = Panel.AllFolded(plan)
	for _, cat in ipairs(plan.categories) do
		ns.Mail.SetFolded(cat.key, not open, MyKey())
	end
	Panel.Refresh()
end

-- The Clear word over the list: nothing goes to the picked recipient any more. Every kind and
-- item is unselected and no money goes; the keep and send numbers stay for next time. Routes
-- are left alone (they say so on their own rows).
function Panel.ClearAll()
	if not state.to then
		return
	end
	Panel.CommitTyping()
	local picks, skips = Panel.Picks(), Panel.Skips()
	for key in pairs(picks) do
		picks[key] = false
	end
	for itemID in pairs(skips) do
		skips[itemID] = nil
	end
	local numbers = Panel.Numbers()
	numbers.gold, numbers.goldSend, state.gift = nil, nil, nil
	state.armed = nil
	Panel.Refresh()
end

-- True when the Clear word has something to clear: a kind selected or money set for the picked recipient.
function Panel.CanClear()
	if not state.to then
		return false
	end
	for _, on in pairs(Panel.Picks()) do
		if on then
			return true
		end
	end
	return Panel.Gold() ~= nil or Panel.GoldSend() ~= nil
end

-- A click on an item, remembered for the picked recipient. In a kind where nothing is going:
-- that item alone goes, the kind turns half ticked. Otherwise the item flips between going and
-- "don't send"; when the last one is taken out, the kind is unticked.
function Panel.ToggleRow(itemID)
	if not state.to or not itemID then
		return
	end
	local picks, skips = Panel.Picks(), Panel.Skips()
	local cat
	for _, c in ipairs(Panel.Plan().categories) do
		for _, row in ipairs(c.rows) do
			if row.itemID == itemID then
				cat = c
			end
		end
	end
	if not cat then
		return
	end
	if cat.state == "none" then
		picks[cat.key] = true
		for _, row in ipairs(cat.rows) do
			skips[row.itemID] = row.itemID ~= itemID or nil
		end
	else
		skips[itemID] = not skips[itemID] or nil
		local going = 0
		for _, row in ipairs(cat.rows) do
			going = going + (skips[row.itemID] and 0 or 1)
		end
		if going == 0 then
			-- The last one came out: the kind is off, and a later tick sends all of it.
			picks[cat.key] = false
			for _, row in ipairs(cat.rows) do
				skips[row.itemID] = nil
			end
		end
	end
	state.armed = nil
	Panel.Refresh()
end

-- What the Send button reads and whether it can be pressed: text, enabled.
function Panel.ButtonState(plan)
	local run = ns.MailBox.Job()
	if run then
		if run.pending then
			return (L["Send next letter (%d of %d)"]):format(run.at + 1, run.letters), true
		elseif run.stopping then
			return L["Stopping..."], false
		end
		return L["Stop"], true
	end
	local runs = plan.jobs or {}
	if #runs == 0 and Panel.SendsGold() and Panel.SpareGold() > 0 then
		runs = { { to = state.to } } -- gold alone
	end
	if not ns.MailBox.open then
		return L["Open a mailbox first."], false
	elseif not state.to and #runs == 0 then
		return L["Pick who gets it"], false
	elseif state.to and plan.stacks > 0 and not ns.Mail.Complete(state.to, ns.MailBox.Me()) then
		-- Forever mails to first name and surname only; an alt's surname is learned at its login.
		return (L["Log in to %s once first"]):format(state.to), false
	elseif #runs == 0 then
		return L["Nothing to send."], false
	elseif #runs > 1 then
		-- Routes: several characters each get their share from the one click.
		return (state.armed and L["Click again: send to %d characters"] or L["Send to %d characters"]):format(#runs), true
	elseif state.armed then
		return (L["Click again: send to %s"]):format(Shown(runs[1].to)), true
	end
	return (L["Send to %s"]):format(Shown(runs[1].to)), true
end

-- The line above the footer: the run's progress, how the last run ended, or what would go.
function Panel.NoteText(plan)
	local run = ns.MailBox.Job()
	if run then
		if run.confirming then
			return L["Confirm the letter in the game's own window."]
		end
		return (L["Letter %d of %d to %s..."]):format(math.min(run.at + 1, run.letters), run.letters, Shown(run.to))
	end
	if ns.Others.note then
		return ns.Others.note -- another addon's mail helper was just turned off: said once
	end
	local last = ns.MailBox.last
	local stacks, letters = plan.allStacks or plan.stacks, plan.allLetters or plan.letters
	if last and stacks == 0 then
		return last.text
	end
	local text
	if plan.sendable == 0 then
		text = L["Nothing in your bags to mail."]
	elseif stacks == 0 then
		text = L["Select items to send."]
	elseif letters == 1 then
		text = (L["%d stacks in 1 letter."]):format(stacks)
	else
		text = (L["%d stacks in %d letters."]):format(stacks, letters)
	end
	if last and last.stopped then
		text = last.text .. "\n" .. text
	end
	return text
end

-- True when the note line has news: a run's progress, how the last run ended, or another addon's
-- helper just turned off. Otherwise the line is not shown and the list takes its room.
function Panel.NoteShown(plan)
	if ns.MailBox.Job() or ns.Others.note then
		return true
	end
	local last = ns.MailBox.last
	return last ~= nil and ((plan.allStacks or plan.stacks) == 0 or last.stopped == true)
end

-- How much goes, for the foot of the "what's being sent" window.
function Panel.CountText(plan)
	local stacks, letters = plan.allStacks or plan.stacks, plan.allLetters or plan.letters
	if stacks == 0 then
		return ""
	elseif letters == 1 then
		return (L["%d stacks in 1 letter."]):format(stacks)
	end
	return (L["%d stacks in %d letters."]):format(stacks, letters)
end

-- ----------------------------------------------------------------- what's being sent

local GOING_W, GOING_ROW, GOING_HEAD, GOING_FOOT = 220, 18, 26, 20
local goingFrame -- the "what's being sent" window, built the first time it is opened

-- Exactly what the Send click would mail now, in the list's order: spare gold first, then every
-- item that goes. { { icon, name, quality, count, to (only when routed to someone else), mine
-- (routed to the picked recipient) } }.
function Panel.Going(plan)
	local out = {}
	if Panel.SendsGold() and Panel.SpareGold() > 0 then
		out[#out + 1] = { gold = true, icon = "Interface\\MoneyFrame\\UI-GoldIcon", name = L["Money"],
			count = Panel.SpareGold() }
	end
	for _, cat in ipairs(plan and plan.categories or {}) do
		for _, item in ipairs(cat.rows) do
			local picked = item.mine or (cat.state ~= "none" and not item.skipped)
			if item.stacks > 0 and (item.route or picked) then
				out[#out + 1] = { itemID = item.itemID, icon = item.icon, name = item.name, quality = item.quality,
					count = item.count, to = item.route, mine = item.mine or nil }
			end
		end
	end
	return out
end

-- True when a line of the "what's being sent" window comes out on a click: money, and items
-- selected in the list. A routed item goes by its route, which the list changes, not this window.
function Panel.CanDrop(entry)
	return entry ~= nil and (entry.gold == true or (entry.itemID ~= nil and not entry.to and not entry.mine))
end

-- A click on a line of the "what's being sent" window takes it out: an item is marked
-- "don't send" (as a click on it in the list does), money stops going.
function Panel.Drop(entry)
	if not Panel.CanDrop(entry) or not state.to then
		return
	end
	Panel.CommitTyping()
	if entry.gold then
		Panel.SetGold(nil)
	else
		Panel.ToggleRow(entry.itemID)
	end
end

-- True when the "what's being sent" window is set to show (remembered).
function Panel.GoingOpen()
	return ns.db.mailGoing == true
end

-- The footer's List link opens and closes the "what's being sent" window.
function Panel.ToggleGoing()
	ns.db.mailGoing = not Panel.GoingOpen()
	Panel.Refresh()
end

-- One line of the "what's being sent" window: icon, name with its count, who gets a routed one.
-- A click takes it out (Panel.Drop); the line lights up under the mouse when it can.
local function GoingRow(side, i)
	local row = side.rows[i]
	if row then
		return row
	end
	row = CreateFrame("Button", nil, side.content)
	row:SetHeight(GOING_ROW)
	row:RegisterForClicks("LeftButtonUp")
	row.hover = Kit.Tex(row, C.gold)
	row.hover:SetAllPoints()
	row.hover:SetAlpha(0.12)
	row.hover:Hide()
	row:SetScript("OnEnter", function(self)
		self.hover:SetShown(Panel.CanDrop(self.entry))
		if self.entry and self.entry.itemID then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(self.entry.itemID)
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", function(self)
		self.hover:Hide()
		GameTooltip:Hide()
	end)
	row:SetScript("OnClick", function(self)
		self.hover:Hide()
		GameTooltip:Hide()
		Panel.Drop(self.entry)
	end)
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(GOING_ROW - 4, GOING_ROW - 4)
	row.icon:SetPoint("LEFT", 4, 0)
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	row.aside = Kit.Text(row, 10, C.dim)
	row.aside:SetPoint("RIGHT", -4, 0)
	row.text = Kit.Text(row, 11, C.text)
	row.text:SetPoint("LEFT", GOING_ROW + 4, 0)
	row.text:SetPoint("RIGHT", row.aside, "LEFT", -4, 0)
	row.text:SetJustifyH("LEFT")
	row.text:SetWordWrap(false)
	side.rows[i] = row
	return row
end

-- Builds the "what's being sent" window: a small list that rides at the mail list's side and
-- closes with it. A click on a line takes it out; the X closes it.
local function BuildGoing()
	local side = CreateFrame("Frame", "FullSendGoing", frame)
	side:SetWidth(GOING_W)
	side:SetFrameStrata(frame:GetFrameStrata() or "FULLSCREEN_DIALOG")
	side:EnableMouse(true)
	Kit.Tex(side, C.bg):SetAllPoints()
	Kit.Outline(side, C.border)
	side.title = Kit.Text(side, 12, C.gold)
	side.title:SetPoint("TOPLEFT", 10, -7)
	side.title:SetText(L["What's being sent"])
	local x = CreateFrame("Button", nil, side)
	x:SetSize(GOING_HEAD - 4, GOING_HEAD - 4)
	x:SetPoint("TOPRIGHT", -2, -2)
	x.label = Kit.Text(x, 14, C.dim)
	x.label:SetPoint("CENTER")
	x.label:SetText("x")
	x:SetScript("OnEnter", function(self)
		self.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
	end)
	x:SetScript("OnLeave", function(self)
		self.label:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
	end)
	x:SetScript("OnClick", function()
		Panel.ToggleGoing()
	end)
	local inner = CreateFrame("Frame", nil, side)
	inner:SetPoint("TOPLEFT", 4, -GOING_HEAD)
	inner:SetPoint("BOTTOMRIGHT", -4, GOING_FOOT)
	side.scroll, side.content = Kit.ScrollArea(inner)
	side.count = Kit.Text(side, 10, C.dim)
	side.count:SetPoint("BOTTOMLEFT", 10, 5)
	side.count:SetPoint("BOTTOMRIGHT", -10, 5)
	side.count:SetJustifyH("LEFT")
	side.rows = {}
	side.empty = Kit.Text(side, 10, C.dim)
	side.empty:SetPoint("TOPLEFT", 10, -GOING_HEAD - 4)
	side.empty:SetPoint("TOPRIGHT", -10, -GOING_HEAD - 4)
	side.empty:SetJustifyH("LEFT")
	side.empty:SetText(L["Select items to send."])
	side:Hide()
	goingFrame = side
	return side
end

-- Fills the "what's being sent" window from the plan, or hides it when it is switched off. It
-- is as tall as its lines need, never taller than the mail list, and sits at the list's right
-- unless that would push it off the screen.
local function RenderGoing(plan)
	if not Panel.GoingOpen() then
		if goingFrame then
			goingFrame:Hide()
		end
		return
	end
	local side = goingFrame or BuildGoing()
	local list = Panel.Going(plan)
	for i, entry in ipairs(list) do
		local row = GoingRow(side, i)
		row.entry = entry
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -(i - 1) * GOING_ROW)
		row:SetWidth(GOING_W - 14)
		row.icon:SetTexture(entry.icon or ns.Compat.ItemIcon(entry.itemID))
		if entry.gold then
			row.text:SetText(entry.name .. " " .. Kit.Money(entry.count))
		else
			local name = ns.Compat.QualityCode(entry.quality) .. ns.EscapeText(entry.name) .. "|r"
			row.text:SetText(entry.count > 1 and (name .. " |cffaaaaaax" .. entry.count .. "|r") or name)
		end
		row.aside:SetText(entry.to and (L["to %s"]):format(ns.EscapeText(Shown(entry.to))) or "")
		row:Show()
	end
	for j = #list + 1, #side.rows do
		side.rows[j]:Hide()
		side.rows[j].entry = nil
	end
	side.empty:SetShown(#list == 0)
	side.content:SetWidth(GOING_W - 14)
	side.content:SetHeight(math.max(#list * GOING_ROW, 10))
	side.count:SetText(Panel.CountText(plan))
	local tall = GOING_HEAD + math.max(#list, 2) * GOING_ROW + GOING_FOOT + 4
	side:SetHeight(math.min(tall, math.max(frame:GetHeight() or HEIGHT, 100)))
	local right, screen = frame:GetRight(), UIParent and UIParent:GetWidth()
	side:ClearAllPoints()
	if type(right) == "number" and type(screen) == "number" and right + GOING_W + 4 > screen then
		side:SetPoint("TOPRIGHT", frame, "TOPLEFT", -4, 0)
	else
		side:SetPoint("TOPLEFT", frame, "TOPRIGHT", 4, 0)
	end
	side:Show()
	side.scroll.Update()
end

-- The click on the footer's button: send (twice for anyone who is not your alt), the next
-- letter, or stop.
function Panel.SendClick()
	local Box = ns.MailBox
	local run = Box.Job()
	if run then
		if run.pending then
			Box.Continue()
		else
			Box.Stop()
		end
		return
	end
	Panel.CommitTyping() -- a number typed but not entered counts
	local plan = Panel.Plan()
	local _, enabled = Panel.ButtonState(plan)
	if not enabled then
		return
	end
	local runs = {}
	for i, one in ipairs(plan.jobs) do
		runs[i] = { to = one.to, slots = one.slots, picked = one.picked }
	end
	if Panel.SendsGold() then
		-- Spare gold goes with the picked recipient's letters, or in a letter of its own.
		local last = runs[#runs]
		if not (last and last.picked) then
			last = { to = state.to, slots = {}, picked = true }
			runs[#runs + 1] = last
		end
		last.keepGold = Panel.Gold()
		last.sendGold = Panel.GoldSend()
	end
	local strangers = false -- anyone who is not your own alt wants the second click
	for _, one in ipairs(runs) do
		strangers = strangers or not Panel.ToAlt(one.to)
	end
	if not state.armed and strangers then
		local token = {}
		state.armed = token
		Panel.Refresh()
		C_Timer.After(CONFIRM_FOR, function()
			if state.armed == token then
				state.armed = nil
				Panel.Refresh()
			end
		end)
		return
	end
	state.armed, state.gift = nil, nil -- one-time money goes once
	-- Every routed character in turn, the picked recipient last (Panel.RunNext).
	state.queue = runs
	Panel.RunNext(true)
	Panel.Refresh()
end

-- Starts the next run of a Send click, when the one before ended well. A run that stopped
-- early drops the rest.
function Panel.RunNext(first)
	local Box = ns.MailBox
	if not state.queue or Box.Job() then
		return
	end
	if not first and Box.last and Box.last.stopped then
		state.queue = nil
		return
	end
	local one = table.remove(state.queue, 1)
	if not one then
		state.queue = nil
		return
	end
	if #state.queue == 0 then
		state.queue = nil
	end
	local started, why = Box.Start(one.to, one.slots, one.keepGold, one.sendGold)
	if not started then
		Box.last = { text = why, stopped = true }
		state.queue = nil
	end
end

-- ----------------------------------------------------------------- frames

-- "|cffrrggbb" for a class, or the plain text color.
local function ClassCode(classFile)
	local colors = _G.RAID_CLASS_COLORS
	local c = classFile and type(colors) == "table" and colors[classFile]
	if type(c) == "table" and c.r then
		return ns.ColorCode({ c.r, c.g, c.b })
	end
	return ns.ColorCode(C.text)
end

-- A tab button's look: gold while its list is in view.
local function PaintTabs()
	for _, b in ipairs(frame.tabs) do
		local c = b.key == state.tab and C.gold or C.dim
		b.label:SetTextColor(c[1], c[2], c[3])
	end
end

-- ----------------------------------------------------------------- text size

-- The sizes the header's right-click menu offers, in points, for the names in the two lists.
Panel.FONT_SIZES = { 9, 10, 11, 12, 13, 14, 16, 18 }

-- The list text size in points (the player's pick, else the standard 11).
function Panel.FontSize()
	local n = ns.db and tonumber(ns.db.mailFont) or BASE_FONT
	return math.max(8, math.min(24, math.floor(n)))
end

-- Sets a font string to base points, moved by as much as the list text size is off the standard.
local function Sized(fs, base)
	if type(fs.GetFont) ~= "function" or type(fs.SetFont) ~= "function" then
		return
	end
	local font, _, flags = fs:GetFont()
	fs:SetFont(font or _G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", base + Panel.FontSize() - BASE_FONT, flags or "")
end

-- Row height for the text size now, and the parts of the window that are sized by it.
local function FitRows()
	ROW = math.max(16, BASE_ROW + Panel.FontSize() - BASE_FONT)
	if frame and frame.people then
		frame.people:SetHeight(PEOPLE_ROWS * ROW + 4)
	end
end

-- A people row at the text size now.
local function FitPerson(row)
	row:SetHeight(ROW)
	row.star:SetSize(ROW, ROW)
	Sized(row.name, 11)
	Sized(row.level, 10)
end

-- An item or kind row at the text size now.
local function FitItem(row)
	row:SetHeight(ROW)
	row.icon:SetSize(ROW - 4, ROW - 4)
	row.fold:SetSize(INDENT, ROW)
	Sized(row.text, 11)
	Sized(row.aside, 10)
end

-- Saves the list text size and redraws.
function Panel.SetFontSize(points)
	ns.db.mailFont = tonumber(points) or BASE_FONT
	Panel.Refresh()
end

-- Right-click on the window's header: the text size, by its number. Where the client has no
-- menus, each right-click takes the next size.
function Panel.HeaderMenu(owner)
	local opened = Kit.ContextMenu(owner, function(_, root)
		root:CreateTitle(L["Font size"])
		for _, points in ipairs(Panel.FONT_SIZES) do
			root:CreateRadio(tostring(points), function()
				return Panel.FontSize() == points
			end, function()
				Panel.SetFontSize(points)
			end)
		end
	end)
	if not opened then
		local nextOne = 1
		for i, points in ipairs(Panel.FONT_SIZES) do
			if points == Panel.FontSize() then
				nextOne = i % #Panel.FONT_SIZES + 1
			end
		end
		Panel.SetFontSize(Panel.FONT_SIZES[nextOne])
	end
end

-- A row of the people list, made on first use.
local function PersonRow(i)
	local row = frame.people.rows[i]
	if row then
		return row
	end
	row = CreateFrame("Button", nil, frame.people.content)
	row:SetHeight(ROW)
	row.pick = row:CreateTexture(nil, "BACKGROUND") -- a soft gold wash on the picked name
	row.pick:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.16)
	row.pick:SetAllPoints()
	local glow = row:CreateTexture(nil, "HIGHLIGHT")
	glow:SetColorTexture(1, 0.9, 0.7, 0.07)
	glow:SetAllPoints()
	row.name = Kit.Text(row, 11, C.text)
	row.name:SetPoint("LEFT", 6, 0)
	row.level = Kit.Text(row, 10, C.dim)
	row.level:SetPoint("RIGHT", -26, 0)
	-- The star: gold on a favorite, faint grey on everyone else.
	row.star = CreateFrame("Button", nil, row)
	row.star:SetSize(ROW, ROW)
	row.star:SetPoint("RIGHT", -2, 0)
	row.star.icon = row.star:CreateTexture(nil, "ARTWORK")
	row.star.icon:SetTexture(STAR)
	row.star.icon:SetSize(12, 12)
	row.star.icon:SetPoint("CENTER")
	row.star:SetScript("OnClick", function()
		if row.who and row.who.isAlt then
			Panel.StarClick(row.person)
		else
			Panel.FavClick(row.who)
		end
	end)
	row.star:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(row.who and row.who.isAlt
			and L["Favorite: kept on the Favorites tab. The favorite alt you used last is picked for you at every mailbox."]
			or L["Favorite: kept on the Favorites tab for all your characters."], 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	row.star:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	row:SetScript("OnClick", function()
		Panel.PickRecipient(row.person, row.who and row.who.tab or state.tab)
	end)
	frame.people.rows[i] = row
	return row
end

-- Fills the people list from the tab in view.
local function RenderPeople()
	local list = Panel.People()
	local width = math.max((frame.people:GetWidth() or WIDTH) - 6, 100)
	for i, person in ipairs(list) do
		local row = PersonRow(i)
		FitPerson(row)
		row.person, row.who = person.name, person
		local starred = person.starred
		if not person.isAlt then
			starred = person.fav or ns.Mail.IsFavorite(ns.MailBox.Me(), person.name)
		end
		row:SetWidth(width)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
		local dim = (person.tab == "friends" or person.tab == "guild") and not person.online
		row.name:SetText(ClassCode(person.classFile) .. ns.EscapeText(Shown(person.name)) .. "|r")
		row.name:SetAlpha(dim and 0.55 or 1)
		row.level:SetText(person.level and tostring(person.level) or "")
		row.pick:SetShown(person.name == state.to)
		row.star:Show()
		row.star.icon:SetDesaturated(not starred)
		row.star.icon:SetAlpha(starred and 1 or 0.25)
		row:Show()
	end
	for i = #list + 1, #frame.people.rows do
		frame.people.rows[i]:Hide()
	end
	local empty = ""
	if #list == 0 then
		if state.search and state.search ~= "" then
			empty = L["No name matches."]
		elseif state.tab == "alts" then
			empty = L["No alts yet. Log in to each one once and it shows up here."]
		elseif state.tab == "favs" then
			empty = L["No favorites yet. Star an alt, a friend or a guild member."]
		elseif state.tab == "friends" then
			empty = L["No friends seen online in game yet. Blizzard only names a Battle.net friend's character while they play as visible. Once seen, they stay listed. To mail now, pick from Guild or type a name in Search."] -- luacheck: no max line length
		else
			empty = L["No guild members to show."]
		end
	end
	frame.people.empty:SetText(empty)
	frame.people.content:SetWidth(width)
	frame.people.content:SetHeight(math.max(#list * ROW, 10))
	frame.people.scroll.Update()
end

-- A row of the items list (a kind's heading or an item), made on first use.
local function ItemRow(i)
	local row = frame.items.rows[i]
	if row then
		return row
	end
	row = CreateFrame("Button", nil, frame.items.content)
	row:SetHeight(ROW)
	local glow = row:CreateTexture(nil, "HIGHLIGHT")
	glow:SetColorTexture(1, 0.9, 0.7, 0.07)
	glow:SetAllPoints()
	row.check = Kit.Checkbox(row, function()
		return row.kindState == "all"
	end, function()
		Panel.ToggleCategory(row.kind)
	end, function()
		return state.to ~= nil and not ns.MailBox.Job()
	end)
	row.check:SetSize(14, 14)
	row.check:SetPoint("LEFT", INDENT, 0)
	-- Half ticked (some items of the kind go, some don't): a green bar in the box.
	row.check.some = Kit.Tex(row.check, C.accent, "OVERLAY")
	row.check.some:SetPoint("TOPLEFT", 3, -5)
	row.check.some:SetPoint("BOTTOMRIGHT", -3, 5)
	row.check.some:Hide()
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(ROW - 4, ROW - 4)
	row.icon:SetPoint("LEFT", INDENT + 20, 0)
	row.text = Kit.Text(row, 11, C.text)
	row.text:SetWordWrap(false)
	row.aside = Kit.Text(row, 10, C.dim)
	row.aside:SetPoint("RIGHT", -6, 0)
	row.aside:SetJustifyH("RIGHT")
	-- A kind's fold arrow, at the far left of its heading like a folder tree: down when its
	-- items show, to the right when they are folded away.
	row.fold = CreateFrame("Button", nil, row)
	row.fold:SetSize(INDENT, ROW)
	row.fold:SetPoint("LEFT", 0, 0)
	row.fold.arrow = row.fold:CreateTexture(nil, "ARTWORK")
	row.fold.arrow:SetTexture(Kit.MEDIA .. "chevron")
	row.fold.arrow:SetSize(12, 12)
	row.fold.arrow:SetPoint("CENTER", 1, 0)
	row.fold.arrow:SetVertexColor(C.dim[1], C.dim[2], C.dim[3])
	row.fold:SetScript("OnClick", function()
		if row.kind then
			Panel.ToggleFold(row.kind)
		end
	end)
	row.fold:Hide()
	row:SetScript("OnEnter", function(self)
		if self.itemID then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetItemByID(self.itemID)
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	-- A click anywhere on a kind's line ticks it, like its checkbox; on an item it leaves the
	-- item out or puts it back.
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row:SetScript("OnClick", function(self, button)
		if ns.MailBox.Job() then
			return
		end
		if self.gold then
			Panel.EditKeep("gold")
		elseif button == "RightButton" then
			if self.groupKey and IsShiftKeyDown() then
				Panel.Route(nil, self.itemID)
			elseif self.groupKey then
				Panel.EditKeep(self.itemID)
			elseif self.kind then
				Panel.Route(self.kind)
			end
		elseif self.groupKey then
			if state.keeping == self.itemID then
				Panel.CommitTyping()
			end
			if not Panel.ClickAdded(self.itemID) then
				Panel.ToggleRow(self.itemID)
			end
		elseif self.kind then
			Panel.ToggleCategory(self.kind)
		end
	end)
	frame.items.rows[i] = row
	return row
end

-- True while the item search box over the list holds text.
function Panel.Searching()
	return state.itemSearch ~= nil and state.itemSearch:gsub("%s", "") ~= ""
end

-- The items of a kind the list shows: all of them, or while searching only those whose name
-- holds the typed text (any case), nil when none does and the kind is left out.
function Panel.VisibleRows(cat)
	if not Panel.Searching() then
		return cat.rows
	end
	local want = state.itemSearch:lower():gsub("^%s+", ""):gsub("%s+$", "")
	local out = {}
	for _, item in ipairs(cat.rows) do
		if tostring(item.name or ""):lower():find(want, 1, true) then
			out[#out + 1] = item
		end
	end
	return #out > 0 and out or nil
end

-- Fills the items list: each kind with its checkbox, count and fold button, and its items under
-- it unless it is folded. The items of an unticked kind are dimmed; so is an item left out.
local function RenderItems(plan)
	local width = math.max((frame.items:GetWidth() or WIDTH) - 6, 100)
	local i = 0
	local function Next()
		i = i + 1
		local row = ItemRow(i)
		FitItem(row)
		row:SetWidth(width)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
		row:Show()
		return row
	end
	local keepRow -- the row whose "keep on hand" number is being typed
	if state.to and not Panel.Searching() then
		-- Gold: send a number, or (your own alts only) keep a number and the rest goes with the
		-- Send click.
		local row = Next()
		local keep, send = Panel.Gold(), Panel.GoldSend()
		local on = keep ~= nil or send ~= nil
		row.kind, row.groupKey, row.itemID, row.gold = nil, nil, nil, true
		row.check:Hide()
		row.fold:Hide()
		row.icon:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
		row.icon:SetDesaturated(not on)
		row.icon:Show()
		row.text:ClearAllPoints()
		row.text:SetPoint("LEFT", INDENT + 20 + ROW, 0)
		row.text:SetPoint("RIGHT", row.aside, "LEFT", -6, 0)
		row.text:SetText(on and (L["%s goes"]):format(Kit.Money(Panel.SpareGold())) or L["Gold, silver and copper"])
		row.text:SetAlpha(on and 1 or 0.6)
		row.aside:ClearAllPoints()
		row.aside:SetPoint("RIGHT", -6, 0)
		row.aside:SetText((send and (L["send %s"]):format(ns.Mail.MoneyInput(send)))
			or (keep and (L["keep %s"]):format(ns.Mail.MoneyInput(keep)))
			or L["click to send money"])
		if state.keeping == "gold" then
			keepRow = row
			row.aside:SetText("")
			row.text:SetText("")
		end
	end
	for _, cat in ipairs(plan.categories) do
		local shown = Panel.VisibleRows(cat)
		if shown then
			local head = Next()
			head.kind, head.groupKey, head.itemID, head.kindState, head.gold = cat.key, nil, nil, cat.state, nil
			head.check:Show()
			head.check.Paint()
			head.check.some:SetShown(cat.state == "some")
			head.icon:Hide()
			head.text:ClearAllPoints()
			head.text:SetPoint("LEFT", INDENT + 20, 0)
			head.text:SetPoint("RIGHT", head.aside, "LEFT", -6, 0)
			head.text:SetText(cat.route and (L["%s |cff999999to %s|r"]):format(cat.label, ns.EscapeText(Shown(cat.route)))
				or cat.label)
			head.text:SetAlpha(cat.state ~= "none" and 1 or 0.6)
			local folded = not Panel.Searching() and ns.Mail.Folded(cat.key, MyKey())
			head.aside:ClearAllPoints()
			head.aside:SetPoint("RIGHT", -6, 0)
			head.aside:SetText(tostring(cat.stacks))
			head.fold.arrow:SetRotation(folded and math.pi / 2 or 0)
			head.fold:Show()
			if not folded then
				for _, item in ipairs(shown) do
					local out = item.stacks == 0
						or (not item.route and not item.mine and (item.skipped or cat.state == "none"))
					local row = Next()
					row.kind, row.groupKey, row.itemID, row.gold = nil, item.key, item.itemID, nil
					row.check:Hide()
					row.fold:Hide()
					row.aside:ClearAllPoints()
					row.aside:SetPoint("RIGHT", -6, 0)
					row.icon:SetTexture(item.icon or ns.Compat.ItemIcon(item.itemID))
					row.icon:Show()
					row.icon:SetDesaturated(out)
					row.text:ClearAllPoints()
					row.text:SetPoint("LEFT", INDENT + 20 + ROW, 0)
					row.text:SetPoint("RIGHT", row.aside, "LEFT", -6, 0)
					local name = ns.Compat.QualityCode(item.quality) .. ns.EscapeText(item.name) .. "|r"
					if item.stacks == 0 then
						name = ns.Compat.QualityCode(item.quality) .. ns.EscapeText(item.name) .. "|r"
					elseif item.count > 1 then
						name = name .. " |cffaaaaaax" .. item.count .. "|r"
					end
					row.text:SetText(name)
					row.text:SetAlpha(out and 0.35 or 1)
					local aside = (item.rest and "") or (item.send and (L["send %d"]):format(item.send))
						or (item.keep and (L["keep %d"]):format(item.keep)) or ""
					if cat.state ~= "none" and item.stacks > 0 and (item.skipped or not (item.keep or item.send)) then
						aside = item.skipped and L["don't send"] or (item.held and (L["quest keeps %d"]):format(item.held)) or ""
					end
					if item.stacks > 0 and (item.route or item.mine) and not cat.route then
						-- Routed on its own (a routed kind says so on its heading).
						aside = (L["to %s"]):format(ns.EscapeText(Shown(item.route or state.to)))
					end
					row.aside:SetText(aside)
					if state.keeping == item.itemID and not keepRow then
						keepRow = row
						row.aside:SetText("") -- the words are the buttons beside the box (frame.words)
					end
				end
			end
		end
	end
	for j = i + 1, #frame.items.rows do
		frame.items.rows[j]:Hide()
		frame.items.rows[j].itemID, frame.items.rows[j].groupKey, frame.items.rows[j].kind = nil, nil, nil
	end
	local box, words, coins = frame.keepBox, frame.words, frame.coins
	local money = keepRow ~= nil and state.keeping == "gold"
	words.keep:SetShown(keepRow ~= nil and not (money and Panel.OneTimeGold()))
	words.send:SetShown(keepRow ~= nil)
	if not money then
		coins:Hide()
	end
	if keepRow then
		-- An item takes one number box; money takes three, gold, silver and copper.
		local input = money and coins or box
		if money then
			box:Hide()
		end
		input:SetParent(keepRow)
		input:ClearAllPoints()
		input:SetPoint("RIGHT", keepRow, "RIGHT", -4, 0)
		-- send, then keep, then the box (placed from the right). The one in use is gold, the other dim.
		local at = -((input:GetWidth() or 44) + 6)
		for _, mode in ipairs({ "keep", "send" }) do
			local word = words[mode]
			local color = ((state.keepMode or "keep") == mode) and C.gold or C.dim
			word:SetParent(keepRow)
			word:ClearAllPoints()
			word:SetPoint("RIGHT", keepRow, "RIGHT", at, 0)
			word.label:SetTextColor(color[1], color[2], color[3])
			FitWord(word)
			at = at - (word:GetWidth() or 38)
		end
		if money and not coins:IsShown() then
			local now = state.keepMode == "send" and Panel.GoldSend() or Panel.Gold()
			local g, sv, c = ns.Mail.CoinsOf(now)
			coins.g:SetText(g)
			coins.s:SetText(sv)
			coins.c:SetText(c)
			coins:Show()
			coins.g:SetFocus()
			coins.g:HighlightText()
		elseif not money and not box:IsShown() then
			local now = state.keepMode == "send" and Panel.Send()[state.keeping] or Panel.Keep()[state.keeping]
			box:SetText(now and tostring(now) or "")
			box:Show()
			box:SetFocus()
			box:HighlightText()
		end
	else
		state.keeping, state.keepMode = nil, nil
		box:Hide()
	end
	frame.items.empty:SetShown(i == 0 and Panel.Searching())
	frame.items.content:SetWidth(width)
	frame.items.content:SetHeight(math.max(i * ROW, 10))
	frame.items.scroll.Update()
end

-- A scrolling list inside the body: { scroll, content, rows } on the returned holder frame.
local function List(parent)
	local holder = CreateFrame("Frame", nil, parent)
	Kit.Tex(holder, C.box):SetAllPoints()
	local inner = CreateFrame("Frame", nil, holder)
	inner:SetPoint("TOPLEFT", 2, -2)
	inner:SetPoint("BOTTOMRIGHT", -2, 2)
	holder.scroll, holder.content = Kit.ScrollArea(inner)
	holder.rows = {}
	return holder
end

-- Creates the window: tabs, search box, people, the "To" line, the item search, the items, the note line, and
-- Send and Close in the footer.
local function BuildFrame()
	panel = Kit.NewPanel({
		name = NAME,
		title = L["Send Mail"],
		width = WIDTH,
		height = HEIGHT,
		db = function()
			return ns.db
		end,
		pointKey = "mailPoint",
		sizeKey = "mailSize",
		resize = { MIN_W, MIN_H, MAX_W, MAX_H },
		buttons = {
			{ "", 200, function()
				Panel.SendClick()
			end, primary = true },
			{ L["List"], nil, function()
				Panel.ToggleGoing()
			end },
		},
	})
	frame = panel.frame
	frame.panel = panel
	-- Right-click the header: the text size menu.
	panel.header:SetScript("OnMouseUp", function(self, button)
		if button == "RightButton" then
			Panel.HeaderMenu(self)
		end
	end)
	frame.send = panel.buttons[1]
	-- One footer row: Send fills the left, then the quiet words List and Close at the right.
	local link, close = panel.buttons[2], panel.closeButton
	local bar = Kit.Bar(panel.footer)
	bar:SetPoint("RIGHT", close, "LEFT", -6, 0)
	link:ClearAllPoints()
	link:SetPoint("RIGHT", bar, "LEFT", -6, 0)
	frame.send:ClearAllPoints()
	frame.send:SetPoint("LEFT", 12, 0)
	frame.send:SetPoint("RIGHT", link, "LEFT", -10, 0)
	frame.list = link
	local body = panel.body

	frame.tabs = {}
	local previous
	for i, def in ipairs(TABS) do
		local b = Kit.FlatButton(body, def.label, 70, function()
			state.tab, state.tabChosen = def.key, true
			if def.key == "guild" then
				ns.MailBox.RequestGuild()
			end
			Panel.Refresh()
		end)
		b:SetHeight(TAB_H)
		b.key = def.key
		if previous then
			b:SetPoint("LEFT", previous, "RIGHT", 4, 0)
		else
			b:SetPoint("TOPLEFT")
		end
		frame.tabs[i] = b
		previous = b
	end

	-- The "keep on hand" box: one, moved onto the item row that was right-clicked. Enter saves
	-- (empty or 0: no limit), and so does the Send button or a click elsewhere; Escape leaves the
	-- number as it was.
	local keep = CreateFrame("EditBox", nil, body)
	keep:SetSize(44, ROW - 2)
	keep:SetAutoFocus(false)
	keep:SetNumeric(true)
	keep:SetMaxLetters(5)
	keep:SetFontObject("GameFontHighlightSmall")
	keep:SetJustifyH("CENTER")
	Kit.Tex(keep, C.box):SetAllPoints()
	Kit.Outline(keep, C.accent)
	keep:SetScript("OnEnterPressed", function()
		Panel.CommitTyping()
	end)
	-- The two words beside the box, keep and send: the gold one is in use, a click picks the
	-- other (so does Tab in the box). Once the number is saved the row shows only that one.
	local words = {}
	for mode, text in pairs({ keep = L["keep"], send = L["send"] }) do
		local word = CreateFrame("Button", nil, body)
		word:SetSize(38, ROW - 2)
		word.label = Kit.Text(word, 10, C.dim)
		word.label:SetPoint("CENTER")
		word.label:SetText(text)
		word:SetScript("OnClick", function()
			Panel.SwitchMode(mode)
			if state.keeping == "gold" and frame.coins then
				frame.coins.g:SetFocus()
			else
				keep:SetFocus()
			end
		end)
		word:Hide()
		words[mode] = word
	end
	frame.words = words
	local function Leave()
		if state.keeping then
			state.keeping, state.keepMode = nil, nil
			Panel.Refresh()
		end
	end
	keep:SetScript("OnEscapePressed", Leave)
	-- A click elsewhere saves what was typed, like Enter. Only Escape drops it.
	keep:SetScript("OnEditFocusLost", function()
		for _, word in pairs(words) do
			if word:IsShown() and word:IsMouseOver() == true then
				return -- the click on the word comes next
			end
		end
		Panel.CommitTyping()
	end)
	keep:SetScript("OnTabPressed", function()
		Panel.SwitchMode()
	end)
	keep:Hide()
	frame.keepBox = keep

	-- Money: three boxes like the game's own mail money, gold, silver and copper, each with its
	-- coin. Enter saves, so does the Send button or a click outside them; Tab steps to the next
	-- box; Escape leaves the amount as it was.
	local coins = CreateFrame("Frame", nil, body)
	local order = {
		{ key = "g", width = 40, letters = 6, icon = "Interface\\MoneyFrame\\UI-GoldIcon" },
		{ key = "s", width = 24, letters = 2, icon = "Interface\\MoneyFrame\\UI-SilverIcon" },
		{ key = "c", width = 24, letters = 2, icon = "Interface\\MoneyFrame\\UI-CopperIcon" },
	}
	local x = 0
	local function AnyFocus()
		for _, one in ipairs(order) do
			if coins[one.key]:HasFocus() then
				return true
			end
		end
		return false
	end
	for i, one in ipairs(order) do
		local b = CreateFrame("EditBox", nil, coins)
		b:SetSize(one.width, ROW - 2)
		b:SetPoint("LEFT", x, 0)
		b:SetAutoFocus(false)
		b:SetNumeric(true)
		b:SetMaxLetters(one.letters)
		b:SetFontObject("GameFontHighlightSmall")
		b:SetJustifyH("RIGHT")
		b:SetTextInsets(2, 3, 0, 0)
		Kit.Tex(b, C.box):SetAllPoints()
		Kit.Outline(b, C.accent)
		local coin = coins:CreateTexture(nil, "ARTWORK")
		coin:SetSize(12, 12)
		coin:SetPoint("LEFT", b, "RIGHT", 2, 0)
		coin:SetTexture(one.icon)
		x = x + one.width + 16
		b:SetScript("OnEnterPressed", function()
			Panel.CommitTyping()
		end)
		b:SetScript("OnEscapePressed", Leave)
		b:SetScript("OnTabPressed", function()
			local nextBox = coins[order[i % #order + 1].key]
			nextBox:SetFocus()
			nextBox:HighlightText()
		end)
		-- A click outside the three boxes and the two words saves, like Enter. The check waits a
		-- moment, so focus moving to the next box does not count.
		b:SetScript("OnEditFocusLost", function()
			C_Timer.After(0, function()
				if not coins:IsShown() or AnyFocus() then
					return
				end
				for _, word in pairs(words) do
					if word:IsShown() and word:IsMouseOver() == true then
						return
					end
				end
				Panel.CommitTyping()
			end)
		end)
		coins[one.key] = b
	end
	coins:SetSize(x - 2, ROW - 2)
	coins:Hide()
	frame.coins = coins

	-- The search box: narrows the list in view as you type.
	local search = CreateFrame("EditBox", nil, body)
	search:SetHeight(SEARCH_H)
	search:SetPoint("TOPLEFT", previous, "TOPRIGHT", 6, 0)
	search:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, 0)
	search:SetAutoFocus(false)
	search:SetFontObject("GameFontHighlightSmall")
	search:SetTextInsets(6, 6, 0, 0)
	search:SetMaxLetters(24)
	Kit.Tex(search, C.box):SetAllPoints()
	Kit.Outline(search, C.border)
	search.hint = Kit.Text(search, 10, C.dim)
	search.hint:SetPoint("LEFT", 6, 0)
	search.hint:SetText(L["Search"])
	search:SetScript("OnTextChanged", function(self)
		local text = self:GetText() or ""
		if text ~= "" and (state.search or "") == "" then
			ns.MailBox.RequestGuild() -- a search looks through the guild too
		end
		state.search = text
		self.hint:SetShown(text == "")
		if frame.people then
			RenderPeople()
		end
	end)
	search:SetScript("OnEscapePressed", function(self)
		self:SetText("")
		self:ClearFocus()
	end)
	search:SetScript("OnEnterPressed", function(self)
		if (self:GetText() or "") ~= "" then
			Panel.PickFirst()
		end
		self:ClearFocus()
	end)
	frame.search = search

	local people = List(body)
	people:SetPoint("TOPLEFT", 0, -(TAB_H + GAP))
	people:SetPoint("TOPRIGHT", 0, -(TAB_H + GAP))
	people:SetHeight(PEOPLE_ROWS * ROW + 4)
	people.empty = Kit.Text(people, 10, C.dim)
	people.empty:SetPoint("TOPLEFT", 8, -8)
	people.empty:SetPoint("TOPRIGHT", -8, -8)
	frame.people = people

	local to = Kit.Text(body, 12, C.gold)
	to:SetPoint("TOPLEFT", people, "BOTTOMLEFT", 2, -GAP)
	to:SetPoint("TOPRIGHT", people, "BOTTOMRIGHT", -160, -GAP)
	to:SetWordWrap(false)
	frame.to = to

	-- "Collapse all" / "Expand all", a quiet text button at the right of the To: line.
	local all = CreateFrame("Button", nil, body)
	all:SetSize(88, TO_H - 4)
	all:SetPoint("TOPRIGHT", people, "BOTTOMRIGHT", -2, -GAP + 2)
	all.label = Kit.Text(all, 10, C.dim)
	all.label:SetPoint("RIGHT", 0, 0)
	all:SetScript("OnEnter", function(self)
		self.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
	end)
	all:SetScript("OnLeave", function(self)
		self.label:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
	end)
	all:SetScript("OnClick", function()
		Panel.FoldAll()
	end)
	frame.all = all

	-- "Clear", the same quiet text left of it: nothing goes to the picked recipient (Panel.ClearAll).
	local clear = CreateFrame("Button", nil, body)
	clear:SetSize(56, TO_H - 4)
	clear:SetPoint("RIGHT", all, "LEFT", -4, 0) -- the button, not its text: the two never overlap
	clear.label = Kit.Text(clear, 10, C.dim)
	clear.label:SetPoint("RIGHT", 0, 0)
	clear.label:SetText(L["Clear"])
	FitWord(clear)
	clear:SetScript("OnEnter", function(self)
		self.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
	end)
	clear:SetScript("OnLeave", function(self)
		self.label:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
	end)
	clear:SetScript("OnClick", function()
		Panel.ClearAll()
	end)
	frame.clear = clear

	-- The note line, only while there is news (Panel.NoteShown): the list gives it room then.
	local note = Kit.Text(body, 10, C.dim)
	note:SetPoint("BOTTOMLEFT")
	note:SetPoint("BOTTOMRIGHT")
	note:SetHeight(NOTE_H)
	note:SetJustifyH("CENTER")
	note:SetJustifyV("MIDDLE")
	frame.note = note

	-- The item search box under the To: line: the list shows only the items whose name holds
	-- the text (Panel.VisibleRows). Escape or closing the window empties it.
	local find = CreateFrame("EditBox", nil, body)
	find:SetHeight(SEARCH_H)
	find:SetPoint("TOPLEFT", people, "BOTTOMLEFT", 0, -(GAP + TO_H))
	find:SetPoint("TOPRIGHT", people, "BOTTOMRIGHT", 0, -(GAP + TO_H))
	find:SetAutoFocus(false)
	find:SetFontObject("GameFontHighlightSmall")
	find:SetTextInsets(6, 6, 0, 0)
	find:SetMaxLetters(40)
	Kit.Tex(find, C.box):SetAllPoints()
	Kit.Outline(find, C.border)
	find.hint = Kit.Text(find, 10, C.dim)
	find.hint:SetPoint("LEFT", 6, 0)
	find.hint:SetText(L["Search items"])
	find:SetScript("OnTextChanged", function(self)
		local text = self:GetText() or ""
		self.hint:SetShown(text == "")
		if (state.itemSearch or "") ~= text then
			state.itemSearch = text ~= "" and text or nil
			Panel.Refresh()
		end
	end)
	find:SetScript("OnEscapePressed", function(self)
		self:SetText("")
		self:ClearFocus()
	end)
	find:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
	end)
	frame.find = find

	local items = List(body)
	items:SetPoint("TOPLEFT", find, "BOTTOMLEFT", 0, -GAP)
	items:SetPoint("BOTTOMRIGHT", 0, 0)
	items.empty = Kit.Text(items, 10, C.dim)
	items.empty:SetPoint("TOPLEFT", 8, -8)
	items.empty:SetPoint("TOPRIGHT", -8, -8)
	items.empty:SetJustifyH("LEFT")
	items.empty:SetText(L["No items match."])
	items.empty:Hide()
	frame.items = items

	frame:SetScript("OnHide", function()
		Panel.CommitTyping()
		state.itemSearch = nil
		find:SetText("")
		state.armed, state.openedByMail, state.gift = nil, nil, nil
		ns.Others.note = nil
	end)
	frame:SetScript("OnSizeChanged", function()
		Panel.Refresh()
	end)
end

-- Paints everything from the current state. Does nothing while the window is closed.
function Panel.Refresh()
	if not frame or not frame:IsShown() then
		return
	end
	FitRows()
	local plan = Panel.Plan()
	frame.plan = plan
	PaintTabs()
	RenderPeople()
	frame.to:SetText(state.to and (L["To: %s"]):format(Shown(state.to)) or L["Pick who gets it"])
	local news = Panel.NoteShown(plan)
	frame.items:SetPoint("BOTTOMRIGHT", 0, news and NOTE_H + 2 or 0)
	RenderItems(plan)
	frame.all.label:SetText(Panel.AllFolded(plan) and L["Expand all"] or L["Collapse all"])
	FitWord(frame.all)
	frame.all:SetShown(#plan.categories > 0)
	frame.clear:SetShown(Panel.CanClear())
	frame.note:SetText(news and Panel.NoteText(plan) or "")
	frame.note:SetShown(news)
	frame.list:SetRest(Panel.GoingOpen() and C.gold or C.dim)
	RenderGoing(plan)
	local text, enabled = Panel.ButtonState(plan)
	frame.send.label:SetText(text)
	frame.send:SetEnabled(enabled)
	frame.send:SetAlpha(enabled and 1 or 0.5)
end

-- Opens the window: beside the mailbox unless the player dragged it somewhere, with the bank
-- alt (or the last recipient) picked.
function Panel.Show()
	if not ns.snapshot then
		ns.ScanNow("mail")
	end
	if not frame then
		BuildFrame()
	end
	if not frame:IsShown() then
		if not state.to then
			DefaultRecipient()
		end
		-- The tab the recipient was picked from; with nobody picked, the first tab with names
		-- (a new player with no favorites, alts or friends yet lands on Guild).
		state.tab = state.toTab
		if not state.tab or #Panel.People() == 0 then
			state.tab = Panel.FirstFilledTab()
			state.tabChosen = nil -- the player has not picked a tab yet this time
		end
		if not ns.RestorePoint(frame, "mailPoint") then
			local mailbox = _G.MailFrame
			frame:ClearAllPoints()
			if mailbox and mailbox.IsShown and mailbox:IsShown() then
				-- Past what another addon still shows beside the mail window (Others.lua).
				frame:SetPoint("TOPLEFT", mailbox, "TOPRIGHT", 12 + ns.Others.Room(), 0)
			else
				frame:SetPoint("CENTER")
			end
		end
	end
	panel:Show()
	Panel.Refresh()
end

-- Closes the window.
function Panel.Hide()
	if frame then
		frame:Hide()
	end
end

-- True while the window is open.
function Panel.IsShown()
	return frame ~= nil and frame:IsShown() and true or false
end

-- /fs mail: opens or closes the window.
function Panel.Toggle()
	if Panel.IsShown() then
		Panel.Hide()
	else
		Panel.Show()
	end
end

-- The Send Mail tab came up: open beside it when the setting is on and the bags hold something
-- to mail. Closes again with the tab, unless the player opened it.
function Panel.OnSendTab(shown)
	if shown then
		Panel.Intro()
		if not Panel.Enabled() or ns.db.mailOpen == false or Panel.IsShown() or ns.InCombat() then
			return
		end
		local snap = ns.ScanNow("mailbox") or ns.snapshot
		if ns.Mail.Plan(snap, {}, {}).sendable == 0 then
			return
		end
		Panel.Show()
		state.openedByMail = true
	elseif frame and state.openedByMail and not ns.MailBox.Job() then
		frame:Hide()
	end
end

local hooked

-- Follows the game's Send Mail tab (once it exists): the list opens and closes with it.
local function HookSendTab()
	local tab = _G.SendMailFrame
	if hooked or type(tab) ~= "table" or type(tab.HookScript) ~= "function" then
		return
	end
	hooked = true
	tab:HookScript("OnShow", function()
		Panel.OnSendTab(true)
	end)
	tab:HookScript("OnHide", function()
		Panel.OnSendTab(false)
	end)
	if type(tab.IsShown) == "function" and tab:IsShown() then
		Panel.OnSendTab(true)
	end
end

-- ----------------------------------------------------------------- first-time note (built in)

local intro -- the note's panel, built the first time it is due

-- Turns the mail list off, like the power button beside FullSend in the menu.
function Panel.TurnOff()
	ns.db.mailEnabled = false
	Panel.Hide()
	ns.Others.Apply() -- the other addons' mail helpers come back
end

-- True when the first-time note is still owed: only for the copy built into BagsNasty (a player
-- who installed FullSend on its own knows what it is), once per account, and not when the mail
-- list is already off.
function Panel.IntroDue()
	return ns.builtIn == true and Panel.Enabled() and ns.db.introSeen ~= true
end

-- The Send Mail tab opened: the first time ever, a small note says FullSend is included with
-- BagsNasty and can be turned off, with the quiet words Turn off and Close. Built in, it is a card
-- in the look of BagsNasty's what's-new card (Welcome.Card there); without that, a plain kit
-- panel. force (/fs intro, to look at it again): shows it whatever copy runs and however often
-- it was seen.
function Panel.Intro(force)
	if force ~= true and not Panel.IntroDue() then
		return
	end
	ns.db.introSeen = true
	local gold = "|cfff2c259"
	local text = L["%sFullSend|r included with BagsNasty. Turn off here or later in the menu if unwanted."]:format(gold)
	local function Off()
		Panel.TurnOff()
		intro:Hide()
	end
	local host = ns.builtIn and ns.Welcome -- BagsNasty's own module, seen through this copy's table
	if not intro and type(host) == "table" and type(host.Card) == "function" then
		-- Two quiet words side by side, neither louder than the other.
		local card
		card = host.Card({ name = "FullSendIntro", lines = { text }, links = {
			{ L["Turn off"], Off },
			{ Kit.L.Close, function() -- the kit's own word, already translated
				card:Hide()
			end },
		} })
		intro = { frame = card, text = card.lines[1], buttons = card.links }
		function intro:Show()
			self.frame:Show()
		end
		function intro:Hide()
			self.frame:Hide()
		end
		function intro:IsShown()
			return self.frame:IsShown() and true or false
		end
	elseif not intro then
		intro = Kit.NewPanel({ name = "FullSendIntro", title = "FullSend", width = 380, height = 116, y = 140,
			buttons = { { L["Turn off"], 80, Off } } })
		intro.text = Kit.Text(intro.body, 11, C.text)
		intro.text:SetPoint("TOPLEFT")
		intro.text:SetPoint("TOPRIGHT")
		intro.text:SetJustifyH("LEFT")
		intro.text:SetWordWrap(true)
		intro.text:SetSpacing(3)
	end
	intro.text:SetText(text)
	intro.buttons[1]:SetShown(Panel.Enabled())
	intro:Show()
end

-- The note's panel while it shows, or nil (for tests).
function Panel.IntroShown()
	return intro and intro:IsShown() and intro or nil
end

-- False when Mail was turned off with the power button in the settings menu.
function Panel.Enabled()
	return ns.db ~= nil and ns.db.mailEnabled ~= false
end

-- At login: follow the Send Mail tab and the mailbox, and keep an open window current.
function Panel.Setup()
	HookSendTab()
	ns.Listen("MAIL_OPEN", HookSendTab) -- for a client that builds its mail window late
	-- A mailbox addon that replaces the game's mail window (Postbox) never shows the game's Send
	-- Mail tab: beside it, the list opens with the mailbox and closes with it.
	ns.Listen("MAIL_OPEN", function()
		if ns.MailBox.Replaced() then
			Panel.OnSendTab(true)
		end
	end)
	ns.Listen("MAIL_SHUT", function()
		if frame and state.openedByMail then
			frame:Hide()
		else
			Panel.Refresh()
		end
	end)
	ns.Listen("MAIL_RUN", function()
		Panel.RunNext() -- a Send click with routes: the next character's letters
	end)
	ns.Listen("MAIL_PEOPLE", function()
		-- The guild roster or friends list came in after the window opened on an empty tab: move
		-- to the first tab that has names, unless the player picked this one.
		if frame and frame:IsShown() and not state.tabChosen and not state.toTab and #Panel.People() == 0 then
			state.tab = Panel.FirstFilledTab()
		end
	end)
	for _, message in ipairs({ "MAIL_OPEN", "MAIL_RUN", "MAIL_PEOPLE", "SNAPSHOT_UPDATED" }) do
		ns.Listen(message, function()
			Panel.Refresh()
		end)
	end
end
