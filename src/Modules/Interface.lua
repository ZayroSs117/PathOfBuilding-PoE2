-- Shared visual styles for the native SimpleGraphic controls.
local ui = {
	background = "^x0B111B",
	panel = "^x141E2E",
	field = "^x0D1624",
	button = "^x243348",
	border = "^x384D65",
	divider = "^x29394E",
	hover = "^x304961",
	selected = "^x174641",
	accent = "^x5BDAC8",
	text = "^xEDF3FB",
	muted = "^xAEBDD1",
	disabled = "^x8190A6",
}

-- Leave a small corner inset without introducing texture assets.
function ui.fill(x, y, width, height)
	if width < 8 or height < 8 then
		DrawImage(nil, x, y, width, height)
		return
	end
	DrawImage(nil, x + 2, y, width - 4, height)
	DrawImage(nil, x, y + 2, 2, height - 4)
	DrawImage(nil, x + width - 2, y + 2, 2, height - 4)
end

function ui.control(x, y, width, height, enabled, hover, selected, borderFunc, surface)
	if not enabled then
		SetDrawColor(ui.divider)
	elseif hover or selected then
		SetDrawColor(ui.accent)
	elseif borderFunc then
		SetDrawColor(borderFunc())
	else
		SetDrawColor(ui.border)
	end
	ui.fill(x, y, width, height)
	if not enabled then
		SetDrawColor(ui.panel)
	elseif selected then
		SetDrawColor(ui.selected)
	elseif hover then
		SetDrawColor(ui.hover)
	else
		SetDrawColor(surface or ui.field)
	end
	ui.fill(x + 1, y + 1, width - 2, height - 2)
	SetDrawColor(enabled and ui.text or ui.disabled)
end

return ui
