-- MailPanel: the mail tool's window, a kit panel that opens beside the mailbox's Send Mail tab
-- (or with /bn mail). Top: who gets it. The Alts, Favorites, Friends and Guild tabs list names, a
-- search box narrows them, the star marks your bank alt (picked for you next time) or, on a friend
-- or guild member, a favorite (kept on the Favorites tab for all your characters). A picked name
-- also lands in the game's own To: box. Under that: what goes. A right-click on a kind (Shift +
-- right-click on an item) routes it: it then always goes to the picked character, and one Send
-- mails every routed character their share.
-- Each kind of thing has a checkbox (ticked, half ticked or empty) and lists its items, unless
-- the arrow at its left folded it shut (remembered); a click
-- on an item marks it "don't send" or picks it alone out of an unticked kind, and that is
-- remembered for the recipient. A right-click on an item asks how many of it this character
-- keeps on hand: only what is over that number goes. The footer's button sends,
-- one letter of twelve after another.
--
-- What is listed and what is held back is Mail.lua's call; reading people and sending is
-- MailBox.lua's.

local _, ns = ...

local Kit = LibStub("ForeverKit-1")
local L = ns.L
local C = Kit.COLORS

local Panel = {}
ns.MailPanel = Panel

local NAME = "BagsNastyMail"
local WIDTH, HEIGHT = 340, 500
local MIN_W, MIN_H, MAX_W, MAX_H = 320, 380, 600, 1000 -- drag-resize limits
local ROW = 20
local INDENT = 16 -- the fold arrow's column at the left of the items list
local PEOPLE_ROWS = 5 -- names in view before the list scrolls
local TAB_H, SEARCH_H, TO_H, NOTE_H, GAP = 22, 22, 20, 30, 6
local CONFIRM_FOR = 4 -- seconds the Send button waits for its second click (not your own alt)
local STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"
local TABS = {
	{ key = "alts", label = L["Alts"] },
	{ key = "favs", label = L["Favorites"] },
	{ key = "friends", label = L["Friends"] },
	{ key = "guild", label = L["Guild"] },
}

local panel, frame
-- What the window shows now. tab: the people list in view; to: the picked name; toTab: the list
-- it was picked from; search: the typed filter; armed: waiting for the second click.
local state = { tab = "alts" }
Panel.state = state

-- ----------------------------------------------------------------- what to show

-- The names of the tab in view, filtered by the search box.
function Panel.People()
	local Box = ns.MailBox
	local lists = {
		alts = Box.Alts,
		favs = function()
			return ns.Mail.Favorites(Box.Me())
		end,
		friends = Box.Friends,
		guild = Box.Guild,
	}
	local function From(tab)
		local list = lists[tab]()
		for _, person in ipairs(list) do
			person.tab = tab
		end
		return list
	end
	if not state.search or state.search:gsub("%s", "") == "" then
		return From(lists[state.tab] and state.tab or "alts")
	end
	-- Typing searches everyone at once: alts, then favorites, friends and guild, each name once.
	local all, seen = {}, {}
	for _, def in ipairs(TABS) do
		for _, person in ipairs(From(def.key)) do
			if not seen[person.name] then
				seen[person.name] = true
				all[#all + 1] = person
			end
		end
	end
	return ns.Mail.Filter(all, state.search)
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

-- The ticked kinds for the picked recipient (saved per recipient), or none before a pick.
function Panel.Picks()
	if not state.to then
		return {}
	end
	return ns.Mail.PicksFor(RecipientKey())
end

-- The items left out for the picked recipient (saved per recipient).
function Panel.Skips()
	if not state.to then
		return {}
	end
	return ns.Mail.SkipsFor(RecipientKey())
end

-- What this character keeps on hand: { [itemID] = n } (saved per character).
function Panel.Keep()
	return ns.Mail.KeepFor(ns.MailBox.Me().key)
end

-- Sets how many of an item this character keeps on hand (nothing, 0 or less: no limit).
function Panel.SetKeep(itemID, n)
	n = tonumber(n)
	if itemID then
		Panel.Keep()[itemID] = (n and n >= 1) and math.floor(n) or nil
	end
	state.keeping, state.armed = nil, nil
	Panel.Refresh()
end

-- The gold this character keeps when it mails one of your alts (the rest goes along), or nil
-- when no gold is sent.
function Panel.Gold()
	local me = ns.MailBox.Me()
	return me.key and tonumber(ns.Mail.DB().gold[me.key]) or nil
end

-- True when the Send click would also send spare gold: an alt is picked and a number is set.
function Panel.SendsGold()
	return Panel.Gold() ~= nil and state.to ~= nil and Panel.ToAlt()
		and ns.Mail.Complete(state.to, ns.MailBox.Me())
end

-- The gold that would go now: what the character has over the kept amount (before postage).
function Panel.SpareGold()
	local keep, money = Panel.Gold(), ns.MailBox.Money()
	if not keep or not money then
		return 0
	end
	return math.max(math.floor(money / 10000) - keep, 0)
end

-- Sets the gold to keep (nothing typed: no gold is sent; 0: all of it goes).
function Panel.SetGold(n)
	local me = ns.MailBox.Me()
	n = tonumber(n)
	if me.key then
		ns.Mail.DB().gold[me.key] = (n and n >= 0) and math.floor(n) or nil
	end
	state.keeping, state.armed = nil, nil
	Panel.Refresh()
end

-- A right-click on an item: its row shows a box for the number to keep on hand.
function Panel.EditKeep(itemID)
	state.keeping = itemID
	Panel.Refresh()
end

-- What would go now (Mail.Plan), from the last scan.
function Panel.Plan()
	local me = ns.MailBox.Me()
	return ns.Mail.Plan(ns.snapshot, Panel.Picks(), Panel.Skips(), ns.Mail.DB().hidden, Panel.Keep(),
		{ routes = ns.Mail.Routes(me), to = state.to, self = me.full or me.name })
end

-- A name as the window shows it ("First Surname" on Forever).
local function Shown(name)
	return ns.Mail.Display(name, ns.MailBox.Me())
end

-- Picks who gets the mail, and remembers it for this character.
function Panel.PickRecipient(name, tab)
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

-- Who is picked when the window opens: the bank alt, else whoever this character mailed last.
local function DefaultRecipient()
	local me = ns.MailBox.Me()
	for _, alt in ipairs(ns.MailBox.Alts()) do
		if alt.bank then
			state.to, state.toTab = alt.name, "alts"
			return
		end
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

-- Stars an alt as the bank alt (or takes the star off) and picks it.
function Panel.StarClick(name)
	local first = name and name:match("^([^%s%-]+)") or name
	local now = ns.Mail.SetBankAlt(ns.MailBox.Me(), name, first)
	if now then
		Panel.PickRecipient(now, "alts")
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
	ns.Mail.SetFolded(key, not ns.Mail.Folded(key))
	Panel.Refresh()
end

-- True when every kind in the list is folded shut (so the button over the list offers to open them).
function Panel.AllFolded(plan)
	for _, cat in ipairs((plan or Panel.Plan()).categories) do
		if not ns.Mail.Folded(cat.key) then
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
		ns.Mail.SetFolded(cat.key, not open)
	end
	Panel.Refresh()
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
		return (L["Letter %d of %d to %s..."]):format(math.min(run.at + 1, run.letters), run.letters, Shown(run.to))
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
		text = L["Tick what to send."]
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
		-- Spare gold goes with the picked alt's letters, or in a letter of its own.
		local last = runs[#runs]
		if not (last and last.picked) then
			last = { to = state.to, slots = {}, picked = true }
			runs[#runs + 1] = last
		end
		last.keepGold = Panel.Gold() * 10000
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
	state.armed = nil
	-- The picked recipient first, then every routed character in turn (Panel.RunNext).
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
	local started, why = Box.Start(one.to, one.slots, one.keepGold)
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
	-- The star: gold on the bank alt, a faint grey one on your other alts (click to move it).
	row.star = CreateFrame("Button", nil, row)
	row.star:SetSize(ROW, ROW)
	row.star:SetPoint("RIGHT", -2, 0)
	row.star.icon = row.star:CreateTexture(nil, "ARTWORK")
	row.star.icon:SetTexture(STAR)
	row.star.icon:SetSize(12, 12)
	row.star.icon:SetPoint("CENTER")
	row.star:SetScript("OnClick", function()
		if row.who and row.who.tab == "alts" then
			Panel.StarClick(row.person)
		else
			Panel.FavClick(row.who)
		end
	end)
	row.star:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(row.who and row.who.tab == "alts" and L["Bank alt: picked for you at every mailbox."]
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
		row.person, row.who = person.name, person
		local starred = person.bank
		if person.tab ~= "alts" then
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
			empty = L["No favorites yet. Star a friend or a guild member."]
		elseif state.tab == "friends" then
			empty = L["No friends to show. Battle.net friends appear while they play here."]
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
			Panel.ToggleRow(self.itemID)
		elseif self.kind then
			Panel.ToggleCategory(self.kind)
		end
	end)
	frame.items.rows[i] = row
	return row
end

-- Fills the items list: each kind with its checkbox, count and fold button, and its items under
-- it unless it is folded. The items of an unticked kind are dimmed; so is an item left out.
local function RenderItems(plan)
	local width = math.max((frame.items:GetWidth() or WIDTH) - 6, 100)
	local i = 0
	local function Next()
		i = i + 1
		local row = ItemRow(i)
		row:SetWidth(width)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
		row:Show()
		return row
	end
	local keepRow -- the row whose "keep on hand" number is being typed
	if state.to and Panel.ToAlt() then
		-- Gold, for your own alts only: keep a number, the rest goes with the Send click.
		local row = Next()
		local keep = Panel.Gold()
		row.kind, row.groupKey, row.itemID, row.gold = nil, nil, nil, true
		row.check:Hide()
		row.fold:Hide()
		row.icon:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
		row.icon:SetDesaturated(keep == nil)
		row.icon:Show()
		row.text:ClearAllPoints()
		row.text:SetPoint("LEFT", INDENT + 20 + ROW, 0)
		row.text:SetPoint("RIGHT", row.aside, "LEFT", -6, 0)
		row.text:SetText(keep and (L["Gold: %dg goes"]):format(Panel.SpareGold()) or L["Gold"])
		row.text:SetAlpha(keep and 1 or 0.6)
		row.aside:ClearAllPoints()
		row.aside:SetPoint("RIGHT", -6, 0)
		row.aside:SetText(keep and (L["keep %dg"]):format(keep) or L["click to send spare gold"])
		if state.keeping == "gold" then
			keepRow = row
			row.aside:SetText(L["keep"])
			row.aside:ClearAllPoints()
			row.aside:SetPoint("RIGHT", -52, 0)
		end
	end
	for _, cat in ipairs(plan.categories) do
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
		local folded = ns.Mail.Folded(cat.key)
		head.aside:ClearAllPoints()
		head.aside:SetPoint("RIGHT", -6, 0)
		head.aside:SetText(tostring(cat.stacks))
		head.fold.arrow:SetRotation(folded and math.pi / 2 or 0)
		head.fold:Show()
		if not folded then
			for _, item in ipairs(cat.rows) do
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
				local aside = item.keep and (L["keep %d"]):format(item.keep) or ""
				if cat.state ~= "none" and item.stacks > 0 and (item.skipped or not item.keep) then
					aside = item.skipped and L["don't send"] or (item.held and (L["quest keeps %d"]):format(item.held)) or ""
				end
				if item.stacks > 0 and (item.route or item.mine) and not cat.route then
					-- Routed on its own (a routed kind says so on its heading).
					aside = (L["to %s"]):format(ns.EscapeText(Shown(item.route or state.to)))
				end
				row.aside:SetText(aside)
				if state.keeping == item.itemID and not keepRow then
					keepRow = row
					row.aside:SetText(L["keep"])
					row.aside:ClearAllPoints()
					row.aside:SetPoint("RIGHT", -52, 0)
				end
			end
		end
	end
	for j = i + 1, #frame.items.rows do
		frame.items.rows[j]:Hide()
		frame.items.rows[j].itemID, frame.items.rows[j].groupKey, frame.items.rows[j].kind = nil, nil, nil
	end
	local box = frame.keepBox
	if keepRow then
		box:SetParent(keepRow)
		box:ClearAllPoints()
		box:SetPoint("RIGHT", keepRow, "RIGHT", -4, 0)
		if not box:IsShown() then
			local now = Panel.Keep()[state.keeping]
			if state.keeping == "gold" then
				now = Panel.Gold()
			end
			box:SetText(now and tostring(now) or "")
			box:Show()
			box:SetFocus()
			box:HighlightText()
		end
	else
		state.keeping = nil
		box:Hide()
	end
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

-- Creates the window: tabs, search box, people, the "To" line, the items, the note line, and
-- Send and Close in the footer.
local function BuildFrame()
	panel = Kit.NewPanel({
		name = NAME,
		title = L["Mail"],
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
			end },
		},
	})
	frame = panel.frame
	frame.panel = panel
	frame.send = panel.buttons[1]
	local body = panel.body

	frame.tabs = {}
	local previous
	for i, def in ipairs(TABS) do
		local b = Kit.FlatButton(body, def.label, 70, function()
			state.tab = def.key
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
	-- (empty or 0: no limit), Escape or a click elsewhere leaves the number as it was.
	local keep = CreateFrame("EditBox", nil, body)
	keep:SetSize(44, ROW - 2)
	keep:SetAutoFocus(false)
	keep:SetNumeric(true)
	keep:SetMaxLetters(5)
	keep:SetFontObject("GameFontHighlightSmall")
	keep:SetJustifyH("CENTER")
	Kit.Tex(keep, C.box):SetAllPoints()
	Kit.Outline(keep, C.accent)
	keep:SetScript("OnEnterPressed", function(self)
		if state.keeping == "gold" then
			Panel.SetGold(tonumber(self:GetText() or ""))
		else
			Panel.SetKeep(state.keeping, tonumber(self:GetText() or ""))
		end
	end)
	local function Leave()
		if state.keeping then
			state.keeping = nil
			Panel.Refresh()
		end
	end
	keep:SetScript("OnEscapePressed", Leave)
	keep:SetScript("OnEditFocusLost", Leave)
	keep:Hide()
	frame.keepBox = keep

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
	to:SetPoint("TOPRIGHT", people, "BOTTOMRIGHT", -92, -GAP)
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

	local note = Kit.Text(body, 10, C.dim)
	note:SetPoint("BOTTOMLEFT")
	note:SetPoint("BOTTOMRIGHT")
	note:SetHeight(NOTE_H)
	note:SetJustifyH("CENTER")
	note:SetJustifyV("MIDDLE")
	frame.note = note

	local items = List(body)
	items:SetPoint("TOPLEFT", people, "BOTTOMLEFT", 0, -(GAP + TO_H))
	items:SetPoint("BOTTOMRIGHT", 0, NOTE_H + 2)
	frame.items = items

	frame:SetScript("OnHide", function()
		state.armed, state.openedByMail = nil, nil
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
	local plan = Panel.Plan()
	frame.plan = plan
	PaintTabs()
	RenderPeople()
	frame.to:SetText(state.to and (L["To: %s"]):format(Shown(state.to)) or L["Pick who gets it"])
	RenderItems(plan)
	frame.all.label:SetText(Panel.AllFolded(plan) and L["Expand all"] or L["Collapse all"])
	frame.all:SetShown(#plan.categories > 0)
	frame.note:SetText(Panel.NoteText(plan))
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
		state.tab = state.toTab or "alts"
		if not ns.RestorePoint(frame, "mailPoint") then
			local mailbox = _G.MailFrame
			frame:ClearAllPoints()
			if mailbox and mailbox.IsShown and mailbox:IsShown() then
				frame:SetPoint("TOPLEFT", mailbox, "TOPRIGHT", 12, 0)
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

-- /bn mail: opens or closes the window.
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
	for _, message in ipairs({ "MAIL_OPEN", "MAIL_RUN", "MAIL_PEOPLE", "SNAPSHOT_UPDATED" }) do
		ns.Listen(message, function()
			Panel.Refresh()
		end)
	end
end
