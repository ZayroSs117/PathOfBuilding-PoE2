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
