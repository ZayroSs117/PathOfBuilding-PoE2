local budget = LoadModule("Modules/PassiveBudget")

describe("Passive budget", function()
	local function player(level, hashes, sets, stats)
		return { level = level, class = "Duelist", passives = { hashes = hashes, specialisations = sets, quest_stats = stats } }
	end

	before_each(function()
		newBuild()
	end)

	it("does not grant campaign rewards from a level, estimated act, or unrelated quest stats", function()
		local report = budget.calculate(build, player(27, { 244, 7251, 39383, 36252 }, nil, { "+30 to [Spirit|Spirit]", "+2 Ascendancy Skill Points" }))
		assert.are.equal(2, report.standardSpent)
		assert.are.equal(26, report.standardTotalMin)
		assert.are.equal(24, report.minAvailable)
		assert.are.equal(0, report.questPointsMin)
		assert.is_nil(report.available)
		assert.is_nil(report.maxAvailable)
		assert.is_truthy(report.short:find("au moins 24", 1, true))
	end)

	it("counts explicit quest rewards once and never interprets a zero lower bound as an exact balance", function()
		local report = budget.calculate(build, player(1, { }))
		assert.are.equal(0, report.minAvailable)
		assert.is_nil(report.available)
		assert.is_truthy(report.short:find("confirmer", 1, true))
		report = budget.calculate(build, player(5, { }, nil, {
			"+2 [WeaponSetPassiveSkillPoints|Weapon Set Passive Skill Points]",
			"+2 Weapon Set Passive Skill Points", "+1 Weapon Set Passive Skill Point", "+5 Passive Skill Points",
		}))
		assert.are.equal(5, report.questPointsMin)
		assert.are.equal(9, report.minAvailable)
		assert.is_nil(report.available)
	end)

	it("separates free quest flags from spent points and explicit quest point grants", function()
		local hashes = { 244, 7251, 17386, 22820, 34570, 46213, 17386 }
		local stats = { "+20 to maximum Life", "+30 to Spirit", "+2 Weapon Set Passive Skill Points" }
		local report = budget.calculate(build, player(5, hashes, nil, stats))
		assert.are.same({ "Candlemass' Essence", "Clan Relics", "Gembloom Skull", "Head of the Winter Wolf" }, report.rewards)
		assert.are.equal(2, report.standardSpent)
		assert.are.equal(2, report.questPointsMin)
		assert.are.equal(4, report.minAvailable)
		assert.is_nil(report.available)
		assert.are.equal(budget.calculate(build, player(5, { 244, 7251 }, nil, stats)).signature, report.signature)
	end)

	it("only recognises the 1.0 common quest flags and never hides a real or unknown passive", function()
		local flags = { 7753, 7855, 9654, 14354, 17386, 22820, 30762, 34570, 44745, 46213,
			48343, 49123, 49308, 52660, 55625, 57906, 61559, 61963, 64768 }
		local report = budget.calculate(build, player(1, flags))
		assert.are.equal(19, #report.rewards)
		assert.are.equal(0, report.standardSpent)
		assert.are.equal(0, report.minAvailable)
		local tree = { treeVersion = "1_0", nodes = { [17386] = { type = "Normal" } } }
		local fake = { latestTree = tree }
		assert.are.equal(1, budget.calculate(fake, player(3, { 17386 })).standardSpent)
		assert.is_nil(budget.calculate(fake, player(3, { 17386 }, { set2 = { 22820 } })).standardSpent)
		local partial = budget.calculate(fake, player(3, { 17386, 22820, 999999 }))
		assert.are.same({ "Clan Relics" }, partial.rewards)
		assert.is_nil(partial.minAvailable)
		assert.matches("1 identifiant", partial.short)
		tree.treeVersion = "other"
		assert.is_nil(budget.calculate(fake, player(3, { 22820 })).standardSpent)
	end)

	it("charges a single pool for the most expensive of three sets, ignoring free masteries and duplicate hashes", function()
		local tree = { nodes = { } }
		for i = 1, 8 do tree.nodes[i] = { type = "Normal" } end
		tree.nodes[1].type = "Socket"
		tree.nodes[7].isFreeAllocate = true
		tree.nodes[8].ascendancyName = "Master at Arms"
		local report = budget.calculate({ latestTree = tree }, player(12, { 1, 1, 8 }, {
			set1 = { 2, 2 }, set2 = { 3, 4 }, set3 = { 4, 5, 6, 7, 8 },
		}))
		assert.are.equal(3, report.weaponSpent)
		assert.are.equal(4, report.standardSpent)
		assert.are.equal(3, report.questPointsMin)
		assert.are.equal(10, report.minAvailable)
	end)

	it("respects actual 1.0 conversion nodes and free Weapon Mastery without adding points", function()
		for _, conversion in ipairs({ 50042, 8272 }) do
			local report = budget.calculate(build, player(27, { conversion }, { set3 = { 244, 8478 } }))
			assert.are.equal(1, report.standardSpent)
			assert.are.equal(0, report.questPointsMin)
			assert.are.equal(0, report.bonusPoints)
			assert.are.equal(25, report.minAvailable)
		end
	end)

	it("follows the native importer when a set repeats a hash from the base tree", function()
		local report = budget.calculate(build, player(17, { 244 }, { set1 = { 244 }, set2 = { 7251 } }))
		assert.are.equal(1, report.standardSpent)
		assert.are.equal(1, report.weaponSpent)
		assert.are.equal(1, report.questPointsMin)
		assert.are.equal(16, report.minAvailable)
	end)

	it("counts real ascendancy passive grants and the guaranteed grant from both Path Seeker variants", function()
		local pathSeeker
		for id, node in pairs(build.latestTree.nodes) do
			if node.dn == "Path Seeker" then pathSeeker = id break end
		end
		assert.is_not_nil(pathSeeker)
		local snapshot = player(40, { 12183, pathSeeker })
		local report = budget.calculate(build, snapshot)
		assert.are.equal(0, report.standardSpent)
		assert.are.equal(5, report.bonusPoints)
		assert.are.equal(44, report.minAvailable)
		snapshot.passives.skill_overrides = { [tostring(pathSeeker)] = { name = "Path of the Warrior" } }
		assert.are.equal(5, budget.calculate(build, snapshot).bonusPoints)
	end)

	it("separates local planning, free allocations and both ascendancies from the last import", function()
		local simulated = {
			characterLevel = 9,
			spec = { allocNodes = {
				{ type = "ClassStart" }, { type = "AscendClassStart" }, { type = "Normal" },
				{ type = "Notable", ascendancyName = "Ascendancy" },
				{ type = "Notable", ascendancyName = "Secondary", isMultipleChoiceOption = true },
				{ type = "Socket" }, { type = "Normal", isFreeAllocate = true },
				{ type = "Normal", allocMode = 1 }, { type = "Normal", allocMode = 2 },
			} },
			latestTree = build.latestTree,
		}
		local plan = budget.calculate(simulated)
		assert.are.equal(3, plan.standardSpent)
		assert.are.equal(5, plan.minAvailable)
		assert.are.equal(0, plan.questPointsMin)
		simulated.characterLevelAutoMode = true
		assert.is_nil(budget.calculate(simulated).minAvailable)
		local imported = budget.calculate(simulated, player(27, { 244 }))
		assert.are.equal(1, imported.standardSpent)
		assert.are.equal(25, imported.minAvailable)
	end)

	it("does not fabricate negative balances, exact values or a usable signature for incomplete data", function()
		local report = budget.calculate(build, player(2, { 244, 7251 }))
		assert.are.equal(2, report.standardTotalMin)
		assert.are.equal(0, report.minAvailable)
		assert.is_nil(report.available)
		for _, snapshot in ipairs({
			{ level = 27 }, player(nil, { }), player(27, { -99999 }),
			player(27, { }, { set4 = { 244 } }), player(27, { }, "unavailable"), player(27, { unexpected = 244 }),
		}) do
			local missing = budget.calculate(build, snapshot)
			assert.is_nil(missing.minAvailable)
			assert.is_nil(missing.signature)
			assert.is_string(missing.explanation)
		end
	end)

	it("invalidates a declared balance on a new level, tree, choice, set or reward, but ignores reordering", function()
		local snapshot = player(27, { 244, 7251 })
		local initial = budget.calculate(build, snapshot).signature
		assert.is_string(initial)
		assert.are.same(initial, budget.calculate(build, player(27, { 7251, 244 })).signature)
		assert.are_not.same(initial, budget.calculate(build, player(28, { 244, 7251 })).signature)
		assert.are_not.same(initial, budget.calculate(build, player(27, { 244 })).signature)
		assert.are_not.same(initial, budget.calculate(build, player(27, { 244 }, { set2 = { 7251 } })).signature)
		assert.are_not.same(initial, budget.calculate(build, player(27, { 244, 7251 }, nil, { "+2 Weapon Set Passive Skill Points" })).signature)
		snapshot.passives.skill_overrides = { ["244"] = { name = "Strength" } }
		assert.are_not.same(initial, budget.calculate(build, snapshot).signature)
	end)
end)
