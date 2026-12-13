local json = require("dkjson")

describe("Guide and coach tab", function()
	local main = __mainObject__.main
	local originalDownload
	local originalTime
	local tab
	local now

	before_each(function()
		newBuild()
		originalTime = _G.GetTime
		now = 0
		_G.GetTime = function() return now end
		originalDownload = launch.DownloadPage
		tab = build.guideTab
		build.characterLevelAutoMode = false
		build.characterLevel = 28
		build.controls.modeGuide:Click()
		runCallback("OnFrame")
	end)

	after_each(function()
		_G.GetTime = originalTime
		launch.DownloadPage = originalDownload
		tab:Shutdown()
	end)

	it("starts with the leveling guide offline and updates in place on the next snapshot", function()
		assert.is_nil(launch.promptMsg)
		assert.is_nil(tab.pending)
		assert.are.equal("Lvl 23-46", tab.variant.name)
		assert.are.equal(8, tab.report.missingSupports)
		local calls = 0
		tab.reader = {
			fetch = function(url, callback) calls = calls + 1 end,
			stop = function() end,
			update = function() end,
		}
		local refresh = { name = "Test", seconds = 30, snapshot = {
			level = 29, skills = {
				{ typeLine = "Charged Slash", socketedItems = { { typeLine = "Lightning Attunement", support = true } } },
			},
		} }
		build.importTab.characterRefresh = refresh
		tab:Update()
		assert.are.equal(60, tab.interval)
		assert.are.equal(1, calls)
		tab:SetFrequency(0)
		assert.are.equal(7, tab.report.missingSupports)
		assert.are.equal(29, tab.report.level)
		assert.are.equal(1, tab.report.supportCount)
		tab.controls.question:SetText("Que faut-il sur Charged Slash ?")
		tab.controls.send:Click()
		assert.matches("Elemental Armament II", tab.history[2].text)
		assert.matches("niv. 2", tab.history[2].text)
		refresh.snapshot = { level = 47, skills = { } }
		tab:Update()
		assert.are.equal(0, tab.interval)
		assert.are.equal(1, calls)
		assert.are.equal("Lvl 46-65", tab.variant.name)
		tab.controls.stage:SetSel(3)
		tab:Update()
		assert.are.equal("Lvl 23-46", tab.variant.name)
	end)

	it("renders both full and compact layouts and keeps chat out of shared builds", function()
		tab:Ask("Quels soutiens manquent ?")
		for _, size in ipairs({ { 1110, 770 }, { 760, 550 }, { 580, 510 } }) do
			local viewPort = { x = 312, y = 32, width = size[1], height = size[2] }
			tab:Draw(viewPort, { })
			if size[1] < 820 then
				tab.showChat = false
				tab.controls.switch:Click()
				tab:Draw(viewPort, { })
				assert.is_true(tab.chatPane.shown)
				assert.is_false(tab.gemPane.shown)
			end
			for _, control in pairs(tab.controls) do
				if control:IsShown() then
					local x, y = control:GetPos()
					local w, h = control:GetSize()
					assert.is_true(x >= viewPort.x and x + w <= viewPort.x + viewPort.width)
					assert.is_true(y >= viewPort.y and y + h <= viewPort.y + viewPort.height)
				end
			end
		end
		local exported = build:SaveDB("code")
		assert.is_nil(exported:find("Quels soutiens", 1, true))
	end)

	it("polls only when enabled, backs off after an error and drops stale requests", function()
		local requests = { }
		local initialReport = tab.report
		tab.reader = {
			fetch = function(url, callback) table.insert(requests, callback) end,
			stop = function() end,
			update = function() end,
		}
		tab:Update()
		assert.are.equal(0, #requests)
		tab.controls.frequency:SetSel(3)
		assert.are.equal(60, tab.interval)
		assert.are.equal(1, #requests)
		tab:SetFrequency(30)
		assert.are.equal(1, #requests)
		requests[1](copyTable(tab.guide))
		now = 29999
		tab:Update()
		assert.are.equal(1, #requests)
		assert.is_true(initialReport == tab.report)
		build.viewMode = "TREE"
		now = 30000
		tab:Update()
		assert.are.equal(2, #requests)
		requests[2](nil, "Indisponible.", 60)
		now = 89999
		tab:Update()
		assert.are.equal(2, #requests)
		now = 90000
		tab:Update()
		assert.are.equal(3, #requests)
		tab:SetFrequency(0)
		local late = copyTable(tab.guide)
		late.variants[1].name = "Obsolete"
		requests[3](late)
		now = 240000
		tab:Update()
		assert.are.equal(3, #requests)
		assert.is_nil(tab.pending)
		assert.is_true(initialReport == tab.report)
		assert.are.equal("Lvl 1-23", tab.guide.variants[1].name)
	end)

	it("keeps the previous data and pauses after repeated reader timeouts", function()
		local calls = 0
		local guide = tab.guide
		tab.reader = {
			fetch = function(url, callback)
				calls = calls + 1
				callback(nil, "Indisponible.", 60)
			end,
			stop = function() end,
		}
		tab:SetFrequency(30)
		now = 60000
		tab:Update()
		assert.are.equal(180000, tab.nextAt)
		now = 180000
		tab:Update()
		assert.are.equal(0, tab.interval)
		assert.are.equal(3, calls)
		assert.is_true(guide == tab.guide)
		assert.is_nil(tab.nextAt)
	end)

	it("discards local model answers if a newer character is already displayed", function()
		local finish
		launch.DownloadPage = function(_, _, callback) finish = callback end
		tab.model = "local-model"
		tab:Ask("Quelle est ma prochaine étape ?")
		build.characterLevel = 47
		tab:Update()
		finish({ body = '{"choices":[{"message":{"content":"Ancienne réponse"}}]}' })
		assert.is_false(tab.thinking)
		assert.are.equal("Le build a changé. "..tab.report.nextStep, tab.history[#tab.history].text)
	end)

	it("sends a bounded comparison to the loaded local model only when asked", function()
		local calls = 0
		launch.DownloadPage = function(_, url, callback, params)
			calls = calls + 1
			if calls == 1 then
				assert.are.equal("http://127.0.0.1:1234/api/v1/models", url)
				callback({ body = '{"models":[{"type":"llm","loaded_instances":[{"id":"local-model"}]}]}' })
			else
				assert.are.equal("http://127.0.0.1:1234/v1/chat/completions", url)
				local payload = json.decode(params.body)
				assert.are.equal("local-model", payload.model)
				assert.matches("Charged Slash", payload.messages[2].content)
				assert.matches("Ancestral Call I", payload.messages[2].content)
				assert.matches("Wake of Destruction", payload.messages[2].content)
				assert.is_nil(params.body:find("Authorization", 1, true))
				assert.are.equal("Et ensuite ?", payload.messages[#payload.messages].content)
				callback({ body = '{"choices":[{"message":{"content":"Réponse locale"}}]}' })
			end
		end
		tab:ToggleAI()
		tab:Ask("Et ensuite ?")
		assert.are.equal(2, calls)
		assert.are.equal("Réponse locale", tab.history[#tab.history].text)
	end)
end)
