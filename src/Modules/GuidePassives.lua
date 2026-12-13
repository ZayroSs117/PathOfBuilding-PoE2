local budget = LoadModule("Modules/PassiveBudget")
local route = LoadModule("Modules/PassiveRoute")
local guideText = LoadModule("Modules/GuideText")
local panel = { }
local ui = main.ui
local gold = "^xFFCC78"
local coral = "^xFF8984"

local function numberLabel(n)
	return n == 1 and "1 point libre" or n.." points libres"
end

-- Travel nodes in a .build export don't specify the chosen attribute. Only
-- report requirements calculated by this build, not a purported author choice.
local function attributeHint(build, plan)
	local first = build.spec.nodes[plan.nextId]
	if not first or not first.isAttribute and first.name ~= "Attribute" then return end
	local output = build.calcsTab and build.calcsTab.mainOutput or { }
	local gaps = { }
	for _, stat in ipairs({ { "Str", "Strength" }, { "Dex", "Dexterity" }, { "Int", "Intelligence" } }) do
		local current, required = output[stat[1]], output["Req"..stat[1]]
		if type(current) == "number" and type(required) == "number" and required > current then
			table.insert(gaps, (required - current).." "..stat[2])
		end
	end
	if #gaps > 0 then return "Prérequis manquants dans PoB · "..table.concat(gaps, ", ").."." end
	return "Choisis l’attribut selon les prérequis de tes gemmes et de ton équipement."
end

local function updateBalance(tab)
	local info = tab.points
	local value = tab.confirmedPoints and tab.confirmedPoints.value
	info.declared = value
	local spent = info.standardSpent and (info.standardSpent.." investi"..(info.standardSpent == 1 and "" or "s")) or "Import partiel"
	info.display = value and (spent.." · "..numberLabel(value).." en jeu") or info.short
	local available = value or info.minAvailable
	tab.route.previewCount = value == 0 and 0 or math.min(5, available and available > 0 and available or 5)
	tab.route.balance = value
	tab.route.minimum = info.minAvailable
	local balance = value and numberLabel(value) or info.minAvailable and info.minAvailable > 0 and (info.minAvailable.."+ libres")
	tab.route.label = "Trajet suggéré"..(balance and (" · "..balance) or "")
	tab.controls.balance.label = balance or "Mes points"
	tab.controls.balance.tooltipText = guideText.plain(info.explanation.." Clique pour indiquer le solde affiché en jeu.")
	tab.controls.pathScroll:SetOffset(0)
	tab.report.passives = panel.answer(tab)
end

function panel.refresh(tab, refresh)
	local spec = tab.build.spec
	local info = budget.calculate(tab.build, tab.snapshot)
	tab.points = info
	local identity = refresh and refresh.id or spec
	local declared = tab.confirmedPoints
	if declared and (identity ~= declared.identity or info.signature ~= declared.signature) then
		tab.confirmedPoints = nil
	end
	tab.pointIdentity = identity
	tab.route = route.calculate(tab.build, tab.guide, tab.variant, tab.snapshot, tab.notesFirst)
	tab.route.attributeHint = attributeHint(tab.build, tab.route)
	if tab.route.attributeHint then tab.route.nextStep = tab.route.nextStep.." "..tab.route.attributeHint end
	updateBalance(tab)
end

function panel.setBalance(tab, count)
	local info = tab.points
	if count ~= nil then
		if not info or not info.signature then return false, "Vérifie le niveau et importe l'arbre du personnage." end
		if type(count) ~= "number" or count < 0 or count > 999 or count % 1 ~= 0 then return false, "Entre un nombre entier positif ou nul." end
		if info.minAvailable and count < info.minAvailable then
			return false, "Le minimum calculé est de "..info.minAvailable..". Vérifie le personnage et son arbre."
		end
		tab.confirmedPoints = { identity = tab.pointIdentity, signature = info.signature, value = count }
	else
		tab.confirmedPoints = nil
	end
	updateBalance(tab)
	return true
end

function panel.openBalance(tab)
	local info = tab.points
	if not info or not info.signature then
		main:OpenMessagePopup("Points passifs", guideText.plain(info and info.explanation or "Importe ton personnage."))
		return
	end
	local identity = tab.pointIdentity
	local controls = { }
	local label = function(y, value, x)
		return new("LabelControl"):LabelControl(nil, { x or 0, y, 0, 16 }, guideText.plain(value))
	end
	controls.description = label(26, "Combien de points passifs libres vois-tu dans le jeu ?")
	controls.value = new("EditControl"):EditControl(nil, { 0, 52, 104, 28 }, info.declared and tostring(info.declared) or "", nil, "%D", 3)
	controls.details = label(96, "Le jeu seul indique le solde exact. La saisie vaut pour ce niveau et cet arbre.")
	local extra = 0
	if info.rewards then
		local n = #info.rewards
		local heading = info.rewardLabel
		local spent = info.standardSpent
		if spent then
			heading = (spent == 1 and "1 point investi" or spent.." points investis").."    ·    "..heading
		end
		controls.rewards = label(128, gold..heading)
		for i, name in ipairs(info.rewards) do
			local x = i == n and n % 2 == 1 and 0 or i % 2 == 1 and -130 or 130
			controls["reward"..i] = label(154 + math.floor((i - 1) / 2) * 22, ui.accent..name, x)
		end
		extra = 36 + math.ceil(n / 2) * 22
	end
	controls.error = label(123 + extra, "")
	controls.confirm = new("ButtonControl"):ButtonControl(nil, { -149, 157 + extra, 132, 27 }, "Confirmer", function()
		if not tab.report or tab.pointIdentity ~= identity or info.signature ~= tab.points.signature then
			controls.error.label = coral.."Le personnage a change. Rouvre Mes points."
			return
		end
		local ok, err = panel.setBalance(tab, tonumber(controls.value.buf))
		if ok then main:ClosePopup() else controls.error.label = coral..guideText.plain(err) end
	end)
	controls.confirm.enabled = function() return controls.value.buf:match("^%d+$") ~= nil end
	controls.reset = new("ButtonControl"):ButtonControl(nil, { 0, 157 + extra, 140, 27 }, "Recalculer", function()
		if tab.report then panel.setBalance(tab, nil) end
		main:ClosePopup()
	end)
	controls.cancel = new("ButtonControl"):ButtonControl(nil, { 149, 157 + extra, 132, 27 }, "Annuler", function() main:ClosePopup() end)
	main:OpenPopup(560, 204 + extra, "Points passifs disponibles", controls, "confirm", "value", "cancel")
end

function panel.answer(tab, question)
	local info, plan = tab.points, tab.route
	local lines = { info.display.."." }
	if question and (question:find("combien") or question:find("libre") or question:find("dépens") or question:find("depens")) then
		table.insert(lines, info.explanation)
	end
	if not plan.nextId then
		table.insert(lines, plan.reason or plan.nextStep)
		return table.concat(lines, " ")
	end
	if info.declared == 0 then table.insert(lines, "À ton prochain point, voici le trajet conseillé.") end
	local count = math.min(#plan.ids, math.max(1, plan.previewCount))
	if question then
		local requested = tonumber(question:match("(%d+)%s*point"))
		if requested then count = math.min(count, math.max(1, requested)) end
	end
	table.insert(lines, "Trajet proposé")
	local section = 1
	for i = 1, count do
		local node = tab.build.spec.nodes[plan.ids[i]]
		if i > plan.sections[section].last then section = section + 1 end
		local destination = plan.sections[section].target
		table.insert(lines, i..". "..node.name..(destination ~= node.name and (" → "..destination) or ""))
	end
	if plan.attributeHint then table.insert(lines, plan.attributeHint) end
	if info.declared == nil then table.insert(lines, "Confirme le solde en jeu avant de dépenser tes points.") end
	return table.concat(lines, "\n")
end

function panel.matches(question)
	local q = question:lower()
	return q:find("passif") or q:find("arbre") or q:find("point") or q:find("branche")
		or q:find("noeud") or q:find("nœud") or q:find("passive") or q:find("tree")
end

local function description(node)
	local stats = node.sd or node.stats
	if not stats or not stats[1] then return node.type == "Socket" and "Jewel Socket" or "Voir sur l'arbre" end
	return escapeGGGString(stats[1]):gsub("%^%d", ""):gsub("%^x%x%x%x%x%x%x", "")
end

-- Draw only the visible rows. Icons are the same textures as in the actual tree.
function panel.draw(tab, fill, text)
	local pane = tab.gemPane
	local x, y = tab.x + pane.x, tab.y + pane.y
	local width = pane.w
	local plan, info = tab.route, tab.points
	fill(ui.panel, x, y, width, pane.h)
	if not plan or not tab.report then
		text(x + 15, y + 51, 16, ui.muted, tab.guide and "Lecture du personnage en cours…" or "Guide indisponible.", width - 32)
		return
	end
	local summary = plan.count.." / "..plan.total.." pris   ·   "..info.display
	text(x + 16, y + 47, 16, ui.text, summary, width - 30)
	fill(ui.divider, x + 16, y + 73, width - 32, 4)
	if plan.total > 0 and plan.count > 0 then
		fill(ui.accent, x + 16, y + 73, math.floor((width - 32) * plan.count / plan.total), 4)
	end
	local scroll = tab.controls.pathScroll
	local height, contentW = pane.h - 94, width - 20
	local remaining = (plan.unreachable or 0) + plan.skipped
	local intro = plan.priorityCount > 0 and "Priorités du guide · trajet suggéré, hors ascendance" or "Trajet suggéré · hors ascendance"
	if plan.notesFirst then intro = "Note de Ronarray · trajet suggéré, hors ascendance" end
	if remaining > 0 then intro = "Ordre suggéré · "..remaining.." à vérifier sur l'arbre" end
	if info.declared == 0 then intro = "Trajet suggéré pour tes prochains points" end
	local listHeight = 38 + #plan.sections * 34 + #plan.ids * 57
	scroll:SetContentDimension(listHeight, height)
	scroll.shown = scroll.enabled
	local cursorX, cursorY = GetCursorPos()
	local inPanel = cursorX >= x and cursorX < x + contentW and cursorY >= y + 88 and cursorY < y + 88 + height
		and not tab.controls.stage.dropped and not tab.controls.frequency.dropped
	SetViewport(x, y + 88, contentW, height)
	local top = -scroll.offset
	if not plan.nextId then
		text(16, 5, 16, ui.muted, plan.reason or plan.nextStep, contentW - 25)
		if plan.skipped > 0 then text(16, 31, 16, coral, plan.skipped.." nœuds inconnus à vérifier.", contentW - 25) end
	else
		text(16, top + 5, 15, ui.muted, intro, contentW - 25)
	end
	top = top + 35
	for _, section in ipairs(plan.sections) do
		if top > height then break end
		if top > -33 then
			fill(ui.button, 7, top, contentW - 7, 31)
			local range = section.first == section.last and "Point "..section.first or "Points "..section.first.." à "..section.last
			text(17, top + 6, 16, ui.text, range.."    ·    "..section.target, contentW - 29, true)
		end
		top = top + 34
		for i = section.first, section.last do
			if top > height then break end
			if top > -56 then
				local node = tab.build.spec.nodes[plan.ids[i]]
				local over = inPanel and cursorY >= y + 88 + top and cursorY < y + 88 + top + 56
				if over then
					tab.hoveredPassive = node.id
					fill(ui.hover, 7, top, contentW - 7, 55)
				end
				local colour = i <= plan.previewCount and gold or coral
				fill(colour, 8, top + 5, 3, 44)
				text(31, top + 17, 18, colour, tostring(i), nil, true, "CENTER_X")
				local asset = node.icon and tab.build.spec.tree:GetAssetByName(node.icon)
				if asset and asset.found then
					SetDrawColor(1, 1, 1)
					DrawImage(asset.handle, 52, top + 7, 40, 40, unpack(asset))
				end
				text(101, top + 6, 17, ui.text, node.name, contentW - 125, true)
				text(101, top + 30, 15, ui.muted, description(node), contentW - 125)
				text(contentW - 8, top + 15, 19, over and ui.accent or ui.muted, ">", nil, true, "RIGHT_X")
			end
			top = top + 57
		end
	end
	SetViewport()
end

return panel
