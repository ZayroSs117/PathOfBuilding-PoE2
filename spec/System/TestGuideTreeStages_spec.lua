local source = LoadModule("Modules/GuideSource")
local markers = LoadModule("Classes/GuideTreeOverlay")

describe("Guide stages in the main tree", function()
	local viewport = { x = 312, y = 32, width = 1400, height = 800 }
	local tree, guide, controls, cursor

	before_each(function()
		cursor = _G.GetCursorPos
		_G.GetCursorPos = function() return -1, -1 end
		newBuild()
		build.spec:SelectClass(build.spec.tree.classNameMap.Duelist)
		build.characterLevelAutoMode = false
		build.characterLevel = 28
		build.controls.modeTree:Click()
		runCallback("OnFrame")
		tree, guide = build.treeTab, build.guideTab
		controls = tree.controls
		tree:Draw(viewport, { })
	end)

	after_each(function()
		_G.GetCursorPos = cursor
		guide:Shutdown()
	end)

	it("offers the cached stage before visiting the coach, without starting a reader", function()
		assert.is_nil(guide.pending)
		assert.are.equal(0, guide.interval)
		assert.is_truthy(controls.guideToggle:IsShown())
		assert.is_nil(guide:GetTreeOverlay())
		assert.are.equal("Auto / 23-46", controls.guideStage:GetSelValue().label)
		controls.guideToggle:Click()
		tree:Draw(viewport, { })
		assert.is_true(guide:GetTreeOverlay().guideOnly)
		assert.is_false(controls.reset:IsEnabled())
		assert.is_falsy(controls.guideNext:IsShown())
		assert.matches("Passif du guide", markers.hint(guide.route, guide.route.nextId))
		controls.guideCompare:Click()
		tree:Draw(viewport, { })
		assert.is_false(guide:GetTreeOverlay().guideOnly)
		assert.is_true(controls.reset:IsEnabled())
		assert.matches("Aucun passif", tree.guideBar.caption)
		assert.is_truthy(controls.guideNext:IsShown())
	end)

	it("selects level bands by mouse, keeping the coach and refreshed guide in sync", function()
		local before = build.spec:EncodeURL("")
		local live = source.builtin()
		-- The site's first tab can be Endgame even when leveling.
		table.insert(live.variants, 1, table.remove(live.variants, 5))
		guide:SetGuide(live)
		guide:Update()
		tree:Draw(viewport, { })
		local stage = controls.guideStage
		assert.are.equal("1-23", stage.list[2].label)
		assert.are.equal("23-46", stage.list[3].label)
		assert.are.equal("46-65", stage.list[4].label)
		local function click(yOffset)
			local x, y = stage:GetPos()
			_G.GetCursorPos = function() return x + 20, y + yOffset end
			tree:Draw(viewport, { { type = "KeyDown", key = "LEFTBUTTON" } })
			tree:Draw(viewport, { { type = "KeyUp", key = "LEFTBUTTON" } })
		end
		click(8)
		assert.is_true(stage.dropped)
		click(stage.height + 2 + (stage.height + 2) * 1.5)
		assert.is_false(stage.dropped)
		assert.are.equal("Lvl 1-23", guide.variant.name)
		assert.are.equal(40, guide:GetTreeOverlay().total)
		assert.are.equal(2, guide.controls.stage.selIndex)
		guide:SetGuide(source.builtin())
		guide:Update()
		tree:Draw(viewport, { })
		assert.are.equal("1-23", stage:GetSelValue().label)
		stage:SetSel(4)
		assert.are.equal(91, guide.route.total)
		guide.controls.stage:SetSel(1)
		guide:Update()
		tree:Draw(viewport, { })
		assert.are.equal(1, stage.selIndex)
		assert.are.equal(73, guide.route.total)
		assert.are.equal(before, build.spec:EncodeURL(""))
	end)

	it("fits all stage nodes below the toolbar, keeps manual zoom, and recentres on request", function()
		local before = build.spec:EncodeURL("")
		guide:OpenGuideTree()
		local view = tree.viewer
		for i = 2, 4 do
			controls.guideStage:SetSel(i)
			tree:Draw(viewport, { })
			local height = viewport.height - 32
			local scale = math.min(viewport.width, height) / build.spec.tree.size * view.zoom
			for id in pairs(guide.route.missing) do
				local node = build.spec.nodes[id]
				local x = viewport.width / 2 + view.zoomX + node.x * scale
				local y = height / 2 + view.zoomY + node.y * scale
				assert.is_true(x > 0 and x < viewport.width)
				assert.is_true(y > tree.guideBar.height + 8 and y < height)
			end
		end
		local full = view.zoomLevel
		controls.guideCompare:Click()
		tree:Draw(viewport, { })
		controls.guideNext:Click()
		tree:Draw(viewport, { })
		local close = view.zoomLevel
		assert.is_true(close > full)
		guide:InvalidateReport()
		guide:Update()
		tree:Draw(viewport, { })
		assert.are.equal(close, view.zoomLevel)
		controls.guideFit:Click()
		tree:Draw(viewport, { })
		assert.are.equal(full, view.zoomLevel)
		assert.are.equal(before, build.spec:EncodeURL(""))
	end)
end)
