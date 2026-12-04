std = "lua51"
max_line_length = 120
exclude_files = { "tools/**", ".luacheckrc" }

-- Globals the addon defines.
globals = {
	"BagsNastyDB",
	"SLASH_BAGSNASTY1",
	"SLASH_BAGSNASTY2",
	"SlashCmdList",
	"BagsNasty_OnCompartmentClick",
}

-- Game API the addon reads.
read_globals = {
	"issecretvalue",
	"CreateFrame",
	"UIParent",
	"UISpecialFrames",
	"DEFAULT_CHAT_FRAME",
	"InCombatLockdown",
	"IsControlKeyDown",
	"ButtonFrameTemplate_HidePortrait",
	"GetBuildInfo",
	"UnitLevel",
	"UnitClass",
	"UnitRace",
	"UnitFactionGroup",
	"UnitName",
	"GetRealmName",
	"Enum",
	"BANK_CONTAINER",
	"NUM_BANKBAGSLOTS",
	"C_Bank",
	"date",
	"GetContainerNumSlots",
	"GetContainerNumFreeSlots",
	"GetContainerItemInfo",
	"GetContainerItemQuestInfo",
	"GetItemInfo",
	"GetSpecialization",
	"IsAddOnLoaded",
	"NUM_BAG_SLOTS",
	"NUM_TOTAL_EQUIPPED_BAG_SLOTS",
	"WOW_PROJECT_ID",
	"WOW_PROJECT_CAMELOT",
	"C_AddOns",
	"C_Container",
	"C_Item",
	"C_QuestLog",
	"C_SkillInfo",
	"C_SpecializationInfo",
	"C_Timer",
	"LibQuestieDB",
	"Auctionator",
	"Baganator",
	"PawnGetItemValue",
	"time",
	"unpack",
}

files["tests/**"] = {
	globals = { "_G" },
	allow_defined_top = true,
	max_line_length = false,
	ignore = { "111", "112", "113", "122", "142", "143", "212" },
}
