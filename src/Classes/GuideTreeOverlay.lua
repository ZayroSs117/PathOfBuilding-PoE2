-- Visual hints only. The guide owns the route, ranks and point budget.
local text = LoadModule("Modules/GuideText")
local ui = main.ui
local missing, matched, upcoming = "^xFF8176", ui.accent, "^xFFD36A"
local minPreviewZoom = 15
local overlay = { }

local function rank(guide, id)
	local index = guide.order[id]
	if index and index <= math.min(5, guide.previewCount or 5) then return index end
end

local function title(guide)
	return guide.label or (guide.suggested and "Trajet suggéré" or "Guide")
end

-- Fit nearby numbered points without zooming out so far that individual
-- nodes become hard to click if the route switches branches.
function overlay.focusZoom(guide, spec, target, viewport)
	local level = 18
	if not guide or not rank(guide, target.id) then return level end
	local scale = math.min(viewport.width, viewport.height) / spec.tree.size * 1.2 ^ level
	for id in pairs(guide.order) do
		local node = spec.nodes[id]
		if node and node.size and rank(guide, id) then
			local dx = math.abs(node.x - target.x) + node.size * 1.25
			local dy = math.abs(node.y - target.y) + node.size * 1.25
			local topMargin = node.y < target.y and 56 or 12
			while level > minPreviewZoom and (dx * scale > viewport.width / 2 - 12 or dy * scale > viewport.height / 2 - topMargin) do
				level, scale = level - 1, scale / 1.2
			end
		end
	end
	return level
end

function overlay.hint(guide, id)
	if not guide.matched[id] and not guide.missing[id] then return end
	local label = text.plain(title(guide)).."   /   "
	if guide.matched[id] then return matched..label.."Acquis" end
	local index = rank(guide, id)
	if index then return upcoming..label.."Point "..index end
	return missing..label..text.plain("À prendre")
end

local function drawRing(image, x, y, radius, colour)
	SetDrawColor(colour)
	DrawImage(image, x - radius, y - radius, radius * 2, radius * 2)
end

function overlay.drawNode(guide, id, image, x, y, size, hovered, zoomLevel)
	local index = rank(guide, id)
	local colour = index and upcoming or guide.matched[id] and matched or missing
	-- The inner edge of small_ring.png sits at 80% of its outer radius.
	local radius = math.max(3, size * 1.25) + (hovered and 2 or 0)
	SetDrawLayer(nil, 35)
	drawRing(image, x, y, radius + 1, ui.background)
	drawRing(image, x, y, radius, colour)
	-- Once zoomed out, avoid stacking labels on top of adjacent passives.
	if index and (index == 1 or zoomLevel >= minPreviewZoom or hovered) then
		SetDrawLayer(nil, 36)
		local half = size < 9 and 7 or 9
		local left, top = math.floor(x - radius * 0.72) - half, math.floor(y - radius * 0.72) - half
		SetDrawColor(ui.background)
		ui.fill(left - 1, top - 1, half * 2 + 2, half * 2 + 2)
		SetDrawColor(upcoming)
		ui.fill(left, top, half * 2, half * 2)
		SetDrawColor(ui.background)
		DrawString(left + half, top + 1, "CENTER_X", half * 2 - 2, "VAR BOLD", tostring(index))
	end
	SetDrawColor(1, 1, 1)
end

local entries = {
	{ label = "À prendre", colour = missing },
	{ label = "Acquis", colour = matched },
	{ label = "Prochains", colour = upcoming },
}

function overlay.layoutLegend(bar, maxWidth)
	bar.title = title(bar.overlay)
	bar.titleX = bar.width + 10
	local width = bar.titleX + DrawStringWidth(16, "VAR BOLD", text.plain(bar.title)) + 12
	bar.showTitle = width <= maxWidth
	if bar.showTitle then bar.width = width end
	bar.legendX = bar.width
	bar.entryCount = 0
	for index, entry in ipairs(entries) do
		entry.width = entry.width or 34 + DrawStringWidth(16, "VAR", text.plain(entry.label))
		if bar.width + entry.width > maxWidth or index == 3 and not rank(bar.overlay, bar.overlay.nextId) then break end
		bar.width = bar.width + entry.width
		bar.entryCount = index
	end
end

function overlay.drawLegend(bar, image)
	local x, y = bar.x, bar.y
	SetDrawColor(ui.border)
	ui.fill(x, y, bar.width, bar.height)
	SetDrawColor(ui.panel)
	ui.fill(x + 1, y + 1, bar.width - 2, bar.height - 2)
	if bar.showTitle then
		SetDrawColor(ui.text)
		text.draw(x + bar.titleX, y + 10, "LEFT", 16, "VAR BOLD", bar.title)
	end
	x = x + bar.legendX
	for index = 1, bar.entryCount do
		local entry = entries[index]
		drawRing(image, x + 10, y + 18, 7, entry.colour)
		text.draw(x + 22, y + 10, "LEFT", 16, "VAR", entry.label)
		x = x + entry.width
	end
end

return overlay
