local source = LoadModule("Modules/GuideSource")
local main = __mainObject__.main

describe("Gem progression", function()
	local tab, guide, snapshot, popups, cursor
	local function refresh(data)
		build.importTab.characterRefresh = { snapshot = data, id = "test", seconds = 30 }
		tab:Update()
		return tab.gemPlan
	end
	local function skill(name, level, sockets)
		return { typeLine = name, socketedItems = {}, sockets = sockets,
			properties = { { name = "Level", values = { { tostring(level), 0 } } } } }
	end

	before_each(function()
		newBuild()
		popups, cursor = main.popups, _G.GetCursorPos
		main.popups = {}
		build.viewMode = "GUIDE"
		tab = build.guideTab
		tab.started = true
		guide = source.builtin()
		-- The browser puts Endgame before the numbered stages and omits notes.
		guide.source = "browser"
		table.insert(guide.variants, 1, table.remove(guide.variants, 5))
		for _, variant in ipairs(guide.variants) do variant.notes = nil end
		tab:SetGuide(guide)
		snapshot = { level = 33, class = "Duelist1", equipment = {}, skills = {
			skill("Charged Slash", 8), skill("Bloodied Blade", 8), skill("Cyclone", 8, { {}, {} }),
		} }
	end)

	after_each(function()
		tab:Shutdown()
		build.importTab.characterRefresh = nil
		main.popups, _G.GetCursorPos = popups, cursor
	end)

	it("separates the next guide stage from optional upgrades and engraving levels", function()
		local plan = refresh(snapshot)
		assert.are.equal("Lvl 23-46", plan.stage)
		assert.are.equal("Lvl 46-65", plan.future.variant)
		assert.are.equal("Cyclone", plan.focus.name)
		assert.are.equal("Charged Slash", plan.first.name)
		assert.are.equal(9, plan.first.maxLevel)
		assert.are.equal(22, plan.switch.gem.requiredLevel)
		assert.are.equal(7, plan.switch.gem.tier)
		assert.are.equal(4, plan.switch.checks[3].tier)
		assert.are.equal("2 / 4", plan.switch.slots)
		assert.is_false(plan.switch.ready)
		assert.are.equal(8, tab.report.missingSupports)
		assert.is_nil(tab.report.nextStep:find("Cyclone", 1, true))
		tab:Ask("Quand passer à Cyclone ?")
		assert.matches("Wake of Destruction", tab.history[#tab.history].text)
		assert.matches("Burgeon I", tab.history[#tab.history].text)
		assert.matches("Charged Slash", tab.history[#tab.history].text)
	end)

	it("checks the active link and equipped items again on each new snapshot", function()
		snapshot.equipment = { { name = "Wake of Destruction" }, { name = "Greentusk", inventoryId = "Weapon3" } }
		snapshot.skills[2].socketedItems = { { typeLine = "Ancestral Call I", support = true } }
		local plan = refresh(snapshot)
		assert.is_true(plan.switch.checks[1].ok)
		assert.is_true(plan.switch.checks[2].ok)
		assert.is_false(plan.switch.checks[3].ok)
		assert.is_false(plan.switch.ready)
		local ready = copyTable(snapshot)
		ready.skills[3].socketedItems = ready.skills[2].socketedItems
		ready.skills[2].socketedItems = {}
		assert.is_true(refresh(ready).switch.ready)
		local unknown = copyTable(ready)
		unknown.equipment = nil
		assert.is_nil(refresh(unknown).switch.checks[1].ok)
		assert.is_false(tab.gemPlan.switch.ready)
	end)

	it("previews without changing the followed stage, counts or tree, and resets at a boundary", function()
		local plan = refresh(snapshot)
		local tree, report = tab.route, tab.report
		local view = { x = 14, y = 82, width = 1310, height = 650 }
		tab:DrawHomePanel(view, {}, false)
		tab.controls.previewGems:Click()
		tab:DrawHomePanel(view, {}, false)
		assert.is_true(tab.previewGems)
		assert.is_false(tab.controls.stage.shown)
		assert.is_nil(tab.controls.stage:GetSelValue().index)
		assert.are.equal(plan.stage, tab.variant.name)
		assert.is_true(tree == tab.route and report == tab.report)
		_G.GetCursorPos = function() return view.x + tab.gemPane.x + 52, view.y + tab.gemPane.y + 110 end
		tab:DrawHomePanel(view, {}, false)
		assert.are.equal("Cyclone", tab.gemCard.row.name)
		tab.controls.previewGems:Click()
		tab:DrawHomePanel(view, {}, false)
		assert.are.equal("Charged Slash", tab.gemCard.row.name)
		tab.controls.previewGems:Click()
		local nextLevel = copyTable(snapshot)
		nextLevel.level = 34
		refresh(nextLevel)
		assert.is_true(tab.previewGems)
		nextLevel = copyTable(snapshot)
		nextLevel.level = 46
		local nextPlan = refresh(nextLevel)
		assert.is_false(tab.previewGems)
		assert.are.equal("Lvl 46-65", nextPlan.stage)
		assert.are.equal("Early Endgame", nextPlan.future.variant)
		assert.matches("Garde Bloodied Blade", nextPlan.detail)
		tab.controls.stage:SelByValue("Endgame", "label")
		tab:Update()
		assert.is_nil(tab.gemPlan.future)
		tab:DrawHomePanel(view, {}, false)
		assert.is_false(tab.controls.previewGems.shown)
	end)

	it("keeps details and navigation in bounds on compact screens and hides them in the coach", function()
		refresh(snapshot)
		for _, width in ipairs({ 532, 869, 870, 1352 }) do
			local view = { x = 14, y = 82, width = width, height = width == 532 and 310 or 570 }
			tab:DrawHomePanel(view, {}, false)
			for _, name in ipairs({ "gemSteps", "previewGems", "stage", "filter", "gemScroll" }) do
				local control = tab.controls[name]
				local x, y = control:GetPos()
				local w, h = control:GetSize()
				assert.is_true(x >= view.x and x + w <= view.x + width, name)
				assert.is_true(y >= view.y and y + h <= view.y + view.height, name)
			end
			assert.is_true(tab.controls.gemSteps.y + tab.controls.gemSteps.height <= tab.gemPane.y)
			assert.is_true(tab.controls.previewGems.y + tab.controls.previewGems.height <= tab.gemPane.y)
		end
		tab.controls.gemSteps:Click()
		assert.is_not_nil(main.popups[1])
		main:ClosePopup()
		tab:Layout({ x = 0, y = 0, width = 1280, height = 700 })
		assert.is_false(tab.controls.gemSteps.shown)
		assert.is_false(tab.controls.previewGems.shown)
	end)

	it("keeps unrelated guides independent and skips non-progressive examples", function()
		guide.url = "https://mobalytics.gg/poe-2/builds/example"
		tab:SetGuide(guide)
		local plan = refresh(snapshot)
		assert.is_nil(plan.switch)
		assert.is_nil(plan.answer:find("Greentusk", 1, true))
		tab.controls.stage:SelByValue("MY Character (Campaign End)", "label")
		tab:Update()
		assert.is_nil(tab.gemPlan.future)
	end)
end)
