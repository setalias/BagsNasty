-- What tools/check-locales.lua checks in BagsNasty: the files whose L["..."] texts need a
-- translation, and the texts that come from data (hand notes, event names, quest list headings).
local function Read(path)
	local f = assert(io.open(path, "rb"))
	local s = f:read("*a")
	f:close()
	return s
end

return {
	code = {
		"Core.lua", "Assess.lua", "Wording.lua", "Export.lua", "Verdicts.lua", "Tooltip.lua", "Recipes.lua", "Overlay.lua",
		"Welcome.lua", "Keys.lua", "Waypoint.lua", "MapPins.lua", "Rolls.lua", "LootPopup.lua", "LootMarks.lua",
		"LootKey.lua", "LootPage.lua", "Picker.lua",
		"Commands.lua", "Settings.lua", "Options.lua",
	},
	data = function()
		local out = {}
		local ns = {}
		assert(loadfile("HandData.lua"))("BagsNasty", ns)
		local D = ns.HandData
		for _, entry in pairs(D.HAND) do
			out[#out + 1] = entry[2]
			out[#out + 1] = entry.others and entry.others[2]
		end
		for _, why in pairs(D.KEPT_FOR) do
			out[#out + 1] = why
		end
		for _, why in pairs(D.TOOLS) do
			out[#out + 1] = why
		end
		for _, classes in pairs(D.KEPT_FOR_CLASS) do
			for _, why in pairs(classes) do
				out[#out + 1] = why
			end
		end
		for _, note in pairs(D.REWARD_NOTES) do
			out[#out + 1] = note
		end
		for _, note in pairs(D.TURNIN_REWARD_NOTES) do
			out[#out + 1] = note
		end
		for _, quest in pairs(D.QUESTS) do
			for _, piece in ipairs(quest.pieces) do
				out[#out + 1] = piece.wing
			end
		end
		for _, name in pairs(D.EVENT_SORTS) do
			if type(name) == "string" then
				out[#out + 1] = name
			end
		end
		for _, name in pairs(D.SEASONAL_QUESTS) do
			out[#out + 1] = name
		end
		local quest = Read("QuestData.lua")
		-- the completed quests list's headings
		local sorts = quest:match("local SORT_NAMES = (%b{})")
		for name in sorts:gmatch('"([^"]+)"') do
			out[#out + 1] = name
		end
		out[#out + 1] = "Other"
		-- why QuestieDB can't be read (shown on the Overview page)
		for reason in quest:gmatch('return nil, "([^"]+)"') do
			out[#out + 1] = reason
		end
		out[#out + 1] = "missing."
		out[#out + 1] = "QuestieDB did not list its quests."
		return out
	end,
}
