-- Compare the selected guide stage with the latest character or the open PoB build.
local coach = { }
local ranks = { i = 1, ii = 2, iii = 3, iv = 4, v = 5 }

-- Older guide stages still use the pre-1.0 name of this support.
local function supportName(name)
	return name == "Rapid Attacks III" and "Frantic Rapid Attacks" or name
end

local function key(text)
	return sanitiseText(text or ""):lower():gsub("[^%w]+", " "):match("^%s*(.-)%s*$")
end

local function gemInfo(data, name, support)
	local base = sanitiseText(name):lower() .. (support and " support" or "")
	return data.gems[data.gemForBaseName[base]]
end

-- A character may have equipment modifiers or corruption added to the displayed
-- level. Use the base level for engraving advice, as in the main importer.
local function apiLevel(skill)
	local level
	for _, prop in ipairs(skill.properties or { }) do
		local value = prop.values and prop.values[1] and tostring(prop.values[1][1]) or ""
		local base = value:match("(%d+) Levels? from Gem")
		if base then
			return tonumber(base)
		elseif prop.name == "Level" then
			level = tonumber(value:match("%d+"))
		end
	end
	return level
end

local function readEquipment(build, character)
	local groups = { }
	local supportCount = 0
	local function add(name, level, sockets, raw)
		local group = { name = name, key = key(name), level = level, slots = sockets, supports = { }, rawGem = raw }
		table.insert(groups, group)
		return group
	end
	local function addSupport(group, name, raw)
		name = supportName(name)
		table.insert(group.supports, { name = name, key = key(name), skill = group.name, rawGem = raw })
		supportCount = supportCount + 1
	end
	if character and character.skills then
		for _, skill in ipairs(character.skills) do
			local group = add(sanitiseText(skill.typeLine), apiLevel(skill), skill.sockets and #skill.sockets, skill)
			group.occupied = #(skill.socketedItems or { })
			for _, socket in ipairs(skill.socketedItems or { }) do
				local name = sanitiseText(socket.typeLine)
				if name then
					-- Meta gems can contain active skills as well as supports.
					if socket.support or (socket.support == nil and not gemInfo(build.data, name, false) and gemInfo(build.data, name, true)) then
						addSupport(group, name, socket)
					else
						add(name, apiLevel(socket), nil, socket)
					end
				end
			end
		end
	else
		-- A manual import also supplies artwork. Only attach matching sockets
		-- so a planned swap in the PoB editor keeps its own level and stats.
		local manual = build.importTab and build.importTab.manualCharacterSnapshot
		local imported = { }
		for _, raw in ipairs(manual and manual.skills or { }) do
			imported[key(raw.typeLine)] = raw
		end
		for _, socketGroup in ipairs(build.skillsTab.socketGroupList) do
			local group
			for _, gem in ipairs(socketGroup.gemList) do
				if gem.nameSpec and gem.nameSpec ~= "" then
					local effect = gem.grantedEffect or gem.gemData and gem.gemData.grantedEffect
					if gem.support or effect and effect.support then
						if group then
							local match
							for _, socket in ipairs(group.rawGem and group.rawGem.socketedItems or { }) do
								if key(socket.typeLine) == key(gem.nameSpec) then match = socket break end
							end
							addSupport(group, gem.nameSpec, match)
						end
					else
						local raw = imported[key(gem.nameSpec)]
						local active = add(gem.nameSpec, gem.level, nil, raw and gem.level == apiLevel(raw) and raw or nil)
						active.quality = gem.quality
						group = group or active
					end
				end
			end
		end
	end
	return groups, supportCount
end

-- Consume each copy once. Two different skills may require the same support.
local function take(list, wanted)
	for _, item in ipairs(list) do
		if not item.used and item.key == wanted then
			item.used = true
			return item
		end
	end
end

local function skillRow(data, skill, current, characterLevel)
	local name = skill.name
	local info = gemInfo(data, name, false)
	local row = { skill = name, name = name, support = false, currentLevel = current and current.level }
	row.rawGem, row.slug = current and current.rawGem, skill.slug
	local tier = info and info.Tier
	if tier and tier > 0 then
		row.tier = tier
		row.level = math.max(tier, tonumber(skill.level) or tier)
		local levels = info.grantedEffect.levels
		row.requiredLevel = levels[row.level] and levels[row.level].levelRequirement
		row.kind = info.tags.persistent and "d'esprit" or "d'aptitude"
		for level = info.naturalMaxLevel, tier, -1 do
			if levels[level] and levels[level].levelRequirement <= characterLevel then
				row.maxLevel = level
				break
			end
		end
	end

	if current and not row.currentLevel and tonumber(skill.level) then
		row.status, row.detail = "unknown", "Niveau à vérifier"
		row.action = name.." est équipée. Vérifie son niveau en jeu. Le guide indique le niveau "..skill.level.."."
	elseif current and (not row.level or not row.currentLevel or row.currentLevel >= row.level) then
		row.status = "matched"
		row.detail = row.currentLevel and ("Niv. "..row.currentLevel) or "Équipée"
		row.action = name.." est équipée"..(row.currentLevel and (" au niveau "..row.currentLevel) or "").."."
		if row.currentLevel and row.maxLevel and row.maxLevel > row.currentLevel then
			row.suggestion = "Ton niveau permet une gemme "..row.kind.." brute niv. "..row.maxLevel.." pour améliorer "..name..". Vérifie aussi tes attributs."
		end
	elseif not info then
		row.status, row.detail = "unknown", "À vérifier"
		row.action = "PoB ne reconnaît pas "..name..". Vérifie son nom dans le guide."
	elseif not row.tier then
		row.status, row.detail = "missing", "Source spéciale"
		row.action = "Vérifie la source de "..name.." dans le guide. PoB ne donne aucun niveau de gravure."
		if name == "Parry" then
			row.detail = "Accordée par l'équipement"
			row.action = "Parry dépend de ton équipement. Vérifie la compétence accordée par ton arme ou ta rondache."
		end
	elseif row.requiredLevel and row.requiredLevel > characterLevel then
		row.status, row.detail = "locked", "Perso niv. "..row.requiredLevel
		row.action = name.." niv. "..row.level.." demande un personnage de niveau "..row.requiredLevel.."."
	else
		row.status = current and "upgrade" or "missing"
		row.detail = "Gemme "..row.kind.." niv. "..row.level
		local verb = current and "Améliore " or "Grave "
		row.action = verb..name.." avec une gemme "..row.kind.." brute niv. "..row.level.."."
	end
	return row
end

local function supportRow(data, skill, guideName, current)
	local name = supportName(guideName)
	local info = gemInfo(data, name, true)
	local row = { skill = skill, name = name, support = true }
	if info and info.Tier and info.Tier > 0 then
		row.tier = info.Tier
	end
	local linked = current and take(current.supports, key(name))
	row.parentLevel = current and current.level
	if linked then
		row.rawGem = linked.rawGem
		row.status, row.detail = "matched", "En place"
		row.action = name.." est déjà sur "..skill.."."
	elseif not info then
		row.status, row.detail = "unknown", "À vérifier"
		row.action = "Vérifie "..name.." sur "..skill..". PoB ne reconnaît pas ce soutien."
		if gemInfo(data, name.." I", true) then
			row.action = "Le guide indique "..name.." sur "..skill.." sans préciser son rang. Vérifie le rang avant de le graver."
		end
	else
		row.status = "missing"
		row.detail = row.tier and ("Soutien brut niv. "..row.tier) or "Source spéciale"
		row.action = "Ajoute "..name.." à "..skill.."."
	end
	return row
end

local function supportSource(row)
	return row.tier and (" Utilise une gemme de soutien brute niv. "..row.tier..".") or " Vérifie sa source dans le guide."
end

local function completeSupport(row, current, groups)
	-- Reserve all correct links before suggesting moves from another skill.
	for _, group in ipairs(groups) do
		local other = group ~= current and take(group.supports, key(row.name))
		if other then
			-- The same gem may scale differently when linked to another skill.
			row.iconURL = other.rawGem and other.rawGem.icon
			row.status, row.detail = "misplaced", "Sur "..group.name
			row.action = "Déplace "..row.name.." de "..group.name.." vers "..row.skill.."."
			return
		end
	end

	local family, targetRank = key(row.name):match("^(.-) ([iv]+)$")
	if family and current then
		for _, support in ipairs(current.supports) do
			local currentFamily, currentRank = support.key:match("^(.-) ([iv]+)$")
			if not support.used and currentFamily == family and ranks[currentRank] and ranks[targetRank] then
				support.used = true
				row.currentName = support.name
				row.action = "Sur "..row.skill..", le guide indique "..row.name..". Tu as "..support.name.."."
				if ranks[currentRank] > ranks[targetRank] then
					row.status, row.detail = "unknown", "Rang supérieur équipé"
					return
				end
				row.status = "upgrade"
				break
			end
		end
	end
	row.action = row.action..supportSource(row)
end

-- Only name a swap for a single unambiguous difference. All links, including
-- moves to other skills, must already have been reserved before this check.
local function spareSupport(data, target, groups, targets)
	local current = target.current
	if not current or not current.slots or current.slots ~= current.occupied
		or #current.supports ~= current.slots or #target.supports ~= current.slots then return end
	for _, group in ipairs(groups) do
		if group ~= current and group.key == current.key then return end
	end
	for _, other in ipairs(targets) do
		if other ~= target and key(other.skill.name) == current.key then return end
	end
	local wanted, missing = { }
	for _, row in ipairs(target.supports) do
		local info = gemInfo(data, row.name, true)
		if not info or not info.gemFamily or wanted[info.gemFamily] then return end
		wanted[info.gemFamily] = true
		if row.status ~= "matched" then
			if missing or (row.status ~= "missing" and row.status ~= "misplaced") then return end
			missing = row
		end
	end
	if not missing then return end
	-- Every other requested support has a distinct exact match. Protect the
	-- same family even when its higher rank has a completely different name.
	for _, support in ipairs(current.supports) do
		if not support.used then
			local info = gemInfo(data, support.name, true)
			if info and info.gemFamily and not wanted[info.gemFamily] then return support.name end
		end
	end
end

local function addRow(report, row)
	table.insert(report.rows, row)
	local field = row.status
	if field == "missing" then
		field = row.support and "missingSupports" or "missingSkills"
	elseif field == "upgrade" then
		field = "upgrades"
	end
	report[field] = report[field] + 1
end

function coach.compare(build, variant, character)
	local groups, supportCount = readEquipment(build, character)
	local report = {
		level = character and character.level or build.characterLevel,
		equippedCount = #groups + supportCount, skillCount = #groups, supportCount = supportCount,
		missingSkills = 0, missingSupports = 0, upgrades = 0, matched = 0, locked = 0, misplaced = 0, unknown = 0,
		rows = { }, groups = groups, variant = variant and variant.name, notes = variant and variant.notes,
	}
	local targets = { }
	for _, skill in ipairs(variant and variant.skills or { }) do
		local current = take(groups, key(skill.name))
		local target = { current = current, skill = skillRow(build.data, skill, current, report.level), supports = { } }
		for i, support in ipairs(skill.supports or { }) do
			local name = type(support) == "table" and support.name or support
			local row = supportRow(build.data, skill.name, name, current)
			row.slug = type(skill.supportSlugs) == "table" and skill.supportSlugs[i] or nil
			table.insert(target.supports, row)
		end
		table.insert(targets, target)
	end
	for _, target in ipairs(targets) do
		local current = target.current
		addRow(report, target.skill)
		for _, row in ipairs(target.supports) do
			if row.status == "missing" then
				completeSupport(row, current, groups)
				if not current then
					row.action = "Équipe d'abord "..row.skill..". "..row.action
					row.deferred = true
				end
			end
			addRow(report, row)
		end
	end
	for _, target in ipairs(targets) do
		local current = target.current
		if current and current.slots and current.slots > 0 and current.occupied >= current.slots then
			local spare = spareSupport(build.data, target, groups, targets)
			for _, row in ipairs(target.supports) do
				if row.status == "missing" or row.status == "misplaced" then
					if spare then
						row.replaceName = spare
						row.action = "Sur "..row.skill..", remplace "..spare.." par "..row.name.."."
							..(row.status == "misplaced" and (" "..row.action) or supportSource(row))
					else
						row.action = "Il faut d'abord une place libre sur "..row.skill..". "..row.action
					end
				end
			end
		end
	end
	report.total = #report.rows
	local later
	for _, row in ipairs(report.rows) do
		if row.status ~= "matched" and not row.deferred then
			if row.status ~= "unknown" and row.status ~= "locked" then
				report.nextStep = row.action
				break
			end
			later = later or row.action
		end
	end
	report.nextStep = report.nextStep or later or (report.total == 0 and "Choisis une étape du guide pour comparer les gemmes." or "Toutes les gemmes de cette étape sont en place.")
	return report
end

local function normaliseQuery(text)
	return key(text:lower():gsub("é", "e"):gsub("è", "e"):gsub("ê", "e"):gsub("à", "a"):gsub("ù", "u"))
end

local function listEquipped(report)
	local names = { }
	for _, group in ipairs(report.groups) do
		table.insert(names, group.name..(group.level and (" niv. "..group.level) or ""))
	end
	local summary = string.format("Niveau %d. Tu as %d aptitude%s et %d soutien%s.", report.level,
		report.skillCount, report.skillCount > 1 and "s" or "", report.supportCount, report.supportCount > 1 and "s" or "")
	if #names > 0 then
		summary = summary.." "..table.concat(names, ", ").."."
	end
	return summary
end

local function describeRow(row)
	if row.status == "matched" and row.tier and row.support then
		return row.action.." Pour en graver une autre, utilise une gemme de soutien brute niv. "..row.tier.."."
	elseif row.suggestion then
		return row.action.." "..row.suggestion
	end
	return row.action
end

function coach.answer(report, question)
	local query = " "..normaliseQuery(question or ""):gsub("rapid attacks iii", "frantic rapid attacks").." "
	if report.notes and report.notes ~= "" and (query:find("passer a") or query:find("transition") or query:find("quand") and query:find("cyclone")) then
		return report.notes
	end
	local named = { }
	local active
	local longest = 0
	for _, row in ipairs(report.rows) do
		local name = key(row.name)
		local family, rank = name:match("^(.-) ([iv]+)$")
		local found = query:find(" "..name.." ", 1, true) and #name
		if not found and family and ranks[rank] and query:find(" "..family.." ", 1, true) then
			local mentioned = query:match(" "..family.." (%w+) ")
			local number = ranks[mentioned] or tonumber(mentioned)
			if not number or number == ranks[rank] then
				found = #family
			end
		end
		if found and found >= longest then
			if found > longest then
				named = { }
				active = nil
			end
			longest = found
			if row.support then
				table.insert(named, describeRow(row))
			else
				active = row
			end
		end
	end
	if #named > 0 then
		return table.concat(named, "\n")
	elseif active then
		local lines = { describeRow(active) }
		for _, row in ipairs(report.rows) do
			if row.support and row.skill == active.name then
				table.insert(lines, row.action)
			end
		end
		return table.concat(lines, "\n")
	end
	for _, group in ipairs(report.groups) do
		if query:find(" "..group.key.." ", 1, true) then
			return group.name.." est équipée. Elle ne figure pas dans cette étape du guide."
		end
		for _, support in ipairs(group.supports) do
			if query:find(" "..support.key.." ", 1, true) then
				return support.name.." est sur "..group.name..". Ce soutien ne figure pas dans cette étape du guide."
			end
		end
	end
	local upgrade = query:find("amelior") or query:find("evolu") or query:find("monter") or query:find("upgrad")
	if query:find("manqu") or query:find("soutien") or query:find("support") or query:find("ajout") or upgrade then
		local lines = { }
		local onlySupports = query:find("soutien") or query:find("support")
		for _, row in ipairs(report.rows) do
			if upgrade and row.suggestion and not onlySupports then
				table.insert(lines, row.suggestion)
			elseif row.status ~= "matched" and (not onlySupports or row.support) then
				table.insert(lines, row.action)
			end
		end
		if #lines > 0 then
			return table.concat(lines, "\n")
		elseif onlySupports and report.total > 0 then
			return "Tous les soutiens indiqués sont en place."
		end
	elseif query:find("niveau") or query:find("level") or query:find("perso") or query:find("equip") or query:find("combien") or query:find("mes gemmes") or query:find("j ai") then
		return listEquipped(report)
	elseif query:find("dps") or query:find("degat") then
		return "Choisis l'aptitude dans Main Skill et ouvre Calcs pour ses dégâts. La comparaison suit les gemmes du guide."
	end
	return report.nextStep
end

return coach
