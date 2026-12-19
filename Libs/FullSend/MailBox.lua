-- MailBox: the mail tool's hands. The only file that reads the mailbox, the friends list and the
-- guild roster, and the only one that attaches and sends. Everything it decides comes from
-- Mail.lua; everything it shows goes through MailPanel.lua.
--
-- Sending: one letter at a time. A letter's stacks are attached, the postage is checked, the
-- letter is sent, and the next one waits for the game to confirm (MAIL_SEND_SUCCESS). A refused
-- letter, a closed mailbox, combat, an empty purse or a silent server stops the run and says why
-- (in the panel and in /fs log, never in chat). If this client refuses a letter that no click
-- started, FullSend remembers that and asks for one click per letter from then on.

local _, top = ...
local ns = top.FullSend or top -- its own table when built into BagsNasty (Core.lua)
local L = ns.L

local Box = {}
ns.MailBox = Box

local ADDON = ns.ADDON
local WAIT = 15 -- seconds a letter may stay unanswered before the run stops
local PAUSE = 0.4 -- seconds between a confirmed letter and the next
local SETTLE_STEP, SETTLE_TRIES = 0.2, 15 -- how often and how long a run waits for split stacks to land

-- A global function by name, or nil.
local function Global(name)
	local f = _G[name]
	return type(f) == "function" and f or nil
end

-- A function from a C_ namespace, or nil.
local function Fn(namespace, name)
	local t = _G[namespace]
	return type(t) == "table" and type(t[name]) == "function" and t[name] or nil
end

-- fn(...)'s results under pcall, or nothing when fn is missing or fails.
local function Ask(fn, ...)
	if not fn then
		return nil
	end
	local results = { pcall(fn, ...) }
	if not results[1] then
		return nil
	end
	return unpack(results, 2, table.maxn(results))
end

-- ----------------------------------------------------------------- who

-- This realm's name, or nil on a client without realm names (Forever: a character is a first
-- name and a surname, unique across the region).
local function Realm()
	local realm = ns.String((Ask(Global("GetRealmName")))) or ns.String((Ask(Global("GetNormalizedRealmName"))))
	return realm ~= "" and realm or nil
end

-- The character at the mailbox: { name, realm, faction, key }. key is the character's saved
-- record ("Name-Realm", as Compat.CharacterKey writes it).
function Box.Me()
	local name = ns.String((Ask(Global("UnitName"), "player")))
	local realm = Realm()
	local faction = ns.String(Ask(Global("UnitFactionGroup"), "player"))
	local key = ns.Compat.CharacterKey()
	-- Without realm names (Forever) the key holds the full name, "First-Surname".
	local full = realm == nil and key and not key:find("-?", 1, true) and key:gsub("%-", " ", 1) or name
	return { name = name, full = full, realm = realm, faction = faction, key = key }
end

-- Remembers this character's faction, class and level with its saved record, so the other
-- characters can list it as an alt.
function Box.SaveWho(snapshot)
	local record = ns.CharRecord(snapshot and snapshot.characterKey)
	local c = snapshot and snapshot.character
	if record and c then
		record.who = { faction = c.faction, classFile = c.classFile, level = c.level }
	end
end

-- Your other characters on this realm (Mail.Alts).
function Box.Alts()
	return ns.Mail.Alts(ns.db and ns.db.chars, Box.Me())
end

-- One game account of a Battle.net friend: added to out when it is a character in this game on
-- your side. tally counts why the others were left out (for /fs log, no names).
local function BattleNetCharacter(out, me, game, tally)
	if type(game) ~= "table" or ns.IsSecret(game) or ns.Known(game.isOnline) ~= true then
		return
	end
	tally.online = tally.online + 1
	if ns.String(game.clientProgram) ~= "WoW" then
		return
	end
	local project = ns.Number(_G.WOW_PROJECT_ID)
	local theirs, faction = ns.Number(game.wowProjectID), ns.String(game.factionName)
	if theirs and project and theirs ~= project then
		tally.otherGame = tally.otherGame + 1
		return
	end
	if faction and me.faction and faction ~= me.faction then
		tally.otherSide = tally.otherSide + 1
		return
	end
	local name = ns.String(game.characterName)
	if not name or name == "" then
		tally.noName = tally.noName + 1
		return
	end
	tally.here = tally.here + 1
	out[#out + 1] = { name = name, realm = ns.String(game.realmName), level = ns.Number(game.characterLevel),
		online = true, battleNet = true }
end

-- Battle.net friends who are in this game now, on your side: their character's name, realm and
-- level. Every game account of a friend is looked at, not only the one the game puts first (a
-- friend with the Battle.net app open as well would be missed). Added to out.
local function BattleNetFriends(out, me, tally)
	local count = ns.Number((Ask(Global("BNGetNumFriends")))) or 0
	local info = Fn("C_BattleNet", "GetFriendAccountInfo")
	local accounts = Fn("C_BattleNet", "GetFriendNumGameAccounts")
	local account = Fn("C_BattleNet", "GetFriendGameAccountInfo")
	tally.battleNet = count
	for i = 1, count do
		local n = accounts and account and ns.Number((Ask(accounts, i))) or 0
		if n > 0 then
			for j = 1, n do
				BattleNetCharacter(out, me, Ask(account, i, j), tally)
			end
		elseif info then
			local friend = Ask(info, i)
			BattleNetCharacter(out, me, type(friend) == "table" and not ns.IsSecret(friend) and friend.gameAccountInfo, tally)
		end
	end
end

-- The friends list plus Battle.net friends who play here, tidied for this realm (Mail.Tidy).
-- A Battle.net friend's character is only named while they are online, so each one seen is
-- remembered and listed offline from then on. Empty when the client will not say.
function Box.Friends()
	local out = {}
	local me = Box.Me()
	local tally = { friends = 0, battleNet = 0, online = 0, otherGame = 0, otherSide = 0, noName = 0, here = 0 }
	local count = ns.Number(Ask(Fn("C_FriendList", "GetNumFriends"))) or 0
	local info = Fn("C_FriendList", "GetFriendInfoByIndex")
	for i = 1, info and count or 0 do
		local f = Ask(info, i)
		if type(f) == "table" and not ns.IsSecret(f) then
			out[#out + 1] = { name = ns.String(f.name), level = ns.Number(f.level), online = ns.Known(f.connected) == true }
		end
	end
	tally.friends = #out
	local first = #out + 1
	BattleNetFriends(out, me, tally)
	local list = ns.Mail.Tidy(out, me)
	-- Remember the Battle.net characters seen now; add the ones seen before who are away.
	local seen = ns.db and ns.Mail.SeenFriends(me) or {}
	local listed = {}
	for _, person in ipairs(list) do
		listed[person.name] = person
	end
	for i = first, #out do
		for _, person in ipairs(ns.Mail.Tidy({ out[i] }, me)) do
			seen[person.name] = { level = person.level }
		end
	end
	for name, who in pairs(seen) do
		if not listed[name] and name ~= me.name and name ~= me.full then
			list[#list + 1] = { name = name, level = type(who) == "table" and who.level or nil, online = false }
		end
	end
	table.sort(list, function(a, b)
		if a.online ~= b.online then
			return a.online
		end
		return a.name < b.name
	end)
	-- What the game answered, once per change, for /fs log (numbers only).
	local line = ("Friends: %d on the friends list; Battle.net %d friends, %d game accounts online, %d here, "
		.. "%d other game, %d other side, %d unnamed; %d listed"):format(tally.friends, tally.battleNet, tally.online,
		tally.here, tally.otherGame, tally.otherSide, tally.noName, #list)
	if line ~= Box.friendsSaid then
		Box.friendsSaid = line
		ns.Log(line)
	end
	return list
end

-- Asks the server for a fresh guild roster (GUILD_ROSTER_UPDATE follows).
function Box.RequestGuild()
	local ask = Fn("C_GuildInfo", "GuildRoster") or Global("GuildRoster")
	if ask then
		pcall(ask)
	end
end

-- The guild roster, tidied for this realm. Empty without a guild or when the client will not say.
function Box.Guild()
	local out = {}
	local count = ns.Number(Ask(Global("GetNumGuildMembers"))) or 0
	local info = Global("GetGuildRosterInfo")
	for i = 1, info and count or 0 do
		local name, _, _, level, _, _, _, _, online, _, classFile = Ask(info, i)
		out[#out + 1] = { name = ns.String(name), level = ns.Number(level), classFile = ns.String(classFile),
			online = ns.Known(online) == true }
	end
	return ns.Mail.Tidy(out, Box.Me())
end

-- ----------------------------------------------------------------- the letter being written

-- How many of the letter's attachment slots are filled.
function Box.Attached()
	local has = Global("HasSendMailItem")
	local n = 0
	for i = 1, has and ns.Mail.PER_LETTER or 0 do
		if ns.Known(Ask(has, i)) == true then
			n = n + 1
		end
	end
	return n
end

-- True when this client has everything sending needs.
-- The character's money in copper, or nil when the client does not say.
function Box.Money()
	return ns.Number(Ask(Global("GetMoney")))
end

-- True when a mailbox addon that replaces the game's mail window is loaded (its Send tab is not
-- the game's, so the mail list opens with the mailbox instead).
function Box.Replaced()
	return ns.Compat.IsAddOnLoaded("Postbox")
end

function Box.CanSend()
	return Global("SendMail") ~= nil and Global("ClickSendMailItemButton") ~= nil and Global("HasSendMailItem") ~= nil
		and Fn("C_Container", "PickupContainerItem") ~= nil
end

-- Puts back whatever the cursor still holds.
local function EmptyCursor()
	if ns.Known(Ask(Global("CursorHasItem"))) == true then
		Ask(Global("ClearCursor"))
	end
end

-- Takes every attachment off the letter.
local function ClearLetter()
	EmptyCursor()
	Ask(Global("ClearSendMail"))
end

-- Attaches one planned stack. Only whole stacks go on: the game attaches the WHOLE stack when
-- a split part is dropped on a letter, so a part is first set down in a free bag slot of its
-- own (SplitAside). Skipped when the slot no longer holds exactly what was planned.
-- Returns true when it went on.
local function Attach(s)
	local now = ns.Compat.SlotItem(s.bag, s.slot)
	if not now or now.itemID ~= s.itemID or now.isLocked or now.isBound ~= false or now.count ~= s.count then
		return false
	end
	local before = Box.Attached()
	pcall(Fn("C_Container", "PickupContainerItem"), s.bag, s.slot)
	local held = ns.Known(Ask(Global("CursorHasItem"))) == true
	pcall(Global("ClickSendMailItemButton"))
	-- It went on when the letter shows one more, or when the stack left the cursor.
	local on = Box.Attached() > before or (held and ns.Known(Ask(Global("CursorHasItem"))) ~= true)
	EmptyCursor()
	return on
end

-- An empty slot in the backpack or a bag that takes anything (not a profession or reagent
-- bag), not in taken.
local function FreeSlot(taken)
	local slots, free = Fn("C_Container", "GetContainerNumSlots"), Fn("C_Container", "GetContainerNumFreeSlots")
	for _, bag in ipairs(ns.Compat.CarriedBags()) do
		local _, family = Ask(free, bag)
		if bag <= (ns.Number(NUM_BAG_SLOTS) or 4) and (ns.Number(family) or 0) == 0 then
			for slot = 1, ns.Number(Ask(slots, bag)) or 0 do
				local key = bag .. ":" .. slot
				if not taken[key] and not ns.Compat.SlotItem(bag, slot) then
					taken[key] = true
					return bag, slot
				end
			end
		end
	end
end

-- Sets every part of a stack the letter takes down in a free bag slot of its own, so Attach
-- can put it on whole. The planned slot then points at the new one. A part with no free slot
-- for it stays planned as a split, and Attach leaves it out. Returns the moved slots, and true
-- when a part found no free slot.
local function SplitAside(letter)
	local split, taken, moved, noRoom = Fn("C_Container", "SplitContainerItem"), {}, {}, false
	for _, s in ipairs(letter) do
		local now = s.split and ns.Compat.SlotItem(s.bag, s.slot)
		if now and now.itemID == s.itemID and not now.isLocked and (now.count or 0) > s.count and split then
			local bag, slot = FreeSlot(taken)
			if bag then
				EmptyCursor()
				pcall(split, s.bag, s.slot, s.count)
				pcall(Fn("C_Container", "PickupContainerItem"), bag, slot)
				EmptyCursor()
				s.bag, s.slot, s.split = bag, slot, nil
				moved[#moved + 1] = s
			else
				noRoom = true
			end
		elseif now and now.count == s.count then
			s.split = nil -- the stack shrank to just what goes
		end
	end
	return moved, noRoom
end

-- True when every moved part sits in its new slot, unlocked.
local function Settled(moved)
	for _, s in ipairs(moved) do
		local now = ns.Compat.SlotItem(s.bag, s.slot)
		if not now or now.isLocked or now.count ~= s.count then
			return false
		end
	end
	return true
end

-- ----------------------------------------------------------------- the run

local job -- the run in progress: { to, letters, at, sent, postage, waiting, pending, token, onChange }
local letterToken = 0 -- counts every letter of every run, so one letter's timeout never ends another's

-- The run in progress, or nil: { to, letters = n, at = letters done, sent = stacks sent,
-- postage, waiting (a letter is on its way), pending (the next letter wants a click),
-- confirming (the game's own window asks the player to confirm the letter) }.
function Box.Job()
	if not job then
		return nil
	end
	return { to = job.to, letters = math.max(#job.letters, 1), at = job.at, sent = job.sent, postage = job.postage,
		waiting = job.waiting == true, pending = job.pending == true, stopping = job.stop ~= nil,
		confirming = job.confirming == true }
end

-- Tells the panel something changed.
local function Changed()
	ns.Notify("MAIL_RUN")
end

-- Ends the run. why: a sentence when it stopped early. The outcome goes to the log and stays
-- readable as Box.last until the next run.
local function End(why)
	local done = job
	job = nil
	if not done then
		return
	end
	local line
	if done.sent > 0 then
		line = (L["Mailed %d stacks to %s in %d letters. Postage: %s."]):format(done.sent,
			ns.Mail.Display(done.to, Box.Me()), done.at,
			ns.Export.Money(done.postage))
	end
	if (done.goldSent or 0) > 0 then
		local gold = (L["Sent %s to %s."]):format(ns.Export.Money(done.goldSent), ns.Mail.Display(done.to, Box.Me()))
		line = line and (line .. " " .. gold) or gold
	end
	if done.noRoom then
		local room = L["No free bag slot to split a stack, so some items stayed."]
		line = line and (line .. " " .. room) or room
	end
	if why then
		line = line and (line .. " " .. why) or why
	end
	Box.last = { text = line or L["Nothing was sent."], stopped = why ~= nil }
	ns.Log(Box.last.text)
	ns.RequestScan("mail")
	Changed()
end

-- Stops the run after the letter on its way (the Stop button, or the mailbox closing).
function Box.Stop(why)
	if not job then
		return
	end
	why = why or L["Stopped."]
	if job.waiting and Box.open and not job.confirming then
		job.stop = why -- the letter on its way still counts: end when the game confirms it
		Changed()
	else
		End(why)
	end
end

-- Writes and sends the next letter of the run. Stacks that moved since the list was made are
-- left out; a letter with nothing left is skipped.
local function SendNext()
	if not job or job.waiting or job.settling then
		return
	end
	job.pending = nil
	if not Box.open then
		return End(L["The mailbox closed."])
	elseif ns.InCombat() then
		return End(L["Stopped: you are in combat."])
	end
	local letter
	local attached, items = 0, {}
	local wantsGold = (job.keepGold ~= nil or job.sendGold ~= nil) and not job.goldDone
	repeat
		letter = job.letters[job.at + 1]
		if not letter then
			if wantsGold then
				break -- no items left: the spare gold goes in a letter of its own
			end
			return End()
		end
		if Box.Attached() > 0 then
			return End(L["Finish or clear the letter you are writing first."])
		end
		for _, s in ipairs(letter) do
			if Attach(s) then
				attached = attached + 1
				items[#items + 1] = s
			end
		end
		if attached == 0 then
			table.remove(job.letters, job.at + 1) -- everything in it moved: on to the next
		end
	until attached > 0
	local price = ns.Number(Ask(Global("GetSendMailPrice"))) or 0
	local money = ns.Number(Ask(Global("GetMoney")))
	if money and price > money then
		ClearLetter()
		return End((L["Not enough money for the postage (%s)."]):format(ns.Export.Money(price)))
	end
	-- Gold rides in the run's last letter: the set amount, or what is left over the kept amount,
	-- after this letter's postage (every earlier letter is paid by now).
	local gold = 0
	if wantsGold and job.letters[job.at + 2] == nil then
		job.goldDone = true
		local left = math.max((money or 0) - price, 0)
		gold = job.sendGold and math.min(job.sendGold, left) or math.max(left - job.keepGold, 0)
		if Global("SetSendMailMoney") == nil then
			gold = 0
		end
	end
	-- A letter with nothing but coins goes from one silver up (a character with only 70s can still
	-- send it); a few copper waits for the next letter with items.
	if attached == 0 and gold < 100 then
		return End()
	end
	job.gold = gold
	Ask(Global("SetSendMailMoney"), gold)
	Ask(Global("SetSendMailCOD"), 0)
	job.waiting, job.count, job.price = true, attached, price
	letterToken = letterToken + 1
	job.token = letterToken
	local token, since = job.token, ns.Now()
	Changed()
	local ok = pcall(Global("SendMail"), job.to, #items > 0 and ns.Mail.Subject(items) or ns.Mail.GoldSubject(gold), "")
	if not ok then
		ClearLetter()
		return End(L["The game refused the letter."])
	end
	C_Timer.After(WAIT, function()
		-- Not while the game asks the player to confirm the letter: that takes as long as it takes.
		if job and job.waiting and not job.confirming and job.token == token and ns.Now() - since >= WAIT - 1 then
			End(L["The mailbox did not answer."])
		end
	end)
end

-- Starts mailing the planned stacks to a character. Call from a click. Returns true when the
-- run started, else false and why not. keepGold: copper this character keeps; what it has over
-- that goes in the last letter (nil: no gold is sent). sendGold: copper to send instead, no
-- more than the character has after postage.
function Box.Start(to, slots, keepGold, sendGold)
	if job then
		return false, L["Still sending."]
	elseif not Box.open then
		return false, L["Open a mailbox first."]
	elseif not Box.CanSend() then
		return false, L["This client does not let addons send mail."]
	elseif type(to) ~= "string" or to == "" or (#(slots or {}) == 0 and not keepGold and not sendGold) then
		return false, L["Nothing to send."]
	elseif Box.Attached() > 0 then
		return false, L["Finish or clear the letter you are writing first."]
	end
	Box.last = nil
	job = { to = to, letters = ns.Mail.Letters(slots), at = 0, sent = 0, postage = 0, keepGold = keepGold,
		sendGold = sendGold }
	-- Parts of stacks are set aside in free slots first; the first letter waits until the bags
	-- show them (a moved stack is locked for a moment).
	local moved
	moved, job.noRoom = SplitAside(slots)
	if Settled(moved) then
		SendNext()
		return true
	end
	job.settling = true
	local run, tries = job, 0
	local function Check()
		if job ~= run then
			return
		end
		tries = tries + 1
		if Settled(moved) or tries >= SETTLE_TRIES then
			job.settling = nil
			SendNext()
		else
			C_Timer.After(SETTLE_STEP, Check)
		end
	end
	C_Timer.After(SETTLE_STEP, Check)
	Changed()
	return true
end

-- The click on "Send next letter", when this client wants one per letter.
function Box.Continue()
	if job and job.pending then
		SendNext()
	end
end

-- The game confirmed the letter: count it, then the next one (after a click, if the client
-- wants one).
local function OnSuccess()
	if not job or not job.waiting then
		return
	end
	job.waiting, job.confirming = nil, nil
	job.at = job.at + 1
	job.sent = job.sent + (job.count or 0)
	job.postage = job.postage + (job.price or 0)
	job.goldSent = (job.goldSent or 0) + (job.gold or 0)
	job.gold = nil
	if job.stop or not job.letters[job.at + 1] then
		return End(job.stop)
	end
	if ns.Mail.DB().manual then
		job.pending = true
		Changed()
		return
	end
	Changed()
	C_Timer.After(PAUSE, SendNext)
end

-- The game refused the letter (unknown name, full mailbox, other faction...): its own red text
-- says which. The attachments go back to the bags.
local function OnFailed()
	if job and job.waiting then
		job.waiting, job.confirming = nil, nil
		ClearLetter()
		End(L["The game refused the letter. Its red message says why."])
	end
end

-- The game asks the player to confirm the letter in a window of its own (gold, or a name it does
-- not know): the run waits for the answer instead of timing out.
local function OnConfirmAsked()
	if job and job.waiting then
		job.confirming = true
		Changed()
	end
end

-- The player said no in that window: the attachments go back to the bags and the run ends.
local function OnConfirmCancelled()
	if job and job.waiting and job.confirming then
		job.waiting, job.confirming = nil, nil
		ClearLetter()
		End(L["You cancelled the letter."])
	end
end

-- The client blocked something FullSend did without a click while a letter was being written:
-- from now on every letter waits for its own click.
local function OnBlocked(_, addon)
	if addon ~= ADDON or not job then
		return
	end
	ns.Mail.DB().manual = true
	job.waiting, job.confirming = nil, nil
	job.goldDone = nil -- the letter did not go: its gold rides with the retry
	ClearLetter()
	job.pending = true
	Changed()
end

-- At login: mailbox events, and each character's who-record after every scan.
function Box.Setup()
	ns.On("MAIL_SHOW", function()
		Box.open = true
		Box.RequestGuild()
		pcall(Fn("C_FriendList", "ShowFriends") or Global("ShowFriends") or function() end) -- asks for a fresh list
		ns.Notify("MAIL_OPEN")
	end)
	ns.On("MAIL_CLOSED", function()
		if Box.open then
			Box.open = false
			Box.Stop(L["The mailbox closed."])
			ns.Notify("MAIL_SHUT")
		end
	end)
	ns.On("MAIL_SEND_SUCCESS", OnSuccess)
	ns.On("MAIL_FAILED", OnFailed)
	ns.On("SECURE_TRANSFER_CONFIRM_SEND_MAIL", OnConfirmAsked)
	ns.On("SECURE_TRANSFER_CANCEL", OnConfirmCancelled)
	ns.On("ADDON_ACTION_BLOCKED", OnBlocked)
	ns.On("ADDON_ACTION_FORBIDDEN", OnBlocked)
	ns.On("GUILD_ROSTER_UPDATE", function()
		ns.Notify("MAIL_PEOPLE")
	end)
	for _, event in ipairs({ "FRIENDLIST_UPDATE", "BN_FRIEND_INFO_CHANGED" }) do
		ns.On(event, function()
			ns.Notify("MAIL_PEOPLE")
		end)
	end
	ns.Listen("SNAPSHOT_UPDATED", Box.SaveWho)
end
