-- A small stand-in for the WoW: Forever client, enough to load BagsNasty and drive its events.
-- Tests describe the game in `Mock.state`, call Mock.Boot(), then fire events and run timers.
-- Update this file whenever the addon starts using a new API.

local Mock = {}

Mock.SECRET = setmetatable({}, { __tostring = function()
	return "<secret>"
end })

local ADDON_FILES -- read from the TOC

local function ReadToc(root)
	local files = {}
	for line in io.lines(root .. "BagsNasty.toc") do
		line = line:gsub("\r", "")
		if line ~= "" and not line:match("^##") and not line:match("^#") then
			files[#files + 1] = line
		end
	end
	return files
end

-- -------------------------------------------------------------------- default world

function Mock.DefaultState()
	return {
		combat = false,
		level = 50,
		class = { "Shaman", "SHAMAN" },
		race = { "Orc", "Orc", 2 },
		faction = "Horde",
		bags = {
			[0] = { size = 16, family = 0, slots = {} },
			[1] = { size = 10, family = 0, slots = {} },
		},
		items = {}, -- [itemID] = { name, quality, ..., loaded = true }
		quests = {}, -- { { questID, title, level, isHeader, objectives = { {text, type, ...} } } }
		completed = {},
		skills = {}, -- [skillLineID] = rank
		apis = {}, -- [ "C_Container.GetContainerItemInfo" ] = false removes it
		metadataVersion = "@project-version@",
	}
end

-- -------------------------------------------------------------------- frames

local frames = {}

local function NewFrame(kind, name)
	local f = { kind = kind, name = name, scripts = {}, events = {}, shown = false, text = "" }
	function f:RegisterEvent(event)
		self.events[event] = true
	end
	function f:UnregisterEvent(event)
		self.events[event] = nil
	end
	function f:SetScript(script, fn)
		self.scripts[script] = fn
		-- As in the game: a key script turns keyboard input on, and keys stop at the frame.
		if fn and (script == "OnKeyDown" or script == "OnKeyUp") then
			self.keyboard = true
		end
	end
	function f:SetAttribute(key, value)
		local attributes = rawget(self, "attributes") or {}
		attributes[key] = value
		rawset(self, "attributes", attributes)
	end
	function f:GetAttribute(key)
		return (rawget(self, "attributes") or {})[key]
	end
	function f:EnableKeyboard(on)
		self.keyboard = on and true or false
	end
	function f:SetPropagateKeyboardInput(on) -- restricted-ok: mock
		self.propagate = on and true or false
	end
	function f:GetScript(script)
		return self.scripts[script]
	end
	-- Anchors, kept so tests can see where a window was placed.
	function f:SetPoint(...)
		local anchors = rawget(self, "anchors") or {}
		anchors[#anchors + 1] = { ... }
		rawset(self, "anchors", anchors)
	end
	function f:ClearAllPoints()
		rawset(self, "anchors", {})
	end
	function f:Show()
		self.shown = true
	end
	function f:Hide()
		self.shown = false
		if self.scripts.OnHide then
			self.scripts.OnHide(self)
		end
	end
	function f:IsShown()
		return self.shown
	end
	function f:SetText(text)
		self.text = text
	end
	function f:GetText()
		return self.text
	end
	function f:SetTitle(title)
		self.title = title
	end
	function f:HighlightText()
		self.highlighted = true
	end
	function f:CreateFontString()
		return NewFrame("FontString")
	end
	function f:CreateTexture()
		return NewFrame("Texture")
	end
	function f:GetStringHeight()
		return 12
	end
	function f:GetWidth()
		return 140
	end
	function f:IsVisible()
		return self.shown
	end
	function f:SetAlpha(a)
		self.alpha = a
	end
	function f:SetShown(on)
		if on then
			self:Show()
		else
			self.shown = false
		end
	end
	function f:SetEnabled(on)
		self.enabled = on and true or false
	end
	function f:IsEnabled()
		return rawget(self, "enabled") ~= false
	end
	function f:SetChecked(v)
		self.checked = v and true or false
	end
	function f:GetChecked()
		return self.checked == true
	end
	setmetatable(f, {
		-- Any game method the mock does not model is a no-op. Refresh and Paint are the kit's own
		-- optional fields on its controls (never game methods), so those stay nil when unset.
		__index = function(_, key)
			if key == "Refresh" or key == "Paint" then
				return nil
			end
			return function() end
		end,
	})
	frames[#frames + 1] = f
	if name then
		_G[name] = f
	end
	return f
end

-- Every frame made so far.
function Mock.Frames()
	return frames
end

-- Frames that would swallow every key press: keyboard on, keys not passed on.
function Mock.KeyboardTraps()
	local out = {}
	for _, f in ipairs(frames) do
		if rawget(f, "keyboard") and not rawget(f, "propagate") then
			out[#out + 1] = f.name or f.kind
		end
	end
	return out
end

function Mock.Fire(event, ...)
	for _, f in ipairs(frames) do
		if f.events[event] and f.scripts.OnEvent then
			f.scripts.OnEvent(f, event, ...)
		end
	end
end

-- One macro condition ("@target,harm,nodead") against the state.
local function Holds(state, condition)
	local unit = "target"
	for word in condition:gmatch("[^,]+") do
		local u = state.units[unit]
		local yes
		if word:sub(1, 1) == "@" then
			unit, yes = word:sub(2), true
		elseif word == "combat" then
			yes = state.combat
		elseif word == "dead" then
			yes = u and u.dead
		elseif word == "nodead" then
			yes = u and not u.dead
		elseif word == "harm" then
			yes = u and u.hostile
		elseif word == "help" then
			yes = u and not u.hostile
		else
			error("condition the mock does not know: " .. word)
		end
		if not yes then
			return false
		end
	end
	return true
end

-- What a secure snippet sees of a frame.
local function Handle(frame)
	local handle
	handle = {
		GetAttribute = function(_, key)
			return frame:GetAttribute(key)
		end,
		SetAttribute = function(_, key, v)
			frame:SetAttribute(key, v)
		end,
		RunAttribute = function(_, key)
			assert(loadstring("local self = ... " .. frame:GetAttribute(key)))(handle)
		end,
		ClearBindings = function()
			_G.ClearOverrideBindings(frame)
		end,
		SetBinding = function(_, first, key, action)
			_G.SetOverrideBinding(frame, first, key, action)
		end,
		SetBindingClick = function(_, first, key, button)
			_G.SetOverrideBindingClick(frame, first, key, button)
		end,
	}
	return handle
end

-- A key press on a hidden secure button: the wrapped snippet, the button's action, then PostClick.
-- A macro stands for "target the last enemy" (state.lastEnemy).
local wraps = {}
function Mock.Click(name)
	local state, button = Mock.state, _G[name]
	if button.scripts.PreClick then
		button.scripts.PreClick(button, "LeftButton", true)
	end
	local wrap = wraps[button]
	if wrap then
		Mock.secure = true
		assert(loadstring("local owner, down = ... " .. wrap.body))(Handle(wrap.header), true)
		Mock.secure = false
	end
	local macro = button:GetAttribute("macrotext") or ""
	if macro:find("^/target %[@softinteract,dead%]") then
		local u = state.units.softinteract
		state.units.target = u and u.dead and u or state.units.target
	elseif button:GetAttribute("type") == "target" then
		state.units.target = state.units[button:GetAttribute("unit")]
	elseif macro ~= "" and (not state.units.target or state.units.target.dead or macro:find("^/targetlasttarget\n")) then
		state.units.target = state.lastEnemy
	end
	-- The game's own interact button: Mock.interacted is what it was used on.
	Mock.interacted = nil
	if macro:find("\n/stopmacro [nodead]\n/click GamepadButton5 LeftButton 1\n/click GamepadButton5 LeftButton 0", 1, true)
		and state.units.target and state.units.target.dead then
		Mock.interacted = state.units.target
	end
	if button.scripts.PostClick then
		button.scripts.PostClick(button, "LeftButton", true)
	end
end

-- What the game's secure code does several times a second, in a fight too: work out each state
-- driver, and run the frame's snippet when the answer changed.
function Mock.Drive()
	local state = Mock.state
	for _, d in ipairs(Mock.drivers) do
		local value
		for part in d.conditions:gmatch("[^;]+") do
			local condition, word = part:match("^%s*%[(.-)%]%s*(%S+)")
			if not condition then
				condition, word = "", part:match("%S+")
			end
			if Holds(state, condition) then
				value = word
				break
			end
		end
		local frame = d.frame
		if frame:GetAttribute("state-" .. d.name) ~= value then
			frame:SetAttribute("state-" .. d.name, value)
			local body = assert(loadstring("local self = ... " .. frame:GetAttribute("_onstate-" .. d.name)))
			Mock.secure = true
			body(Handle(frame))
			Mock.secure = false
		end
	end
end

-- -------------------------------------------------------------------- timers

local timers = {}

function Mock.RunTimers()
	local guard = 0
	while #timers > 0 do
		guard = guard + 1
		assert(guard < 1000, "timers keep scheduling timers")
		local batch = timers
		timers = {}
		for _, fn in ipairs(batch) do
			fn()
		end
	end
end

function Mock.PendingTimers()
	return #timers
end

-- -------------------------------------------------------------------- client API

local function Maybe(state, path, fn)
	if state.apis[path] == false then
		return nil
	end
	return fn
end

local function Install(state)
	Mock.chat = {}
	Mock.requested = {}
	frames, timers = {}, {}

	_G.issecretvalue = function(v)
		return v == Mock.SECRET
	end
	_G.DEFAULT_CHAT_FRAME = {
		AddMessage = function(_, msg)
			Mock.chat[#Mock.chat + 1] = msg
		end,
	}
	_G.CreateFrame = function(kind, name, _, template)
		local f = NewFrame(kind, name)
		f.template = template
		return f
	end
	_G.UIParent = NewFrame("Frame", "UIParent")
	_G.UISpecialFrames = {}
	_G.SlashCmdList = {}
	_G.InCombatLockdown = function()
		return state.combat
	end
	local held = state.held or {}
	_G.IsControlKeyDown = function()
		return held.ctrl == true
	end
	_G.IsAltKeyDown = function()
		return held.alt == true
	end
	_G.IsShiftKeyDown = function()
		return held.shift == true
	end
	-- Game settings: state.cvars[name] = text.
	state.cvars = state.cvars or { autoInteract = "0", autoLootDefault = "0", SoftTargetInteract = "1",
		SoftTargetInteractArc = "0", SoftTargetInteractRange = "10.000000", SoftTargetNameplateInteract = "0" }
	_G.C_CVar = {
		GetCVar = function(name)
			return state.cvars[name]
		end,
		SetCVar = function(name, value)
			state.cvars[name] = value
			return true
		end,
	}
	-- The hidden interact button of the game's gamepad bar: state.padBar = "safe", or "changed" by an addon.
	_G.GamepadMainActionBarFrame, _G.GamepadButton5 = nil, nil
	if state.padBar then
		local button = { IsEnabled = function()
			return true
		end, GetName = function()
			return "GamepadButton5"
		end }
		_G.GamepadButton5 = button
		_G.GamepadMainActionBarFrame = { PageUnit = { actionBars = { topBar = { Right = { ActionButton1 = button } } } } }
	end
	_G.issecurevariable = function()
		return state.padBar ~= "changed"
	end
	-- Where the player stands: state.spot = { x, y }, nil in dungeons.
	_G.UnitPosition = function()
		if state.spot then
			return state.spot[1], state.spot[2]
		end
	end
	-- Units: state.units[unit] = { dead, loot, near, hostile, name, player }.
	-- One with `aside` lies a little to the side: the game only notices it with the wide arc.
	state.units = state.units or {}
	local function Seen(unit)
		local u = state.units[unit]
		return not (u and u.aside and unit == "softinteract" and state.cvars.SoftTargetInteractArc ~= "2") and u or nil
	end
	local function Unit(field)
		return function(unit)
			local u = Seen(unit)
			if u and u[field] == Mock.SECRET then
				return Mock.SECRET
			end
			return u ~= nil and u[field] == true
		end
	end
	_G.UnitExists = function(unit) -- false for objects, as on Forever
		return Seen(unit) ~= nil and not Seen(unit).object
	end
	_G.UnitIsUnit = function(a, b)
		return Seen(a) ~= nil and Seen(a) == Seen(b)
	end
	_G.UnitIsDead, _G.UnitIsPlayer = Unit("dead"), Unit("player")
	_G.UnitHasLootInteraction, _G.UnitIsInInteractRange = Unit("loot"), Unit("near")
	-- An object, not a creature: { object = true, cursor = the name of the mouse cursor over it }.
	_G.UnitIsGameObject = Unit("object")
	_G.SetUnitCursorTexture = function(texture, unit)
		local cursor = Seen(unit) and Seen(unit).cursor
		texture.GetAtlas = function()
			return cursor
		end
		return cursor ~= nil
	end
	_G.UnitChannelInfo = function()
		return state.channel
	end
	-- Nameplates: state.plates[unit] = a frame, there only while the game setting is on.
	_G.C_NamePlate = {
		GetNamePlateForUnit = function(unit)
			return state.cvars.SoftTargetNameplateInteract == "1" and state.plates and state.plates[unit] or nil
		end,
	}
	_G.UnitIsTapDenied = Unit("tapped")
	_G.UnitGUID = function(unit)
		return state.units[unit] and (state.units[unit].id or "Creature-" .. unit) or nil
	end
	-- state.fallen[id]: a body with loot that no unit points at.
	_G.CanLootUnit = function(guid)
		if state.fallen and state.fallen[guid] then
			return true
		end
		local u = state.units[guid:match("^Creature%-(.+)$")]
		return u ~= nil and u.canLoot == true
	end
	_G.UnitCanAttack = function(_, unit)
		return Unit("hostile")(unit)
	end
	_G.CreateColor = function(r, g, b, a)
		return { r = r, g = g, b = b, a = a }
	end
	-- Override bindings: Mock.keys[key] = what it does. Plain code may not touch them in a fight.
	Mock.keys, Mock.secure, Mock.drivers = {}, false, {}
	local function Guard()
		assert(Mock.secure or not state.combat, "binding changed by plain code in combat")
	end
	-- Each frame has bindings of its own; the one set last wins.
	local lent = {}
	local function Bind(frame, key, action)
		Guard()
		for i = #lent, 1, -1 do
			if lent[i].frame == frame and (key == nil or lent[i].key == key) then
				table.remove(lent, i)
			end
		end
		if key then
			lent[#lent + 1] = { frame = frame, key = key, action = action }
		end
		Mock.keys = {}
		for _, b in ipairs(lent) do
			Mock.keys[b.key] = b.action
		end
	end
	_G.SetOverrideBinding = function(frame, _, key, action)
		Bind(frame, key, action)
	end
	_G.SetOverrideBindingClick = function(frame, _, key, button)
		Bind(frame, key, "CLICK " .. button)
	end
	_G.ClearOverrideBindings = function(frame)
		Bind(frame)
	end
	-- The game's own watcher of macro conditions, shared by every addon.
	Mock.driverEvents = {}
	_G.SecureStateDriverManager = {
		attributes = {},
		GetAttribute = function(self, name)
			return self.attributes[name]
		end,
		SetAttribute = function(self, name, value)
			Guard()
			self.attributes[name] = value
		end,
		RegisterEvent = function(_, event)
			Mock.driverEvents[event] = true
		end,
		RegisterUnitEvent = function(_, event, unit)
			Mock.driverEvents[event] = unit
		end,
		UnregisterEvent = function(_, event)
			Mock.driverEvents[event] = nil
		end,
	}
	-- The player's own keybinds: state.binds[key] = action.
	wraps = {}
	_G.SecureHandlerWrapScript = function(button, _, header, body)
		wraps[button] = { header = header, body = body }
	end
	_G.GetBindingAction = function(key, override)
		return override and Mock.keys[key] or state.binds and state.binds[key] or ""
	end
	_G.SetBinding = function(key, action)
		assert(not state.combat, "keybinds are locked in combat")
		state.binds = state.binds or {}
		state.binds[key] = action
		return true
	end
	_G.GetCurrentBindingSet = function()
		return state.bindingSet or 1
	end
	_G.SaveBindings = function(set)
		state.savedBinds = set
	end
	_G.GetBindingName = function(action)
		return action == "ASSISTTARGET" and "Assist Target" or action
	end
	_G.RegisterStateDriver = function(frame, name, conditions)
		Mock.drivers[#Mock.drivers + 1] = { frame = frame, name = name, conditions = conditions }
	end
	_G.time = os.time
	_G.GetTime = function()
		return state.now or 100
	end
	_G.C_Timer = {
		After = function(_, fn)
			timers[#timers + 1] = fn
		end,
	}
	_G.NUM_BAG_SLOTS = 4
	_G.NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
	_G.WOW_PROJECT_ID = 18
	_G.WOW_PROJECT_CAMELOT = 18
	_G.GetBuildInfo = function()
		return "1.60.1", "71139", "Nov 25 2026", 16001
	end
	_G.UnitLevel = function()
		return state.level
	end
	_G.UnitClass = function()
		return state.class[1], state.class[2]
	end
	_G.UnitRace = function()
		return state.race[1], state.race[2], state.race[3]
	end
	_G.UnitFactionGroup = function()
		return state.faction
	end
	-- Equipped gear: state.equipped[slot] = item link.
	_G.GetInventoryItemLink = function(_, slot)
		return state.equipped and state.equipped[slot] or nil
	end
	_G.UnitName = function(unit)
		if state.units[unit] then
			return state.units[unit].name
		end
		return state.name or "Thrallson"
	end
	_G.UnitFullName = function()
		-- Forever: the surname comes where other clients give the realm.
		return state.name or "Thrallson", state.noRealm and state.surname or "Testrealm"
	end
	_G.GetRealmName = function()
		if state.noRealm then -- Forever: the client does not name the realm
			return nil
		end
		return "Testrealm"
	end
	-- The player's own calendar: state.today = { year, month, monthDay }.
	_G.date = function(format, ...)
		if format == "*t" and select("#", ...) == 0 then
			local today = state.today or { year = 2026, month = 6, monthDay = 1 }
			return { year = today.year, month = today.month, day = today.monthDay }
		end
		return os.date(format, ...)
	end
	_G.IsInInstance = function()
		return state.instance ~= nil, state.instance or "none"
	end
	_G.UnitClassification = function(unit)
		return state.units[unit] and state.units[unit].rank or "normal"
	end
	Mock.sounds = {}
	_G.PlaySoundFile = function(file)
		Mock.sounds[#Mock.sounds + 1] = file:match("loot%-(.+)%.ogg")
		return true
	end
	-- Forever: keyring at -1, reagent bag 5, character bank tabs 6 to 11 (Mainline layout).
	_G.Enum = state.enum or {
		BagIndex = {
			Keyring = -1, Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5,
			CharacterBankTab_1 = 6, CharacterBankTab_2 = 7, CharacterBankTab_3 = 8,
			CharacterBankTab_4 = 9, CharacterBankTab_5 = 10, CharacterBankTab_6 = 11,
			AccountBankTab_1 = 12, Bankbag = -4,
		},
		BankType = { Character = 0, Account = 2 },
		TooltipDataType = { Item = 0, Spell = 1 },
	}
	_G.BANK_CONTAINER = state.bankContainer
	_G.NUM_BANKBAGSLOTS = state.numBankBagSlots
	_G.C_Bank = {
		FetchPurchasedBankTabIDs = function(bankType)
			if bankType == 0 then
				return state.purchasedTabs or {}
			end
			return {}
		end,
	}
	_G.C_AddOns = {
		GetAddOnMetadata = function(_, field)
			if field == "Version" then
				return state.metadataVersion
			end
		end,
		IsAddOnLoaded = function(name)
			return state.loadedAddons and state.loadedAddons[name] == true
		end,
		DoesAddOnExist = function(name)
			return (state.installedAddons and state.installedAddons[name] == true)
				or (state.loadedAddons and state.loadedAddons[name] == true) or false
		end,
	}

	local function Bag(bag)
		return state.bags[bag]
	end
	local function Slot(bag, slot)
		local b = Bag(bag)
		return b and b.slots[slot]
	end

	_G.C_Container = {
		GetContainerNumSlots = Maybe(state, "C_Container.GetContainerNumSlots", function(bag)
			local b = Bag(bag)
			return b and b.size or 0
		end),
		GetContainerNumFreeSlots = Maybe(state, "C_Container.GetContainerNumFreeSlots", function(bag)
			local b = Bag(bag)
			if not b then
				return 0, 0
			end
			local used = 0
			for _ in pairs(b.slots) do
				used = used + 1
			end
			return b.size - used, b.family
		end),
		GetContainerItemInfo = Maybe(state, "C_Container.GetContainerItemInfo", function(bag, slot)
			local s = Slot(bag, slot)
			if not s then
				return nil
			end
			local item = state.items[s.itemID] or {}
			return {
				itemID = s.itemID,
				stackCount = s.count,
				hyperlink = s.link or ("|cffffffff|Hitem:" .. s.itemID .. "::::::::|h[" .. tostring(item.name) .. "]|h|r"),
				quality = item.quality,
				iconFileID = 134400,
				isLocked = false,
				isBound = s.bound or false,
				hasNoValue = (item.sellPrice or 0) == 0,
				hasLoot = s.loot or false,
			}
		end),
		GetContainerItemQuestInfo = Maybe(state, "C_Container.GetContainerItemQuestInfo", function(bag, slot)
			local s = Slot(bag, slot)
			return {
				isQuestItem = s and s.questItem or false,
				questID = s and s.startsQuest or nil,
				isActive = false,
			}
		end),
	}
	-- The mailbox: the cursor picks a stack up (whole or split), a click on the letter attaches
	-- it, SendMail takes the attached stacks out of the bags and records the letter in
	-- state.mail.sent. Tests fire MAIL_SEND_SUCCESS / MAIL_FAILED themselves.
	state.mail = state.mail or {}
	local mail = state.mail
	mail.attached, mail.sent, mail.cursor = {}, {}, nil
	_G.C_Container.PickupContainerItem = function(bag, slot)
		local s = Slot(bag, slot)
		if s then
			mail.cursor = { bag = bag, slot = slot, count = s.count, itemID = s.itemID }
		end
	end
	_G.C_Container.SplitContainerItem = function(bag, slot, count)
		local s = Slot(bag, slot)
		if s and count < s.count then
			mail.cursor = { bag = bag, slot = slot, count = count, itemID = s.itemID }
		end
	end
	_G.CursorHasItem = function()
		return mail.cursor ~= nil
	end
	_G.ClearCursor = function()
		mail.cursor = nil
	end
	_G.ClickSendMailItemButton = function()
		if mail.cursor and #mail.attached < 12 then
			mail.attached[#mail.attached + 1] = mail.cursor
			mail.cursor = nil
		end
	end
	_G.HasSendMailItem = function(i)
		return mail.attached[i] ~= nil
	end
	_G.ClearSendMail = function()
		mail.attached = {}
	end
	_G.GetSendMailPrice = function()
		return 30 * math.max(1, #mail.attached)
	end
	_G.GetMoney = function()
		return state.money or 100000
	end
	_G.SetSendMailMoney = function(copper)
		mail.money = copper
	end
	_G.SetSendMailCOD = function() end
	_G.SendMail = function(to, subject, body)
		if mail.blocked then -- this client wants a click for every letter
			mail.blocked = nil
			Mock.Fire("ADDON_ACTION_FORBIDDEN", "BagsNasty", "SendMail()")
			return
		end
		local letter = { to = to, subject = subject, body = body, items = {}, money = mail.money or 0 }
		state.money = (state.money or 100000) - 30 * math.max(1, #mail.attached) - letter.money
		mail.money = nil
		for _, a in ipairs(mail.attached) do
			letter.items[#letter.items + 1] = a.itemID .. "x" .. a.count
			local s = Slot(a.bag, a.slot)
			if s then
				s.count = s.count - a.count
				if s.count <= 0 then
					state.bags[a.bag].slots[a.slot] = nil
				end
			end
		end
		mail.attached = {}
		mail.sent[#mail.sent + 1] = letter
	end
	_G.C_FriendList = {
		GetNumFriends = function()
			return #(state.friends or {})
		end,
		GetFriendInfoByIndex = function(i)
			return (state.friends or {})[i]
		end,
	}
	_G.BNGetNumFriends = function()
		return #(state.bnFriends or {})
	end
	_G.C_BattleNet = {
		GetFriendAccountInfo = function(i)
			return (state.bnFriends or {})[i]
		end,
	}
	_G.C_GuildInfo = { GuildRoster = function() end }
	_G.GetNumGuildMembers = function()
		return #(state.guild or {})
	end
	_G.GetGuildRosterInfo = function(i)
		local g = (state.guild or {})[i]
		if g then
			return g.name, "Member", 2, g.level, "Class", "Zone", "", "", g.online, 0, g.classFile
		end
	end

	-- Legacy globals exist only when a test asks for them.
	_G.GetContainerNumSlots = nil
	_G.GetContainerItemInfo = nil
	if state.legacyContainer then
		_G.GetContainerNumSlots = function(bag)
			local b = Bag(bag)
			return b and b.size or 0
		end
		_G.GetContainerItemInfo = function(bag, slot)
			local s = Slot(bag, slot)
			if not s then
				return nil
			end
			return 134400, s.count, false, 1, false, false, "legacylink:" .. s.itemID, false, false, s.itemID, s.bound
		end
	end

	-- The game's loot history: state.loot = { time = n, [encounterID] = { drop, ... } }.
	_G.C_LootHistory = {
		GetLootHistoryTime = function()
			return state.loot and state.loot.time or nil
		end,
		GetAllEncounterInfos = function()
			local out = {}
			for id in pairs(state.loot or {}) do
				if type(id) == "number" then
					out[#out + 1] = { encounterID = id }
				end
			end
			return out
		end,
		GetSortedDropsForEncounter = function(id)
			return state.loot and state.loot[id] or nil
		end,
		GetSortedInfoForDrop = function(id, key)
			for _, drop in ipairs(state.loot and state.loot[id] or {}) do
				if drop.lootListKey == key then
					return drop
				end
			end
			return nil
		end,
	}
	_G.C_Item = {
		GetItemInfo = Maybe(state, "C_Item.GetItemInfo", function(item)
			local id = type(item) == "number" and item or tonumber(tostring(item):match("item:(%d+)"))
			local i = id and state.items[id]
			if not i or i.loaded == false then
				return nil
			end
			return i.name, "link", i.quality, i.itemLevel or 1, i.reqLevel or 0, i.typeName or "Miscellaneous",
				i.subtypeName or "Junk", i.maxStack or 20, i.equipLoc or "", 134400, i.sellPrice or 0, i.classID or 15,
				i.subclassID or 0, i.bindType or 0, 0, nil, i.reagent or false
		end),
		RequestLoadItemDataByID = function(id)
			Mock.requested[id] = (Mock.requested[id] or 0) + 1
		end,
		-- Instant facts come from the client's own files, so they answer even before loading.
		GetItemInfoInstant = function(id)
			local i = state.items[id]
			if not i then
				return nil
			end
			return id, i.typeName or "Miscellaneous", i.subtypeName or "Junk", i.equipLoc or "", 134400,
				i.classID or 15, i.subclassID or 0
		end,
		GetDetailedItemLevelInfo = function(link)
			local id = tonumber(tostring(link):match("item:(%d+)"))
			local i = id and state.items[id]
			return i and (i.realLevel or i.itemLevel) or nil
		end,
		GetItemGem = function(link, index)
			local fields = {}
			for f in ((tostring(link):match("item:([%-%d:]*)") or "") .. ":"):gmatch("([^:]*):") do
				fields[#fields + 1] = f
			end
			local gemID = tonumber(fields[index + 2] or "")
			local g = gemID and state.items[gemID]
			return g and g.name or nil
		end,
		GetItemSpell = function(id)
			local i = state.items[id]
			if i and i.spellID then
				return i.spellName, i.spellID
			end
			return nil
		end,
	}

	-- Item ids that stay the same while the item exists: "guid:<bag>:<slot>:<itemID>".
	local function GuidAt(bag, slot)
		local s = Slot(bag, slot)
		return s and (s.guid or ("guid:%d:%d:%d"):format(bag, slot, s.itemID)) or nil
	end
	_G.ItemLocation = {
		CreateFromBagAndSlot = function(_, bag, slot)
			return { bag = bag, slot = slot }
		end,
	}
	C_Item.GetItemGUID = function(loc)
		return GuidAt(loc.bag, loc.slot)
	end
	C_Item.IsItemGUIDInInventory = function(guid)
		for bag, b in pairs(state.bags) do
			for slot in pairs(b.slots) do
				if GuidAt(bag, slot) == guid then
					return true
				end
			end
		end
		return false
	end
	-- state.blockDelete: the game ignores the delete (as a blocked call would).
	Mock.deleted = {}
	C_Item.DeleteItem = function(guid) -- restricted-ok: mock
		Mock.deleted[#Mock.deleted + 1] = guid
		if state.blockDelete then
			return
		end
		for bag, b in pairs(state.bags) do
			for slot in pairs(b.slots) do
				if GuidAt(bag, slot) == guid then
					b.slots[slot] = nil
					return
				end
			end
		end
	end
	C_Item.GetItemFamily = function(id)
		local i = state.items[id]
		return i and i.family or 0
	end
	-- Lua 5.1 has no bit library; the game does.
	_G.bit = { band = function(a, b)
		local r, p = 0, 1
		while a > 0 and b > 0 do
			if a % 2 == 1 and b % 2 == 1 then
				r = r + p
			end
			a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
		end
		return r
	end }

	-- The loot window: state.loot = { { itemID = n, count = n }, ... } (nil entries are taken).
	_G.ERR_INV_FULL = "Inventory is full."
	Mock.looted = {}
	_G.GetNumLootItems = function()
		return state.loot and table.maxn(state.loot) or 0
	end
	_G.GetLootSlotLink = function(slot)
		local l = state.loot and state.loot[slot]
		local item = l and state.items[l.itemID]
		return l and ("|cff9d9d9d|Hitem:" .. l.itemID .. "::::::::|h[" .. tostring(item and item.name) .. "]|h|r") or nil
	end
	_G.GetLootSlotInfo = function(slot)
		local l = state.loot and state.loot[slot]
		local item = l and state.items[l.itemID]
		if not l then
			return nil
		end
		return 134400, item and item.name, l.count or 1, nil, item and item.quality, false, l.quest ~= nil, l.quest
	end
	_G.LootSlot = function(slot)
		Mock.looted[#Mock.looted + 1] = slot
		if state.loot then
			state.loot[slot] = nil
		end
	end

	_G.C_QuestLog = {
		GetNumQuestLogEntries = Maybe(state, "C_QuestLog.GetNumQuestLogEntries", function()
			return #state.quests, #state.quests
		end),
		GetInfo = function(index)
			local q = state.quests[index]
			if not q then
				return nil
			end
			return { title = q.title, questID = q.questID, level = q.level, isHeader = q.isHeader or false }
		end,
		GetQuestObjectives = function(questID)
			for _, q in ipairs(state.quests) do
				if q.questID == questID then
					return q.objectives or {}
				end
			end
			return {}
		end,
		IsComplete = function(questID)
			for _, q in ipairs(state.quests) do
				if q.questID == questID then
					return q.complete == true
				end
			end
			return false
		end,
		IsQuestFlaggedCompleted = function(questID)
			return state.completed[questID] == true
		end,
		GetAllCompletedQuestIDs = function()
			local ids = {}
			for questID, done in pairs(state.completed) do
				if done then
					ids[#ids + 1] = questID
				end
			end
			table.sort(ids)
			return ids
		end,
		GetLogIndexForQuestID = function(questID)
			for i, q in ipairs(state.quests) do
				if q.questID == questID then
					return i
				end
			end
			return nil
		end,
		IsRepeatableQuest = function(questID)
			return state.repeatable and state.repeatable[questID] == true or false
		end,
		GetTitleForQuestID = function(questID)
			for _, q in ipairs(state.quests) do
				if q.questID == questID then
					return q.title
				end
			end
			return nil
		end,
	}
	_G.C_SkillInfo = {
		GetSkillLineInfoByID = function(id)
			local rank = state.skills[id]
			if not rank then
				return nil
			end
			return { rank = rank, maxRank = 300 }
		end,
	}
	_G.C_SpecializationInfo = {
		GetSpecialization = function()
			return state.spec
		end,
		GetActiveSpecGroup = function()
			return state.specGroup or 1
		end,
	}
	_G.wipe = function(t)
		for k in pairs(t) do
			t[k] = nil
		end
		return t
	end
	_G.GetRealZoneText = function()
		return state.zone
	end
	_G.C_Map = {
		GetAreaInfo = function(areaID)
			return state.areas and state.areas[areaID]
		end,
		-- state.position = { mapID, x, y } (0 to 1): the player stands on that map.
		GetPlayerMapPosition = function(mapID)
			local p = state.position
			if not p or p[1] ~= mapID then
				return nil
			end
			return { GetXY = function()
				return p[2], p[3]
			end }
		end,
	}
	_G.ITEM_SPELL_TRIGGER_ONUSE = "Use:"
	_G.C_TooltipInfo = {
		GetItemByID = function(id)
			local i = state.items[id]
			if not i or i.loaded == false then
				return nil
			end
			local lines = { { leftText = i.name } }
			for _, text in ipairs(i.tip or {}) do -- other tooltip lines ("Conjured Item", "Already known")
				lines[#lines + 1] = { leftText = text }
			end
			if i.use then
				lines[#lines + 1] = { leftText = "|cff00ff00Use: " .. i.use .. "|r" }
			end
			return { type = 0, id = id, lines = lines }
		end,
	}
	-- Race names by raceID (the classic eight, as the client gives them).
	local RACE_NAMES = { "Human", "Orc", "Dwarf", "Night Elf", "Undead", "Tauren", "Gnome", "Troll" }
	_G.C_CreatureInfo = {
		GetRaceInfo = function(raceID)
			local name = RACE_NAMES[raceID]
			return name and { raceName = name, clientFileString = name:gsub(" ", ""), raceID = raceID } or nil
		end,
	}
	_G.C_Reputation = {
		GetFactionDataByID = function(id)
			local name = state.factions and state.factions[id]
			return name and { factionID = id, name = name } or nil
		end,
	}
	_G.GetActiveTalentGroup = nil
	_G.GetNumTalentTabs = state.talents and function()
		return #state.talents[1]
	end or nil
	_G.GetTalentTabInfo = state.talents and function(tab, _, _, group)
		local t = state.talents[group or 1][tab]
		-- Wrath-style returns: id, name, description, icon, pointsSpent, background
		return 260 + tab, t[1], "A tree.", 136048, t[2], "Shaman" .. t[1]
	end or nil
	-- Tooltips: post calls are kept so tests can run them on a fake tooltip.
	Mock.tooltipCalls = {}
	_G.TooltipDataProcessor = {
		AddTooltipPostCall = function(kind, fn)
			Mock.tooltipCalls[#Mock.tooltipCalls + 1] = { kind = kind, fn = fn }
		end,
	}
	_G.GameTooltip = NewFrame("GameTooltip", "GameTooltip")
	_G.Minimap = NewFrame("Minimap", "Minimap")
	Mock.settings = { categories = {}, opened = nil }
	_G.Settings = {
		RegisterCanvasLayoutCategory = function(panel, name)
			local category = { panel = panel, name = name }
			function category:GetID()
				return name
			end
			return category
		end,
		RegisterCanvasLayoutSubcategory = function(parent, panel, name)
			local category = { panel = panel, name = name, parent = parent }
			function category:GetID()
				return name
			end
			Mock.settings.subcategories = Mock.settings.subcategories or {}
			table.insert(Mock.settings.subcategories, category)
			return category
		end,
		RegisterAddOnCategory = function(category)
			Mock.settings.categories[#Mock.settings.categories + 1] = category
		end,
		OpenToCategory = function(id)
			Mock.settings.opened = id
		end,
	}
	if state.questieData then
		Mock.InstallQuestie(state, state.questieData)
	else
		_G.QuestDB, _G.ItemDB, _G.NpcDB, _G.ObjectDB = nil, nil, nil, nil
	end
	_G.LibQuestieDB = state.questie
	_G.QuestieLoader = state.questieLoader -- the Questie addon, when a test installs one
	_G.Auctionator = state.auctionator
	_G.Baganator = state.baganator
	_G.BagsNastyDB = state.savedDB
	_G.PackYerBagsDB = state.pybDB
	_G.LibStub, _G.PackYerBags, _G.BagsNastyAPI = nil, nil, nil
end

-- -------------------------------------------------------------------- QuestieDB

-- A QuestieDB stand-in with its public API: LibQuestieDB, QuestDB, ItemDB, NpcDB, ObjectDB.
-- data = { quests = { [id] = { field = value } }, items = {...}, npcs = {...}, objects = {...},
--          raceMaskById = {...}, classKeys = {...}, contract = 5 }
local function Entity(rows)
	return {
		GetAll = function(id, keys)
			local row = rows[id]
			if not row then
				return nil
			end
			local out = {}
			for i, key in ipairs(keys) do
				out[i] = row[key]
			end
			return out
		end,
		GetAllIds = function()
			local ids = {}
			for id in pairs(rows) do
				ids[#ids + 1] = id
			end
			table.sort(ids)
			return ids
		end,
	}
end

function Mock.InstallQuestie(state, data)
	local contract = data.contract or 5
	state.questie = {
		contractVersion = contract,
		readMode = "baked",
		RequireContract = function(need)
			if need <= contract then
				return true
			end
			return false, "contract " .. contract
		end,
		Support = {
			Get = function(name)
				if name == "ZoneDB" then
					return { private = { areaIdToUiMapId = data.uiMaps or {}, dungeons = data.dungeons } }
				end
			end,
		},
		Enum = {
			raceMaskById = data.raceMaskById or { [2] = 2, [5] = 16, [1] = 1 },
			factionRaceMasks = data.factionRaceMasks or { Alliance = 77, Horde = 178 },
			classKeys = data.classKeys or { SHAMAN = 64, WARRIOR = 1, MAGE = 128 },
		},
	}
	_G.QuestDB = Entity(data.quests or {})
	_G.ItemDB = Entity(data.items or {})
	_G.NpcDB = Entity(data.npcs or {})
	_G.ObjectDB = Entity(data.objects or {})
end

-- -------------------------------------------------------------------- boot

-- Loads every file the TOC lists into a fresh namespace. Returns the namespace.
function Mock.Boot(state, root)
	root = root or Mock.root or "./"
	Mock.state = state or Mock.DefaultState()
	Install(Mock.state)
	ADDON_FILES = ADDON_FILES or ReadToc(root)
	local ns = {}
	for _, file in ipairs(ADDON_FILES) do
		local chunk, err = loadfile(root .. file:gsub("\\", "/"))
		assert(chunk, err)
		chunk("BagsNasty", ns)
	end
	Mock.ns = ns
	return ns
end

-- Boot, log in, and let the first scan run.
function Mock.Login(state, root)
	local ns = Mock.Boot(state, root)
	Mock.Fire("PLAYER_LOGIN")
	Mock.RunTimers()
	return ns
end

function Mock.TocFiles(root)
	return ReadToc(root or Mock.root or "./")
end

-- Puts an item in a slot (and defines it, if it is new).
function Mock.Put(state, bag, slot, itemID, count, item, extra)
	if item then
		state.items[itemID] = item
	end
	local s = { itemID = itemID, count = count }
	for k, v in pairs(extra or {}) do
		s[k] = v
	end
	state.bags[bag].slots[slot] = s
	return s
end

return Mock
