-- Window: one reusable, movable text window with a copyable, scrollable edit box.
-- The text is selected when shown, so Ctrl+C copies it at once; Ctrl+A selects it again and
-- Escape closes the window. Built on first use from templates Blizzard's own Forever UI uses
-- (ButtonFrameTemplate, UIPanelScrollFrameTemplate).

local _, ns = ...

local Window = {}
ns.Window = Window

local NAME = "BagsNastyTextWindow"
local WIDTH, HEIGHT = 640, 460

local frame

-- Creates the window: a movable frame with a scrolling, selectable edit box.
local function Build()
	frame = CreateFrame("Frame", NAME, UIParent, "ButtonFrameTemplate")
	frame:SetSize(WIDTH, HEIGHT)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG") -- the settings window's strata: opened from it, raised above it
	frame:SetToplevel(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:SetClampedToScreen(true)
	frame:Hide()
	table.insert(UISpecialFrames, NAME)
	if type(ButtonFrameTemplate_HidePortrait) == "function" then
		pcall(ButtonFrameTemplate_HidePortrait, frame)
	end

	local hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	hint:SetPoint("TOPLEFT", 14, -32)
	hint:SetText("Ctrl+C copies the selected text. Ctrl+A selects all. Escape closes.")
	frame.hint = hint

	local scroll = CreateFrame("ScrollFrame", NAME .. "Scroll", frame, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 14, -52)
	scroll:SetPoint("BOTTOMRIGHT", -34, 14)
	frame.scroll = scroll

	local box = CreateFrame("EditBox", NAME .. "Text", scroll)
	box:SetMultiLine(true)
	box:SetAutoFocus(false)
	box:SetFontObject("ChatFontNormal")
	box:SetWidth(WIDTH - 60)
	box:SetMaxLetters(0)
	box:SetScript("OnEscapePressed", function()
		frame:Hide()
	end)
	box:SetScript("OnKeyDown", function(self, key)
		if key == "A" and IsControlKeyDown() then
			self:HighlightText()
		end
	end)
	-- The text is a report, not a form: typing puts the report back.
	box:SetScript("OnTextChanged", function(self, userInput)
		if userInput and frame.text then
			self:SetText(frame.text)
			self:HighlightText()
		end
	end)
	scroll:SetScrollChild(box)
	frame.box = box
end

-- Shows text under a title, selected so Ctrl+C copies it.
function Window.Show(title, text)
	if not frame then
		Build()
	end
	if frame.SetTitle then
		frame:SetTitle(title)
	end
	frame.text = text
	frame.box:SetText(text)
	frame:Show()
	frame:Raise()
	frame.box:SetFocus()
	frame.box:SetCursorPosition(0)
	frame.box:HighlightText()
	frame.scroll:SetVerticalScroll(0)
end

-- Closes the window.
function Window.Hide()
	if frame then
		frame:Hide()
	end
end

-- True while the window is open.
function Window.IsShown()
	return frame ~= nil and frame:IsShown()
end
