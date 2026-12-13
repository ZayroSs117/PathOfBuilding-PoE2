local equipment = LoadModule("Classes/CharacterEquipment")

describe("Character equipment", function()
	local panel, cursor, originalDownload, downloads, snapshot, vp

	before_each(function()
		cursor, originalDownload = _G.GetCursorPos, launch.DownloadPage
		_G.GetCursorPos = function() return -1, -1 end
		downloads = { }
		launch.DownloadPage = function(_, url, callback)
			table.insert(downloads, url)
			callback(nil, "Offline")
		end
		newBuild()
		snapshot = { equipment = {
			{ inventoryId = "Weapon", typeLine = "First Sword", frameType = 1 },
			{ inventoryId = "Weapon2", typeLine = "Second Sword", frameType = 2 },
			{ inventoryId = "Offhand2", typeLine = "Buckler", frameType = 0 },
			{ inventoryId = "BodyArmour", name = "Test Coat", typeLine = "Brigandine", frameType = 2, explicitMods = { "+10 to maximum Life" } },
			{ inventoryId = "Flask", x = 0, typeLine = "Life Flask" },
			{ inventoryId = "Flask", x = 1, typeLine = "Mana Flask" },
			{ inventoryId = "Flask", x = 2, typeLine = "Thawing Charm" },
			{ inventoryId = "Flask", x = 4, typeLine = "Stone Charm" },
		} }
		build.importTab.manualCharacterSnapshot = snapshot
		panel = equipment.new(build)
		vp = { x = 20, y = 74, width = 1200, height = 600 }
	end)

	after_each(function()
		_G.GetCursorPos, launch.DownloadPage = cursor, originalDownload
	end)

	local function click(box)
		_G.GetCursorPos = function() return box.x + 5, box.y + 5 end
		panel:Draw(vp, { { type = "KeyDown", key = "LEFTBUTTON" } })
	end

	it("shows both weapon sets without touching the actual build", function()
		panel:Draw(vp, { })
		assert.are.equal("First Sword", panel.entries["Weapon 1"].name)
		assert.is_nil(panel.buttons.bag)
		local original = build.itemsTab.activeItemSet.weaponSet
		click(panel.buttons[2])
		assert.are.equal("Second Sword", panel.entries["Weapon 1"].name)
		assert.are.equal("Buckler", panel.entries["Weapon 2"].name)
		assert.are.equal(original, build.itemsTab.activeItemSet.weaponSet)
		assert.are.equal("Life Flask", panel.entries["Flask 1"].name)
		assert.are.equal("Mana Flask", panel.entries["Flask 2"].name)
		assert.are.equal("Thawing Charm", panel.entries["Charm 1"].name)
		assert.are.equal("Stone Charm", panel.entries["Charm 3"].name)
	end)

	it("uses refreshed items and displays inventory only if supplied", function()
		build.importTab.characterRefresh = { snapshot = { equipment = { { inventoryId = "Helm", typeLine = "New Helm" } },
			inventory = { { typeLine = "Sapphire Ring", x = 2, y = 0, w = 1, h = 1 } } } }
		panel:Draw(vp, { })
		assert.are.equal("New Helm", panel.entries.Helmet.name)
		click(panel.buttons.bag)
		assert.are.equal("Sapphire Ring", panel.boxes[1].name)
		build.importTab.characterRefresh.snapshot.inventory = nil
		panel:Draw(vp, { })
		assert.is_false(panel.bag)
		build.importTab.characterRefresh = nil
	end)

	it("shows granted skills and every line of string and structured PoE 2 modifiers", function()
		local sword = snapshot.equipment[1]
		sword.grantedSkills = { { name = "Grants Skill", values = { { "Level 4 [Slash|Charged Slash]", 25 } } } }
		sword.implicitMods = { { description = "+12 to [Accuracy] and [Str|Strength]" } }
		sword.explicitMods = {
			{ description = "Adds 4 to 7 Physical Damage\r\n\n  +10 to maximum Life", flags = { fractured = true } },
			{ description = "15% increased Attack Speed", flags = { crafted = true } },
			{ flags = { } },
			"+3 to Dexterity\n+5 to Strength",
		}
		panel:Draw(vp, { })
		local rows = panel:Describe(panel.entries["Weapon 1"])
		local labels = { }
		for _, row in ipairs(rows) do table.insert(labels, row[1]) end
		assert.are.same({
			"Grants Skill  Level 4 Charged Slash",
			"+12 to Accuracy and Strength",
			"Adds 4 to 7 Physical Damage",
			"+10 to maximum Life",
			"15% increased Attack Speed",
			"+3 to Dexterity",
			"+5 to Strength",
		}, labels)
		assert.are.equal(rows[3][2], rows[4][2])
		assert.are_not.equal(rows[3][2], rows[5][2])
	end)

	it("keeps all slots visible and supports a separate detail view on compact screens", function()
		for _, size in ipairs({ { 2200, 1150 }, { 920, 460 }, { 560, 400 } }) do
			vp.width, vp.height = size[1], size[2]
			panel:Draw(vp, { })
			assert.are.equal(15, #panel.boxes)
			for _, box in ipairs(panel.boxes) do
				assert.is_true(box.x >= vp.x and box.x + box.w <= vp.x + vp.width)
				assert.is_true(box.y >= vp.y and box.y + box.h <= vp.y + vp.height)
			end
		end
		click(panel.entries["Body Armour"])
		assert.is_true(panel.showDetails)
		assert.are.equal("Body Armour", panel.selected)
		click(panel.buttons.back)
		assert.is_false(panel.showDetails)
	end)

	it("falls back to the local item set and rejects arbitrary image hosts", function()
		snapshot.equipment[1].icon = "https://web.poecdn.com.invalid/gen/image/test.png"
		panel:Draw(vp, { })
		assert.are.equal(0, #downloads)
		build.importTab.manualCharacterSnapshot = nil
		build.itemsTab.items[211] = { baseName = "Test Sword", rarity = "RARE", raw = "Test Sword" }
		build.itemsTab.slots["Weapon 1"].selItemId = 211
		panel:Draw(vp, { })
		assert.are.equal("Test Sword", panel.entries["Weapon 1"].name)
		build.itemsTab.slots["Weapon 1"].selItemId = 0
		build.itemsTab.items[211] = nil
	end)
end)

describe("Character equipment artwork", function()
	local main = __mainObject__.main
	local url = "https://web.poecdn.com/gen/image/test-art.png"
	local id = "fixture-item"
	local dir = "art-test/EquipmentIcons/"
	local hash = common.sha1(url)
	local path, ref = dir..hash..".png", dir..common.sha1(id)..".ref"
	local old, files, reads, requests, loaded, slot, panel, now, blocked
	local png

	local function reopen()
		panel = LoadModule("Classes/CharacterEquipment").new(build)
	end

	before_each(function()
		old = { path = main.userPath, open = io.open, mkdir = _G.MakeDir, image = _G.NewImageHandle,
			download = launch.DownloadPage, time = os.time }
		local fixture = assert(io.open("Assets/icon_bow.png", "rb"))
		png = fixture:read("*a")
		fixture:close()
		files, reads, requests, loaded, now, blocked = { }, { }, { }, { }, 1000, nil
		main.userPath = "art-test/"
		_G.MakeDir = function() end
		os.time = function() return now end
		io.open = function(name, mode)
			if name:sub(1, #dir) ~= dir then return old.open(name, mode) end
			if mode == "rb" then
				reads[name] = (reads[name] or 0) + 1
				if not files[name] then return end
			elseif name == blocked then return end
			return {
				read = function(_, limit) return files[name]:sub(1, limit) end,
				write = function(_, data) files[name] = data return true end,
				close = function() return true end,
			}
		end
		_G.NewImageHandle = function()
			local image = old.image()
			local load = image.Load
			image.Load = function(self, name, ...)
				if name:sub(1, #dir) == dir then table.insert(loaded, name) end
				return load(self, name, ...)
			end
			return image
		end
		launch.DownloadPage = function(_, target, cb, options)
			table.insert(requests, { target = target, cb = cb, options = options })
		end
		slot = { x = 0, y = 0, w = 110, h = 140, filled = true, label = "Arme", icon = "weapon",
			name = "Fixture", colour = "^xFFFFFF", raw = { id = id, icon = url } }
		reopen()
	end)

	after_each(function()
		main.userPath, io.open, _G.MakeDir, _G.NewImageHandle = old.path, old.open, old.mkdir, old.image
		launch.DownloadPage, os.time = old.download, old.time
	end)

	it("resolves a saved item offline from its hashed reference and loads the PNG only once", function()
		panel:DrawSlot(slot)
		panel:DrawSlot(slot)
		assert.are.equal(1, #requests)
		assert.are.equal(url, requests[1].target)
		assert.are.equal(2097152, requests[1].options.maxBinaryBytes)
		assert.are.equal("Accept: image/png", requests[1].options.header)
		requests[1].cb({ body = png })
		assert.are.equal(png, files[path])
		assert.are.equal(hash, files[ref])
		assert.are.equal(path, loaded[1])
		files[ref] = hash:upper()
		slot.raw, slot.item, reads, loaded = nil, { uniqueID = id }, { }, { }
		reopen()
		panel:DrawSlot(slot)
		panel:DrawSlot(slot)
		assert.are.same({ path }, loaded)
		assert.are.same({ [ref] = 1, [path] = 1 }, reads)
		assert.are.equal(1, #requests)
	end)

	it("rejects unsafe references and never interprets their contents as paths or URLs", function()
		files[ref] = "../"..hash:sub(4)
		slot.raw.icon = "https://web.poecdn.com/image/../outside.png"
		panel:DrawSlot(slot)
		assert.are.same({ [ref] = 1 }, reads)
		assert.are.equal(0, #requests)
		assert.are.equal(0, #loaded)
	end)

	it("repairs invalid cached artwork and retries truncated binaries and failed writes after a delay", function()
		files[path] = png:sub(1, 16).."\0\0\4\1"..png:sub(21)
		panel:DrawSlot(slot)
		assert.are.equal(0, #loaded)
		requests[1].cb({ body = png:sub(1, 8) })
		now = now + 119
		panel:DrawSlot(slot)
		assert.are.equal(1, #requests)
		now, blocked = now + 1, path
		panel:DrawSlot(slot)
		requests[2].cb({ body = png })
		assert.is_nil(files[ref])
		assert.are.equal(0, #loaded)
		now, blocked = now + 120, ref
		panel:DrawSlot(slot)
		requests[3].cb({ body = png })
		assert.is_nil(files[ref])
		assert.are.equal(path, loaded[1])
		now, blocked = now + 120, nil
		panel:DrawSlot(slot)
		assert.are.equal(hash, files[ref])
		assert.are.equal(3, #requests)
		assert.are.equal(1, reads[path])
	end)
end)
