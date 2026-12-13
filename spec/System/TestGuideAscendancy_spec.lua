local source = LoadModule("Modules/GuideSource")
local asc = LoadModule("Modules/GuideAscendancy")

describe("Guide ascendancy", function()
	local spec, guide
	before_each(function()
		newBuild()
		spec = build.spec
		spec:SelectClass(spec.tree.classNameMap.Duelist)
		guide = source.builtin()
		guide.duelistOnly = true
	end)

	it("keeps the allocated set 1 frame distinct from missing nodes even with the guide hidden", function()
		spec:ImportFromNodeList("Duelist1", nil, nil, 0, { 34463, 50042, 46444 }, { [46444] = 1 }, {}, {}, latestTreeVersion)
		build.buildFlag = true
		runCallback("OnFrame")
		local node, viewer = spec.nodes[46444], build.treeTab.viewer
		local viewport = { x = 0, y = 0, width = 1280, height = 720 }
		viewer:Focus(node.x, node.y, viewport, build, 18)
		local setColor, drawAsset = _G.SetDrawColor, viewer.DrawAsset
		local current, frame
		_G.SetDrawColor = function(colour, ...)
			current = colour
			return setColor(colour, ...)
		end
		viewer.DrawAsset = function(self, image, x, y, ...)
			if math.abs(x - 640) < 1 and math.abs(y - 360) < 1 then
				frame = current
			end
			return drawAsset(self, image, x, y, ...)
		end
		local ok, err = pcall(viewer.Draw, viewer, build, viewport, {}, nil, true)
		_G.SetDrawColor, viewer.DrawAsset = setColor, nil
		assert.is_true(ok, err)
		assert.are.equal(1, node.allocMode)
		assert.are.equal(colorCodes.WEAPONSET1, frame)
		assert.are_not.equal(colorCodes.NEGATIVE, frame)
		assert.are_not.equal(colorCodes.WEAPONSET2, frame)
		assert.are_not.equal(colorCodes.WEAPONSET3, frame)
	end)

	it("keeps all six stages connected and separate from the player's actual class", function()
		local before = spec:EncodeURL("")
		for i, total in ipairs({ 2, 2, 6, 8, 8, 4 }) do
			local plan = assert(asc.calculate(build, guide, guide.variants[i]), guide.variants[i].name)
			assert.are.equal("Master at Arms", plan.ascendancy)
			assert.are.equal(62386, plan.startId)
			assert.are.equal(total, plan.total)
			assert.are.equal(total, #plan.ids)
			assert.are.equal(0, plan.count)
			assert.are.equal(34463, plan.nextId)
			assert.are.equal(50042, plan.ids[2])
			assert.are.equal(i == 5 and 49122 or 46444, plan.rows[3].id)
			assert.is_true(plan.rows[3].free)
			if i >= 3 then assert.matches("Pit Fighter", asc.answer(plan)) end
			if total >= 6 then assert.is_true(plan.missing[49874]) end
			if total == 8 then assert.are.equal(57008, plan.ids[8]) end
		end
		assert.are.equal(0, spec.curAscendClassId)
		assert.are.equal(before, spec:EncodeURL(""))
	end)

	it("uses actual imported sets, choices and paid allocations, not the sandbox or level", function()
		local snapshot = { class = "Duelist1", level = 28, passives = {
			hashes = { 34463, 34463, 50042, 45394, 30726, 27144, 34566, 49874, 17386 },
			specialisations = { set1 = { 46444 }, set2 = { 49122 } },
			skill_overrides = { ["30726"] = { name = "Pit Fighter" } },
		} }
		local plan = asc.calculate(build, guide, guide.variants[4], snapshot)
		assert.are.equal(6, plan.count)
		assert.are.equal(6, plan.allocatedCount)
		assert.are.equal("Master at Arms", plan.current)
		assert.is_true(plan.matched[46444])
		assert.is_true(plan.matched[49874])
		assert.are.equal(1276, plan.nextId)
		snapshot.passives.specialisations = { set2 = { 46444 } }
		assert.are.equal(46444, asc.calculate(build, guide, guide.variants[4], snapshot).nextId)
		snapshot.passives.specialisations = { set1 = { 46444 } }
		snapshot.passives.skill_overrides = { ["30726"] = { name = "Blackguard Training" } }
		assert.are.equal(30726, asc.calculate(build, guide, guide.variants[4], snapshot).nextId)
	end)

	it("warns about a different ascendancy and rejects mixed or incomplete graphs", function()
		local snapshot = { class = "Knight", passives = { hashes = { 39383 } } }
		local plan = asc.calculate(build, guide, guide.variants[2], snapshot)
		assert.is_true(plan.mismatch)
		assert.is_nil(plan.nextId)
		assert.matches("Knight", plan.nextStep)
		assert.is_nil(asc.calculate(build, guide, { ascendancies = { 50042 } }))
		assert.is_nil(asc.calculate(build, guide, { ascendancies = { 34463, 244 } }))
		assert.is_nil(asc.calculate(build, guide, { ascendancies = { } }))
		assert.is_nil(asc.calculate(build, guide, { ascendancies = { 34463 }, treeVersion = "0_1" }))
	end)

	it("switches between the two overlays, updates on refresh and never edits the character", function()
		local before = spec:EncodeURL("")
		build.characterLevelAutoMode = false
		build.characterLevel = 28
		build:EnterCharacterHome("passives")
		local tab, tree = build.guideTab, build.treeTab
		tab.started = true
		tab:SetGuide(guide)
		tab:Update()
		local view = { x = 0, y = 0, width = 1450, height = 800 }
		build.home:Draw(view, { })
		assert.is_true(tab.controls.ascendancy:IsShown())
		tab.controls.ascendancy:Click()
		build.home:Draw(view, { })
		assert.are.equal("Master at Arms", tab:GetTreeOverlay().ascendancy)
		assert.is_false(tab.controls.balance:IsShown())
		assert.are.equal(73, tab.route.total)
		assert.is_true(tree:FocusGuideNode(50042))
		tab:Ask("Quelle ascendance prendre ?")
		assert.matches("Manifold Master", tab.history[#tab.history].text)
		assert.matches("Determination", tab.history[#tab.history].text)
		build.importTab.characterRefresh = {
			seconds = 30, name = "Test", id = "test",
			snapshot = { class = "Duelist1", level = 28, passives = { hashes = { 34463, 50042 } }, skills = { } },
		}
		tab:Update()
		assert.are.equal(2, tab:GetTreeOverlay().count)
		assert.are.equal(46444, tab:GetTreeOverlay().nextId)
		assert.are.equal(0, tab.points.standardSpent)
		assert.are.equal(1, tab.points.bonusPoints)
		tab.controls.stage:SelByValue("Early Endgame", "label")
		tab:Update()
		assert.are.equal(8, tab:GetTreeOverlay().total)
		view.width = 820
		build.home:Draw(view, { })
		assert.is_true(tree.controls.guideAscendancy:IsShown())
		tree.controls.guideAscendancy:Click()
		assert.is_nil(tab:GetTreeOverlay().ascendancy)
		assert.are.equal(101, tab:GetTreeOverlay().total)
		assert.are.equal(before, spec:EncodeURL(""))
		build.importTab.characterRefresh = nil
		tab:Shutdown()
	end)

	it("validates the separate planner export and lists without damaging the main tree", function()
		local name = "Lvl 23-46"
		local stage = { name = name, mainPoints = 1, skills = { { name = "Cyclone", supports = { } } },
			ascendancySteps = { 46444 }, manifoldFirst = true }
		local mastery = spec.nodes[46444].stringId
		local data = { url = source.defaultURL, variants = { stage }, passives = { [name] = { "projectiles18" } },
			ascendancies = { [name] = { mastery, spec.nodes[50042].stringId, spec.nodes[34463].stringId } },
			ascendancyWeaponSets = { [name] = { [mastery] = 1 } },
		}
		local function read() return source.readBrowserGuide(data, data.url).variants[1] end
		local entry = read()
		assert.are.same({ 46444, 50042, 34463 }, entry.ascendancies)
		assert.are.equal(1, entry.ascendancyWeaponSets["46444"])
		assert.are.same({ 46444 }, entry.ascendancySteps)
		assert.is_true(entry.manifoldFirst)
		stage.ascendancySteps = { 30726 }
		assert.is_nil(read().ascendancySteps)
		data.ascendancies[name] = { mastery, "projectiles18" }
		assert.is_nil(read().ascendancies)
		assert.are.same({ 59915 }, read().passives)
		data.ascendancies[name] = { }
		assert.are.same({ }, read().ascendancies)
	end)
end)
