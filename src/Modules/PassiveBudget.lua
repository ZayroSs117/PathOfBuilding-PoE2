-- Character.passives contains allocations and optional quest_stats, but no
-- unspent balance. A level or an estimated act doesn't prove a reward was used.
local questPassives = LoadModule("Modules/QuestPassives")
local budget = { }

local function incomplete(reason)
	return { short = "Solde à vérifier en jeu", explanation = reason }
end

local function questPoints(stats)
	local normal, weapon = 0, 0
	for _, line in ipairs(stats or { }) do
		if type(line) == "string" then
			line = escapeGGGString(line):lower():gsub("^%s+", ""):gsub("%s+$", "")
			normal = normal + (tonumber(line:match("^%+?(%d+) passive skill points?$")) or 0)
			weapon = weapon + (tonumber(line:match("^%+?(%d+) weapon set passive skill points?$")) or 0)
		end
	end
	-- A generic total may already include the points usable in weapon sets.
	return math.max(normal, weapon)
end

local function bonuses(node)
	local extra, converted = 0, 0
	for _, line in ipairs(node.sd or node.stats or { }) do
		line = escapeGGGString(line):lower()
		extra = extra + (tonumber(line:match("^grants (%d+) passive skill points?$")) or 0)
		converted = converted + (tonumber(line:match("^(%d+) passive skill points become weapon set skill points$")) or 0)
	end
	return math.max(extra, tonumber(node.grantedPassivePoints) or 0), converted
end

local function nodeBonuses(node, override)
	if node.isMultipleChoiceVariant and node.options then
		-- E.g. both Path Seeker options grant four points. Only count the
		-- guaranteed portion when the API did not identify the selected option.
		local guaranteed, possibleConversion
		for _, option in ipairs(node.options) do
			local extra, converted = bonuses(option)
			if override and ((option.name and override.name == option.name)
				or (option.effectId and override.variantEffectId == option.effectId)) then
				return extra, converted
			end
			guaranteed = math.min(guaranteed or extra, extra)
			possibleConversion = math.max(possibleConversion or 0, converted)
		end
		if guaranteed then
			return guaranteed, possibleConversion
		end
	end
	return bonuses(node)
end

function budget.calculate(build, snapshot)
	local spec = build and build.spec
	local passives = snapshot and snapshot.passives
	if snapshot and (type(passives) ~= "table" or type(passives.hashes) ~= "table") then
		return incomplete("L’import ne contient pas l’arbre du personnage.")
	elseif not snapshot and not (spec and spec.allocNodes) then
		return incomplete("Importe l’arbre du personnage pour compter les points dépensés.")
	end
	local level = tonumber((snapshot or { level = build.characterLevel }).level)
	local counts = { [0] = 0, 0, 0, 0 }
	local seen = { [0] = { }, { }, { }, { } }
	local extra, converted = 0, 0
	local entries, bonusesCounted = { }, { }
	local unknown = { }
	local rewards = { }
	local function withRewards(report)
		if #rewards > 0 then
			table.sort(rewards)
			report.rewards = rewards
			report.rewardLabel = #rewards == 1 and "1 récompense de quête gratuite" or #rewards.." récompenses de quête gratuites"
			report.explanation = report.explanation.." "..report.rewardLabel.." · "..table.concat(rewards, ", ").."."
		end
		return report
	end
	local function count(id, node, mode, override)
		if not id or not node or not seen[mode] then return false end
		if seen[mode][id] then return true end
		seen[mode][id] = true
		local choice = override and (override.variantEffectId or override.dn or override.name)
		table.insert(entries, mode .. "/" .. id .. "/" .. tostring(choice or ""))
		if node.type == "ClassStart" or node.type == "AscendClassStart" or node.isFreeAllocate then return true end
		if not bonusesCounted[id] then
			local points, conversion = nodeBonuses(node, override)
			extra, converted = extra + points, converted + conversion
			bonusesCounted[id] = true
		end
		if not node.ascendancyName then
			-- As in ImportTab, an explicit set wins if the same hash is also
			-- present in the common list. Charge it only once.
			if mode ~= 0 and seen[0][id] then
				counts[0] = counts[0] - 1
				seen[0][id] = nil
			end
			counts[mode] = counts[mode] + 1
		end
		return true
	end

	local unknownReason = "L’arbre contient un passif ou un ensemble d’armes inconnu. Vérifie le solde en jeu."
	if passives then
		-- Use the unedited tree for API hashes. Local PoB edits, including
		-- equipment-granted allocations, must not change the imported budget.
		local tree = build and build.latestTree or spec and spec.tree
		local nodes = tree and tree.nodes or spec and spec.nodes or { }
		local overrides = passives.skill_overrides or { }
		local sets = passives.specialisations or { }
		if type(sets) ~= "table" or type(overrides) ~= "table" then return incomplete(unknownReason) end
		local function countList(ids, mode)
			if type(ids) ~= "table" or not mode then return false end
			for index, value in pairs(ids) do
				if type(index) ~= "number" then return false end
				local id = tonumber(value)
				local override = overrides[tostring(id)] or overrides[id]
				if override and type(override) ~= "table" then return false end
				if not id or id < 0 or id % 1 ~= 0 then return false end
				local reward = mode == 0 and questPassives.lookup(tree, id)
				if reward then
					if not seen[0][id] then
						table.insert(rewards, reward.name)
						seen[0][id] = true
					end
				elseif not nodes[id] then
					-- An unknown hash is not proof of a spent point. Still keep
					-- it in the identity of a manually confirmed in-game balance.
					unknown[id] = true
					local choice = override and (override.variantEffectId or override.dn or override.name)
					table.insert(entries, mode.."/?"..id.."/"..tostring(choice or ""))
				elseif not count(id, nodes[id], mode, override) then return false end
			end
			return true
		end
		if not countList(passives.hashes, 0) then return incomplete(unknownReason) end
		for key, ids in pairs(sets) do
			if not countList(ids, tonumber(tostring(key):match("^set([123])$"))) then return incomplete(unknownReason) end
		end
	else
		for id, node in pairs(spec.allocNodes) do
			if not count(id, node, node.allocMode or 0, spec.hashOverrides and spec.hashOverrides[id]) then
				return incomplete(unknownReason)
			end
		end
	end

	-- Each point pays for one allocation in *every* set (including set 3).
	-- Ascendancy nodes may convert normal points into set points without
	-- increasing the budget. A planned tree cannot prove any quest reward.
	local weapon = math.max(counts[1], counts[2], counts[3])
	local spent = counts[0] + weapon
	if next(unknown) then
		local result = incomplete(unknownReason)
		if spent > 0 and level and level >= 1 and level <= 100 and level % 1 == 0 then
			local n = 0
			for _ in pairs(unknown) do n = n + 1 end
			local stats = passives.quest_stats
			local reward = questPoints(type(stats) == "table" and stats or nil)
			table.sort(entries)
			result.signature = table.concat({ "partial", level, reward, snapshot.class or "", table.concat(entries, ",") }, "|")
			result.short = (n == 1 and "1 identifiant non reconnu" or n.." identifiants non reconnus").." · solde à confirmer"
			result.explanation = "Import partiel. Les identifiants inconnus ne permettent pas de calculer le solde. Dans Mes points, saisis le nombre de points libres affiché en jeu."
		end
		return withRewards(result)
	end
	if not level or level < 1 or level > 100 or level % 1 ~= 0 or not snapshot and build.characterLevelAutoMode then
		local result = incomplete("Le niveau du personnage est inconnu ou estimé par PoB. Importe le personnage pour vérifier le solde.")
		result.standardSpent = spent
		return withRewards(result)
	end
	local stats = passives and passives.quest_stats
	local quests = passives and math.max(questPoints(type(stats) == "table" and stats or nil), weapon - converted) or 0
	local total = math.max(spent, level - 1 + extra + quests)
	local free = total - spent
	local short = spent == 1 and "1 pt investi" or spent .. " pts investis"
	short = short .. (free > 0 and (" · au moins %d libre%s"):format(free, free == 1 and "" or "s") or " · solde à confirmer")
	local explanation = ("%s niv. %d · %d points de niveau"):format(snapshot and "Personnage" or "Arbre local", level, level - 1)
	if extra > 0 then explanation = explanation..", +"..extra.." via l’arbre" end
	if quests > 0 then explanation = explanation..", au moins +"..quests.." via les quêtes" end
	explanation = explanation..". Arbre commun · "..counts[0].." points investis."
	if weapon > 0 then explanation = explanation.." Ensemble d’armes le plus chargé · "..weapon.."." end
	explanation = explanation .. (snapshot and " Le jeu ne transmet pas toujours les points gagnés en quête. Vérifie le solde en jeu."
		or " Les quêtes ne sont pas déduites d’un arbre simulé. Vérifie le solde en jeu.")
	table.sort(entries)
	return withRewards({
		level = level, standardSpent = spent, weaponSpent = weapon, bonusPoints = extra, questPointsMin = quests,
		standardTotalMin = total, minAvailable = free, short = short, explanation = explanation,
		-- No verified cap or exact balance is exposed by the Character API.
		-- Leave maxAvailable and available nil even when the lower bound is zero.
		signature = table.concat({ level, extra, quests, snapshot and snapshot.class or "", table.concat(entries, ",") }, "|"),
	})
end

return budget
