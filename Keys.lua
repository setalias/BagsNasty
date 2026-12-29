-- Keys: the names of keys and mouse buttons, and the control that lets the player pick one. Shared with
-- LootScooper, see LootKey.lua.

local _, ns = ...
local L = ns.L
local Kit = LibStub("ForeverKit-1")

local Keys = {}
ns.Keys = Keys

local MODIFIERS = { LALT = "ALT", RALT = "ALT", LCTRL = "CTRL", RCTRL = "CTRL", LSHIFT = "SHIFT", RSHIFT = "SHIFT" }
local NAMES = { ALT = L["Alt"], CTRL = L["Ctrl"], SHIFT = L["Shift"],
	BUTTON1 = L["Left click"], BUTTON2 = L["Right click"], BUTTON3 = L["Middle click"],
	MOUSEWHEELUP = L["Wheel up"], MOUSEWHEELDOWN = L["Wheel down"] }
Keys.MODIFIERS = MODIFIERS

-- Mouse buttons, as click handlers and GLOBAL_MOUSE_DOWN name them, to binding names.
local BUTTONS = { LeftButton = "BUTTON1", RightButton = "BUTTON2", MiddleButton = "BUTTON3" }
Keys.BUTTONS = BUTTONS

-- Mouse buttons and the wheel by themselves, for a key that may be one: "BUTTON4", "SHIFT-MOUSEWHEELUP". The left
-- and right button are never one. what: the button as click handlers name it, or 1 or -1 for the wheel.
function Keys.MouseCombo(what)
	if type(what) == "number" then
		return Keys.Combo(what > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
	end
	local n = what == "MiddleButton" and "3" or type(what) == "string" and what:match("^Button(%d+)$")
	return n and Keys.Combo("BUTTON" .. n) or nil
end

-- A mouse click as a combo, only with a modifier held ("ALT-BUTTON1"). A bare click is never a key.
function Keys.ClickCombo(button)
	local name = BUTTONS[button]
	if not name then
		return nil
	end
	local combo = Keys.Combo(name)
	if combo == name then
		return nil
	end
	return combo
end

-- True for a mouse combo ("ALT-BUTTON1").
local function IsClick(combo)
	return type(combo) == "string" and combo:find("BUTTON%d$") ~= nil
end
Keys.IsClick = IsClick

-- True when a modifier check (IsAltKeyDown...) says the key is held.
local function Down(fn)
	return type(fn) == "function" and fn() == true
end

-- A key press as one name: "W", "ALT-W", "CTRL-SHIFT-Q", or a modifier on its own ("ALT").
function Keys.Combo(key)
	if MODIFIERS[key] then
		return MODIFIERS[key]
	end
	local prefix = ""
	if Down(IsAltKeyDown) then
		prefix = prefix .. "ALT-"
	end
	if Down(IsControlKeyDown) then
		prefix = prefix .. "CTRL-"
	end
	if Down(IsShiftKeyDown) then
		prefix = prefix .. "SHIFT-"
	end
	return prefix .. key
end

-- "Alt + W" for people; "Off" when there is no key.
function Keys.Label(combo)
	if type(combo) ~= "string" or combo == "" then
		return L["Off"]
	end
	local parts = {}
	for part in combo:gmatch("[^-]+") do
		local side = part:match("^BUTTON(%d+)$")
		parts[#parts + 1] = NAMES[part] or side and L["Mouse %d"]:format(tonumber(side)) or part
	end
	return table.concat(parts, " + ")
end

-- Keys that cannot be a key of ours: Escape closes things, and the rest are not real keys.
Keys.REFUSED = { ESCAPE = true, PRINTSCREEN = true, UNKNOWN = true }

-- A key picker for the setting ns.db[key]. Left-click, then press a key (or a combo like Alt + W,
-- or a modifier + mouse click, or with alone a modifier on its own). Escape cancels, a right-click
-- clears it. changed() runs after a change.
function Keys.Picker(parent, key, alone, changed, mouse)
	local b = Kit.FlatButton(parent, "", 170, nil)
	if mouse then
		b:RegisterForClicks("AnyUp")
	else
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
	end
	local capturing, modifier = false, nil
	b.Refresh = function()
		if capturing then
			b.label:SetText(modifier and (Keys.Label(modifier) .. " + ...") or L["Press a key..."])
		else
			b.label:SetText(ns.db[key] and Keys.Label(ns.db[key]) or L["Off"])
		end
	end
	b.Value = function() -- for the window's "Reset page"
		return ns.db[key]
	end
	local function Stop()
		capturing, modifier = false, nil
		b:EnableKeyboard(false)
		b:EnableMouseWheel(false) -- the page scrolls again
		b.Refresh()
	end
	local function Save(combo)
		ns.db[key] = combo
		Stop()
		if changed then
			changed()
		end
	end
	b:SetScript("OnClick", function(_, button)
		-- While capturing, a click with a modifier held is the key ("Alt + Left click").
		local click = capturing and (mouse and Keys.MouseCombo(button) or Keys.ClickCombo(button))
		if click then
			Save(click)
			return
		end
		if button == "RightButton" then
			Save(false)
			return
		end
		if capturing or button ~= "LeftButton" then
			return
		end
		if ns.InCombat() then
			b.label:SetText(L["After combat"])
			return
		end
		capturing, modifier = true, nil
		b:EnableKeyboard(true)
		b:EnableMouseWheel(mouse == true)
		-- The key pressed next is for this picker, not the game.
		-- restricted-ok: out of combat (checked above), from the player's click.
		b:SetPropagateKeyboardInput(false)
		b.Refresh()
	end)
	b:SetScript("OnKeyDown", function(_, pressed)
		if not capturing then
			return
		end
		if pressed == "ESCAPE" then
			Stop()
		elseif Keys.MODIFIERS[pressed] then
			modifier = Keys.MODIFIERS[pressed]
			b.Refresh()
		elseif not Keys.REFUSED[pressed] then
			Save(Keys.Combo(pressed))
		end
	end)
	if mouse then
		b:SetScript("OnMouseWheel", function(_, delta)
			if capturing then
				Save(Keys.MouseCombo(delta))
			end
		end)
	end
	-- A modifier pressed and let go on its own is the key itself ("Alt").
	b:SetScript("OnKeyUp", function(_, pressed)
		if capturing and modifier and Keys.MODIFIERS[pressed] == modifier then
			if alone then
				Save(modifier)
			else
				modifier = nil
				b.Refresh()
			end
		end
	end)
	b:SetScript("OnHide", Stop)
	-- Setting a key script turns keyboard input on, and a frame that takes keys without passing
	-- them on blocks the whole keyboard. The picker only listens after a click.
	Stop()
	return b
end
