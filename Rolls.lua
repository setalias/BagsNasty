-- Rolls: a small list of who picked Need, Greed or Pass on group loot, who has not picked yet,
-- and the roll numbers once the roll is over (asked 2026-12-21). One block per item being rolled
-- for: icon, name and a timer bar, then one line per player.
--
-- Clicking an item's icon, name or bar brings back its Need/Greed/Pass window while you have not
-- picked yet. The game's loot history window is never opened from here: it then runs as addon
-- code, which may not measure the players' hidden names, and throws errors until a /reload.
--
-- It comes up in fights, so it stays out of the way: a left-drag anywhere on it moves it, at any
-- time and without unlocking, a right-drag over it still turns the camera, nothing flashes, Escape
-- is left alone, and it fades out by itself a few seconds after the roll ends (10 by default).
-- Unlock on its settings page to see it without a roll, or to pull its corner.
--
-- The facts come from the game's own loot history (C_LootHistory, the window behind /loot),
-- read through Compat. Nothing here reads chat.

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")
local Compat = ns.Compat

local Rolls = {}
ns.Rolls = Rolls

local FONT = _G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local FADE = 1.5 -- seconds of fading at the end of the stay
local STALE = 10 -- seconds past a roll's timer with no result: treated as over
local MAX_DROPS = 4 -- items shown at once; more wait their turn
local HEAD_H, ROW_H, PAD = 32, 14, 6
local WORD_W, ROLL_W = 46, 26
local GRID = 8 -- dropped on an invisible grid, so it lines up
local SAMPLE_ROLL = 4 -- seconds the Preview's roll lasts
Rolls.MIN_W, Rolls.MAX_W = 170, 420
Rolls.DEFAULT_SPOT = { "TOPLEFT", "CENTER", 260, 140 }

local ORDER = { need = 1, greed = 2, wait = 3, pass = 4 }
local WORD_COLOR = {
	need = { 0.45, 0.90, 0.45 },
	greed = { 1, 0.80, 0.30 },
	wait = { 0.60, 0.57, 0.66 },
	pass = { 0.60, 0.57, 0.66 },
}

-- { { id, drop, doneAt, t0, sample, pin } }: the items on show, oldest first.
Rolls.active = {}
local dismissed = {} -- [drop id] = true: closed with the X, stays away
local f -- the frame, built on first use
local unlocked = false
local sizing = false -- the corner is being pulled
local moving = false -- it is being dragged
local logged = {}
local windows = {} -- our own Need/Greed/Pass windows, reused
local WINDOW_STEP = 80 -- from one of those windows to the next

-- ---------------------------------------------------------------- pure logic

-- The word for a choice, in the game's own language.
function Rolls.Word(state)
	if state == "need" then
		return _G.NEED or "Need"
	elseif state == "greed" then
		return _G.GREED or "Greed"
	elseif state == "pass" then
		return _G.PASS or "Pass"
	end
	return "..."
end

-- A player's first name ("Mira-Stone" -> "Mira").
function Rolls.ShortName(name)
	return (tostring(name or ""):match("^[^%-]+")) or ""
end

-- True when a roll is over: someone won, everyone passed, or its timer ran out long ago.
-- now: the loot history's clock (nil when unknown).
function Rolls.IsDone(drop, now)
	if drop.winner or drop.allPassed then
		return true
	end
	return (now and drop.startTime and drop.duration and now - drop.startTime > drop.duration + STALE) or false
end

-- True when a roll could still be going on or has only just ended (not an old history entry).
function Rolls.IsFresh(drop, now)
	if not (now and drop.startTime) then
		return nil -- unknown
	end
	return now - drop.startTime <= (drop.duration or 0) + STALE
end

-- The lines for one item, top to bottom: the winner, then Need, Greed, not picked yet, Pass;
-- higher rolls first. At most maxRows lines: the last one becomes { more = count }.
-- showPass false leaves out players who passed.
function Rolls.Lines(drop, maxRows, showPass)
	local rows = {}
	for _, row in ipairs(drop.rows or {}) do
		if showPass ~= false or row.state ~= "pass" then
			rows[#rows + 1] = row
		end
	end
	table.sort(rows, function(a, b)
		if a.winner ~= b.winner then
			return a.winner == true
		end
		if ORDER[a.state] ~= ORDER[b.state] then
			return ORDER[a.state] < ORDER[b.state]
		end
		if (a.roll or -1) ~= (b.roll or -1) then
			return (a.roll or -1) > (b.roll or -1)
		end
		return a.name < b.name
	end)
	maxRows = math.max(2, maxRows or 8)
	if #rows > maxRows then
		local more = #rows - (maxRows - 1)
		for i = #rows, maxRows, -1 do
			rows[i] = nil
		end
		rows[maxRows] = { more = more }
	end
	return rows
end

-- A made-up roll for Unlock and Preview. done: with roll numbers and a winner.
function Rolls.Sample(done, index)
	local me = Compat.PlayerName and Compat.PlayerName() or "You"
	local rows = {
		{ name = "Thessaly", class = "MAGE", state = "need", roll = done and 87 or nil, winner = done or false },
		{ name = me, class = ns.Known(select(2, UnitClass("player"))), state = "need", isSelf = true,
			roll = done and 54 or nil },
		{ name = "Brakk", class = "WARRIOR", state = "greed", roll = done and 91 or nil },
		{ name = "Odalys", class = "PRIEST", state = done and "pass" or "wait" },
		{ name = "Fenn", class = "ROGUE", state = "pass" },
	}
	return {
		id = "sample:" .. (index or 1),
		name = "Sword of Unemployment",
		icon = "Interface\\Icons\\INV_Sword_39",
		quality = 4,
		winner = done and "Thessaly" or nil,
		rows = rows,
	}
end

-- ---------------------------------------------------------------- settings

-- A saved number within its limits, or the default.
local function Setting(key, low, high)
	local v = tonumber(ns.db and ns.db[key]) or ns.DEFAULTS[key]
	return math.max(low, math.min(high, v))
end

-- Seconds a finished roll stays, fade included.
local function Hold()
	return Setting("rollsHold", 2, 60)
end

-- ---------------------------------------------------------------- the frame

-- The entry for a drop id, and its place in the list.
local function Find(id)
	for i, entry in ipairs(Rolls.active) do
		if entry.id == id then
			return entry, i
		end
	end
	return nil
end

-- A line of text on the popup.
local function Text(parent, size, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFont(FONT, size, "")
	fs:SetShadowColor(0, 0, 0, 1)
	fs:SetShadowOffset(1, -1)
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(false)
	return fs
end

-- Pins the frame by its top left corner (so it grows down and to the right), on the grid, and
-- saves the spot.
local function Settle()
	local left, top = f:GetLeft(), f:GetTop()
	if not (left and top) then
		return
	end
	left = math.floor(left / GRID + 0.5) * GRID
	top = math.floor(top / GRID + 0.5) * GRID
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
	Kit.SavePoint(ns.db, f, "rollsPoint")
end

-- Puts the frame at its saved spot, or the default one.
local function Place()
	if not Kit.RestorePoint(ns.db, f, "rollsPoint") then
		local p = Rolls.DEFAULT_SPOT
		f:ClearAllPoints()
		f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	end
end

-- The drag starts, from the popup itself or from one of its items.
local function StartDrag()
	moving = true
	f:StartMoving()
end

-- The drag ends: the button was let go, or the last roll left while it was held.
local function StopDrag()
	if moving then
		moving = false
		f:StopMovingOrSizing()
		Settle()
	end
end

-- Right clicks go through the popup, so a right-drag over it still turns the camera. Not while it
-- is unlocked: a right click locks it then. The game only allows this change outside a fight.
local function PassRight()
	if InCombatLockdown() or f.passes == not unlocked then
		return
	end
	f.passes = not unlocked
	if f.passes then
		f:SetPassThroughButtons("RightButton") -- restricted-ok: only outside a fight
	else
		f:SetPassThroughButtons() -- restricted-ok: only outside a fight
	end
end

-- ---------------------------------------------------------------- bringing a roll back up

-- The roll you can still answer for a drop, when no window shows it already. Two of the same
-- item are two rolls: the first one without a window.
local function Unanswered(drop)
	if drop.picked or drop.winner or drop.allPassed then
		return nil
	end
	for _, roll in ipairs(Compat.OpenRolls()) do
		if roll.link == drop.link and not Compat.RollWindowUp(roll.id) then
			local up = false
			for _, w in ipairs(windows) do
				up = up or (w:IsShown() and w.rollID == roll.id)
			end
			if not up then
				return roll
			end
		end
	end
	return nil
end

-- Shows the Need/Greed/Pass window for a roll, above the game's own ones. True when it is up.
local function ShowWindow(roll)
	local index
	for i, w in ipairs(windows) do
		if not w:IsShown() then
			index = i
			break
		end
	end
	index = index or #windows + 1
	local w = windows[index] or Compat.NewRollWindow()
	if not w then
		return false
	end
	windows[index] = w
	local column = _G.GroupLootContainer
	local base = column and column:IsShown() and column:GetTop() or 200
	w:ClearAllPoints()
	w:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, base + (index - 1) * WINDOW_STEP)
	return Compat.FillRollWindow(w, roll)
end

-- An item on the popup was clicked.
function Rolls.Open(entry)
	if not entry or entry.sample then
		return
	end
	local roll = Unanswered(entry.drop)
	if roll and not ShowWindow(roll) then
		ns.Log("Loot rolls: the roll window could not be opened.")
	end
end

-- One item's block: icon, name, timer bar and a pool of player lines.
local function NewBlock(index)
	local C = Kit.COLORS
	local b = CreateFrame("Frame", nil, f)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(24, 24)
	b.icon:SetPoint("TOPLEFT", PAD + 2, -4)
	b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	b.name = Text(b, 11)
	b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 6, -1)
	b.name:SetPoint("TOPRIGHT", b, "TOPRIGHT", -24, -5)
	b.barBack = Kit.Tex(b, { 1, 1, 1, 0.10 }, "BORDER")
	b.barBack:SetHeight(3)
	b.barBack:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMRIGHT", 6, 2)
	b.barBack:SetPoint("RIGHT", b, "RIGHT", -PAD - 2, 0)
	b.bar = Kit.Tex(b, { C.gold[1], C.gold[2], C.gold[3], 0.85 }, "ARTWORK")
	b.bar:SetHeight(3)
	b.bar:SetPoint("LEFT", b.barBack, "LEFT")
	b.status = Text(b, 9)
	b.status:SetPoint("BOTTOMLEFT", b.icon, "BOTTOMRIGHT", 6, 0)
	b.status:SetTextColor(C.dim[1], C.dim[2], C.dim[3])
	if index > 1 then
		b.rule = Kit.Tex(b, C.line, "BORDER")
		b.rule:SetHeight(1)
		b.rule:SetPoint("TOPLEFT", PAD, 0)
		b.rule:SetPoint("TOPRIGHT", -PAD, 0)
	end
	-- The item itself takes a left click, and drags the popup like the rest of it.
	local hit = CreateFrame("Button", nil, b)
	hit:SetPoint("TOPLEFT")
	hit:SetPoint("TOPRIGHT")
	hit:SetHeight(HEAD_H)
	hit:RegisterForClicks("LeftButtonUp")
	local glow = Kit.Tex(hit, { 1, 1, 1, 0.06 }, "HIGHLIGHT")
	glow:SetAllPoints()
	hit:SetScript("OnClick", function()
		Rolls.Open(b.entry)
	end)
	hit:RegisterForDrag("LeftButton")
	hit:SetScript("OnDragStart", StartDrag)
	hit:SetScript("OnDragStop", StopDrag)
	if not InCombatLockdown() then
		hit:SetPassThroughButtons("RightButton") -- restricted-ok: only outside a fight
	end
	b.hit = hit
	b.entry = false
	b.lines = {}
	return b
end

-- Line i of a block: the choice, the player, the roll.
local function Line(block, i)
	local line = block.lines[i]
	if line then
		return line
	end
	local y = -HEAD_H - (i - 1) * ROW_H
	line = {}
	line.word = Text(block, 10)
	line.word:SetPoint("TOPLEFT", PAD + 2, y)
	line.word:SetWidth(WORD_W)
	line.roll = Text(block, 10, "RIGHT")
	line.roll:SetPoint("TOPRIGHT", -PAD - 2, y)
	line.roll:SetWidth(ROLL_W)
	line.name = Text(block, 10)
	line.name:SetPoint("TOPLEFT", PAD + 2 + WORD_W, y)
	line.name:SetPoint("TOPRIGHT", -PAD - 2 - ROLL_W, y)
	block.lines[i] = line
	return line
end

-- Shows or hides the three pieces of a line.
local function LineShown(line, on)
	line.word:SetShown(on)
	line.name:SetShown(on)
	line.roll:SetShown(on)
end

-- A class's color, or plain text color.
local function ClassColor(class)
	local c = class and type(_G.RAID_CLASS_COLORS) == "table" and _G.RAID_CLASS_COLORS[class]
	if type(c) == "table" and c.r then
		return c.r, c.g, c.b
	end
	local t = Kit.COLORS.text
	return t[1], t[2], t[3]
end

-- Fills a block with one entry. Returns the block's height.
local function Fill(block, entry)
	local C = Kit.COLORS
	local drop = entry.drop
	local name, icon, quality = drop.name, drop.icon, drop.quality
	if drop.link then
		name, icon, quality = Compat.LinkFacts(drop.link)
	end
	block.icon:SetTexture(icon)
	block.name:SetText(Compat.QualityCode(quality) .. Kit.EscapeText(name or "?") .. "|r")
	local done = entry.doneAt ~= nil
	block.bar:SetShown(not done)
	block.barBack:SetShown(not done)
	block.status:SetText(done and drop.allPassed and L["Everyone passed"] or "")
	local lines = Rolls.Lines(drop, Setting("rollsRows", 3, 40), ns.db.rollsPass ~= false)
	for i, row in ipairs(lines) do
		local line = Line(block, i)
		LineShown(line, true)
		if row.more then
			line.word:SetText("")
			line.roll:SetText("")
			line.name:SetText(L["+%d more"]:format(row.more))
			line.name:SetTextColor(C.dim[1], C.dim[2], C.dim[3], 1)
		else
			local wc = WORD_COLOR[row.state]
			-- Once the roll is over, the winner stays bright and the rest step back.
			local alpha = (done and drop.winner and not row.winner) and 0.55 or (row.state == "pass" and 0.7 or 1)
			line.word:SetText(Rolls.Word(row.state))
			line.word:SetTextColor(wc[1], wc[2], wc[3], alpha)
			local r, g, b = ClassColor(row.class)
			if row.hidden then
				line.name:SetText(row.hiddenName)
			else
				line.name:SetText(Kit.EscapeText(Rolls.ShortName(row.name)))
			end
			line.name:SetTextColor(r, g, b, alpha)
			line.roll:SetText(row.roll and tostring(row.roll) or "")
			if row.winner then
				line.roll:SetTextColor(C.gold[1], C.gold[2], C.gold[3], 1)
			else
				line.roll:SetTextColor(C.text[1], C.text[2], C.text[3], alpha)
			end
		end
	end
	for i = #lines + 1, #block.lines do
		LineShown(block.lines[i], false)
	end
	return HEAD_H + #lines * ROW_H + PAD
end

-- Builds the frame once.
local function Build()
	if f then
		return f
	end
	local C = Kit.COLORS
	f = CreateFrame("Frame", "BagsNastyRolls", UIParent)
	f:Hide()
	f:SetFrameStrata("MEDIUM")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", StartDrag)
	f:SetScript("OnDragStop", StopDrag)
	f:SetScript("OnHide", StopDrag)
	f:SetScript("OnMouseUp", ns.Settings.LockOnRight)
	Kit.Tex(f, { C.bg[1], C.bg[2], C.bg[3], 0.88 }):SetAllPoints()
	Kit.Outline(f, { C.border[1], C.border[2], C.border[3], 0.6 })
	local edge = Kit.Tex(f, C.gold, "BORDER")
	edge:SetPoint("TOPLEFT")
	edge:SetPoint("BOTTOMLEFT")
	edge:SetWidth(2)

	-- The X: a small mark in a corner-sized click area.
	local close = CreateFrame("Button", nil, f)
	close:SetSize(26, 26)
	close:SetPoint("TOPRIGHT", 0, 0)
	close:SetFrameLevel((f:GetFrameLevel() or 1) + 5)
	local x = close:CreateTexture(nil, "ARTWORK")
	x:SetTexture(Kit.MEDIA .. "close")
	x:SetSize(8, 8)
	x:SetPoint("CENTER", 1, 1)
	x:SetVertexColor(C.dim[1], C.dim[2], C.dim[3])
	close:SetScript("OnEnter", function()
		x:SetVertexColor(C.gold[1], C.gold[2], C.gold[3])
	end)
	close:SetScript("OnLeave", function()
		x:SetVertexColor(C.dim[1], C.dim[2], C.dim[3])
	end)
	close:SetScript("OnClick", function()
		Rolls.Dismiss()
	end)
	f.close = close

	-- While unlocked: its name above it, and a corner to pull for the width.
	f.label = Text(f, 10)
	f.label:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 2, 3)
	f.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
	f.label:SetText(L["Loot rolls"])
	f.label:Hide()
	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", 0, 0)
	grip:SetFrameLevel((f:GetFrameLevel() or 1) + 5)
	local gt = grip:CreateTexture(nil, "OVERLAY")
	gt:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	gt:SetAllPoints()
	grip:SetScript("OnMouseDown", function()
		sizing = true
	end)
	grip:SetScript("OnMouseUp", function()
		sizing = false
		ns.Options.refresh()
	end)
	grip:Hide()
	f.grip = grip

	f.passes = false
	f.blocks = {}
	for i = 1, MAX_DROPS do
		f.blocks[i] = NewBlock(i)
		f.blocks[i]:Hide()
	end
	local since = 0
	f:SetScript("OnUpdate", function(_, dt)
		since = since + (dt or 0)
		if since >= 0.05 then
			since = 0
			Rolls.Tick()
		end
	end)
	f:SetScale(Setting("rollsScale", 50, 200) / 100)
	Place()
	PassRight()
	return f
end

-- Follows the mouse while the corner is held: the width only, the height follows the lines.
local function Resize()
	local left = f:GetLeft()
	local x = GetCursorPosition()
	local scale = f:GetEffectiveScale()
	if not (left and x and scale and scale > 0) then
		return
	end
	local width = math.floor((x / scale - left) / 2 + 0.5) * 2
	width = math.max(Rolls.MIN_W, math.min(Rolls.MAX_W, width))
	if width ~= ns.db.rollsWidth then
		ns.db.rollsWidth = width
		Rolls.Render()
	end
end

-- How much of an entry's roll timer is left, 0..1, or nil when unknown.
local function TimeLeft(entry)
	local drop = entry.drop
	local start, length, now = drop.startTime, drop.duration
	if entry.sample then
		start, length, now = entry.t0, entry.pin and 0 or SAMPLE_ROLL, GetTime()
	else
		now = Compat.LootTime()
	end
	if not (start and now and length and length > 0) then
		return entry.pin and 0.6 or nil
	end
	return math.max(0, math.min(1, 1 - (now - start) / length))
end

-- Draws every item on show, or hides the popup when there is none.
function Rolls.Render()
	if #Rolls.active == 0 then
		if f then
			f:Hide()
		end
		return
	end
	Build()
	local width = Setting("rollsWidth", Rolls.MIN_W, Rolls.MAX_W)
	local y = 0
	PassRight()
	for i, block in ipairs(f.blocks) do
		local entry = Rolls.active[i]
		if entry then
			local height = Fill(block, entry)
			block:ClearAllPoints()
			block:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
			block:SetSize(width, height)
			block.entry = entry
			-- Only an item you can still pick on takes a click.
			block.hit:EnableMouse(not (entry.sample or entry.doneAt or entry.drop.picked))
			block:Show()
			y = y + height
		else
			block.entry = false
			block:Hide()
		end
	end
	f:SetSize(width, y)
	f:Show()
	Rolls.Tick()
end

-- Runs while the popup is up: timer bars, the fade, and taking finished rolls away.
function Rolls.Tick()
	if not f then
		return
	end
	if sizing then
		Resize()
	end
	local now = GetTime()
	local hold = Hold()
	local changed = false
	for i = #Rolls.active, 1, -1 do
		local entry = Rolls.active[i]
		if entry.sample and not entry.pin and not entry.doneAt and now - entry.t0 >= SAMPLE_ROLL then
			entry.drop = Rolls.Sample(true)
			entry.doneAt = now
			changed = true
		elseif not entry.sample and not entry.doneAt and Rolls.IsDone(entry.drop, Compat.LootTime()) then
			entry.doneAt = now
			changed = true
		end
		if entry.doneAt and not entry.pin and now - entry.doneAt >= hold then
			-- Shown and over: a late word from the game about it must not bring it back.
			dismissed[entry.id] = not entry.sample or nil
			table.remove(Rolls.active, i)
			changed = true
		end
	end
	if changed then
		Rolls.Render()
		return
	end
	for _, block in ipairs(f.blocks) do
		local entry = block.entry
		if entry then
			local alpha = 1
			if entry.doneAt and not entry.pin then
				alpha = math.max(0, math.min(1, (hold - (now - entry.doneAt)) / math.min(FADE, hold)))
			else
				local left = TimeLeft(entry)
				block.bar:SetShown(left ~= nil)
				block.barBack:SetShown(left ~= nil)
				if left then
					block.bar:SetWidth(math.max(1, left * (block.barBack:GetWidth() or 0)))
				end
			end
			block:SetAlpha(alpha)
		end
	end
end

-- ---------------------------------------------------------------- what is on show

-- A roll changed (or was found): show it, update it, or start its goodbye when it is over.
-- fromEvent: the game just said this very item changed.
function Rolls.Update(drop, fromEvent)
	if not (drop and ns.db and ns.db.rolls ~= false) or dismissed[drop.id] then
		return
	end
	local now = Compat.LootTime()
	local done = Rolls.IsDone(drop, now)
	local entry = Find(drop.id)
	if not entry then
		-- A roll first seen when it is already over is only shown if it only just ended: the
		-- history also holds every older roll.
		local fresh = Rolls.IsFresh(drop, now)
		if done and (fresh == false or (fresh == nil and not fromEvent)) then
			return
		end
		entry = { id = drop.id }
		Rolls.active[#Rolls.active + 1] = entry
		if not logged.first then
			logged.first = true
			ns.Log("Loot rolls: showing the first roll of this session.")
		end
	end
	entry.drop = drop
	if done and not entry.doneAt then
		entry.doneAt = GetTime()
	end
	Rolls.Render()
end

-- Looks through the loot history for rolls (one fight's, or all).
function Rolls.Scan(encounterID)
	if not (ns.db and ns.db.rolls ~= false) then
		return
	end
	for _, drop in ipairs(Compat.LootDrops(encounterID)) do
		Rolls.Update(drop, false)
	end
end

-- The X: everything on show goes away now and stays away.
function Rolls.Dismiss()
	for _, entry in ipairs(Rolls.active) do
		if not entry.sample then
			dismissed[entry.id] = true
		end
	end
	Rolls.active = {}
	if unlocked then
		ns.Settings.SetUnlocked(false)
	end
	Rolls.Render()
end

-- Takes the made-up rolls away.
local function DropSamples()
	for i = #Rolls.active, 1, -1 do
		if Rolls.active[i].sample then
			table.remove(Rolls.active, i)
		end
	end
end

-- Unlocked: a made-up roll stays up, over the other windows, with its corner to pull.
function Rolls.SetUnlocked(on)
	unlocked = on and true or false
	DropSamples()
	if unlocked then
		table.insert(Rolls.active, 1, { id = "sample:1", drop = Rolls.Sample(true, 1), sample = true, pin = true,
			doneAt = GetTime(), t0 = GetTime() })
		table.insert(Rolls.active, 2, { id = "sample:2", drop = Rolls.Sample(false, 2), sample = true, pin = true,
			t0 = GetTime() })
	end
	Rolls.Render()
	if f then
		sizing = false
		PassRight()
		f:SetFrameStrata(unlocked and "FULLSCREEN_DIALOG" or "MEDIUM") -- over the settings window
		f.label:SetShown(unlocked)
		f.grip:SetShown(unlocked)
	end
end

-- True while the popup is unlocked.
function Rolls.IsUnlocked()
	return unlocked
end

-- Plays a made-up roll from start to fade, to see the popup without a group.
function Rolls.Preview()
	if unlocked then
		return
	end
	DropSamples()
	Rolls.active[#Rolls.active + 1] = { id = "sample:1", drop = Rolls.Sample(false), sample = true, t0 = GetTime() }
	Rolls.Render()
end

-- Back to the default spot.
function Rolls.ResetSpot()
	ns.db.rollsPoint = nil
	if f then
		Place()
	end
end

-- A setting changed: size, width, what is listed. The top left corner stays where it is.
function Rolls.Apply()
	if not f then
		return
	end
	local old, new = f:GetScale(), Setting("rollsScale", 50, 200) / 100
	if old and old > 0 and old ~= new then
		local left, top = f:GetLeft(), f:GetTop()
		f:SetScale(new)
		if left and top then
			f:ClearAllPoints()
			f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / new, top * old / new)
			Kit.SavePoint(ns.db, f, "rollsPoint")
		end
	end
	if ns.db.rolls == false then
		for i = #Rolls.active, 1, -1 do
			if not Rolls.active[i].sample then
				table.remove(Rolls.active, i)
			end
		end
	end
	Rolls.Render()
end

-- Forgets everything (the game cleared its loot history).
function Rolls.Clear()
	dismissed = {}
	for i = #Rolls.active, 1, -1 do
		if not Rolls.active[i].sample then
			table.remove(Rolls.active, i)
		end
	end
	Rolls.Render()
end

-- Listens for rolls. The popup is built now, not at the first roll: in a fight the game would not
-- let right clicks through it.
function Rolls.Setup()
	if ns.db.rolls ~= false then
		Build()
	end
	ns.On("LOOT_HISTORY_UPDATE_DROP", function(_, encounterID, key)
		Rolls.Update(Compat.LootDrop(encounterID, key), true)
	end)
	ns.On("LOOT_HISTORY_UPDATE_ENCOUNTER", function(_, encounterID)
		Rolls.Scan(ns.Number(encounterID))
	end)
	-- A roll frame came up: look, in case the history said nothing about it yet.
	ns.On("START_LOOT_ROLL", function()
		C_Timer.After(0.5, function()
			Rolls.Scan()
			if ns.db.rolls ~= false and #Rolls.active == 0 and not logged.empty then
				logged.empty = true
				ns.Log("Loot rolls: a roll started, but the loot history lists no item for it.")
			end
		end)
	end)
	ns.On("LOOT_HISTORY_CLEAR_HISTORY", Rolls.Clear)
	-- A fight starts while it is unlocked: lock it, so the made-up roll is not in the way.
	ns.On("PLAYER_REGEN_DISABLED", function()
		if unlocked then
			Rolls.SetUnlocked(false)
			ns.Options.refresh()
		end
	end)
end
