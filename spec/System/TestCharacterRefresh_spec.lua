local dkjson = require("dkjson")

describe("Character auto refresh", function()
	local main
	local importTab
	local originalDownload
	local originalGetTime
	local originalOsTime
	local now
	local requests
	local character = { name = "テスト剣士", id = "test-a", class = "Duelist", league = "Test", level = 27 }
	local other = { name = "OtherCharacter", id = "test-b", class = "Warrior", league = "Test", level = 12 }

	local function makeItem(base, inventory, id)
		return { typeLine = base, inventoryId = inventory, id = id, frameType = 0, name = "", ilvl = 27, properties = { } }
	end

	local function gem(name, level, support)
		return {
			typeLine = name,
			support = support,
			properties = {
				{ name = "Level", values = { { tostring(level), 0 } } },
				{ name = "Quality", values = { { "+10%", 0 } } },
			},
		}
	end

	local function snapshot(level)
		local char = copyTable(character)
		char.level = level
		char.passives = { hashes = { 39383 }, specialisations = { set2 = { 36252 } }, quest_stats = { "+30 to [Spirit|Spirit]" } }
		local chargedSlash = gem("Charged Slash", 8)
		chargedSlash.socketedItems = { gem("Rage I", 1, true) }
		char.skills = { chargedSlash }
		char.equipment = { makeItem("Shortsword", "Weapon", "sword"), makeItem("Broadsword", "Weapon2", "swap") }
		local jewel = makeItem("Ruby", "PassiveJewels", "jewel")
		jewel.x = 4
		char.jewels = { jewel }
		return char
	end

	local function respond(index, char)
		requests[index].callback(dkjson.encode({ character = char }))
	end

	before_each(function()
		newBuild()
		main = __mainObject__.main
		importTab = build.importTab
		importTab.charImportMode = "SELECTCHAR"
		importTab.lastCharList = { copyTable(character), copyTable(other) }
		importTab:BuildCharacterList(nil)
		for i, entry in ipairs(importTab.controls.charSelect.list) do
			if entry.char.id == character.id then
				importTab.controls.charSelect:SetSel(i)
			end
		end
		requests = { }
		now = 0
		originalGetTime = _G.GetTime
		originalOsTime = os.time
		_G.GetTime = function() return now end
		os.time = function() return 1800000000 + math.floor(now / 1000) end
		originalDownload = main.api.DownloadCharacter
		main.api.DownloadCharacter = function(_, realm, name, callback, background)
			assert.are.equal("poe2", realm)
			assert.are.equal(character.name, name)
			assert.is_true(background)
			table.insert(requests, { callback = callback })
		end
	end)

	after_each(function()
		_G.GetTime = originalGetTime
		os.time = originalOsTime
		main.api.DownloadCharacter = originalDownload
	end)

	it("updates a Duelist from one request while another tab is open", function()
		build.viewMode = "TREE"
		local importControls = importTab.controls
		importControls.charImportItemsClearSkills.state = false
		importControls.charImportItemsClearItems.state = false
		importControls.charImportItemsIgnoreWeaponSwap.state = true
		importControls.charRefreshInterval:SetSel(2)
		runCallback("OnFrame")
		assert.are.equal(1, #requests)
		respond(1, snapshot(27))
		assert.are.equal(27, build.characterLevel)
		assert.are.equal("Duelist", build.spec.curClassName)
		assert.is_not_nil(build.spec.allocNodes[39383])
		assert.are.equal(2, build.spec.allocNodes[36252].allocMode)
		local gemList = build.skillsTab.socketGroupList[1].gemList
		assert.are.equal("Charged Slash", gemList[1].nameSpec)
		assert.are.equal(8, gemList[1].level)
		assert.are.equal(10, gemList[1].quality)
		assert.are.equal("Rage I", gemList[2].nameSpec)
		local itemsTab = build.itemsTab
		local swordId = itemsTab.slots["Weapon 1"].selItemId
		local jewelNode = build.latestTree.jewelSlots[5]
		assert.are.equal("Shortsword", itemsTab.items[swordId].baseName)
		assert.is_true(itemsTab.slots["Weapon 1 Swap"].selItemId > 0)
		assert.are.equal("Ruby", itemsTab.items[build.spec.jewels[jewelNode]].baseName)

		local alternateSet = itemsTab:NewItemSet(nil, "Plan")
		alternateSet["Weapon 1"].selItemId = swordId
		now = 29999
		importTab:UpdateCharacterRefresh()
		assert.are.equal(1, #requests)
		now = 30000
		importTab:UpdateCharacterRefresh()
		assert.are.equal(2, #requests)
		local level29 = snapshot(29)
		level29.equipment = { makeItem("Scimitar", "Weapon", "new-sword") }
		level29.skills[1].socketedItems = nil
		level29.jewels = nil
		respond(2, level29)
		assert.are.equal(29, build.characterLevel)
		assert.matches("lvl 29", importControls.charSelect:GetSelValue().detail)
		assert.are.equal(1, #build.skillsTab.socketGroupList[1].gemList)
		assert.are.equal(0, itemsTab.slots["Weapon 1 Swap"].selItemId)
		assert.are.equal(0, build.spec.jewels[jewelNode])
		assert.are.equal(swordId, alternateSet["Weapon 1"].selItemId)
		assert.is_false(importControls.charImportItemsClearItems.state)
		assert.is_true(importControls.charImportItemsIgnoreWeaponSwap.state)
	end)

	it("uses 60 seconds, waits for the current request and ignores changes to XP alone", function()
		importTab.controls.charRefreshInterval:SetSel(3)
		importTab:UpdateCharacterRefresh()
		now = 59999
		importTab:UpdateCharacterRefresh()
		assert.are.equal(1, #requests)
		now = 60000
		importTab:UpdateCharacterRefresh()
		assert.are.equal(1, #requests)
		respond(1, snapshot(27))
		local originalGroup = build.skillsTab.socketGroupList[1]
		importTab:UpdateCharacterRefresh()
		assert.are.equal(2, #requests)
		local updated = snapshot(27)
		updated.experience = 123456
		respond(2, updated)
		assert.are.equal(originalGroup, build.skillsTab.socketGroupList[1])
	end)

	it("backs off on rate limiting and keeps the existing build on an incomplete response", function()
		importTab:SetCharacterRefresh(30)
		importTab:UpdateCharacterRefresh()
		requests[1].callback(os.time() + 75, "Response code: 429")
		now = 74000
		importTab:UpdateCharacterRefresh()
		assert.are.equal(1, #requests)
		now = 75000
		importTab:UpdateCharacterRefresh()
		respond(2, snapshot(27))
		local incomplete = copyTable(character)
		incomplete.level = 29
		now = 105000
		importTab:UpdateCharacterRefresh()
		respond(3, incomplete)
		assert.are.equal(27, build.characterLevel)
		assert.matches("Incomplete character data", importTab.characterRefreshStatus)
	end)

	it("discards a pending response when the user changes build sets", function()
		importTab:SetCharacterRefresh(30)
		importTab:UpdateCharacterRefresh()
		local otherSet = build.itemsTab:NewItemSet(nil, "Plan")
		build.itemsTab:SetActiveItemSet(otherSet.id)
		respond(1, snapshot(29))
		assert.is_nil(importTab.characterRefresh)
		assert.are.equal(1, importTab.controls.charRefreshInterval.selIndex)
		assert.are_not.equal(29, build.characterLevel)
		assert.are.equal(0, build.itemsTab.slots["Weapon 1"].selItemId)
	end)

	it("counts unsupported gems without interrupting auto refresh", function()
		local originalPopupCount = #main.popups
		importTab:SetCharacterRefresh(60)
		importTab:UpdateCharacterRefresh()
		local char = snapshot(27)
		table.insert(char.skills[1].socketedItems, gem("Unknown Support", 1, true))
		respond(1, char)
		assert.matches("1 unrecognised gem", importTab.characterRefreshStatus)
		assert.are.equal(originalPopupCount, #main.popups)
		assert.are.equal(2, #build.skillsTab.socketGroupList[1].gemList)
	end)
end)
