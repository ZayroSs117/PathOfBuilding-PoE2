-- Text only. Prefer GGG's per-character gem pages over the local defaults,
-- especially for supports whose values depend on the linked active skill.
local details = { }

local function list(value)
	return type(value) == "table" and value or { }
end

local function clean(value)
	if type(value) == "number" then return tostring(value) end
	if type(value) ~= "string" then return "" end
	return StripEscapes(escapeGGGString(value)):gsub("%b<>", ""):gsub("%s+", " "):match("^%s*(.-)%s*$")
end

local function findGem(name, preferSupport)
	name = sanitiseText(clean(name)):lower()
	if name == "rapid attacks iii" then name = "frantic rapid attacks" end
	local active = data.gemForBaseName[name]
	local support = data.gemForBaseName[name.." support"]
	return data.gems[preferSupport and support or active or support]
end

-- ItemProperty values are pairs of display text and colour index. Keep only
-- the text and expand the positional placeholders used by some descriptions.
local function property(entry)
	if type(entry) ~= "table" then return clean(entry), "", "" end
	local name, values = clean(entry.name), { }
	for _, pair in ipairs(list(entry.values)) do
		local value = clean(type(pair) == "table" and pair[1] or pair)
		if value ~= "" then table.insert(values, value) end
	end
	local value = table.concat(values, ", ")
	local function replace(i) return values[tonumber(i) + 1] or "" end
	if name:find("{%d+}") or name:find("%%%d+") then
		return name:gsub("{(%d+)}", replace):gsub("%%(%d+)", replace), name, value
	elseif name == "" or value == "" then
		return name..value, name, value
	elseif entry.displayMode == 1 then
		return value.." "..name, name, value
	end
	return name.." "..value, name, value
end

local function targetText(gem, targetName)
	local text = "For "..targetName
	local target = findGem(targetName, false)
	local support = gem and gem.grantedEffect
	-- These are base skill checks only. Trigger and item restrictions need a
	-- full calculation environment, which isn't available for a guide row.
	if not target or not support or not support.support or support.isTrigger or support.fromItem then return text end
	local checked = false
	for _, effect in ipairs(target.grantedEffectList) do
		if not effect.support and effect.skillTypes then
			checked = true
			if calcLib.canGrantedEffectSupportActiveSkill(support, {
				activeEffect = { grantedEffect = effect, gemData = target },
				skillTypes = effect.skillTypes, minionSkillTypes = effect.minionSkillTypes,
			}) then return text.." (compatible with base skill)" end
		end
	end
	return checked and text.." (base skill types do not match)" or text
end

local function apiPages(raw, name, add)
	local hasStats = false
	for _, tab in ipairs(list(raw.gemTabs)) do
		for _, page in ipairs(list(list(tab).pages)) do
			page = list(page)
			local label = clean(page.skillName)
			if label == "" then label = clean(tab.name) end
			if label == name or label == "Support" or label == "Skill" then label = "" end
			if label ~= "" then add("meta", label) end
			for _, stat in ipairs(list(page.stats)) do
				if clean(stat) ~= "" then
					hasStats = true
					add("effect", stat, label)
				end
			end
			for _, prop in ipairs(list(page.properties)) do
				add("meta", property(prop), label)
			end
			add("description", page.description)
		end
	end
	return hasStats
end

-- Same stat builder and GGG stat descriptors as Classes/GemTooltip. Never
-- turn a support's engraving tier into the level of its parent skill.
local function statLines(effect, set, first, last, quality)
	local function atLevel(level)
		local row = set.levels[level] or set.levels[1] or { }
		local instance = { level = level, quality = quality, actorLevel = row.actorLevel or 1 }
		return calcLib.buildSkillInstanceStats(instance, effect, set, false)
	end
	local stats = atLevel(first)
	if first ~= last then
		local high = atLevel(last)
		for stat, value in pairs(stats) do
			stats[stat] = { min = value, max = high[stat] or value }
		end
	end
	return data.describeStats(stats, set.statDescriptionScope)
end

local function pobEffects(gem, level, parentLevel, quality, add)
	local support = gem.grantedEffect.support
	for _, effect in ipairs(gem.grantedEffectList) do
		for _, set in ipairs(effect.statSets or { }) do
			local scaled = #set.levels > 1
			local selected = support and parentLevel or not support and level
			local fixed = not scaled and 1 or selected and set.levels[selected] and selected
			local first = fixed or (not support and math.max(1, gem.Tier or 1) or 1)
			local last = fixed or math.min(#set.levels, support and 20 or gem.naturalMaxLevel or 20)
			-- A missing local descriptor must not prevent the rest of the
			-- tooltip (including the official description) from being shown.
			local ok, lines = pcall(statLines, effect, set, first, last, quality)
			if ok and lines[1] then
				local label = clean(set.label)
				if label ~= "" and label ~= gem.name then add("meta", label) end
				for _, line in ipairs(lines) do add("effect", line, label) end
				if not fixed then
					add("meta", (support and "Parent skill levels " or "Gem levels ")..first.."–"..last)
				elseif scaled and support then
					add("meta", "Parent skill level "..fixed)
				end
			end
		end
	end
end

local function requirements(raw, gem, level, add)
	local function group(entries, prefix)
		local parts = { }
		for _, entry in ipairs(list(entries)) do
			local text = property(entry)
			if text ~= "" then table.insert(parts, text) end
		end
		if not parts[1] then return false end
		add("requirement", prefix..table.concat(parts, ", "))
		return true
	end
	group(raw.supportGemRequirements, "Support requirement ")
	if not group(raw.requirements, "Requires ") and gem and not gem.grantedEffect.support then
		local row = gem.grantedEffect.levels[level]
		local needed = row and row.levelRequirement
		if needed and needed > 0 then
			local req = { "Level "..needed }
			for _, attribute in ipairs({ "Str", "Dex", "Int" }) do
				local amount = calcLib.getGemStatRequirement(needed, gem["req"..attribute] or 0, false)
				if amount > 0 then table.insert(req, amount.." "..attribute) end
			end
			add("requirement", "Requires "..table.concat(req, ", "))
		end
	end
	if not group(raw.weaponRequirements, "Requires ") and gem and gem.weaponRequirements then
		add("requirement", "Requires "..gem.weaponRequirements)
	end
end

function details.lines(name, rawGem, targetName, parentLevel)
	local raw = list(rawGem)
	name, targetName = clean(name or raw.typeLine), clean(targetName)
	local gem = findGem(name, raw.support or targetName ~= "")
	local effect = gem and gem.grantedEffect
	local result, seen = { }, { }
	local function add(kind, text, section)
		text = clean(text)
		local key = (section or "").."\n"..text
		if text == "" or seen[key] then return end
		seen[key] = true
		table.insert(result, { kind = kind, text = text })
	end
	local level, base, quality = tonumber(raw.level), nil, tonumber(raw.quality) or 0
	local metadata, properties = { }, { }
	for _, entry in ipairs(list(raw.properties)) do
		local text, key, value = property(entry)
		properties[key] = true
		if key == "Level" then level = tonumber(value:match("%d+")) or level end
		if key == "Quality" then quality = tonumber(value:match("%d+")) or quality end
		base = tonumber(text:match("(%d+) Levels? from Gem")) or base
		if text ~= "Support" and not (key == "Category" and value == name) then table.insert(metadata, text) end
	end
	local hasStats = apiPages(raw, name, add)
	if not hasStats and gem then
		pobEffects(gem, level, tonumber(parentLevel), quality, add)
	elseif not hasStats and not gem and targetName ~= "" and findGem(name.." I", true) then
		add("meta", "The guide does not specify the support rank. Check the gem in game for its exact values.")
	end
	for _, field in ipairs({ "implicitMods", "explicitMods", "enchantMods", "craftedMods", "fracturedMods" }) do
		for _, line in ipairs(list(raw[field])) do add("effect", line) end
	end
	if targetName ~= "" then add("target", targetText(gem, targetName)) end
	if clean(raw.secDescrText) ~= "" then add("description", raw.secDescrText)
	elseif effect then add("description", effect.description) end
	for _, text in ipairs(metadata) do add("meta", text) end
	if level and not properties.Level then add("meta", "Level "..level) end
	if gem then
		if gem.Tier and gem.Tier > 0 and not properties.Tier then add("meta", "Engraving tier "..gem.Tier) end
		if not raw.properties then add("meta", gem.tagString) end
		local row = effect.levels[effect.support and 1 or level] or { }
		if row.cost and not properties.Cost then
			local costs = { }
			for _, resource in ipairs(data.costs) do
				local value = row.cost[resource.Resource]
				if value then
					local amount = string.format("%g", round(value / resource.Divisor, 2))
					table.insert(costs, (resource.ResourceString:gsub("{0}", amount)))
				end
			end
			if costs[1] then add("meta", "Cost "..table.concat(costs, ", ")) end
		end
		if row.baseMultiplier and not properties["Attack Damage"] then
			add("meta", string.format("Attack Damage %g%% of base", row.baseMultiplier * 100))
		end
		if row.spiritReservationFlat and not properties.Reservation then
			add("meta", "Reservation "..row.spiritReservationFlat.." Spirit")
		end
		if row.manaMultiplier and not properties["Cost Multiplier"] and not properties["Cost & Reservation Multiplier"] then
			add("meta", "Cost Multiplier "..(100 + row.manaMultiplier).."%")
		end
		if row.reservationMultiplier and not properties["Reservation Multiplier"] and not properties["Cost & Reservation Multiplier"] then
			add("meta", "Reservation Multiplier "..(100 + row.reservationMultiplier).."%")
		end
	end
	requirements(raw, gem, base or level, add)
	if not result[1] then add("meta", "No gem details available.") end
	return result
end

return details
