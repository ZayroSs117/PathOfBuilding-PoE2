local coach = LoadModule("Modules/GuideCoach")

describe("Guide coach", function()
	local function equipped(name, supports, level)
		local skill = { typeLine = name, socketedItems = { } }
		if level then
			skill.properties = { { name = "Level", values = { { tostring(level) } } } }
		end
		for _, support in ipairs(supports or { }) do
			table.insert(skill.socketedItems, { typeLine = support, support = true })
		end
		return skill
	end

	before_each(function()
		newBuild()
	end)

	it("reserves each linked support before suggesting moves and distinguishes rank from uncut tier", function()
		local variant = { skills = {
			{ name = "Charged Slash", supports = { "Lightning Attunement", "Elemental Armament II", "Rapid Attacks I" } },
			{ name = "Bloodied Blade", supports = { "Defensive Stance", "Rapid Attacks I", "Ancestral Advantage" } },
			{ name = "Herald of Ash", supports = { "Magnified Area I" } },
		} }
		local character = { level = 27, skills = {
			equipped("Charged Slash", { "Lightning Attunement", "Elemental Armament I" }, 7),
			equipped("Bloodied Blade", { "Rapid Attacks I" }, 7),
			equipped("Herald of Ash", { "Defensive Stance" }, 4),
		} }
		local report = coach.compare(build, variant, character)
		assert.equals(27, report.level)
		assert.equals(3, report.skillCount)
		assert.equals(4, report.supportCount)
		assert.equals(7, report.equippedCount)
		assert.equals(10, report.total)
		assert.equals(5, report.matched)
		assert.equals(3, report.missingSupports)
		assert.equals(1, report.misplaced)
		assert.equals(1, report.upgrades)
		assert.equals("upgrade", report.rows[3].status)
		assert.equals(2, report.rows[3].tier)
		assert.equals("missing", report.rows[4].status)
		assert.equals("misplaced", report.rows[6].status)
		assert.matches("Elemental Armament II", report.nextStep)
		assert.matches("niv. 2", report.nextStep, 1, true)
		assert.matches("Herald of Ash", coach.answer(report, "Où mettre Defensive Stance ?"))
		assert.matches("Charged Slash", coach.answer(report, "Quels soutiens il me manque ?"))
		assert.matches("niv. 3", coach.answer(report, "Quel niveau pour Ancestral Advantage ?"), 1, true)
		assert.matches("3 aptitudes et 4 soutiens", coach.answer(report, "Mon personnage"))
	end)

	it("skips premature skill engraving and gives the real uncut support level", function()
		local variant = { skills = {
			{ name = "Cyclone", supports = { "Rage II" } },
			{ name = "Herald of Ash" },
		} }
		local character = { level = 18, skills = { } }
		local report = coach.compare(build, variant, character)
		assert.equals(1, report.locked)
		assert.equals(22, report.rows[1].requiredLevel)
		assert.equals(7, report.rows[1].tier)
		assert.equals(4, report.rows[2].tier)
		assert.matches("Herald of Ash", report.nextStep)
		assert.matches("d'esprit", report.nextStep, 1, true)
		assert.matches("niv. 4", coach.answer(report, "Rage II avec quoi ?"), 1, true)
		assert.matches("niv. 4", coach.answer(report, "Comment faire Rage 2 ?"), 1, true)
		character.level = 27
		report = coach.compare(build, variant, character)
		assert.matches("Cyclone", report.nextStep)
		assert.equals(8, report.rows[1].maxLevel)
		assert.equals(0, report.locked)
	end)

	it("does not suggest downgrading an existing support and can locate other equipment", function()
		local variant = { skills = { { name = "Charged Slash", supports = { "Rage I" } } } }
		local character = { level = 27, skills = { equipped("Charged Slash", { "Rage II", "Rapid Attacks I" }, 6) } }
		local report = coach.compare(build, variant, character)
		assert.equals(0, report.upgrades)
		assert.equals("Rang supérieur équipé", report.rows[2].detail)
		assert.matches("Rapid Attacks I est sur Charged Slash", coach.answer(report, "Où est Rapid Attacks I ?"))
		assert.matches("niv. 8", coach.answer(report, "Quelles gemmes puis-je faire évoluer ?"), 1, true)
	end)

	it("uses actual base level and warns about occupied slots", function()
		local variant = { skills = { { name = "Charged Slash", level = 8, supports = { "Lightning Attunement" } } } }
		local slash = equipped("Charged Slash", { "Rage I", "Rapid Attacks I" }, 10)
		slash.properties[2] = { name = "", values = { { "7 Levels from Gem" } } }
		slash.sockets = { { }, { } }
		local character = { level = 29, skills = { slash } }
		local report = coach.compare(build, variant, character)
		assert.equals("upgrade", report.rows[1].status)
		assert.equals(7, report.rows[1].currentLevel)
		assert.matches("place libre", report.rows[2].action)
		assert.matches("place libre", coach.answer(report, "Quoi ajouter à Charged Slash ?"))
	end)

	it("counts socketed active skills separately and preserves supports on the meta gem", function()
		local variant = { skills = {
			{ name = "Projected Mirage", supports = { "Rapid Attacks I", "Lightning Attunement" } },
			{ name = "Ice Shot", level = 10 },
		} }
		local mirage = equipped("Projected Mirage", { "Rapid Attacks I" }, 12)
		mirage.sockets = { { }, { } }
		local iceShot = equipped("Ice Shot", nil, 10)
		table.insert(mirage.socketedItems, 1, iceShot)
		for _, flags in ipairs({ { support = false }, { } }) do
			iceShot.support = flags.support
			local report = coach.compare(build, variant, { level = 50, skills = { mirage } })
			assert.equals(2, report.skillCount)
			assert.equals(1, report.supportCount)
			assert.equals("matched", report.rows[2].status)
			assert.matches("place libre", report.rows[3].action)
			assert.equals(10, report.rows[4].currentLevel)
		end
	end)

	it("flags a missing base level only when the guide specifies a target", function()
		local variant = { skills = { { name = "Charged Slash", level = 8 }, { name = "Herald of Ash" } } }
		local character = { level = 27, skills = { equipped("Charged Slash"), equipped("Herald of Ash") } }
		local report = coach.compare(build, variant, character)
		assert.equals("unknown", report.rows[1].status)
		assert.matches("niveau 8", report.rows[1].action)
		assert.equals("matched", report.rows[2].status)
	end)

	it("falls back to the open skill set and handles unknown guide gems", function()
		local variant = { skills = { { name = "Charged Slash", supports = { "Rage I", "Test unknown gem" } } } }
		build.characterLevel = 27
		build.skillsTab:PasteSocketGroup("Charged Slash 7/0  1\nRage I 1/0  1")
		local report = coach.compare(build, variant)
		assert.equals(1, report.skillCount)
		assert.equals(1, report.supportCount)
		assert.equals(2, report.matched)
		assert.equals(1, report.unknown)
		assert.matches("Test unknown gem", report.nextStep)
		assert.is_nil(report.rows[3].tier)
	end)

	it("leaves a complete build alone and handles an empty guide", function()
		local character = { level = 29, skills = { equipped("Charged Slash", { "Rage I" }, 8) } }
		local variant = { skills = { { name = "Charged Slash", supports = { "Rage I" } } } }
		local report = coach.compare(build, variant, character)
		assert.equals(2, report.matched)
		assert.matches("en place", report.nextStep)
		assert.matches("en place", coach.answer(report, "Quels soutiens manquent ?"))
		assert.matches("guide", coach.answer(coach.compare(build, nil, character), "Je continue où ?"))
	end)

	it("resolves renamed supports without guessing unspecified ranks", function()
		local variant = {
			notes = "Conseil de transition du guide.",
			skills = { { name = "Charged Slash", supports = { "Rapid Attacks III", "Living Lightning" } } },
		}
		local character = { level = 60, skills = { equipped("Charged Slash", { "Frantic Rapid Attacks" }, 14) } }
		local report = coach.compare(build, variant, character)
		assert.equals("matched", report.rows[2].status)
		assert.equals("unknown", report.rows[3].status)
		assert.matches("rang", report.rows[3].action)
		assert.matches("Frantic Rapid Attacks", coach.answer(report, "Rapid Attacks III ?"))
		assert.equals(variant.notes, coach.answer(report, "Quand passer à Cyclone ?"))
	end)
end)
