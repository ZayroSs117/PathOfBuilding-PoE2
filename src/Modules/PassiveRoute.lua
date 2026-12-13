-- Build a read-only route through the guide's regular passive tree. Never ask
-- PassiveSpec to allocate a node, even temporarily: the open build is live.
local route = { }

local function regular(node)
	return node and not node.ascendancyName and node.type ~= "ClassStart"
		and node.type ~= "AscendClassStart" and node.type ~= "OnlyImage"
		and node.type ~= "Mastery" and not node.isFreeAllocate and not node.isProxy
end

local function allowed(spec, node, taken, blocked)
	if not regular(node) or taken[node.id] or blocked[node.id] then return false end
	if node.variantRequirement and (not node.variantRequirement.effectId or not spec:IsNodeVariantVisible(node)) then return false end
	if node.unlockConstraint then
		for _, id in ipairs(node.unlockConstraint.nodes or { }) do
			if not taken[id] then return false end
		end
	end
	return true
end

local function allocations(spec, snapshot)
	local taken, blocked = { }, { }
	local start = spec.curClass and spec.curClass.startNodeId
	if start then taken[start] = true end
	local passives = snapshot and snapshot.passives
	if passives and passives.hashes then
		for _, value in ipairs(passives.hashes) do
			local id = tonumber(value)
			if regular(spec.nodes[id]) then taken[id] = true end
		end
		for _, ids in pairs(passives.specialisations or { }) do
			for _, value in ipairs(ids) do
				local id = tonumber(value)
				if id then taken[id], blocked[id] = nil, true end
			end
		end
	else
		for id, node in pairs(spec.allocNodes) do
			if regular(node) then
				if (node.allocMode or 0) > 0 then blocked[id] = true else taken[id] = true end
			end
		end
	end
	return taken, blocked
end

-- A multi-source breadth-first search finds connected branches, regardless
-- of the order in which the guide exported its set of node IDs.
local function search(spec, taken, blocked, targets)
	local queue, distance, parent = { }, { }, { }
	for id in pairs(taken) do
		if spec.nodes[id] then
			queue[#queue + 1] = id
			distance[id] = 0
		end
	end
	table.sort(queue)
	local index = 1
	while queue[index] do
		local id = queue[index]
		index = index + 1
		for _, node in ipairs(spec.nodes[id].linked) do
			local to = node.id
			if not distance[to] and (not targets or targets[to]) and allowed(spec, node, taken, blocked) then
				parent[to] = id
				distance[to] = distance[id] + 1
				queue[#queue + 1] = to
			end
		end
	end
	return distance, parent
end

local function priorityMap(guide, variant)
	local priority = { }
	-- Earlier snapshots take precedence only for nodes still present in the
	-- selected stage. A retired branch must not be suggested after a respec.
	for _, earlier in ipairs(guide.variants or { }) do
		if earlier.minLevel and variant.minLevel and earlier.minLevel < variant.minLevel then
			for _, id in ipairs(earlier.passives or { }) do
				priority[id] = math.min(priority[id] or math.huge, earlier.minLevel)
			end
		end
	end
	return priority
end

local function better(a, b)
	if not b then return true end
	for i, value in ipairs(a) do
		if value ~= b[i] then return value < b[i] end
	end
	return false
end

local function choose(spec, missing, taken, distance, priority, steps)
	local best, goal
	for id in pairs(missing) do
		if not taken[id] and distance[id] then
			local node = spec.nodes[id]
			local important = node.type == "Notable" or node.type == "Keystone"
			local score = { steps[id] or math.huge, priority[id] or math.huge,
				important and 0 or 1, distance[id], id }
			if better(score, best) then best, goal = score, id end
		end
	end
	return goal
end

local function appendBranch(plan, spec, taken, parent, goal)
	local path = { }
	local id = goal
	while id and not taken[id] do
		table.insert(path, 1, id)
		id = parent[id]
	end
	for i, nextId in ipairs(path) do
		local rank = #plan.ids + 1
		if (i - 1) % 5 == 0 then
			table.insert(plan.sections, { first = rank, last = rank + math.min(4, #path - i), target = spec.nodes[goal].name })
		end
		plan.ids[rank] = nextId
		plan.order[nextId] = rank
		taken[nextId] = true
	end
end

function route.calculate(build, guide, variant, snapshot, useNotes)
	local spec = build.spec
	local plan = {
		missing = { }, matched = { }, ids = { }, order = { }, sections = { },
		total = 0, count = 0, skipped = 0, specialised = 0, label = "Guide",
	}
	if not variant or not guide or not spec then return plan end
	if guide.duelistOnly and spec.curClassName ~= "Duelist" then
		plan.reason = "Cette étape est prévue pour un Duelist."
		return plan
	end
	local taken, blocked = allocations(spec, snapshot)
	local targets = { }
	for _, id in ipairs(variant.passives or { }) do
		local node = spec.nodes[id]
		if not node then
			plan.skipped = plan.skipped + 1
		elseif regular(node) and not targets[id] then
			targets[id] = true
			plan.total = plan.total + 1
			if taken[id] then
				plan.matched[id] = true
				plan.count = plan.count + 1
			else
				plan.missing[id] = true
				if blocked[id] then plan.specialised = plan.specialised + 1 end
			end
		end
	end
	if plan.total == 0 then
		plan.reason = "Aucun arbre exploitable pour cette étape. Actualise le guide."
		return plan
	end
	local priority = priorityMap(guide, variant)
	local steps = { }
	local preferred = useNotes and variant.alternatePriorities or { }
	for index, id in ipairs(variant.passiveSteps or { }) do
		if type(id) == "number" then steps[id] = #preferred + index end
	end
	for index, id in ipairs(preferred) do steps[id] = index end
	plan.priorityCount = #(variant.passiveSteps or { })
	plan.notesFirst = #preferred > 0
	plan.suggested = true
	while #plan.ids + plan.count < plan.total do
		local distance, parent = search(spec, taken, blocked, targets)
		local goal = choose(spec, plan.missing, taken, distance, priority, steps)
		if not goal then break end
		appendBranch(plan, spec, taken, parent, goal)
	end
	plan.unreachable = plan.total - plan.count - #plan.ids
	plan.nextId = plan.ids[1]
	plan.label = "Trajet suggéré"
	if plan.nextId then
		plan.nextStep = "Prochain passif conseillé · "..spec.nodes[plan.nextId].name.."."
		local section = plan.sections[1]
		if section.target ~= spec.nodes[plan.nextId].name then
			plan.nextStep = plan.nextStep.." Continue vers "..section.target.."."
		end
	elseif plan.count == plan.total then
		plan.nextStep = "Tous les passifs principaux reconnus de cette étape sont pris."
	else
		plan.nextStep = "Aucun trajet direct restant. Vérifie les spécialisations, les prérequis et les branches du guide."
	end
	return plan
end

return route
