local dkjson = require("dkjson")

describe("Character auto refresh", function()
	local main
	local importTab
	local originalDownload
	local originalGetTime
	local originalOsTime
	local now
	local requests
	local originalApi, originalSave, originalPage, originalHook, originalTokens
	local events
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

	local function choice(seconds)
		return { id = character.id, name = character.name, seconds = seconds or 60 }
	end

	local function freshSelection()
		importTab.charImportMode = "AUTHENTICATION"
		importTab.lastCharList = nil
		importTab.controls.charSelect:SetList({ })
		importTab.controls.charSelectLeague:SetList({ })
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
		originalApi, originalSave, originalPage = main.api, main.SaveSettings, launch.DownloadPage
		originalTokens = { main.lastToken, main.lastRefreshToken, main.tokenExpiry }
		main.api = new("PoEAPI"):PoEAPI("fixture-access", "fixture-refresh", os.time() + 3600)
		main.SaveSettings = function() end
		launch.DownloadPage = function() error("Unexpected network request") end
		events = { }
		originalHook = build.OnCharacterRefreshChanged
		build.OnCharacterRefreshChanged = function(_, event, preference)
			table.insert(events, { event, preference })
		end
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
		main.api, main.SaveSettings, launch.DownloadPage = originalApi, originalSave, originalPage
		main.lastToken, main.lastRefreshToken, main.tokenExpiry = originalTokens[1], originalTokens[2], originalTokens[3]
		build.OnCharacterRefreshChanged = originalHook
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
		now = 135000
		importTab:UpdateCharacterRefresh()
		local malformed = snapshot(30)
		malformed.passives.hashes = { unexpected = 39383 }
		respond(4, malformed)
		assert.are.equal(27, build.characterLevel)
		assert.are.equal("waiting", importTab.characterRefreshState)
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

	it("resumes the exact character with only one background request and preserves a raw backpack snapshot", function()
		freshSelection()
		local saved = choice()
		assert.is_true(importTab:ResumeCharacterRefresh(saved))
		assert.are.equal("starting", importTab.characterRefreshState)
		assert.are.equal(character.id, importTab.controls.charSelect:GetSelValue().char.id)
		assert.are.equal(3, importTab.controls.charRefreshInterval.selIndex)
		assert.are.equal(0, #events)
		importTab:UpdateCharacterRefresh()
		assert.are.equal("syncing", importTab.characterRefreshState)
		local data = snapshot(27)
		data.equipment[1].icon = "https://example.invalid/equipped-icon"
		data.inventory = { { icon = "https://example.invalid/backpack-only", x = 1, y = 2 } }
		respond(1, data)
		assert.are.equal("ready", importTab.characterRefreshState)
		assert.are.same({ { "success", choice() } }, events)
		local refresh = importTab.characterRefresh
		assert.are.same(data.equipment, refresh.snapshot.equipment)
		assert.are.same(data.inventory, refresh.snapshot.inventory)
		assert.is_nil(refresh.snapshot.id)
		local socketGroup = build.skillsTab.socketGroupList[1]
		assert.is_true(importTab:SetCharacterRefresh(30))
		assert.are.equal(refresh, importTab.characterRefresh)
		assert.are.same({ "start", choice(30) }, events[2])
		now = 30000
		importTab:UpdateCharacterRefresh()
		data.inventory[1].x = 5
		respond(2, data)
		assert.are.equal(socketGroup, build.skillsTab.socketGroupList[1])
		assert.are.equal(5, refresh.snapshot.inventory[1].x)
		assert.are.equal(2, #events)
		local xml = build:SaveDB("code")
		for _, secret in ipairs({ "fixture-access", "fixture-refresh", "backpack-only", character.id }) do
			assert.is_nil(xml:find(secret, 1, true))
		end
	end)

	it("waits for the initial OAuth renewal before downloading without starting a second exchange", function()
		freshSelection()
		main.api.tokenExpiry = os.time() - 1
		main.api.DownloadCharacter = originalDownload
		local renew, calls
		calls = 0
		launch.DownloadPage = function(_, url, callback, options)
			calls = calls + 1
			assert.are.equal(15, options.timeout)
			if url == "https://www.pathofexile.com/oauth/token" then
				assert.is_nil(renew)
				renew = callback
			else
				assert.are.equal("Authorization: Bearer renewed", options.header)
				callback({ header = "HTTP/2 200\r\n", body = dkjson.encode({ character = snapshot(29) }) })
			end
		end
		importTab:RefreshAuthStatus()
		assert.is_true(importTab:ResumeCharacterRefresh(choice(30)))
		importTab:UpdateCharacterRefresh()
		assert.are.equal(1, calls)
		renew({ body = '{"access_token":"renewed","refresh_token":"rotated","expires_in":3600}' })
		importTab:UpdateCharacterRefresh()
		assert.are.equal(2, calls)
		assert.are.equal("rotated", main.lastRefreshToken)
		assert.are.equal(29, build.characterLevel)
		assert.are.same({ { "success", choice(30) } }, events)
	end)

	it("retains the selection through a timeout, a server error, rate limiting and an incomplete response", function()
		assert.is_true(importTab:ResumeCharacterRefresh(choice()))
		importTab:UpdateCharacterRefresh()
		requests[1].callback(nil, "Response code: 408")
		assert.are.equal("waiting", importTab.characterRefreshState)
		now = 60000
		importTab:UpdateCharacterRefresh()
		requests[2].callback(nil, "Response code: 503")
		now = 120000
		importTab:UpdateCharacterRefresh()
		requests[3].callback(os.time() + 75, "Response code: 429")
		assert.is_true(importTab:SetCharacterRefresh(30))
		now = 194999
		importTab:UpdateCharacterRefresh()
		assert.are.equal(3, #requests)
		now = 195000
		importTab:UpdateCharacterRefresh()
		respond(4, { name = character.name })
		assert.are.equal("waiting", importTab.characterRefreshState)
		assert.are.same({ { "start", choice(30) } }, events)
		now = 225000
		importTab:UpdateCharacterRefresh()
		respond(5, snapshot(31))
		assert.are.equal("ready", importTab.characterRefreshState)
		assert.are.same({ "success", choice(30) }, events[2])
	end)

	it("stops a revoked OAuth session without opening a login page or retrying indefinitely", function()
		main.api.DownloadCharacter = originalDownload
		local calls = 0
		launch.DownloadPage = function(_, url, callback)
			calls = calls + 1
			if url == "https://www.pathofexile.com/oauth/token" then
				callback(nil, "Response code: 400")
			else
				callback({ header = "HTTP/2 401\r\n" }, "Response code: 401")
			end
		end
		assert.is_true(importTab:ResumeCharacterRefresh(choice()))
		importTab:UpdateCharacterRefresh()
		assert.are.equal("auth", importTab.characterRefreshState)
		assert.are.equal("AUTHENTICATION", importTab.charImportMode)
		assert.is_nil(importTab.characterRefresh)
		assert.is_nil(main.api.authToken)
		assert.are.same({ { "auth", choice() } }, events)
		now = 300000
		importTab:UpdateCharacterRefresh()
		assert.is_false(importTab:ResumeCharacterRefresh(choice()))
		assert.are.equal(2, calls)
	end)

	it("never resumes onto a different selection or imports another character with a recycled name", function()
		assert.is_false(importTab:ResumeCharacterRefresh(choice(10)))
		local wrong = choice()
		wrong.id = other.id
		assert.is_false(importTab:ResumeCharacterRefresh(wrong))
		assert.are.equal("mismatch", importTab.characterRefreshState)
		assert.are.equal(0, #requests)
		assert.is_true(importTab:ResumeCharacterRefresh(choice()))
		importTab:UpdateCharacterRefresh()
		local wrongData = snapshot(36)
		wrongData.id = other.id
		respond(1, wrongData)
		assert.is_nil(importTab.characterRefresh)
		assert.are.equal("mismatch", importTab.characterRefreshState)
		assert.are_not.equal(36, build.characterLevel)
		assert.are.equal(0, build.itemsTab.slots["Weapon 1"].selItemId)
		assert.are.same({ "mismatch", choice() }, events[2])
	end)

	it("protects the cached identity only on automatic startup and accepts an explicit manual switch", function()
		local cached = build.cachedCharacterId
		build.cachedCharacterId = other.id
		assert.is_false(importTab:ResumeCharacterRefresh(choice()))
		assert.are.equal("mismatch", importTab.characterRefreshState)
		assert.are.equal(0, #requests)
		assert.is_true(importTab:SetCharacterRefresh(30))
		importTab:UpdateCharacterRefresh()
		respond(1, snapshot(37))
		assert.are.equal(37, build.characterLevel)
		assert.are.same({ "success", choice(30) }, events[3])
		build.cachedCharacterId = cached
	end)

	it("recovers automatically after an invalid response to the OAuth renewal in progress at startup", function()
		freshSelection()
		main.api.tokenExpiry = os.time() - 10
		main.api.DownloadCharacter = originalDownload
		local delayed, calls
		calls = 0
		launch.DownloadPage = function(_, url, callback)
			calls = calls + 1
			if calls == 1 then
				delayed = callback
			elseif url == "https://www.pathofexile.com/oauth/token" then
				callback({ body = '{"access_token":"renewed","refresh_token":"rotated","expires_in":3600}' })
			else
				callback({ header = "HTTP/2 200\r\n", body = dkjson.encode({ character = snapshot(33) }) })
			end
		end
		importTab:RefreshAuthStatus()
		assert.is_true(importTab:ResumeCharacterRefresh(choice(30)))
		delayed({ body = "<html>try again later</html>" })
		assert.are.equal("waiting", importTab.characterRefreshState)
		assert.are.equal("fixture-refresh", main.api.refreshToken)
		assert.are.equal(0, #events)
		now = 29999
		importTab:UpdateCharacterRefresh()
		assert.are.equal(1, calls)
		now = 30000
		importTab:UpdateCharacterRefresh()
		assert.are.equal(3, calls)
		assert.are.equal(33, build.characterLevel)
		assert.are.equal("ready", importTab.characterRefreshState)
		assert.are.same({ { "success", choice(30) } }, events)
	end)

	it("distinguishes an explicit stop from shutdown and ignores their outstanding responses", function()
		assert.is_true(importTab:SetCharacterRefresh(60))
		importTab:UpdateCharacterRefresh()
		assert.is_true(importTab:SetCharacterRefresh(0))
		respond(1, snapshot(47))
		assert.are_not.equal(47, build.characterLevel)
		assert.are.equal("stopped", importTab.characterRefreshState)
		assert.are.same({ { "start", choice() }, { "stop", choice() } }, events)
		assert.is_true(importTab:ResumeCharacterRefresh(choice()))
		importTab:UpdateCharacterRefresh()
		importTab:StopCharacterRefresh()
		respond(2, snapshot(42))
		assert.are_not.equal(42, build.characterLevel)
		assert.are.equal(2, #events)
	end)

	it("keeps the classic 30-second choice across manual tree and equipment imports, a timeout and reopening", function()
		importTab.controls.charRefreshInterval:SetSel(2)
		importTab:UpdateCharacterRefresh()
		respond(1, snapshot(27))
		local job = importTab.characterRefresh
		now = 5000
		importTab:DownloadPassiveTree()
		importTab:UpdateCharacterRefresh()
		assert.are.equal(job, importTab.characterRefresh)
		respond(2, snapshot(28))
		assert.are.equal(28, build.characterLevel)
		now = 12000
		importTab:DownloadItems()
		respond(3, snapshot(28))
		assert.are.equal(job, importTab.characterRefresh)
		assert.are.equal("SELECTCHAR", importTab.charImportMode)
		now = 23000
		importTab:DownloadItems()
		now = 30000
		importTab:UpdateCharacterRefresh()
		assert.are.equal(4, #requests)
		requests[4].callback(nil, "timeout")
		assert.are.equal(job, importTab.characterRefresh)
		assert.are.equal(2, importTab.controls.charRefreshInterval.selIndex)
		assert.are.equal(30000, job.nextAt)
		importTab:UpdateCharacterRefresh()
		respond(5, snapshot(29))
		assert.are.equal(29, build.characterLevel)
		assert.are.same({ { "start", choice(30) }, { "success", choice(30) } }, events)
		importTab:StopCharacterRefresh()
		freshSelection()
		assert.is_true(importTab:ResumeCharacterRefresh(events[#events][2]))
		assert.are.equal(30, importTab.characterRefresh.seconds)
	end)

	it("preserves the resumed selection across roster errors and a differently sorted list before the first sync", function()
		freshSelection()
		local listCallback
		main.api.DownloadCharacterList = function(_, realm, callback, background)
			assert.are.equal("poe2", realm)
			assert.is_true(background)
			listCallback = callback
		end
		assert.is_true(importTab:ResumeCharacterRefresh(choice(30)))
		local job = importTab.characterRefresh
		importTab.controls.charSelectLeague:SetSel(2)
		importTab:UpdateCharacterRefresh()
		assert.are.equal(0, #requests)
		listCallback(nil, "timeout")
		assert.are.equal(job, importTab.characterRefresh)
		assert.are.equal("SELECTCHAR", importTab.charImportMode)
		importTab.controls.charSelectLeague:SetSel(2)
		listCallback(dkjson.encode({ characters = { other, character } }))
		assert.are.equal(character.id, importTab.controls.charSelect:GetSelValue().char.id)
		assert.are.equal(job, importTab.characterRefresh)
		assert.are.equal(0, #events)
		importTab:UpdateCharacterRefresh()
		respond(1, snapshot(28))
		assert.are.same({ { "success", choice(30) } }, events)
	end)

	it("does not retarget a saved feed to a replacement character or import over another build set", function()
		assert.is_true(importTab:SetCharacterRefresh(30))
		importTab:DownloadPassiveTree()
		local alternate = build.itemsTab:NewItemSet(nil, "Plan")
		build.itemsTab:SetActiveItemSet(alternate.id)
		respond(1, snapshot(37))
		assert.are_not.equal(37, build.characterLevel)
		assert.is_nil(importTab.characterRefresh)
		assert.are.same({ "mismatch", choice(30) }, events[2])
		assert.is_true(importTab:SetCharacterRefresh(30))
		main.api.DownloadCharacterList = function(_, _, callback)
			local replaced = copyTable(character)
			replaced.id = other.id
			callback(dkjson.encode({ characters = { replaced } }))
		end
		importTab:DownloadCharacterList()
		importTab:UpdateCharacterRefresh()
		assert.is_nil(importTab.characterRefresh)
		assert.are.equal(1, #requests)
		assert.are.same({ "mismatch", choice(30) }, events[4])
	end)

	it("keeps logout explicit and does not restart a manual request after Off", function()
		assert.is_true(importTab:SetCharacterRefresh(30))
		importTab:DownloadPassiveTree()
		importTab:SetCharacterRefresh(0)
		respond(1, snapshot(37))
		assert.are_not.equal(37, build.characterLevel)
		assert.is_nil(importTab.characterRefresh)
		assert.are.same({ "stop", choice(30) }, events[2])
		assert.is_true(importTab:SetCharacterRefresh(30))
		importTab.controls.logoutApiButton:Click()
		assert.is_nil(importTab.characterRefresh)
		assert.are.equal("AUTHENTICATION", importTab.charImportMode)
		assert.are.same({ "stop", choice(30) }, events[4])
	end)

	it("copies equipment and inventory for manual imports in memory only", function()
		local data = snapshot(27)
		data.inventory = { { typeLine = "Backpack fixture", x = 1, y = 0 } }
		importTab:ImportItemsAndSkills(data)
		data.inventory[1].x = 4
		assert.are.equal(1, importTab.manualCharacterSnapshot.inventory[1].x)
		assert.are.equal("Shortsword", importTab.manualCharacterSnapshot.equipment[1].typeLine)
		assert.is_nil(build:SaveDB("code"):find("Backpack fixture", 1, true))
	end)
end)
