-- Recipes: which of the account's recipes use a crafting material, for item tooltips.
--
-- Asked 2026-12-23: on an alt, a herb's tooltip lists what the account can make with it, whichever
-- character knows the recipe, without naming the character. A profession window that is opened
-- records that character's learned recipes (account wide, in BagsNastyDB.recipes):
--   recipes[characterKey][skillLine] = { [recipeID] = { "Recipe name", itemID, count, ... } }
-- Until a character has opened a profession's window, its recipes are not known.

local _, ns = ...
local L = ns.L

local Recipes = {}
ns.Recipes = Recipes

-- Names listed on the tooltip before "and N more". High enough that a herb is never cut short (the
-- most used one had 9 known recipes on a level 60 alchemist and cook); vials and spices are.
Recipes.MAX_NAMES = 12

-- Forever gives each gathering profession a second skill line, and either one may carry the rank.
local TWIN_LINES = { [182] = 2944, [186] = 2946, [393] = 2947, [2944] = 182, [2946] = 186, [2947] = 393 }

-- Reagent item -> sorted list of recipe names, built on first use and after every new scan.
local index

-- The saved recipes, or nil before the settings are loaded.
local function Saved()
	if not ns.db then
		return nil
	end
	if type(ns.db.recipes) ~= "table" then
		ns.db.recipes = {}
	end
	return ns.db.recipes
end

-- Saves one character's learned recipes of one profession, replacing what was there.
-- recipes: { [recipeID] = { name =, reagents = { [itemID] = count } } }
function Recipes.Record(characterKey, skillLine, recipes)
	local saved = Saved()
	if not saved or not characterKey or not skillLine or type(recipes) ~= "table" then
		return
	end
	local list = {}
	for recipeID, recipe in pairs(recipes) do
		local entry = { recipe.name }
		for itemID, count in pairs(recipe.reagents or {}) do
			entry[#entry + 1] = itemID
			entry[#entry + 1] = count
		end
		list[recipeID] = entry
	end
	saved[characterKey] = type(saved[characterKey]) == "table" and saved[characterKey] or {}
	saved[characterKey][skillLine] = list
	index = nil
end

-- Drops a character's professions they no longer have. skills: { [skillLine] = { rank } }. A skill
-- line Compat.Skills never looks up stays, since its absence says nothing.
function Recipes.Forget(characterKey, skills)
	local saved = Saved()
	local mine = saved and characterKey and saved[characterKey]
	if type(mine) ~= "table" or type(skills) ~= "table" then
		return
	end
	for skillLine in pairs(mine) do
		if ns.Compat.PROFESSION_LINES[skillLine] and not skills[skillLine] and not skills[TWIN_LINES[skillLine] or 0] then
			mine[skillLine] = nil
			index = nil
		end
	end
end

-- Builds the reagent index from every character's saved recipes. One name per recipe, even
-- when several characters know it.
local function Build()
	index = {}
	local seen = {}
	for _, professions in pairs(Saved() or {}) do
		for _, list in pairs(type(professions) == "table" and professions or {}) do
			for _, entry in pairs(type(list) == "table" and list or {}) do
				local name = type(entry) == "table" and entry[1]
				if type(name) == "string" then
					for i = 2, #entry - 1, 2 do
						local itemID = entry[i]
						if type(itemID) == "number" then
							seen[itemID] = seen[itemID] or {}
							if not seen[itemID][name] then
								seen[itemID][name] = true
								index[itemID] = index[itemID] or {}
								table.insert(index[itemID], name)
							end
						end
					end
				end
			end
		end
	end
	for _, names in pairs(index) do
		table.sort(names)
	end
end

-- Sorted names of the account's recipes that use this item, or nil.
function Recipes.UsesFor(itemID)
	if not index then
		Build()
	end
	return index[itemID]
end

-- Tooltip lines for an item: { { text, r, g, b, wrap }, ... }, or nil when no known recipe uses it
-- or the setting is off.
function Recipes.LinesFor(itemID)
	if not ns.db or ns.db.recipeTooltips == false then
		return nil
	end
	local names = Recipes.UsesFor(itemID)
	if not names or #names == 0 then
		return nil
	end
	local shown = {}
	for i = 1, math.min(#names, Recipes.MAX_NAMES) do
		shown[i] = names[i]
	end
	local text = table.concat(shown, ", ")
	if #names > Recipes.MAX_NAMES then
		text = text .. " " .. L["and %d more"]:format(#names - Recipes.MAX_NAMES)
	end
	return {
		{ L["Your recipes that use it:"], 0.9, 0.9, 0.9, false },
		{ "    " .. text, 0.7, 0.7, 0.7, true },
	}
end

-- Reads the open profession window, a moment after it opens or changes (the list fills in
-- over a few updates), and never in a fight.
local pending = false
function Recipes.Scan()
	pending = false
	local key = ns.snapshot and ns.snapshot.characterKey or ns.Compat.CharacterKey()
	local skillLine, recipes = ns.Compat.ProfessionRecipes()
	if key and skillLine and recipes and next(recipes) then
		Recipes.Record(key, skillLine, recipes)
	end
end

-- Queues a scan half a second out, once per burst of updates.
local function Queue()
	if pending then
		return
	end
	pending = true
	C_Timer.After(0.5, Recipes.Scan)
end

ns.On("TRADE_SKILL_SHOW", Queue)
ns.On("TRADE_SKILL_LIST_UPDATE", Queue)

ns.Listen("LOGIN", function()
	local key = ns.Compat.CharacterKey()
	local skills = ns.Compat.Skills()
	if key and next(skills) then
		Recipes.Forget(key, skills)
	end
end)
