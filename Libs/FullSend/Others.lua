-- Others: mail helpers of other addons that sit where the mail list opens, beside the Send Mail
-- tab. EllesmereUI has an Alt List there, NaowhForever its Alts, Attach and Send Groups buttons.
-- The mail list does their job, so while it is on FullSend turns such a helper off: once, through
-- the helper's own on/off setting, with a line in the mail list and in /fs log saying so. The
-- setting on FullSend's Mail list page (shown when one of them is installed) brings them back,
-- and so does FullSend's power button. A helper the player turns on again in its own addon stays
-- on: the mail list then opens beside it instead of over it.
--
-- Saved: db.others[key] = { keys = { ... } } for a helper FullSend turned off (and which of its
-- switches were on), so only those come back. db.takeOver = false leaves every helper alone.
-- Nothing here reads another addon's files or frames beyond its saved on/off switch.

local _, top = ...
local ns = top.FullSend or top -- its own table when built into BagsNasty (Core.lua)
local L = ns.L

local Others = {}
ns.Others = Others

-- fn(...)'s results under pcall, or nil when fn is missing or fails.
local function Ask(fn, ...)
	if type(fn) ~= "function" then
		return nil
	end
	local ok, a, b = pcall(fn, ...)
	if not ok then
		return nil
	end
	return a, b
end

-- EllesmereUI's saved settings while its window skins are loaded, or nil.
local function Ellesmere()
	local db = _G.EllesmereUIDB
	return type(db) == "table" and ns.Compat.IsAddOnLoaded("EllesmereUIBlizzardSkin") and db or nil
end

-- NaowhForever's quality of life settings (Get and Set by key), or nil.
local function Naowh()
	local addon = _G.NaowhForever
	local store = type(addon) == "table" and addon.QoLSettings
	if type(store) == "table" and type(store.Get) == "function" and type(store.Set) == "function" then
		return store
	end
	return nil
end

local NAOWH_KEYS = { "mailAlts", "mailQuickAttach", "mailGroups" } -- its three buttons beside the Send tab
local NAOWH_ROOM = 72 -- how far its buttons reach out from the mail window
local ELLESMERE_ROOM = 214 -- its Alt List, with the gap it keeps

-- Each helper: key (saved under), label (as a sentence names it), present(), on() -> the names
-- of its switches that are on (nil when none), off(keys) -> true when they went off, back(keys),
-- room() -> how far its pieces reach out to the right of the mail window while on.
Others.HELPERS = {
	{
		key = "EllesmereUI",
		label = L["EllesmereUI's Alt List"],
		present = function()
			return Ellesmere() ~= nil
		end,
		on = function()
			local db = Ellesmere()
			return db and db.mailAltList == true and { "mailAltList" } or nil
		end,
		off = function()
			local db = Ellesmere()
			if not db then
				return false
			end
			db.mailAltList = false
			local list = _G.EllesmereUIMailAltList -- its panel, when it is up already
			if type(list) == "table" and type(list.Hide) == "function" then
				pcall(list.Hide, list)
			end
			return true
		end,
		back = function()
			local db = Ellesmere()
			if db then
				db.mailAltList = true
			end
		end,
		room = function()
			local list = _G.EllesmereUIMailAltList
			local width = type(list) == "table" and type(list.GetWidth) == "function" and ns.Number((Ask(list.GetWidth, list)))
			return width and width > 0 and (width + 14) or ELLESMERE_ROOM
		end,
	},
	{
		key = "NaowhForever",
		label = L["NaowhForever's mail buttons"],
		present = function()
			return Naowh() ~= nil
		end,
		on = function()
			local store = Naowh()
			if not store or Ask(store.Get, "enabled") == false then
				return nil
			end
			local keys = {}
			for _, key in ipairs(NAOWH_KEYS) do
				if Ask(store.Get, key) == true then
					keys[#keys + 1] = key
				end
			end
			return keys[1] and keys or nil
		end,
		off = function(keys)
			local store = Naowh()
			if not store then
				return false
			end
			for _, key in ipairs(keys) do
				pcall(store.Set, key, false)
			end
			for _, key in ipairs(keys) do
				if Ask(store.Get, key) == true then
					return false -- it did not take: leave the rest to the player
				end
			end
			return true
		end,
		back = function(keys)
			local store = Naowh()
			for _, key in ipairs(store and keys or {}) do
				pcall(store.Set, key, true)
			end
		end,
		room = function()
			return NAOWH_ROOM
		end,
	},
}

-- db.others, made on first use.
local function Saved()
	local db = ns.db
	if type(db.others) ~= "table" then
		db.others = {}
	end
	return db.others
end

-- The installed helpers' labels (for the settings row), in order. Empty when none is installed.
function Others.Present()
	local out = {}
	for _, helper in ipairs(Others.HELPERS) do
		if helper.present() then
			out[#out + 1] = helper.label
		end
	end
	return out
end

-- True when FullSend may turn helpers off: the mail list is on and the setting allows it.
function Others.TakesOver()
	return ns.db ~= nil and ns.db.mailEnabled ~= false and ns.db.takeOver ~= false
end

-- Turns off each helper that is on and that FullSend has not turned off before. Remembers what
-- it switched, says so once in the mail list (Others.note) and in the log.
function Others.Settle()
	if not Others.TakesOver() then
		return
	end
	local saved = Saved()
	for _, helper in ipairs(Others.HELPERS) do
		local keys = saved[helper.key] == nil and helper.present() and helper.on() or nil
		if keys and helper.off(keys) then
			saved[helper.key] = { keys = keys }
			Others.note = (L["%s is off now: this list does its job. FullSend's settings bring it back."]):format(helper.label)
			ns.Log((L["Turned off %s. FullSend's settings bring it back."]):format(helper.label))
		end
	end
end

-- Turns back on what FullSend turned off, and forgets it (the setting was unticked, or FullSend
-- was turned off).
function Others.Restore()
	local saved = Saved()
	for _, helper in ipairs(Others.HELPERS) do
		local record = saved[helper.key]
		if type(record) == "table" then
			if helper.present() then
				helper.back(type(record.keys) == "table" and record.keys or {})
				ns.Log((L["Turned %s back on. It may need a /reload to show."]):format(helper.label))
			end
			saved[helper.key] = nil
		end
	end
	Others.note = nil
end

-- The setting or the power button changed: turn helpers off, or bring them back.
function Others.Apply()
	if Others.TakesOver() then
		Others.Settle()
	else
		Others.Restore()
	end
end

-- How far to the right of the mail window the mail list opens: past whatever a helper that is
-- still on shows there.
function Others.Room()
	local room = 0
	for _, helper in ipairs(Others.HELPERS) do
		if helper.present() and helper.on() then
			room = math.max(room, helper.room())
		end
	end
	return room
end

-- At login: settle at every mailbox visit (the other addons have read their settings by then).
function Others.Setup()
	ns.Listen("MAIL_OPEN", function()
		Others.Settle()
	end)
end
