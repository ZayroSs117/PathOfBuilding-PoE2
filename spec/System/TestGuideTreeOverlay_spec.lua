local markers = LoadModule("Classes/GuideTreeOverlay")

describe("Passive guide overlay", function()
	local viewport = { x = 312, y = 32, width = 1500, height = 800 }
	local tab, guide, route, cursor, originalPopups
	local main = __mainObject__.main

	before_each(function()
		cursor = _G.GetCursorPos
		-- An open modal deliberately suppresses the game's hover tooltips.
		originalPopups, main.popups = main.popups, { }
		newBuild()
		tab, guide = build.treeTab, build.guideTab
		route = {
			total = 4, label = "Guide", nextId = 97, matched = { [59779] = true },
			missing = { [97] = true, [52442] = true, [34061] = true },
			order = { [97] = 1, [52442] = 2, [34061] = 3 },
		}
		guide.route = route
		guide.overlayEnabled = true
	end)

	after_each(function()
		_G.GetCursorPos = cursor
		main.popups = originalPopups
	end)

	it("respects the confirmed point budget and caps the preview at five", function()
		assert.matches("Acquis", markers.hint(route, 59779))
		assert.matches("Point 2", markers.hint(route, 52442))
		assert.is_nil(markers.hint(route, 1000000))
		route.previewCount = 1
		assert.matches("prendre", markers.hint(route, 52442))
		route.previewCount = 0
		assert.matches("prendre", markers.hint(route, 97))
		route.previewCount = 10
		route.order[34061] = 6
		assert.matches("prendre", markers.hint(route, 34061))
	end)

	it("centres without allocating and refreshes the tooltip when the overlay is hidden", function()
		local function hasStep()
			for _, line in ipairs(tab.viewer.tooltip.lines) do
				if line.text and line.text:find("Point 1", 1, true) then return true end
			end
			return false
		end
		tab:Draw(viewport, { })
		assert.is_false(tab:FocusGuideNode(-1))
		tab.controls.guideNext:Click()
		_G.GetCursorPos = function() return viewport.x + viewport.width / 2, viewport.y + (viewport.height - 32) / 2 end
		tab:Draw(viewport, { })
		assert.are.equal(97, tab.viewer.hoverNode.id)
		assert.is_true(hasStep())
		assert.is_falsy(build.spec.nodes[97].alloc)
		tab.controls.guideToggle:Click()
		tab:Draw(viewport, { })
		assert.are.equal(97, tab.viewer.hoverNode.id)
		assert.is_false(hasStep())
		assert.is_falsy(tab.controls.guideNext:IsShown())
		assert.is_truthy(tab.controls.guideToggle:IsShown())
	end)

	it("leaves comparisons and unavailable routes untouched", function()
		tab.isComparing = true
		assert.is_false(tab:FocusGuideNode(route.nextId))
		tab:Draw(viewport, { })
		assert.is_nil(tab.guideBar.overlay)
		assert.is_falsy(tab.controls.guideToggle:IsShown())
		tab.isComparing = false
		guide.route = nil
		tab:Draw(viewport, { })
		assert.is_nil(tab.guideBar.overlay)
		assert.is_falsy(tab.controls.guideToggle:IsShown())
	end)

	it("keeps the compact toolbar within bounds and prevents wheel events from passing through it", function()
		local small = { x = 312, y = 32, width = 620, height = 560 }
		local zoom = tab.viewer.zoomLevel
		_G.GetCursorPos = function() return small.x + 185, small.y + 25 end
		tab:Draw(small, { { type = "KeyUp", key = "WHEELDOWN" } })
		assert.are.equal(zoom, tab.viewer.zoomLevel)
		assert.is_true(tab.guideBar.width <= small.width - 16)
		assert.are.equal(3, tab.guideBar.entryCount)
	end)
end)
