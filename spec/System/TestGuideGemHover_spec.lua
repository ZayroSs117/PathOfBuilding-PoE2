local coach = LoadModule("Modules/GuideCoach")
local gemArt = LoadModule("Modules/GuideGemArt")
local main = __mainObject__.main
local source = LoadModule("Modules/GuideSource")

describe("Guide gem hover", function()
	local tab, view, old, sample, variant
	local function render(row, right, events)
		local x = view.x + (right and tab.gemPane.x or 0) + 52
		_G.GetCursorPos = function() return x, view.y + 88 + (row - 1) * 58 + 28 end
		tab:DrawHomePanel(view, events or { }, false)
	end
	before_each(function()
		old = { cursor = _G.GetCursorPos, key = _G.IsKeyDown, download = launch.DownloadPage, popups = main.popups, root = main.userPath }
		old.measure = _G.DrawStringWidth
		newBuild()
		main.popups = { }
		main.userPath = "test-gem-hover/"
		launch.DownloadPage = function() error("Unexpected download") end
		local function active(name, level)
			return { typeLine = name, properties = { { name = "Level", values = { { tostring(level), 0 } } } },
				socketedItems = { { typeLine = "Rapid Attacks I", support = true, secDescrText = "Supports Attacks." } } }
		end
		sample = { level = 28, skills = { active("Bloodied Blade", 6), active("Charged Slash", 7) } }
		variant = { name = "Example", skills = {
			{ name = "Charged Slash", supports = { "Rapid Attacks I", "Ancestral Advantage" } },
			{ name = "Bloodied Blade", supports = { "Rapid Attacks I" } },
		} }
		tab = build.guideTab
		tab.report = coach.compare(build, variant, sample)
		view = { x = 14, y = 82, width = 1310, height = 650 }
		render(0)
	end)
	after_each(function()
		_G.GetCursorPos, _G.IsKeyDown, launch.DownloadPage = old.cursor, old.key, old.download
		_G.DrawStringWidth = old.measure
		main.popups, main.userPath = old.popups, old.root
	end)

	it("uses the right socket for two copies, including the guide, and preserves clicks", function()
		render(2, false, { { type = "KeyDown", key = "LEFTBUTTON" } })
		assert.is_nil(main.popups[1])
		assert.are.equal("Bloodied Blade", tab.gemCard.row.skill)
		assert.are.equal(6, tab.gemCard.row.parentLevel)
		assert.are.equal(sample.skills[1].socketedItems[1], tab.gemCard.row.rawGem)
		assert.matches("attaque plus vite", tab.gemCard.lines[1].text)
		render(2, true)
		assert.are.equal("Charged Slash", tab.gemCard.row.skill)
		assert.are.equal(sample.skills[2].socketedItems[1], tab.gemCard.row.rawGem)
		assert.are.equal(7, tab.gemCard.row.parentLevel)
		render(3, true)
		assert.are.equal("Ancestral Advantage", tab.gemCard.row.name)
		assert.is_nil(tab.gemCard.row.rawGem)
		render(3, true, { { type = "KeyDown", key = "LEFTBUTTON" } })
		assert.is_not_nil(main.popups[1])
		assert.is_nil(tab.gemCard)
	end)

	it("clears the tooltip outside rows, under menus, and on a new report", function()
		render(1)
		assert.are.equal("Bloodied Blade", tab.gemCard.row.name)
		render(0)
		assert.is_nil(tab.gemCard)
		tab.controls.stage.dropped = true
		render(2)
		assert.is_nil(tab.gemCard)
		tab.controls.stage.dropped = false
		render(2)
		tab:InvalidateReport()
		assert.is_nil(tab.gemCard)
	end)

	it("keeps a long description on screen and scrolls the card separately", function()
		-- The headless SimpleGraphic stub returns 1 for every string.
		_G.DrawStringWidth = function(size, font, value) return #value * size / 2 end
		sample.skills[1].secDescrText = ("A much longer description. "):rep(80)
		tab.wornOnly = true
		view.width, view.height = 544, 420
		render(1)
		local card = tab.gemCard
		assert.is_true(card.limit > 0)
		assert.is_true(card.y >= view.y and card.y + card.height <= view.y + view.height)
		assert.is_true(card.x >= view.x and card.x + card.width <= view.x + view.width)
		_G.IsKeyDown = function(key) return key == "CTRL" end
		render(1, false, { { type = "KeyDown", key = "WHEELDOWN" } })
		assert.are.equal(3, card.scroll)
		assert.are.equal(0, tab.controls.wornScroll.offset)
	end)

	it("fetches the real inventory image, never the socket indicator, and retries no duplicate request", function()
		local raw = sample.skills[1].socketedItems[1]
		raw.icon = "https://web.poecdn.com/gen/image/testing/AttackSupportGem.png"
		raw.socketedIcon = "https://web.poecdn.com/gen/image/testing/WhiteSocket.png"
		local requests = { }
		launch.DownloadPage = function(_, url, callback, options)
			assert.are.equal(2097152, options.maxBinaryBytes)
			table.insert(requests, url)
			callback(nil, "Offline")
		end
		render(2)
		render(2)
		assert.are.same({ raw.icon }, requests)
		gemArt.resolve({ name = "Rage I", support = true, slug = "../escape", rawGem = { icon = "https://invalid.example/a.png" } }, tab.icons)
		assert.are.equal(1, #requests)
	end)

	it("keeps the original validated guide slugs for the matching column", function()
		local guide = source.readBrowserGuide({ url = source.defaultURL, variants = { { name = "Example", skills = {
			{ name = "Parry", slug = "parry-2", supports = { "rapid-attacks-iii" } },
			{ name = "Shroud", slug = "../other", supports = { } },
		} } } }, source.defaultURL)
		local rows = coach.compare(build, guide.variants[1], sample).rows
		assert.are.equal("parry-2", rows[1].slug)
		assert.are.equal("rapid-attacks-iii", rows[2].slug)
		assert.is_nil(rows[3].slug)
	end)
end)
