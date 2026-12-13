-- Visual hints only. The guide owns the route, ranks and point budget.
local text = LoadModule("Modules/GuideText")
local ui = main.ui
local missing, matched, upcoming = "^xFF3038", "^x36F4D6", "^xFFD352"
local minPreviewZoom = 15
local overlay = { }

function overlay.help(guide)
	if guide.ascendancy then
		main:OpenMessagePopup("Ascendance", text.plain(table.concat({
			upcoming..guide.ascendancy.."   ·   "..guide.count.." / "..guide.total.." points du guide",
			"^7Les points d’ascendance et les passifs ordinaires sont séparés.",
			"Les maîtrises et les choix gratuits ne dépensent aucun point.",
			"Les chiffres dorés indiquent les prochains points conseillés.",
			matched.."Turquoise   /   Déjà pris     ^xFF8984Rouge   /   Reste à prendre",
			"^7Vérifie tes points disponibles en jeu après chaque épreuve.",
			"L’aperçu ne modifie ni ton personnage ni ton arbre PoB.",
		}, "\n")))
		return
	end
	local lines = {
		"Choisis Auto pour suivre ton niveau ou une tranche pour voir son arbre.",
		"Clique sur Voir le trajet si la barre est réduite.",
		"",
		upcoming.."Guide seul  /  Le chemin complet du guide apparaît en or.",
		"^7Avec mon perso  /  Compare ton arbre avec cette étape.",
		matched.."Turquoise  /  Passifs déjà pris sur ce trajet.",
		"^xFF8984Rouge  /  Passifs et chemins qui restent pour terminer l'étape.",
		upcoming.."Numéros en or  /  Ordre conseillé des prochains points.",
		"",
		"^7Prochain point rapproche la vue. Vue globale montre toute l'étape.",
		"Ctrl + 8 puis Passifs affiche la liste. Clique sur une ligne pour la situer.",
		"Dans Mes points, saisis le nombre de points libres indiqué en jeu.",
		"",
	}
	local remaining = guide.total - (guide.count or 0)
	table.insert(lines, "Sur cette étape, "..(guide.count or 0).." / "..guide.total.." acquis et "..remaining.." à prendre au total.")
	table.insert(lines, "Ce compteur ne donne pas ton solde. PoB ne dépense rien en jeu.")
	if (guide.unknownImported or 0) > 0 then
		table.insert(lines, "Import partiel. PoB ignore les identifiants absents de son arbre.")
	end
	main:OpenMessagePopup("Lire le trajet du guide", text.plain(table.concat(lines, "\n")))
end

local function rank(guide, id)
	if guide.guideOnly then return end
	local index = guide.order[id]
	if guide.ascendancy then return index end
	if index and index <= math.min(5, guide.previewCount or 5) then return index end
end

-- Centre the whole stage in the space below the toolbar. Only run this on
-- request or when the stage changes, never on a routine character refresh.
function overlay.fit(viewer, bar, viewport, build)
	local guide, spec = bar.overlay, build.spec
	local x1, y1, x2, y2
	local function include(id)
		local node = spec.nodes[id]
		if not node or not node.x or not node.y or not node.size then return end
		local r = node.size * 1.5
		x1, y1 = math.min(x1 or math.huge, node.x - r), math.min(y1 or math.huge, node.y - r)
		x2, y2 = math.max(x2 or -math.huge, node.x + r), math.max(y2 or -math.huge, node.y + r)
	end
	include(guide.startId or spec.curClass.startNodeId)
	for id in pairs(guide.matched) do include(id) end
	for id in pairs(guide.missing) do include(id) end
	if not x1 then return end
	local margin = bar.height + 8
	local base = math.min(viewport.width, viewport.height) / spec.tree.size
	local zoom = guide.ascendancy and 18 or 20
	while zoom > 0 do
		local scale = base * 1.2 ^ zoom
		if (x2 - x1) * scale <= viewport.width - 54 and (y2 - y1) * scale <= viewport.height - margin - 54 then break end
		zoom = zoom - 1
	end
	viewer:Focus((x1 + x2) / 2, (y1 + y2) / 2, viewport, build, zoom)
	viewer.zoomY = viewer.zoomY + margin / 2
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
			local topMargin = node.y < target.y and 85 or 12
			while level > minPreviewZoom and (dx * scale > viewport.width / 2 - 12 or dy * scale > viewport.height / 2 - topMargin) do
				level, scale = level - 1, scale / 1.2
			end
		end
	end
	return level
end

function overlay.hint(guide, id)
	if not guide.matched[id] and not guide.missing[id] then return end
	if guide.guideOnly then return upcoming.."Passif du guide" end
	local label = text.plain(title(guide)).."   /   "
	if guide.ascendancy then
		for _, row in ipairs(guide.rows) do
			if row.id == id and (row.free or row.check or id == 30726 or id == 57008) then
				return (row.owned and not row.check and matched or upcoming)..label..text.plain(row.detail)
			end
		end
	end
	if guide.weaponSets and guide.weaponSets[id] then
		return matched..label.."Acquis / Ensemble "..table.concat(guide.weaponSets[id], ", ")
	end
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
	local colour = (guide.guideOnly or index) and upcoming or guide.matched[id] and matched or missing
	-- The inner edge of small_ring.png sits at 80% of its outer radius.
	local radius = math.max(5, size * (guide.ascendancy and 1.02 or 1.35)) + (hovered and 2 or 0)
	SetDrawLayer(nil, 35)
	drawRing(image, x, y, radius + 1, ui.background)
	drawRing(image, x, y, radius, colour)
	if radius < 10 then drawRing(image, x, y, radius - 0.8, colour) end
	-- Once zoomed out, avoid stacking labels on top of adjacent passives.
	if index and (index == 1 or zoomLevel >= minPreviewZoom or hovered) then
		SetDrawLayer(nil, 36)
		local half = index == 1 and 10 or 9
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

function overlay.layoutLegend(bar, maxWidth)
	local guide = bar.overlay
	local count = guide.count or 0
	local special = guide.specialised or 0
	local caption = title(guide)
	if guide.ascendancy then
		caption = guide.mismatch and "Ton choix · "..guide.current or guide.ascendancy
	elseif guide.guideOnly then
		caption = guide.allocatedCount == 0 and "Aucun passif importé" or "Aperçu de l’étape"
	elseif guide.count == 0 then
		caption = guide.allocatedCount == 0 and "Aucun passif importé" or "Aucun point commun, vérifie l’import"
	elseif (guide.unknownImported or 0) > 0 then
		caption = guide.unknownImported == 1 and "1 identifiant non reconnu" or guide.unknownImported.." identifiants non reconnus"
	elseif special > 0 then
		caption = "Dont "..special.." sur ensemble d’armes"
	end
	local x = 8
	bar.entries = bar.entries or { }
	bar.entryCount = 0
	local function add(label, colour)
		local entry = bar.entries[bar.entryCount + 1] or { }
		if entry.label ~= label then
			entry.label = label
			entry.width = (colour and 36 or 12) + DrawStringWidth(16, "VAR", text.plain(label))
		end
		if x + entry.width > maxWidth then return end
		entry.x, entry.colour = x, colour
		bar.entryCount = bar.entryCount + 1
		bar.entries[bar.entryCount] = entry
		x = x + entry.width
	end
	if guide.ascendancy then
		if guide.guideOnly then
			add(guide.total.." points d’ascendance", upcoming)
		else
			add(count.." / "..guide.total.." points d’ascendance", matched)
			if count < guide.total then add((guide.total - count).." à prendre", missing) end
			if guide.pendingChoices > 0 then add(guide.pendingChoices..(guide.pendingChoices == 1 and " choix gratuit" or " choix gratuits"), missing) end
		end
	elseif guide.guideOnly then
		add(guide.total.." passifs du guide", upcoming)
	else
		add(count.." / "..guide.total.." acquis", matched)
		add((guide.total - count).." à prendre sur l’étape", missing)
		if rank(guide, guide.nextId) then add("Prochains", upcoming) end
	end
	bar.caption = x + DrawStringWidth(16, "VAR", text.plain(caption)) + 12 <= maxWidth and caption or nil
	bar.captionX = x
	if bar.caption then x = x + DrawStringWidth(16, "VAR", text.plain(caption)) + 12 end
	bar.width = math.max(bar.width, x)
	bar.height = bar.height + 25
end

function overlay.drawLegend(bar, image)
	local x, y = bar.x, bar.y
	SetDrawColor(ui.border)
	ui.fill(x, y, bar.width, bar.height)
	SetDrawColor(ui.panel)
	ui.fill(x + 1, y + 1, bar.width - 2, bar.height - 2)
	if bar.author then
		SetDrawColor(upcoming)
		text.draw(x + 10, y + 10, "LEFT", 16, "VAR BOLD", bar.author)
	end
	if not bar.overlay then return end
	y = y + bar.height - 22
	for index = 1, bar.entryCount do
		local entry = bar.entries[index]
		drawRing(image, x + entry.x + 8, y + 8, 8, entry.colour)
		SetDrawColor(ui.text)
		text.draw(x + entry.x + 22, y, "LEFT", 16, "VAR", entry.label)
	end
	if bar.caption then
		SetDrawColor(ui.muted)
		text.draw(x + bar.captionX, y, "LEFT", 16, "VAR", bar.caption)
	end
end

return overlay
