-- A read-only comparison. Never switch class, weapon set or tree variant to
-- preview a guide, including when the player has not yet ascended.
local asc = { }

local function paid(node)
	return node.type ~= "AscendClassStart" and not node.isFreeAllocate and not node.isMultipleChoiceOption
end

local function allocations(spec, snapshot)
	local taken, sets = { }, { }
	if not snapshot then
		for id, node in pairs(spec.allocNodes) do
			taken[id] = true
			if (node.allocMode or 0) > 0 then sets[id] = { [node.allocMode] = true } end
		end
		return taken, sets, spec.hashOverrides or { }
	end
	local p = snapshot.passives
	if type(p) ~= "table" or type(p.hashes) ~= "table" then return end
	for _, id in pairs(p.hashes) do taken[id] = true end
	for i = 1, 3 do
		for _, id in pairs((p.specialisations or { })["set"..i] or { }) do
			taken[id] = true
			sets[id] = sets[id] or { }
			sets[id][i] = true
		end
	end
	return taken, sets, p.skill_overrides or { }
end

-- Priorities refer to objectives, sometimes even to a free mastery before
-- its parent. Walk the selected graph from the correct ascendancy start.
local function path(spec, selected, start, goals, ids)
	local parent, queue = { [start] = start }, { start }
	for _, id in ipairs(queue) do
		for _, linked in ipairs(spec.nodes[id].linked) do
			if selected[linked.id] and not parent[linked.id] then
				parent[linked.id] = id
				table.insert(queue, linked.id)
			end
		end
	end
	local order, seen = { }, { [start] = true }
	local function visit(id)
		if seen[id] or not parent[id] then return end
		visit(parent[id])
		seen[id] = true
		table.insert(order, id)
	end
	for _, id in ipairs(goals or { }) do visit(id) end
	for _, id in ipairs(ids) do visit(id) end
	if #order == #ids then return order, parent end
end

-- The campaign note describes the order across trials. The numbered
-- endgame panel describes a completed build and can contradict that order.
local function hasCampaignNote(guide, name)
	if not guide.duelistOnly or name ~= "Master at Arms" then return false end
	for _, stage in ipairs(guide.variants) do
		if stage.manifoldFirst == true then return true end
	end
	return false
end

local function choiceName(node, override)
	if type(override) ~= "table" then return end
	for _, option in ipairs(node.options or { }) do
		if option.effectId and option.effectId == (override.variantEffectId or override.skill) or option.name == override.name then
			return option.name
		end
	end
end

function asc.calculate(build, guide, stage, snapshot)
	local spec, ids = build.spec, stage and stage.ascendancies
	if not spec or not guide or not ids or #ids == 0 or #ids > 64 or spec.treeVersion ~= latestTreeVersion then return end
	if (stage.treeVersion or guide.treeVersion or latestTreeVersion) ~= spec.treeVersion then return end
	local tree = spec.tree
	local name = tree.nodes[ids[1]] and tree.nodes[ids[1]].ascendancyName
	local target = tree.ascendNameMap[name]
	if not target or target.classId ~= spec.curClassId then return end
	local start = target.ascendClass.startNodeId
	if not spec.nodes[start] then return end
	local selected = { }
	for _, id in ipairs(ids) do
		local node = spec.nodes[id]
		if not node or node.ascendancyName ~= name or id == start or selected[id] then return end
		selected[id] = true
	end
	local taken, sets, overrides = allocations(spec, snapshot)
	if not taken then return end
	local current = spec.curAscendClassId ~= 0 and spec.curAscendClassBaseName or nil
	if snapshot and snapshot.class then
		local class = tree.ascendNameMap[snapshot.class] or tree.internalAscendNameMap[snapshot.class]
		if (class and class.classId or tree.classNameMap[snapshot.class]) ~= target.classId then return end
		current = class and class.ascendClass.id
	end
	local note = hasCampaignNote(guide, name)
	local goals = note and { 50042, 30726, 34566, 57008 } or stage.ascendancySteps
	local order, parent = path(spec, selected, start, goals, ids)
	if not order then return end
	local plan = {
		ascendancy = name, startId = start, current = current, label = name,
		matched = { }, missing = { }, order = { }, ids = { }, rows = { },
		count = 0, total = 0, allocatedCount = 0, pendingChoices = 0,
		campaignNote = note, fallback = stage.ascendancyFallback,
	}
	local children = { }
	for _, id in ipairs(order) do
		if not paid(tree.nodes[id]) then
			local owner = parent[id]
			children[owner] = children[owner] or { }
			table.insert(children[owner], id)
		end
	end
	-- Karui is a separate, zero-cost option omitted by some planner exports.
	if note and selected[34566] and not children[34566] and spec.nodes[49874] then children[34566] = { 49874 } end
	for id in pairs(taken) do
		local node = tree.nodes[id]
		if node and node.ascendancyName and paid(node) then plan.allocatedCount = plan.allocatedCount + 1 end
	end
	local function add(id, free)
		local node = tree.nodes[id]
		local set = (stage.ascendancyWeaponSets or { })[tostring(id)]
		if note and id == 46444 and not set then set = 1 end
		local wrongSet = set and sets[id] and not sets[id][set]
		local owned = taken[id] and not wrongSet
		local row = { id = id, name = node.name, owned = owned, free = free }
		if owned then plan.matched[id] = true else plan.missing[id] = true end
		if not free then
			plan.total = plan.total + 1
			row.number = plan.total
			if owned then
				plan.count = plan.count + 1
			else
				table.insert(plan.ids, id)
				if #plan.ids <= 2 then plan.order[id] = plan.total end
			end
		end
		if free then
			row.detail = node.isFreeAllocate and "Maîtrise gratuite" or "Choix gratuit"
			if set then row.detail = row.detail.." · Jeu "..set end
			if wrongSet then row.detail = row.detail.." · autre jeu détecté" end
		elseif node.isMultipleChoiceVariant then
			local choice = choiceName(node, overrides[id] or overrides[tostring(id)])
			if note and id == 30726 then
				row.detail = "Pit Fighter · Blood of the Arena"
				if owned and choice ~= "Pit Fighter" then
					row.check = true
					row.detail = "Pit Fighter · "..(choice and "Actuel "..choice or "Choix à vérifier")
				end
			else
				row.detail = choice and "Ton choix · "..choice or "Option non précisée par le guide"
			end
		elseif id == 50042 then
			row.detail = "Une maîtrise gratuite par jeu d’armes"
		else
			row.detail = escapeGGGString((node.stats or { })[1] or ""):match("^[^\n]*")
		end
		if free and not owned or row.check then plan.pendingChoices = plan.pendingChoices + 1 end
		if not plan.nextId and (not owned or row.check) then
			plan.nextId = id
			plan.nextChoice = free or row.check
		end
		table.insert(plan.rows, row)
	end
	for _, id in ipairs(order) do
		if paid(tree.nodes[id]) then
			add(id, false)
			for _, child in ipairs(children[id] or { }) do add(child, true) end
		end
	end
	if plan.total == 0 then return end
	plan.nextStep = plan.nextId and ((plan.nextChoice and "Choix à vérifier · " or "À suivre · ")..tree.nodes[plan.nextId].name) or "Étape terminée."
	if current and current ~= name then
		plan.mismatch = true
		plan.nextStep = "Ton personnage est "..current..". Le guide vise "..name.."."
		plan.nextId, plan.nextChoice, plan.order = nil, nil, { }
	elseif not current then
		plan.nextStep = "Choisis "..name.." après ton épreuve d’ascendance."
	end
	return plan
end

function asc.answer(plan)
	if not plan then return "Le guide ne fournit pas d’ascendance exploitable pour cette étape et cette classe." end
	local lines = { plan.ascendancy.." · "..plan.count.." / "..plan.total.." points du guide.", plan.nextStep }
	for _, row in ipairs(plan.rows) do
		local label = row.free and "" or row.number..". "
		local extra = row.free or row.id == 30726 or row.id == 57008
		table.insert(lines, label..row.name..(extra and " · "..row.detail or "")..(row.owned and not row.check and " (acquis)" or ""))
	end
	table.insert(lines, "Vérifie tes points d’ascendance disponibles dans le jeu.")
	return table.concat(lines, "\n")
end

local ui = main.ui
local gold, coral = "^xFFD352", "^xFF8984"

-- Use the same scroll control and node hit targets as the main route. In
-- contrast to that route, also keep acquired rows and free choices visible.
function asc.draw(tab, fill, text)
	local pane, plan = tab.gemPane, tab.ascendancy
	local x, y = tab.x + pane.x, tab.y + pane.y
	local w, h = pane.w, pane.h
	fill(ui.panel, x, y, w, h)
	if not plan then return end
	local summary = plan.count.." / "..plan.total.." points"
	text(x + 14, y + 46, 19, ui.text, plan.ascendancy, w - 148, true)
	text(x + w - 16, y + 48, 16, ui.accent, summary, 126, true, "RIGHT_X")
	fill(ui.divider, x + 14, y + 74, w - 28, 4)
	if plan.count > 0 then fill(ui.accent, x + 14, y + 74, (w - 28) * plan.count / plan.total, 4) end
	local scroll = tab.controls.pathScroll
	local width, height = w - 18, h - 94
	local mx, my = GetCursorPos()
	local inPanel = mx >= x and mx < x + width and my >= y + 88 and my < y + 88 + height
		and not tab.controls.stage.dropped and not tab.controls.frequency.dropped
	local header = plan.mismatch and ("Ton ascendance · "..plan.current.."   /   Guide · "..plan.ascendancy)
		or plan.current and ("Ton ascendance · "..plan.current.."   /   "..plan.allocatedCount.." pts investis")
		or "À choisir après ton épreuve d’ascendance"
	local origin = plan.campaignNote and "Ordre de la note de campagne" or "Trajet suggéré selon le guide"
	if plan.fallback then origin = origin.." · "..plan.fallback end
	local foot = { "Vérifie tes points d’ascendance en jeu.", "Le signe + indique un choix gratuit." }
	if plan.nextChoice then foot[1] = "Vérifie ce choix dans le jeu." end
	local upcoming = plan.campaignNote and plan.total == 2
	local content = 62 + #plan.rows * 64 + 20 + #foot * 22 + (upcoming and 90 or 0)
	scroll:SetContentDimension(content, height)
	scroll.shown = scroll.enabled
	SetViewport(x, y + 88, width, height)
	local top = -scroll.offset
	text(14, top + 2, 16, plan.mismatch and coral or gold, header, width - 18, true)
	text(14, top + 26, 15, ui.muted, origin, width - 18)
	top = top + 56
	for _, row in ipairs(plan.rows) do
		if top > height then break end
		if top > -64 then
			local over = inPanel and my >= y + 88 + top and my < y + 88 + top + 60
			if over then tab.hoveredPassive = row.id end
			local nextRow = row.id == plan.nextId
			local tint = row.check and coral or row.owned and ui.accent or nextRow and gold or ui.muted
			local offset = row.free and 14 or 0
			fill(over and ui.hover or nextRow and ui.button or ui.field, 8 + offset, top, width - 10 - offset, 60)
			fill(tint, 8 + offset, top + 4, 3, 52)
			text(28 + offset, top + 19, 17, tint, row.free and "+" or tostring(row.number), nil, true, "CENTER_X")
			local node = tab.build.spec.tree.nodes[row.id]
			local art = node.icon and tab.build.spec.tree:GetAssetByName(node.icon)
			if art and art.found then
				SetDrawColor(1, 1, 1)
				DrawImage(art.handle, 44 + offset, top + 9, 42, 42, unpack(art))
			end
			local badge = (row.check or nextRow and row.free) and "Vérifier" or row.owned and "Acquis" or nextRow and "Suite" or ""
			local title = row.name:gsub("^Weapon Mastery: ", "")
			text(96 + offset, top + 7, 17, row.owned and ui.accent or ui.text, title, width - 114 - offset - (badge ~= "" and 58 or 0), true)
			text(width - 10, top + 9, 14, tint, badge, 58, true, "RIGHT_X")
			text(96 + offset, top + 33, 15, row.free and gold or ui.muted, row.detail, width - 110 - offset)
		end
		top = top + 64
	end
	for _, line in ipairs(foot) do
		top = top + 22
		text(14, top - 12, 15, ui.muted, line, width - 18)
	end
	if upcoming then
		fill(ui.divider, 14, top + 23, width - 22, 1)
		text(14, top + 39, 15, gold, "Prochaine épreuve   ·   Points 3 et 4", width - 18, true)
		text(14, top + 62, 16, ui.text, "Armour and Evasion → Formative Years", width - 18)
		text(14, top + 84, 15, ui.muted, "Choisis Pit Fighter pour Blood of the Arena.", width - 18)
	end
	SetViewport()
end

return asc
