describe("Main menu language", function()
	local main = __mainObject__.main
	local previous, loadXML, saveXML, controls

	before_each(function()
		previous = main.menuLanguage
		loadXML, saveXML = common.xml.LoadXMLFile, common.xml.SaveXMLFile
		main:SetMenuLanguage("en")
		newBuild()
		controls = build.controls
	end)

	after_each(function()
		common.xml.LoadXMLFile, common.xml.SaveXMLFile = loadXML, saveXML
		build.controls = controls
		main:SetMenuLanguage(previous)
	end)

	it("translates an open build without changing selected characters, refresh timing or game names", function()
		local tab = build.importTab
		local character = { name = "Tree", class = "Duelist", league = "Test" }
		tab.controls.charSelect.list = { { char = character, label = character.name } }
		tab.controls.charRefreshInterval:SelByValue(60, "seconds")
		tab.characterRefreshStatus = "Level 27 - checked at 21:15:00 (1 unrecognised gem)"
		local activeMode, name = build.viewMode, build.buildName
		main:SetMenuLanguage("fr")
		assert.are.equal("Arbre", controls.modeTree.label)
		assert.are.equal("Gemmes", controls.modeSkills.label)
		assert.matches("Ctrl %+ 2", controls.modeSkills.tooltipText)
		assert.are.equal("Importer un personnage", tab.controls.sectionCharImport.label)
		assert.are.equal("60 secondes", tab.controls.charRefreshInterval:GetSelValue().label)
		assert.matches("Niveau 27 / Synchro 21:15:00 %(1 gemme non reconnue%)", tab.controls.charRefreshStatus:GetProperty("label"))
		assert.are.equal("Tree", tab.controls.charSelect:GetSelValue().label)
		assert.are.equal("Duelist", tab.controls.charSelect:GetSelValue().char.class)
		assert.are.equal(name, build.buildName)
		assert.are.equal(activeMode, build.viewMode)
		main:SetMenuLanguage("en")
		assert.are.equal("Tree", controls.modeTree.label)
		assert.are.equal("60 seconds", tab.controls.charRefreshInterval:GetSelValue().label)
		assert.are.equal(60, tab.controls.charRefreshInterval:GetSelValue().seconds)
		assert.are.equal(tab.characterRefreshStatus, tab.controls.charRefreshStatus:GetProperty("label"))
	end)

	it("previews the new language in Options and restores the previous language on cancel", function()
		main:OpenOptionsPopup()
		local options = main.popups[1].controls
		options.menuLanguage:SetSel(2)
		assert.are.equal("fr", main.menuLanguage)
		assert.are.equal("Annuler", options.cancel:GetProperty("label"))
		options.cancel:Click()
		assert.are.equal("en", main.menuLanguage)
		assert.are.equal("Tree", controls.modeTree.label)
	end)

	it("keeps the import checkboxes and selectors clear of the scrollbar on smaller screens", function()
		main:SetMenuLanguage("fr")
		local tab = build.importTab
		tab.charImportMode = "SELECTCHAR"
		for _, width in ipairs({ 648, 490, 920 }) do
			tab:Draw({ x = 312, y = 32, width = width, height = 465 }, { })
			local right = tab.controls.scrollBar:GetPos()
			local league = tab.controls.charSelectLeague
			assert.is_true(league:GetPos() + league.width < right)
			for _, name in ipairs({ "charImportItemsClearSkills", "charImportItemsClearItems", "charImportItemsIgnoreWeaponSwap" }) do
				local checkbox = tab.controls[name]
				assert.is_true(checkbox:GetPos() + checkbox.width + checkbox.labelWidth < right)
			end
		end
	end)

	it("persists preferences separately from builds and can load them before build controls exist", function()
		local preferences
		common.xml.SaveXMLFile = function(root)
			for _, node in ipairs(root) do
				if node.elem == "Misc" then preferences = node end
			end
			return true
		end
		common.xml.LoadXMLFile = function()
			return { { elem = "PathOfBuilding2", preferences } }
		end
		main:SetMenuLanguage("fr")
		main:SaveSettings()
		assert.are.equal("fr", preferences.attrib.menuLanguage)
		main:SetMenuLanguage("en")
		build.controls = nil
		main:LoadSettings(true)
		assert.are.equal("fr", main.menuLanguage)
		build.controls = controls
		newBuild()
		controls = build.controls
		assert.are.equal("Arbre", controls.modeTree.label)
		assert.are.equal("Suivi automatique", build.importTab.controls.charRefreshLabel.label:sub(#main.ui.accent + 1))
		preferences.attrib.menuLanguage = nil
		main:LoadSettings(true)
		assert.are.equal("en", main.menuLanguage)
		main:SetMenuLanguage("other")
		assert.are.equal("en", main.menuLanguage)
	end)
end)
