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

	it("keeps all six public trees connected to the Duelist start, separate from notable order", function()
		newBuild()
		local tree = build.latestTree
		local guide = source.builtin()
		local sizes = { 40, 73, 91, 101, 113, 110 }
		local steps = { 9, 15, 20, 22, 26, 0 }
		for i, stage in ipairs(guide.variants) do
			assert.are.equal(sizes[i], #stage.passives)
			assert.are.equal(steps[i], #(stage.passiveSteps or { }))
			local selected = { }
			for _, id in ipairs(stage.passives) do
				assert.is_number(id)
				assert.is_nil(selected[id])
				assert.is_table(tree.nodes[id])
				assert.is_nil(tree.nodes[id].ascendancyName)
				selected[id] = true
			end
			for _, id in ipairs(stage.passiveSteps or { }) do
				assert.is_true(selected[id])
			end
			local function visit(id)
				selected[id] = nil
				for _, linked in ipairs(tree.nodes[id].linkedId) do
					if selected[linked] then visit(linked) end
				end
			end
			visit(tree.classStartNodeNameMap.Duelist)
			assert.are.same({ }, selected)
		end
		assert.are.same({ 25513, 48006, 51867 }, guide.variants[1].alternatePriorities)
		assert.are.equal("Overwhelm", tree.nodes[guide.variants[2].passiveSteps[2]].name)
		assert.are.equal("Ripping Blade", tree.nodes[guide.variants[2].passiveSteps[9]].name)
	end)

	it("resolves .build IDs, drops stale priorities, and keeps skills if a tree is unavailable", function()
		newBuild()
		local stage = { name = "Lvl 23-46", skills = { { name = "Charged Slash", supports = { } } },
			mainPoints = 2, passiveSteps = { 25513 } }
		local exports = { [stage.name] = { "projectiles18", "two_handed18" } }
		local function readStage()
			local result = { url = source.defaultURL, variants = { stage }, passives = exports }
			return source.readBrowserGuide(result, source.defaultURL).variants[1]
		end
		assert.are.same({ 59915, 25513 }, readStage().passives)
		assert.are.same({ 25513 }, readStage().passiveSteps)
		stage.passiveSteps = { 25513, 48006 }
		assert.is_nil(readStage().passiveSteps)
		for _, invalid in ipairs({ { "projectiles18" }, { "projectiles18", "unknown" }, { "projectiles18", "projectiles18" } }) do
			exports[stage.name] = invalid
			assert.is_nil(readStage().passives)
			assert.are.equal("Charged Slash", readStage().skills[1].name)
		end
		exports = nil
		assert.are.equal("Charged Slash", readStage().skills[1].name)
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
