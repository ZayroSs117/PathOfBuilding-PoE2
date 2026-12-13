local details = LoadModule("Modules/GuideGemDetails")

local function joined(rows, kind)
	local result = { }
	for _, row in ipairs(rows) do
		assert.is_string(row.kind)
		assert.is_string(row.text)
		assert.is_not_equal("", row.text)
		if not kind or row.kind == kind then table.insert(result, row.text) end
	end
	return table.concat(result, "\n")
end

local function prop(name, text)
	return { name = name, values = text and { { text, 0 } } or { } }
end

describe("Guide gem details", function()
	it("uses PoB's exact Rapid Attacks I modifier and checks the base skill type", function()
		local rows = details.lines("Rapid Attacks I", nil, "Charged Slash")
		assert.are.equal("Supported Skills have 15% increased Attack Speed", joined(rows, "effect"))
		assert.matches("Supports Attacks", joined(rows, "description"))
		assert.matches("Charged Slash", joined(rows, "target"))
		assert.matches("compatible with base skill", joined(rows, "target"))
		local excluded = details.lines("Rapid Attacks I", nil, "Herald of Ash")
		assert.matches("do not match", joined(excluded, "target"))
	end)

	it("reads the real Rage I support page, strips GGG links and skips socketing instructions", function()
		local raw = {
			support = true, secDescrText = "Supports [Melee] Attacks that [Hit].",
			descrText = "Place into an empty support socket.",
			gemTabs = { { name = "Support", pages = { { skillName = "", stats = {
				"Supported Skills grant 3 [Rage|Rage] on [Melee] [Hit]",
			} } } } },
			explicitMods = { "Supported Skills grant 3 Rage on Melee Hit" },
		}
		local rows = details.lines("Rage I", raw, "Bloodied Blade")
		assert.are.equal("effect", rows[1].kind)
		assert.are.equal("Supported Skills grant 3 Rage on Melee Hit", joined(rows, "effect"))
		assert.are.equal("Supports Melee Attacks that Hit.", joined(rows, "description"))
		assert.is_nil(joined(rows):find("socket"))
		assert.are.equal(joined(rows, "effect"), joined(details.lines("Rage I"), "effect"))
	end)

	it("uses linked skill values for Defensive Stance and preserves the exact cost and strength requirement", function()
		local raw = {
			support = true, properties = {
				prop("[SupportGem|Support]"), prop("[SupportGemCategory|Category]", "Defensive Stance"),
				prop("", "Stats scale to parent gem level"), prop("Cost Multiplier", "110%"),
			},
			supportGemRequirements = { prop("+5 [Strength|Str]", "(5)") },
			gemTabs = { { name = "Support", pages = { { skillName = "", stats = {
				"Gain [Guard] equal to 5% of maximum [Life] plus 30",
				"[Guard] duration is 4 seconds",
			} } } } },
		}
		local before = copyTable(raw)
		local rows = details.lines("Defensive Stance", raw, "Bloodied Blade")
		assert.are.equal("Gain Guard equal to 5% of maximum Life plus 30\nGuard duration is 4 seconds", joined(rows, "effect"))
		assert.matches("Bloodied Blade", joined(rows, "target"))
		assert.matches("compatible with base skill", joined(rows, "target"))
		assert.matches("%+5 Str %(5%)", joined(rows, "requirement"))
		assert.matches("Stats scale to parent gem level", joined(rows, "meta"))
		assert.matches("Cost Multiplier 110%%", joined(rows, "meta"))
		assert.matches("Engraving tier 2", joined(rows, "meta"))
		assert.are.same(before, raw)
	end)

	it("does not mistake the support's engraving tier for a parent level", function()
		local base = details.lines("Defensive Stance", nil, "Bloodied Blade")
		assert.matches("5%% of maximum Life plus %(5%-100%)", joined(base, "effect"))
		assert.matches("Guard duration is 4 seconds", joined(base, "effect"))
		assert.matches("Parent skill levels", joined(base, "meta"))
		local linked = details.lines("Defensive Stance", nil, "Bloodied Blade", 6)
		assert.matches("5%% of maximum Life plus 30", joined(linked, "effect"))
		assert.matches("Parent skill level 6", joined(linked, "meta"))
	end)

	it("keeps each active page's effects, level and requirements in the order supplied by GGG", function()
		local raw = {
			properties = { prop("Level", "6"), prop("Cost", "17 Mana"), prop("Attack Damage", "92%") },
			requirements = { prop("Level", "18"), { name = "Str", values = { { "21", 0 } }, displayMode = 1 } },
			weaponRequirements = { prop("", "[Sword|One Hand Sword]"), prop("", "[Sword|Two Hand Sword]") },
			gemTabs = {
				{ name = "Bloodied Blade", pages = {
					{ skillName = "Strikes", stats = { "Strike effect" } },
					{ skillName = "Explosion", stats = { "Explosion effect" }, properties = { prop("Attack Damage", "102%") } },
				} },
				{ name = "Ready Stance", pages = { { skillName = "Ready Stance", description = "Hold to enter [Ready Stance]." } } },
			},
		}
		local rows = details.lines("Bloodied Blade", raw)
		local text = joined(rows)
		assert.matches("Strikes\nStrike effect\nExplosion\nExplosion effect\nAttack Damage 102%%", text)
		assert.matches("Ready Stance\nHold to enter Ready Stance%.", text)
		assert.matches("Level 6\nCost 17 Mana\nAttack Damage 92%%", text)
		assert.matches("Requires Level 18, 21 Str", joined(rows, "requirement"))
		assert.matches("Requires One Hand Sword, Two Hand Sword", joined(rows, "requirement"))
		assert.are.equal("", joined(rows, "target"))
	end)

	it("handles unknown gems without displaying raw keys or inventing values", function()
		local rows = details.lines("Uncatalogued Skill", {
			properties = { prop("{0} Mana", "17") },
			explicitMods = { "Gain 2 [Rage|Rage]" },
		})
		assert.are.equal("Gain 2 Rage", joined(rows, "effect"))
		assert.are.equal("17 Mana", joined(rows, "meta"))
		assert.are.equal("No gem details available.", joined(details.lines("Unknown Skill")))
		local unranked = details.lines("Living Lightning", nil, "Charged Slash")
		assert.matches("does not specify the support rank", joined(unranked, "meta"))
		assert.are.equal("", joined(unranked, "effect"))
	end)

	it("fills missing costs and damage only when the exact active level is known", function()
		local active = details.lines("Charged Slash", { level = 8 })
		assert.matches("Cost 11 Mana", joined(active, "meta"))
		assert.matches("Attack Damage 113%% of base", joined(active, "meta"))
		assert.is_nil(joined(details.lines("Charged Slash"), "meta"):find("Cost 11 Mana"))
	end)
end)
