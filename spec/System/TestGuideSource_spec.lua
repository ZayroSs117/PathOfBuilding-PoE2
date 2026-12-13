local source = LoadModule("Modules/GuideSource")

describe("Guide source", function()
	it("keeps the canonical public build URL for the reader", function()
		assert.are.equal(source.defaultURL, source.normaliseURL("  "..source.defaultURL.."?ws-id=activeVariantId%2C5#skills"))
		assert.is_nil(source.normaliseURL("https://mobalytics.gg.example.org/poe-2/builds/abc"))
		assert.is_nil(source.normaliseURL("https://mobalytics.gg/poe-2/builds/../secret"))
		assert.is_nil(source.normaliseURL("https://example.org/poe-2/builds/abc"))
	end)

	it("uses the highest matching leveling stage, even when Endgame appears first", function()
		local guide = source.builtin()
		table.insert(guide.variants, 1, table.remove(guide.variants, 5))
		assert.are.equal("Lvl 1-23", source.selectVariant(guide, 22).name)
		assert.are.equal("Lvl 23-46", source.selectVariant(guide, 23).name)
		assert.are.equal("Lvl 46-65", source.selectVariant(guide, 46).name)
		assert.are.equal("Early Endgame", source.selectVariant(guide, 66).name)
		local stage, index = source.selectVariant(guide, 27)
		assert.are.equal(stage, guide.variants[index])
		assert.are.same({ "Lightning Attunement", "Elemental Armament II", "Rapid Attacks I" }, stage.skills[1].supports)
		assert.are.equal("Defensive Stance", stage.skills[2].supports[1])
		assert.are.equal("Magnified Area I", stage.skills[3].supports[1])
	end)

	it("extracts a copied expanded skill list without treating set or spirit labels as gems", function()
		local guide = source.parse([[
Skill Gems
Track Build
Support Gem Capacity
30
Collapse Skills
1
Charged Slash
Set 1
Lightning Attunement
Elemental Armament II
Rapid Attacks I
2
Herald of Ash
Level 12
•
Spirit 30
Magnified Area I
3
Parry
Gem Priority
Expand Priority
]], source.defaultURL, "Lvl 23-46")
		local skills = guide.variants[1].skills
		assert.are.equal(3, #skills)
		assert.are.equal("Elemental Armament II", skills[1].supports[2])
		assert.are.equal(12, skills[2].level)
		assert.are.same({ "Magnified Area I" }, skills[2].supports)
		assert.are.same({ }, skills[3].supports)
		assert.is_nil(source.parse("Gem Priority\n1\n2", source.defaultURL))
		assert.is_nil(source.parse("Collapse Skills\n1\n", source.defaultURL))
	end)

	it("never launches a reader for an arbitrary URL", function()
		local failure
		source.fetch("https://example.org/poe-2/builds/abc", function(guide, err, retry)
			assert.is_nil(guide)
			assert.are.equal(0, retry)
			failure = err
		end)
		assert.is_string(failure)
	end)
end)
