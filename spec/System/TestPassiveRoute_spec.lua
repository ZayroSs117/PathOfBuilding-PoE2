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
		assert.are.equal(4, plan.unreachable)
		assert.are.equal(1, plan.specialised)
		assert.are.equal(1, plan.skipped)
	end)

	it("uses an imported snapshot even if the PoB sandbox differs", function()
		spec.allocNodes[9] = spec.nodes[9]
		local plan = route.calculate(fake, guide, stage, { passives = { hashes = { 2, 3 }, specialisations = { set1 = { 4 } } } })
		assert.is_true(plan.matched[2])
		assert.is_true(plan.missing[9])
		assert.are.equal(2, plan.count)
		assert.are.equal(9, plan.nextId)
		assert.is_nil(plan.order[4])
		assert.is_nil(plan.order[8])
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
