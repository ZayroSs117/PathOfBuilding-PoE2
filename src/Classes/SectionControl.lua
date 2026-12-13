-- Path of Building
--
-- Class: Section Control
-- Section box with label
--

---@class SectionControl: Control
local SectionClass = newClass("SectionControl", "Control")

function SectionClass:SectionControl(anchor, rect, label)
	self:Control(anchor, rect)
	self.label = label
	return self
end

function SectionClass:Draw()
	local x, y = self:GetPos()
	local width, height = self:GetSize()
	SetDrawLayer(nil, -10)
	local ui = main.ui
	SetDrawColor(ui.divider)
	ui.fill(x, y, width, height)
	SetDrawColor(ui.panel)
	ui.fill(x + 1, y + 1, width - 2, height - 2)
	SetDrawLayer(nil, 0)
	local label = self:GetProperty("label")
	local labelWidth = DrawStringWidth(16, "VAR BOLD", label)
	SetDrawColor(ui.panel)
	ui.fill(x + 8, y - 9, labelWidth + 18, 20)
	SetDrawColor(ui.accent)
	DrawImage(nil, x + 8, y - 7, 3, 16)
	DrawString(x + 17, y - 7, "LEFT", 16, "VAR BOLD", label)
	SetDrawColor(1, 1, 1)
end
