describe("Native interface", function()
	local main = __mainObject__.main
	local getSize, getScale, setScale, getCursor, previousScale

	before_each(function()
		getSize, getScale = _G.GetScreenSize, _G.GetScreenScale
		setScale, getCursor = _G.SetDPIScaleOverridePercent, _G.GetCursorPos
		previousScale = main.dpiScaleOverridePercent
	end)

	after_each(function()
		_G.GetScreenSize, _G.GetScreenScale = getSize, getScale
		_G.SetDPIScaleOverridePercent, _G.GetCursorPos = setScale, getCursor
		main:SetInterfaceScale(previousScale)
	end)

	it("resizes automatically and allows manual adjustments without overriding a larger Windows scale", function()
		local width, height, system = 1920, 1009, 1
		local scale = system
		_G.GetScreenSize = function() return width, height end
		_G.GetScreenScale = function() return scale end
		_G.SetDPIScaleOverridePercent = function(percent)
			scale = percent == 0 and system or percent / 100
		end
		main.controls.zoomReset:Click()
		assert.are.equal(1.25, scale)
		assert.are.equal(1536, main.screenW)
		main.controls.zoomIn:Click()
		assert.are.equal(1.5, scale)
		main.controls.zoomOut:Click()
		assert.are.equal(1.25, scale)
		width, height = 2560, 1369
		main.controls.zoomReset:Click()
		assert.are.equal(1.5, scale)
		system = 1.75
		main.controls.zoomReset:Click()
		assert.are.equal(1.75, scale)
	end)

	it("keeps clicks aligned with padded drop-down rows", function()
		local drop = new("DropDownControl"):DropDownControl(nil, { 10, 10, 180, 22 }, { "A", "B", "C", "D" })
		local viewport = { x = 0, y = 0, width = 300, height = 200 }
		drop.dropped = true
		_G.GetCursorPos = function() return 30, 79 end
		drop:Draw(viewport)
		assert.are.equal(2, drop.hoverSel)
		drop:OnKeyUp("LEFTBUTTON")
		assert.are.equal("B", drop:GetSelValue())
	end)

	it("lets the player scroll to export controls on shorter displays", function()
		newBuild()
		local tab = build.importTab
		tab.charImportMode = "SELECTCHAR"
		local viewport = { x = 312, y = 32, width = 900, height = 600 }
		_G.GetCursorPos = function() return 500, 324 end
		tab:Draw(viewport, { { type = "KeyUp", key = "WHEELDOWN" } })
		local bar = tab.controls.scrollBar
		assert.is_true(bar.enabled)
		assert.is_true(bar.offset > 0)
		bar:SetOffset(bar.offsetMax)
		tab:Draw(viewport, { })
		local _, y = tab.controls.poe2ExportSave:GetPos()
		assert.is_true(y + tab.controls.poe2ExportSave.height <= viewport.y + viewport.height)
		viewport.height = 1200
		tab:Draw(viewport, { })
		assert.is_false(bar.enabled)
		assert.are.equal(0, bar.offset)
	end)
end)
