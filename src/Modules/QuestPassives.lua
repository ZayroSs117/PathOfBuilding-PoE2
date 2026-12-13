-- The character API includes quest flags in passives.hashes. PoB's playable
-- tree omits them. Some imports have only flags, others also list quest_stats.
-- Source: https://data.exiledata.dev/poe2/1.0.0.3.3/passive_skill_trees/Default.min.json
-- SHA-256: 95891ddee63656c1b74133cf639ebe08d0139c6abec60d0d212cfb5f20042609
-- passives with id starting "QuestFlagRewardPassive", is_free true,
-- skill_points == 0 and weapon_set_points == 0. A flag does not tell us
-- which option was chosen for rewards such as Clan Relics.
-- config refers to Info in Data/QuestRewards.lua. Only set this for fixed
-- stats with a matching PoB checkbox. Do not synthesise modifiers or choices.
local rewards = {
	[7753] = { name = "Uhtred's Boon" },
	[7855] = { name = "Tattoo of Ngamahu" },
	[9654] = { name = "Eye of Hinekora", config = "Silent Hall" },
	[14354] = { name = "Gemrot Skull", config = "Ignagduk" },
	[17386] = { name = "Candlemass' Essence", config = "Candlemass" },
	[22820] = { name = "Clan Relics" },
	[30762] = { name = "Tattoo of Tawhoa" },
	[34570] = { name = "Head of the Winter Wolf", config = "Beira" },
	[44745] = { name = "Vorana's Boon" },
	[46213] = { name = "Gembloom Skull", config = "King In The Mists" },
	[48343] = { name = "Mysterious Vial", config = "Molten Shrine" },
	[49123] = { name = "The Flame Core", config = "Blackjaw" },
	[49308] = { name = "Sisters of Garukhan", config = "Sisters of Garukhan Shrine" },
	[52660] = { name = "Venom Draught" },
	[55625] = { name = "Gemcrust Skull", config = "Lythara" },
	[57906] = { name = "Medved's Boon" },
	[61559] = { name = "Tattoo of Tasalio" },
	[61963] = { name = "Karui Lesson" },
	[64768] = { name = "Goddess of Justice" },
}

local quest = { }

-- Only look up common hashes. Never shadow a real node or a class alias.
function quest.lookup(tree, id)
	if tree and tree.treeVersion == "1_0" and not tree.nodes[id]
		and not (tree.switchableNodes and tree.switchableNodes[id]) then
		return rewards[id]
	end
end

return quest
