-- Window: BagsNasty's one copyable text window (exports, diagnostics, the log, reports). The
-- window itself is the kit's (Libs/ForeverKit/TextWindow.lua); this file only names it.
-- The text is selected when shown, so Ctrl+C copies it at once; Escape closes the window.

local _, ns = ...
local Kit = LibStub("ForeverKit-1")

local Window = {}
ns.Window = Window

local window = Kit.NewTextWindow("BagsNastyTextWindow") -- built the first time it is shown

-- Shows text under a title, selected so Ctrl+C copies it.
function Window.Show(title, text)
	window:Show(title, text)
end

-- Closes the window.
function Window.Hide()
	window:Hide()
end

-- True while the window is open.
function Window.IsShown()
	return window:IsShown()
end
