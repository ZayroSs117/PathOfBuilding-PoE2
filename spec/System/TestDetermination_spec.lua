describe("Weapon Mastery: Determination", function()
	local mastery = 46444
	local baseMods = "Your hits can't be evaded\nNever deal Critical Hits\nNearby enemies have 100% less Armour"

	local function calculate()
		build.configTab:BuildModList()
		build.buildFlag = true
		runCallback("OnFrame")
		return build.calcsTab.mainOutput, build.calcsTab.mainEnv
	end

	local function importTree(set)
		local nodes = { 34463, 50042 }
		if set then
			table.insert(nodes, mastery)
		end
		build.spec:ImportFromNodeList("Duelist1", nil, nil, 0, nodes, { [mastery] = set }, {}, {}, latestTreeVersion)
		return calculate()
	end

	local function selectSkill(text)
		build.skillsTab:PasteSocketGroup(text)
		build.mainSocketGroup = #build.skillsTab.socketGroupList
		build.calcsTab.input.skill_number = build.mainSocketGroup
	end

	before_each(function()
		newBuild()
		build.itemsTab:CreateDisplayItemFromRaw([[
			Test Sword
			Shortsword
			Quality: 0
			Adds 100 to 100 Physical Damage
			Adds 100 to 100 Fire Damage
		]])
		local item = build.itemsTab.displayItem
		build.itemsTab:AddDisplayItem(true)
		build.itemsTab.slots["Weapon 1"]:SetSelItemId(item.id)
		build.configTab.input.customMods = baseMods
		build.configTab.input.enemyDistance = 1
		selectSkill("Bloodied Blade 7/0  1")
	end)

	it("parses all three lines of the allocated mastery on the imported weapon set", function()
		local _, env = importTree(1)
		local node = build.spec.allocNodes[mastery]
		assert.are.equal(1, node.allocMode)
		assert.are.equal("Bloodied Blade", env.player.mainSkill.activeEffect.grantedEffect.name)
		local _, ascendancy, _, _, setPoints = build.spec:CountAllocNodes()
		assert.are.equal(2, ascendancy)
		assert.are.equal(0, setPoints)
		assert.is_truthy(env.conditionsUsed.KilledRecently)
		for index = 1, 3 do
			assert.is_nil(node.mods[index].extra)
			assert.is_table(node.mods[index].list)
		end
		assert.are.equal(1, env.modDB:Sum("BASE", nil, "ParryDebuffDuration"))
	end)

	it("averages only boosted physical hits and weights their leech by damage", function()
		local normal = importTree()
		assert.is_nil(normal.VampiricBoostUptimeRatio)
		local output = importTree(1)
		local ratio = 1 / (output.Speed * 6)
		assert.are.equal(ratio * 100, output.VampiricBoostUptimeRatio)
		assert.is_true(output.MainHand.PhysicalMin > normal.MainHand.PhysicalMin)
		assert.are.equal(normal.MainHand.FireMin, output.MainHand.FireMin)
		assert.is_true(output.TotalDPS > normal.TotalDPS)
		assert.near(30 * ratio * 130 / (100 + 30 * ratio), output.MainHand.LifeLeechFromPhysical, 0.001)
		assert.is_table(build.calcsTab.calcsEnv.player.breakdown.VampiricBoostUptimeRatio)
		local compare, current = build.calcsTab:GetMiscCalculator()
		local removed = compare({ removeNodes = { [build.spec.nodes[mastery]] = true } })
		assert.is_true(removed.TotalDPS < current.TotalDPS)
		assert.is_nil(removed.VampiricBoostUptimeRatio)
	end)

	it("shows small leech changes instead of a signed zero in the comparison", function()
		local lines = {}
		local tooltip = { AddLine = function(_, _, line) table.insert(lines, line) end }
		build:CompareStatList(tooltip, { { stat = "LifeLeech", label = "Life Leech", fmt = ".1f" } }, {},
			{ LifeLeech = 0.023 }, { LifeLeech = 0 }, "Removing the mastery")
		assert.matches("-0.023", lines[2], nil, true)
	end)

	it("shows the boosted hit in Max Hit mode, with no double application", function()
		local normal = importTree()
		build.configTab.input.warcryMode = "MAX"
		build.configTab.input.customMods = baseMods .. "\nYour Strikes are Vampirically Boosted once every 6 seconds"
		local output = importTree(1)
		assert.are.equal(100, output.VampiricBoostUptimeRatio)
		assert.near(normal.MainHand.PhysicalMin * 1.3, output.MainHand.PhysicalMin, 1)
		assert.are.equal(30, output.MainHand.LifeLeechFromPhysical)
		assert.are.equal(0, output.MainHand.LifeLeechFromFire)
	end)

	it("does not grant the boost to spells or to the wrong weapon set", function()
		local output, env = importTree(2)
		assert.is_nil(output.VampiricBoostUptimeRatio)
		assert.are.equal(0, env.modDB:Sum("BASE", nil, "ParryDebuffDuration"))
		importTree(1)
		selectSkill("Bone Cage 7/0  1")
		output, env = calculate()
		assert.are.equal("Bone Cage", env.player.mainSkill.activeEffect.grantedEffect.name)
		assert.is_nil(output.VampiricBoostUptimeRatio)
	end)

	it("intimidates nearby enemies only after a recent kill and does not stack with manual Intimidate", function()
		local base, env = importTree(1)
		assert.is_true(not env.enemy.modDB:Flag(nil, "Condition:Intimidated"))
		build.configTab.input.conditionKilledRecently = true
		local near, nearEnv = calculate()
		assert.is_true(nearEnv.enemy.modDB:Flag(nil, "Condition:Intimidated"))
		assert.are.equal(-10, nearEnv.enemy.modDB:Sum("INC", nil, "Damage"))
		assert.is_true(near.TotalDPS > base.TotalDPS)
		build.configTab.input.conditionEnemyIntimidated = true
		assert.are.equal(near.TotalDPS, calculate().TotalDPS)
		build.configTab.input.conditionEnemyIntimidated = false
		build.configTab.input.enemyDistance = 500
		local _, farEnv = calculate()
		assert.is_true(not farEnv.enemy.modDB:Flag(nil, "Condition:Intimidated"))
	end)

	for _, name in ipairs({ "Charged Slash", "Cyclone" }) do
		it("calculates " .. name .. " with and without the mastery", function()
			selectSkill(name .. " 7/0  1")
			local base, env = importTree()
			assert.are.equal(name, env.player.mainSkill.activeEffect.grantedEffect.name)
			local boosted = importTree(1)
			assert.is_true(boosted.VampiricBoostUptimeRatio > 0)
			assert.is_true(boosted.MainHand.PhysicalMin > base.MainHand.PhysicalMin)
			assert.are.equal(base.MainHand.LightningMin, boosted.MainHand.LightningMin)
		end)
	end
end)
