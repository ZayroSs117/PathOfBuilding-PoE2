describe("Parried debuff duration", function()
	local determination = "Parried Debuff lasts for an additional +1 second"

	before_each(function()
		newBuild()
	end)

	local function selectParry(support)
		build.itemsTab:CreateDisplayItemFromRaw([[
			Generic EV Shield
			Desert Buckler
			Evasion: 230
			Quality: 20
		]])
		build.itemsTab:AddDisplayItem()
		runCallback("OnFrame")
		build.skillsTab:PasteSocketGroup("skillId:ParryPlayer Parry 20/0  1" .. (support or ""))
		build.mainSocketGroup = #build.skillsTab.socketGroupList
		build.calcsTab.input.skill_number = build.mainSocketGroup
		runCallback("OnFrame")
	end

	local function applyMods(mods)
		build.configTab.input.customMods = mods
		build.configTab:BuildModList()
		build.buildFlag = true
		runCallback("OnFrame")
	end

	it("adds Determination to the game base without activating the damage debuff", function()
		selectParry()
		assert.are.equal(2, build.calcsTab.calcsOutput.ParryDebuffDuration)
		local damage = build.calcsTab.mainOutput.AverageDamage
		applyMods(determination)
		assert.are.equal(3, build.calcsTab.calcsOutput.ParryDebuffDuration)
		assert.are.equal(damage, build.calcsTab.mainOutput.AverageDamage)
		local breakdown = build.calcsTab.calcsEnv.player.breakdown.ParryDebuffDuration
		assert.matches("+1.00s", table.concat(breakdown, "\n"), nil, true)
	end)

	it("scales the added second with duration modifiers and removes it cleanly", function()
		selectParry()
		local increased = "50% increased Parried Debuff Duration"
		applyMods(determination .. "\n" .. increased)
		assert.are.equal(4.5, build.calcsTab.calcsOutput.ParryDebuffDuration)
		applyMods(increased)
		assert.are.equal(3, build.calcsTab.calcsOutput.ParryDebuffDuration)
	end)

	it("does not grant Parried to an unrelated skill", function()
		build.skillsTab:PasteSocketGroup("Bone Cage 20/0  1")
		applyMods(determination)
		assert.is_nil(build.calcsTab.calcsOutput.ParryDebuffDuration)
	end)

	it("respects Frenzied Riposte preventing its supported attack from applying Parried", function()
		selectParry("\nFrenzied Riposte 1/0  1")
		applyMods(determination)
		assert.is_nil(build.calcsTab.calcsOutput.ParryDebuffDuration)
	end)
end)
