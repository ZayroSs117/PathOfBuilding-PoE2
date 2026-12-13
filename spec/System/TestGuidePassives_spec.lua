local source = LoadModule("Modules/GuideSource")
local panel = LoadModule("Modules/GuidePassives")
local routing = LoadModule("Modules/PassiveRoute")

describe("Guide passives in the PoB 2 tree", function()
	local tab, guide
	before_each(function()
		newBuild()
		build.spec:SelectClass(build.spec.tree.classNameMap.Duelist)
		build.characterLevelAutoMode = false
		build.characterLevel = 28
		build.controls.modeGuide:Click()
		runCallback("OnFrame")
		guide = source.builtin()
		tab = build.guideTab
		tab:SetGuide(guide)
		tab:Update()
	end)

	after_each(function()
		tab:Shutdown()
	end)

	it("finds connected paths on the real tree and never mutates the build", function()
		local before = build.spec:EncodeURL("")
		for _, stage in ipairs(guide.variants) do
			local plan = routing.calculate(build, guide, stage)
			assert.is_true(plan.total > 0, stage.name)
			assert.is_truthy(plan.nextId, stage.name)
			local taken = { [build.spec.curClass.startNodeId] = true }
			for i, id in ipairs(plan.ids) do
				local neighbour = false
				for _, node in ipairs(build.spec.nodes[id].linked) do
					if taken[node.id] then neighbour = true end
				end
				assert.is_true(neighbour, stage.name.." / "..id)
				assert.is_nil(taken[id])
				assert.are.equal(i, plan.order[id])
				taken[id] = true
			end
			assert.are.equal(plan.total, plan.count + #plan.ids + plan.unreachable)
			assert.are.equal(0, plan.unreachable, stage.name)
		end
		assert.are.equal(before, build.spec:EncodeURL(""))
	end)

	it("prioritises the numbered list and allows selecting the alternate written goals", function()
		local stage = guide.variants[1]
		local list = routing.calculate(build, guide, stage)
		local notes = routing.calculate(build, guide, stage, nil, true)
		assert.are.equal("Remorseless", list.sections[1].target)
		assert.are.equal("Overwhelm", notes.sections[1].target)
		assert.is_true(notes.order[25513] < notes.order[48006])
		assert.is_true(notes.order[48006] < notes.order[51867])
		assert.are.equal(40, list.total)
		assert.are.equal(73, tab.route.total)
	end)

	it("limits the preview to the confirmed balance and clears the entry after a change", function()
		local ids = tab.route.ids
		local hashes = { }
		for i = 1, 25 do hashes[i] = ids[i] end
		local snapshot = { class = "Duelist", level = 28, skills = { }, passives = { hashes = hashes } }
		tab:SetFrequency(0)
		build.importTab.characterRefresh = { name = "Test", id = "test", snapshot = snapshot, seconds = 60 }
		tab:Update()
		assert.are.equal(2, tab.points.minAvailable)
		assert.is_false(panel.setBalance(tab, 1))
		assert.is_true(panel.setBalance(tab, 2))
		assert.are.equal(2, tab.route.previewCount)
		assert.are.equal(25, tab.route.count)
		tab:Ask("Combien de points libres ?")
		assert.matches("2 points libres en jeu", tab.history[#tab.history].text)
		local exported = build:SaveDB("code")
		assert.is_nil(exported:find("points libres en jeu", 1, true))
		tab:OpenGuideTree()
		assert.are.equal("TREE", build.viewMode)
		assert.is_true(tab:GetTreeOverlay().matched[ids[1]])
		assert.is_true(tab:GetTreeOverlay().missing[ids[26]])
		local updated = copyTable(snapshot)
		table.insert(updated.passives.hashes, ids[26])
		build.importTab.characterRefresh.snapshot = updated
		tab:Update()
		assert.are.equal(1, tab.points.minAvailable)
		assert.is_nil(tab.confirmedPoints)
		assert.is_true(tab:GetTreeOverlay().matched[ids[26]])
		tab:ToggleTreeOverlay()
		assert.is_nil(tab:GetTreeOverlay())
	end)

	it("lists quest rewards separately without changing the guide route or reporting an incomplete import", function()
		local first, second = tab.route.ids[1], tab.route.ids[2]
		local snapshot = { class = "Duelist", level = 2, skills = { }, passives = { hashes = { first, 17386, 22820, 34570, 46213 } } }
		tab:SetFrequency(0)
		build.importTab.characterRefresh = { name = "Test", id = "test", snapshot = snapshot, seconds = 30 }
		tab:Update()
		assert.are.equal(0, tab.route.unknownImported)
		assert.are.equal(1, tab.route.allocatedCount)
		assert.are.equal(1, tab.route.count)
		assert.are.equal(second, tab.route.nextId)
		assert.are.equal(1, tab.points.standardSpent)
		assert.are.equal(0, tab.points.minAvailable)
		assert.matches("Clan Relics", tab.controls.balance.tooltipText)
		panel.openBalance(tab)
		local controls = main.popups[1].controls
		main:ClosePopup()
		assert.matches("Clan Relics", controls.reward2.label)
		assert.matches("4 ", controls.rewards.label)
		assert.is_true(panel.setBalance(tab, 0))
	end)

	it("allows an in-game balance on a partially recognised tree without inventing a total", function()
		local snapshot = { class = "Duelist", level = 28, skills = { }, passives = { hashes = { tab.route.ids[1], 999999 } } }
		tab:SetFrequency(0)
		build.importTab.characterRefresh = { name = "Test", id = "test", snapshot = snapshot, seconds = 60 }
		tab:Update()
		assert.is_nil(tab.points.standardSpent)
		assert.is_nil(tab.points.minAvailable)
		assert.are.equal(1, tab.route.unknownImported)
		assert.is_true(panel.setBalance(tab, 2))
		assert.are.equal(2, tab.route.previewCount)
		assert.matches("Import partiel", tab.points.display)
		local updated = copyTable(snapshot)
		updated.passives.hashes[2] = 999998
		build.importTab.characterRefresh.snapshot = updated
		tab:Update()
		assert.is_nil(tab.confirmedPoints)
		updated = copyTable(snapshot)
		updated.class = "Witch"
		build.importTab.characterRefresh.snapshot = updated
		tab:Update()
		assert.is_false(tab:HasTreeOverlay())
		tab.controls.path:Click()
		tab:Draw({ x = 312, y = 32, width = 1150, height = 750 }, { })
	end)

	it("renders paths and switches panels on small screens", function()
		tab.controls.path:Click()
		for _, size in ipairs({ {1110, 770}, {870, 580}, {580, 510} }) do
			tab:Draw({ x = 312, y = 32, width = size[1], height = size[2] }, { })
			assert.is_true(tab.controls.tree:IsShown())
			assert.is_false(tab.controls.filter:IsShown())
			assert.is_false(tab.controls.gemScroll:IsShown())
		end
		tab.controls.gems:Click()
		tab:Draw({ x = 312, y = 32, width = 1150, height = 750 }, { })
		assert.is_false(tab.controls.tree:IsShown())
		assert.is_true(tab.controls.filter:IsShown())
		assert.is_false(tab.controls.pathScroll:IsShown())
	end)

	it("does not display stale passives while waiting for a newly selected character", function()
		tab:SetFrequency(0)
		assert.is_true(tab:HasTreeOverlay())
		build.importTab.characterRefresh = { name = "Test", id = "test", seconds = 60 }
		tab:Update()
		assert.is_nil(tab.report)
		assert.is_nil(tab.points)
		assert.is_false(tab:HasTreeOverlay())
		tab.controls.path:Click()
		tab:Draw({ x = 312, y = 32, width = 1150, height = 750 }, { })
		assert.is_false(tab.controls.balance:IsEnabled())
		assert.is_false(tab.controls.tree:IsEnabled())
		build.importTab.characterRefresh.snapshot = { level = 27, class = "Duelist", passives = { hashes = { } }, skills = { } }
		tab:Update()
		assert.are.equal(27, tab.report.level)
		assert.is_true(tab:HasTreeOverlay())
	end)

	it("distinguishes a zero balance from an unknown one and keeps the entry session-only", function()
		build.characterLevel = 1
		tab:Update()
		assert.is_nil(tab.points.declared)
		tab.controls.balance:Click()
		local popup = __mainObject__.main.popups[1]
		popup.controls.value:SetText("0")
		popup.controls.confirm:Click()
		assert.are.equal(0, tab.points.declared)
		assert.are.equal(0, tab.route.previewCount)
		assert.is_nil(build:SaveDB("code"):find("points libres en jeu", 1, true))
		tab.controls.balance:Click()
		__mainObject__.main.popups[1].controls.reset:Click()
		assert.is_nil(tab.points.declared)
		assert.are.equal(5, tab.route.previewCount)
	end)
end)
