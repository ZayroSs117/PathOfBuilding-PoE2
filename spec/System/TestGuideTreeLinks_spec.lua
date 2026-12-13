local links = LoadModule("Classes/GuideTreeLinks")

describe("Guide tree connections", function()
	local cursor, keyDown, quad, colour, layer
	local spec, viewer, guide, strokes

	local function capture(scale)
		strokes = { }
		local currentLayer, tint
		_G.SetDrawLayer = function(_, sublayer) currentLayer = sublayer end
		_G.SetDrawColor = function(value) tint = value end
		_G.DrawImageQuad = function(_, ...)
			table.insert(strokes, { tint = tint, layer = currentLayer, vertices = { ... } })
		end
		links.draw(viewer, { spec = spec }, guide, function(x, y) return x, y end, scale or 1)
	end

	before_each(function()
		cursor, keyDown = _G.GetCursorPos, _G.IsKeyDown
		quad, colour, layer = _G.DrawImageQuad, _G.SetDrawColor, _G.SetDrawLayer
		spec = {
			nodes = {
				[1] = { id = 1, x = -50, y = 0, linked = { } },
				[2] = { id = 2, x = 0, y = 0 },
				[3] = { id = 3, x = 50, y = 0 },
			},
			tree = { scaleImage = 1 }, curClass = { startNodeId = 1 },
		}
		viewer = { connectorQueue = { lines = { n = 1, { nodeId1 = 2, nodeId2 = 3, type = "LineConnector" } } } }
		guide = { missing = { [3] = true }, matched = { [2] = true }, order = { [3] = 1 } }
	end)

	after_each(function()
		_G.GetCursorPos, _G.IsKeyDown = cursor, keyDown
		_G.DrawImageQuad, _G.SetDrawColor, _G.SetDrawLayer = quad, colour, layer
	end)

	it("colours every pending link red, even to a numbered node, and includes the class start", function()
		spec.nodes[1].linked = { spec.nodes[2] }
		capture(0.001)
		assert.are.equal(4, #strokes)
		assert.are.equal("^x080D16", strokes[1].tint)
		assert.are.equal("^xFF3038", strokes[2].tint)
		assert.are.equal("^x36F4D6", strokes[4].tint)
		assert.is_true(strokes[1].layer < strokes[2].layer)
		assert.is_true(math.abs(strokes[2].vertices[2] - strokes[2].vertices[4]) >= 2)
		guide.guideOnly = true
		capture()
		assert.are.equal("^xFFD352", strokes[2].tint)
		assert.are.equal("^xFFD352", strokes[4].tint)
	end)

	it("colours the selected ascendancy from its own start and ignores other trees", function()
		guide.ascendancy, guide.startId = "Master at Arms", 2
		guide.matched[2] = nil
		spec.nodes[2].isAscendancyStart = true
		spec.nodes[2].ascendancyName = guide.ascendancy
		spec.nodes[3].ascendancyName = guide.ascendancy
		viewer.connectorQueue.lines[1].ascendancyName = guide.ascendancy
		capture()
		assert.are.equal("^xFF3038", strokes[2].tint)
		spec.nodes[3].ascendancyName = "Knight"
		capture()
		assert.are.equal(0, #strokes)
	end)

	it("excludes off-route nodes, filtered connectors and unavailable start branches", function()
		guide.missing[3] = nil
		spec.nodes[1].linked = {
			{ id = 4, ascendancyName = "Knight" },
			{ id = 5, variantRequirement = { } },
			{ id = 6, unlockConstraint = { } },
		}
		for id = 4, 6 do guide.missing[id] = true end
		spec.IsNodeVariantVisible = function() return false end
		viewer.checkUnlockConstraints = function() return false end
		capture()
		assert.are.equal(0, #strokes)
		guide.missing[3] = true
		spec.nodes[3].ascendancyName = "Knight"
		capture()
		assert.are.equal(0, #strokes)
		spec.nodes[3].ascendancyName = nil
		viewer.connectorQueue.lines.n = 0
		capture()
		assert.are.equal(0, #strokes)
	end)

	it("follows the native orbit boundaries and joins mirrored arc halves", function()
		newBuild()
		local tree = build.spec.tree
		local queue = viewer.connectorQueue.lines
		local sweep = math.pi / 3
		spec.nodes[2].y = -50
		spec.nodes[3].x, spec.nodes[3].y = 50 * math.sin(2 * sweep), -50 * math.cos(2 * sweep)
		for i = 1, 2 do
			local arc = { nodeId1 = 2, nodeId2 = 3, c = { }, connectionArt = tree.connectionArt.default }
			tree:BuildArc(sweep, 1, 0, 0, 0, arc, i == 2)
			for j = 1, 8 do arc.c[j] = arc.vert.Normal[j] end
			queue[i] = arc
		end
		queue.n = 2
		capture()
		local first, last = { }, { }
		for _, stroke in ipairs(strokes) do
			if stroke.tint == "^xFF3038" then
				local p = stroke.vertices
				local x1, y1 = (p[1] + p[3]) / 2, (p[2] + p[4]) / 2
				local x2, y2 = (p[5] + p[7]) / 2, (p[6] + p[8]) / 2
				assert.is_near(50, math.sqrt(x2 * x2 + y2 * y2), 0.001)
				local half = (x1 * y2 - y1 * x2) > 0 and 1 or 2
				first[half] = first[half] or { x1, y1 }
				last[half] = { x2, y2 }
			end
		end
		for i = 1, 2 do
			assert.is_near(spec.nodes[i + 1].x, first[i][1], 0.001)
			assert.is_near(spec.nodes[i + 1].y, first[i][2], 0.001)
			assert.is_near(last[1][i], last[2][i], 0.001)
		end
	end)

	it("keeps guide-only hover and zoom interactive without editing the build", function()
		newBuild()
		local active = build.spec
		active:SelectClass(active.tree.classNameMap.Duelist)
		local node = active.nodes[59779]
		active:AllocNode(node)
		local tree = build.treeTab.viewer
		local viewport = { x = 0, y = 0, width = 900, height = 600 }
		tree:Focus(node.x, node.y, viewport, build, 17)
		_G.GetCursorPos = function() return 450, 300 end
		local preview = { guideOnly = true, matched = { [node.id] = true }, missing = { }, order = { }, label = "Guide" }
		local click = { { type = "KeyDown", key = "LEFTBUTTON" }, { type = "KeyUp", key = "LEFTBUTTON" } }
		tree:Draw(build, viewport, click, preview)
		assert.are.equal(node, tree.hoverNode)
		assert.is_true(node.alloc)
		tree:Draw(build, viewport, { { type = "KeyUp", key = "WHEELUP" } }, preview)
		assert.are.equal(18, tree.zoomLevel)
		_G.IsKeyDown = function(key) return key == "ALT" end
		tree:Draw(build, viewport, { { type = "KeyDown", key = "WHEELUP" } }, preview)
		assert.are.equal(0, active.allocMode)
		_G.IsKeyDown = keyDown
		preview.guideOnly = false
		tree:Draw(build, viewport, click, preview)
		assert.is_falsy(node.alloc)
	end)
end)
