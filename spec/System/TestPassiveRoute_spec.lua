local route = LoadModule("Modules/PassiveRoute")

describe("Passive guide routing", function()
	local spec, fake, guide, stage
	before_each(function()
		spec = { nodes = { }, allocNodes = { }, curClass = { startNodeId = 1 }, curClassName = "Duelist" }
		for i = 1, 16 do
			spec.nodes[i] = { id = i, type = "Normal", name = "Node "..i, linked = { } }
		end
		local function connect(a, b)
			table.insert(spec.nodes[a].linked, spec.nodes[b])
			table.insert(spec.nodes[b].linked, spec.nodes[a])
		end
		for i = 1, 7 do connect(i, i + 1) end
		connect(1, 9)
		connect(9, 10)
		connect(1, 11)
		connect(11, 12)
		connect(1, 13)
		connect(13, 14)
		connect(14, 15)
		spec.nodes[1].type = "ClassStart"
		spec.nodes[8].type = "Notable"
		spec.nodes[10].type = "Notable"
		spec.nodes[11].ascendancyName = "Master at Arms"
		spec.nodes[15].unlockConstraint = { nodes = { 16 } }
		spec.allocNodes[1] = spec.nodes[1]
		fake = { spec = spec }
		stage = { minLevel = 23, passives = { 8, 10, 9, 6, 3, 5, 2, 4, 7 } }
		guide = { variants = { stage } }
	end)

	it("routes through the player's neighbours and never allocates or double-counts", function()
		stage.passives[10] = 9
		local result = route.calculate(fake, guide, stage)
		assert.are.same({ 9, 10, 2, 3, 4, 5, 6, 7, 8 }, result.ids)
		assert.are.equal(9, result.total)
		assert.are.equal(3, #result.sections)
		assert.are.equal(7, result.sections[2].last)
		assert.is_nil(spec.allocNodes[9])
		assert.is_nil(spec.nodes[9].alloc)
		assert.is_true(result.suggested)
	end)

	it("prioritises published notables and then nodes in earlier stages", function()
		guide.variants[2] = { minLevel = 1, passives = { 2, 3, 4, 5, 6, 7, 8, 16 } }
		assert.are.equal(2, route.calculate(fake, guide, stage).nextId)
		stage.passiveSteps = { 10, 8 }
		local plan = route.calculate(fake, guide, stage)
		assert.are.equal(9, plan.nextId)
		assert.are.equal(2, plan.order[10])
		assert.is_nil(plan.missing[16])
	end)

	it("does not create shortcuts via other classes, ascendency, locked or set-only nodes", function()
		stage.passives = { 1, 2, 3, 9, 10, 11, 12, 13, 14, 15, 42 }
		spec.allocNodes[2] = spec.nodes[2]
		spec.nodes[2].allocMode = 1
		local plan = route.calculate(fake, guide, stage)
		assert.are.same({ 9, 10, 13, 14 }, plan.ids)
		assert.is_nil(plan.missing[1])
		assert.is_nil(plan.missing[11])
		assert.are.equal(3, plan.unreachable)
		assert.are.equal(1, plan.specialised)
		assert.is_true(plan.matched[2])
		assert.is_nil(plan.missing[2])
		assert.are.same({ 1 }, plan.weaponSets[2])
		assert.are.equal(1, plan.skipped)
	end)

	it("uses an imported snapshot even if the PoB sandbox differs", function()
		spec.allocNodes[9] = spec.nodes[9]
		local plan = route.calculate(fake, guide, stage, { passives = { hashes = { 2, 3 }, specialisations = { set1 = { 4 } } } })
		assert.is_true(plan.matched[2])
		assert.is_true(plan.missing[9])
		assert.is_true(plan.matched[4])
		assert.is_nil(plan.missing[4])
		assert.are.same({ 1 }, plan.weaponSets[4])
		assert.are.equal(3, plan.count)
		assert.are.equal(3, plan.allocatedCount)
		assert.are.equal(9, plan.nextId)
		assert.is_nil(plan.order[4])
		assert.is_nil(plan.order[8])
	end)

	it("matches a specialised node once across all three sets without routing through it", function()
		local snapshot = { passives = {
			hashes = { "2", 3, 3 },
			specialisations = { set3 = { 3, 3 }, set1 = { "3", 9 }, set2 = { 3 } },
		} }
		local plan = route.calculate(fake, guide, stage, snapshot)
		assert.are.same({ 1, 2, 3 }, plan.weaponSets[3])
		assert.are.same({ 1 }, plan.weaponSets[9])
		assert.is_true(plan.matched[2])
		assert.is_nil(plan.weaponSets[2])
		assert.is_nil(plan.missing[3])
		assert.is_nil(plan.missing[9])
		assert.are.equal(2, plan.specialised)
		assert.are.equal(3, plan.count)
		assert.are.equal(3, plan.allocatedCount)
		assert.are.equal(6, plan.unreachable)
		assert.are.same({ }, plan.ids)
	end)

	it("accepts a tree consisting entirely of specialised nodes and excludes unrelated passives from progress", function()
		stage.passives = { 2, 3, 4 }
		local plan = route.calculate(fake, guide, stage, { passives = {
			hashes = { }, specialisations = { set2 = { 2, 3, 4, 9 }, set3 = { 11 } },
		} })
		assert.are.equal(3, plan.specialised)
		assert.are.equal(3, plan.count)
		assert.are.equal(4, plan.allocatedCount)
		assert.are.equal(0, plan.unreachable)
		assert.is_nil(plan.matched[9])
		assert.is_nil(plan.weaponSets[9])
		assert.is_nil(plan.nextId)
		assert.matches("ensembles", plan.nextStep)
	end)

	it("does not paint an unreadable import or a different class or tree version as missing", function()
		spec.allocNodes[2] = spec.nodes[2]
		for _, snapshot in ipairs({
			{ }, { passives = { } }, { passives = { hashes = "unavailable" } },
			{ passives = { hashes = { 1, 99999 } } },
			{ passives = { hashes = { 2 }, specialisations = { set1 = 3 } } },
			{ passives = { hashes = { 2 }, specialisations = { set4 = { 3 } } } },
			{ class = "Witch", passives = { hashes = { 2 } } },
		}) do
			local plan = route.calculate(fake, guide, stage, snapshot)
			assert.are.equal(0, plan.total)
			assert.are.same({ }, plan.missing)
			assert.is_truthy(plan.reason)
		end
		local partial = route.calculate(fake, guide, stage, { passives = { hashes = { 2, 99999 } } })
		assert.are.equal(1, partial.unknownImported)
		assert.is_true(partial.matched[2])
		local unrelated = route.calculate(fake, guide, stage, { passives = { hashes = { 13 } } })
		assert.are.equal(1, unrelated.allocatedCount)
		assert.are.equal(0, unrelated.count)
		spec.treeVersion = "0_5"
		assert.are.equal(0, route.calculate(fake, guide, stage).total)
		spec.treeVersion = latestTreeVersion
		guide.duelistOnly = true
		spec.curClassName = "Witch"
		assert.are.equal(0, route.calculate(fake, guide, stage).total)
	end)

	it("recognises the native Duelist import, display and internal ascendancy names and active switchable aliases", function()
		newBuild()
		local current = build.spec
		local actual = LoadModule("Modules/GuideSource").builtin()
		actual.duelistOnly = true
		local target = actual.variants[2]
		current:ImportFromNodeList("Duelist1", nil, nil, 0, { 59915, 2455 }, { [2455] = 2 }, { }, { }, latestTreeVersion)
		local localPlan = route.calculate(build, actual, target)
		assert.is_true(localPlan.matched[59915])
		assert.are.same({ 2 }, localPlan.weaponSets[2455])
		for _, name in ipairs({ "Duelist", "Master at Arms", "Duelist1" }) do
			local plan = route.calculate(build, actual, target, {
				class = name, passives = { hashes = { 64678 }, specialisations = { set2 = { 59974 } } },
			})
			assert.are.equal(0, plan.unknownImported)
			assert.are.equal(2, plan.count)
			assert.is_true(plan.matched[59915])
			assert.is_true(plan.matched[2455])
			assert.are.same({ 2 }, plan.weaponSets[2455])
			assert.is_nil(plan.order[2455])
		end
	end)

	it("keeps unavailable and completed stages distinct", function()
		local unavailable = route.calculate(fake, guide, { })
		assert.are.equal(0, unavailable.total)
		assert.is_truthy(unavailable.reason)
		local completed = route.calculate(fake, guide, stage, { passives = { hashes = stage.passives } })
		assert.are.equal(9, completed.count)
		assert.are.equal(0, completed.unreachable)
		assert.is_nil(completed.nextId)
	end)
end)
