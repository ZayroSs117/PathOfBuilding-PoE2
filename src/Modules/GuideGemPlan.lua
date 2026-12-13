-- Only compare the next chronological stage. A guide's source order can
-- start with Endgame and can also contain examples of the author's character.
local coach = LoadModule("Modules/GuideCoach")
local plan = { }

local function following(tab)
	local order
	for _, entry in ipairs(tab.controls.stage.list) do
		if entry.index then
			local variant = tab.guide.variants[entry.index]
			if variant == tab.variant then
				order = entry.order
			elseif order and entry.order > order and entry.order <= 102 then
				return variant
			end
		end
	end
end

local function find(report, skill, support)
	for _, row in ipairs(report and report.rows or {}) do
		if row.skill == skill and row.name == (support or skill) and row.support == (support ~= nil) then return row end
	end
end

local function linked(report, skill)
	local names = {}
	for _, row in ipairs(report.rows) do
		if row.support and row.skill == skill then table.insert(names, row.name) end
	end
	return table.concat(names, "  /  ")
end

local function equipped(character, name)
	if not character or type(character.equipment) ~= "table" then return nil end
	for _, item in ipairs(character.equipment) do
		if sanitiseText(item.name or "") == name then return true end
	end
	return false
end

-- This is Ronarray's campaign note, not a level gate in the game. Only
-- apply it to the relevant link in his guide. Never infer stash contents.
local function transition(tab, report)
	if not tab.guide.duelistOnly or tab.guide.source == "clipboard" or not tab.variant.minLevel then return end
	local gem = find(report, "Cyclone")
	local call = find(report, "Cyclone", "Ancestral Call I")
	if not gem or not call then return end
	local character = tab.snapshot or (not tab.build.importTab.characterRefresh and tab.build.importTab.manualCharacterSnapshot)
	local checks = {
		{ name = "Wake of Destruction", ok = equipped(character, "Wake of Destruction") },
		{ name = "Greentusk", ok = equipped(character, "Greentusk") },
		{ name = call.name, ok = call.status == "matched", tier = call.tier },
	}
	local ready = gem.status == "matched"
	local pending = {}
	for _, check in ipairs(checks) do
		if not check.ok then
			ready = false
			table.insert(pending, check.name)
		end
	end
	local message = ready and "Prérequis repérés. Vérifie les emplacements et les jeux d’armes."
		or "Garde Bloodied Blade puis Charged Slash en attendant les prérequis."
	local slots
	for _, group in ipairs(report.groups) do
		if group.name == gem.name and group.slots then
			local count = 0
			for _, row in ipairs(report.rows) do
				if row.skill == gem.name and row.support then count = count + 1 end
			end
			slots = group.slots.." / "..count
			break
		end
	end
	local detail = "Cyclone"
	if gem.currentLevel then detail = detail.." niv. "..gem.currentLevel.." équipée" end
	if gem.requiredLevel and gem.tier then
		detail = detail..". Gravure dès le niveau "..gem.requiredLevel.." avec une gemme d’aptitude brute niv. "..gem.tier
	end
	detail = detail..". Le niveau seul ne déclenche pas la transition."
	local needs = "Équipe Wake of Destruction et au moins un Greentusk. Lie Ancestral Call I à Cyclone"
	if call.tier then needs = needs.." (soutien brut niv. "..call.tier..")" end
	if slots then needs = needs..".\nEmplacements de soutien disponibles sur la gemme / conseillés · "..slots end
	if #pending > 0 then needs = needs..".\nÀ vérifier en jeu · "..table.concat(pending, ", ") end
	return { checks = checks, ready = ready, slots = slots, gem = gem, message = message, detail = detail, needs = needs.."." }
end

local function priority(report, mainSkill)
	if mainSkill and (mainSkill.status ~= "matched" or mainSkill.suggestion) then return mainSkill end
	local later, upgrade
	for _, row in ipairs(report.rows) do
		if not row.deferred and row.status ~= "matched" then
			if row.status ~= "unknown" and row.status ~= "locked" and (row.tier or row.status == "misplaced") then return row end
			later = later or row
		end
		if row.suggestion then upgrade = upgrade or row end
	end
	return upgrade or later
end

local function action(row)
	if row.suggestion then
		return row.name.."   "..row.currentLevel.." → "..row.maxLevel,
			"Gemme "..row.kind.." brute niv. "..row.maxLevel.." · Vérifie tes attributs"
	elseif row.replaceName then
		return row.skill.."   /   "..row.replaceName.." → "..row.name, row.detail
	end
	return row.name, (row.support and row.skill.."   /   " or "")..row.detail
end

function plan.build(tab)
	local current = tab.report
	local nextVariant = following(tab)
	local future = nextVariant and coach.compare(tab.build, nextVariant, tab.snapshot)
	local result = { current = current, future = future, stage = tab.variant.name }
	local early = tab.guide.duelistOnly and tab.guide.source ~= "clipboard" and tab.variant.minLevel
		and find(current, "Bloodied Blade") and find(current, "Charged Slash")
	local switch = transition(tab, current)
	if not switch and early then switch = transition(tab, future) end
	result.switch = switch
	local first = priority(current, early)
	local lines = { "Palier suivi · "..result.stage }
	if first then
		result.first = first
		result.title, result.detail = action(first)
		table.insert(lines, first.suggestion or first.action)
		for _, row in ipairs(current.rows) do
			if row.replaceName and row ~= first then
				result.second = row
				table.insert(lines, row.action)
				break
			end
		end
	else
		result.title = current.total > 0 and "Tout est en place" or "Aucune gemme indiquée"
		result.detail = current.nextStep
	end
	if switch and not early and not switch.ready then
		result.title, result.detail = "Avant de passer à Cyclone", switch.message
		result.first, result.second = switch.gem, nil
		lines = { lines[1] }
	end
	if early then table.insert(lines, "Maintiens Bloodied Blade pour entrer en Ready Stance, puis utilise Charged Slash.") end
	if switch and not early then
		table.insert(lines, "Cyclone   /   "..linked(current, "Cyclone"))
	end
	if future then
		result.focus = future.rows[1]
		for _, row in ipairs(future.rows) do
			if not row.support and not find(current, row.name) then result.focus = row break end
		end
		if early and switch then result.focus = switch.gem end
		table.insert(lines, "\nPalier suivant · "..future.variant)
		if result.focus then
			result.links = linked(future, result.focus.name)
			table.insert(lines, result.focus.name..(result.links ~= "" and "   /   "..result.links or ""))
		end
	end
	if switch then
		table.insert(lines, "\n"..switch.detail)
		table.insert(lines, switch.needs)
		table.insert(lines, switch.message)
	end
	result.answer = table.concat(lines, "\n")
	return result
end

function plan.matches(question, progress)
	if not progress then return false end
	local q = question:lower()
	return q:find("suite") or q:find("prochain") or q:find("palier suivant") or q:find("transition")
		or (progress.switch and q:find("cyclone") and (q:find("quand") or q:find("passer") or q:find("niveau") or q:find("soutien")))
end

return plan
