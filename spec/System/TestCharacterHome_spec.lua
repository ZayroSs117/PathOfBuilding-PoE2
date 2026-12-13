local follow = LoadModule("Modules/CharacterFollow")
local json = require("dkjson")
local source = LoadModule("Modules/GuideSource")
local main = __mainObject__.main

describe("Local character home", function()
	local old, files, sample, profile, requests
	local dir = "follow-test/GuideCache/"
	local function boot()
		follow.startup(main, false)
		runCallback("OnFrame")
		assert.is_nil(launch.promptMsg)
		assert.is_true(build.followSession)
		assert.is_true(main:InCharacterHome())
	end

	before_each(function()
		old = { api = main.api, profile = main.followProfile, path = main.userPath, open = io.open, rename = os.rename,
			remove = os.remove, mkdir = _G.MakeDir, cursor = _G.GetCursorPos, popups = main.popups, save = main.SaveSettings }
		_G.GetCursorPos = function() return -25, -25 end
		main.popups, main.SaveSettings = { }, function() end
		newBuild()
		main.userPath, main.followProfile = "follow-test/", nil
		files, requests = { }, { }
		-- No live account, real settings or on-disk character files.
		_G.MakeDir = function() end
		io.open = function(path, mode)
			if not path:find(dir, 1, true) then return old.open(path, mode) end
			if mode == "rb" and not files[path] then return end
			return {
				read = function() return files[path] end,
				write = function(_, content) files[path] = content return true end,
				close = function() return true end,
			}
		end
		os.rename = function(path, dest)
			assert.is_truthy(path:find(dir, 1, true))
			if not files[path] then return end
			files[dest], files[path] = files[path], nil
			return true
		end
		os.remove = function(path) assert.is_truthy(path:find(dir, 1, true)) files[path] = nil end
		sample = { id = string.rep("a", 64), name = "TestPlayer", class = "Duelist", level = 28, league = "Test",
			passives = { hashes = { 39383 } }, skills = { }, equipment = { } }
		profile = { id = sample.id, name = sample.name, seconds = 60, guideSeconds = 0, stage = "Lvl 1-23" }
		main.api = {
			authToken = "test", refreshToken = "test", ERROR_NO_AUTH = "No auth",
			ValidateAuth = function(_, callback) callback(true, false) end,
			DownloadCharacter = function(_, realm, name, cb, background)
				assert.are.equal("poe2", realm)
				assert.are.equal(sample.name, name)
				assert.is_true(background)
				table.insert(requests, cb)
			end,
		}
	end)

	after_each(function()
		main.api, main.userPath, main.followProfile = old.api, old.path, old.profile
		io.open, os.rename, os.remove = old.open, old.rename, old.remove
		_G.MakeDir, _G.GetCursorPos, main.popups, main.SaveSettings = old.mkdir, old.cursor, old.popups, old.save
		newBuild()
	end)

	it("only restores a valid local profile, never a shared build URL or OAuth fields", function()
		profile.refreshToken, profile.equipment, profile.guideURL = "private", {}, "https://example.org"
		assert.is_true(follow.save(main.userPath, profile))
		local data = follow.load(main.userPath)
		assert.is_nil(data.refreshToken)
		assert.is_nil(data.equipment)
		assert.are.equal(source.defaultURL, data.guideURL)
		follow.startup(main, true)
		assert.is_nil(main.newMode)
		for _, bad in ipairs({ {}, { id = "bad", name = "Test", seconds = 60 }, { id = profile.id, name = "../x", seconds = 60 },
			{ id = profile.id, name = "x", seconds = 1 } }) do assert.is_nil(follow.validate(bad)) end
		files[dir.."CharacterFollow.json"] = "{"
		follow.startup(main, false)
		assert.is_nil(main.newMode)
	end)

	it("resumes once, stores frequency and stage locally, and keeps the last good build through an outage", function()
		assert.is_true(follow.save(main.userPath, profile))
		boot()
		assert.are.equal(1, #requests)
		assert.are.equal(60, build.importTab.characterRefresh.seconds)
		requests[1](json.encode({ character = sample }))
		runCallback("OnFrame")
		assert.are.equal("Duelist", build.spec.curClassName)
		assert.are.equal(28, build.characterLevel)
		assert.are.equal("Lvl 1-23", build.guideTab.variant.name)
		assert.are.equal(0, build.guideTab.interval)
		assert.are.equal(profile.id, build.cachedCharacterId)
		local export = build:SaveDB("code")
		assert.is_nil(export:find(profile.id, 1, true))
		assert.is_nil(export:find(profile.name, 1, true))
		build.home:Open("sync")
		runCallback("OnFrame")
		build.home.controls.rate:SetSel(2)
		assert.are.equal(30, follow.load(main.userPath).seconds)
		build.guideTab.controls.stage:SetSel(4)
		runCallback("OnFrame")
		assert.are.equal("Lvl 46-65", follow.load(main.userPath).stage)
		boot()
		assert.are.equal(2, #requests)
		assert.are.equal(30, build.importTab.characterRefresh.seconds)
		assert.are.equal(28, build.characterLevel)
		requests[2](nil, "timeout")
		runCallback("OnFrame")
		assert.are.equal("waiting", build.importTab.characterRefreshState)
		assert.are.equal("Lvl 46-65", build.guideTab.variant.name)
		assert.is_truthy(build.guideTab.route.total > 0)
		build.importTab:SetCharacterRefresh(0)
		assert.are.equal(0, follow.load(main.userPath).seconds)
		boot()
		assert.are.equal(2, #requests)
		assert.is_nil(build.importTab.characterRefresh)
		assert.are.equal(28, build.characterLevel)
	end)

	it("shows one workspace with both sets, the passive list, worn gems, settings and a way back", function()
		build.spec:SelectClass(build.spec.tree.classNameMap.Duelist)
		build.characterLevelAutoMode = false
		build.characterLevel = 28
		build.controls.modeHome:Click()
		runCallback("OnFrame")
		local home = build.home
		assert.are.equal("gear", home.page)
		assert.is_true(home.equipment.setCount >= 2)
		local original = build.spec:EncodeURL("")
		for _, size in ipairs({ { 1380, 780 }, { 890, 650 }, { 560, 500 } }) do
			local view = { x = 0, y = 0, width = size[1], height = size[2] }
			for _, page in ipairs({ "passives", "gems", "coach", "sync", "gear" }) do
				home.controls[page]:Click()
				home:Draw(view, { })
				assert.are.equal(page, home.page)
				assert.is_true(home.controls.advanced.x + home.controls.advanced.width <= size[1])
				if page == "passives" and home.controls.list.shown then
					home.controls.list:Click()
					home:Draw(view, { })
					assert.is_true(home.listOnly)
				end
			end
		end
		assert.is_truthy(build.guideTab.report.wornRows)
		assert.are.equal(original, build.spec:EncodeURL(""))
		home.controls.advanced:Click()
		assert.is_false(home.active)
		build.controls.modeHome:Click()
		assert.is_true(home.active)
	end)

	it("persists 30 s from the classic importer, including a manual import, then resumes the same feed", function()
		local tab = build.importTab
		tab.charImportMode, tab.lastCharList = "SELECTCHAR", { sample }
		tab:BuildCharacterList(nil)
		tab.controls.charRefreshInterval:SetSel(2)
		assert.are.equal(30, follow.load(main.userPath).seconds)
		tab:UpdateCharacterRefresh()
		requests[1](json.encode({ character = sample }))
		tab:DownloadItems()
		requests[2](json.encode({ character = sample }))
		assert.is_truthy(tab.controls.charRefreshSaved:GetProperty("label"):find("30 s", 1, true))
		tab.controls.charRefreshInterval:OnKeyUp("WHEELUP")
		assert.are.equal(30, tab.characterRefresh.seconds)
		boot()
		assert.are.equal(3, #requests)
		requests[3](json.encode({ character = sample }))
		assert.are.equal(sample.id, build.importTab.characterRefresh.id)
		assert.are.equal(30, build.importTab.characterRefresh.seconds)
		build.home:Open("sync")
		runCallback("OnFrame")
		build.home.controls.rate:OnKeyUp("WHEELUP")
		assert.are.equal(30, follow.load(main.userPath).seconds)
	end)

	it("retries a failed write and recovers a known good backup", function()
		profile.seconds = 30
		local open = io.open
		io.open = function(path, mode)
			if mode ~= "wb" then return open(path, mode) end
		end
		follow.remember(build, "start", profile)
		assert.is_true(build.followSaveError)
		io.open = open
		build.followRetryAt = 0
		follow.update(build)
		assert.is_false(build.followSaveError)
		local key = dir.."CharacterFollow.json"
		assert.are.equal(30, follow.load(main.userPath).seconds)
		files[key..".bak"], files[key] = files[key], "{"
		assert.are.equal(30, follow.load(main.userPath).seconds)
	end)

	it("does not undo a 30 s choice in another window when changing the guide", function()
		assert.is_true(follow.save(main.userPath, profile))
		boot()
		requests[1](json.encode({ character = sample }))
		runCallback("OnFrame")
		profile.seconds = 30
		assert.is_true(follow.save(main.userPath, profile))
		build.guideTab.controls.stage:SetSel(4)
		runCallback("OnFrame")
		assert.are.equal(30, follow.load(main.userPath).seconds)
	end)
end)
