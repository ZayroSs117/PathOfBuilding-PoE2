-- Public Mobalytics guides. Character data and account details never leave PoB here.
local dkjson = require("dkjson")
local source = { defaultURL = "https://mobalytics.gg/poe-2/builds/cyclone-duelist-build-leveling-starter" }

function source.normaliseURL(text)
	if type(text) ~= "string" then return end
	local url = text:match("^%s*([^?#%s]+)")
	local slug = url and url:match("^https://mobalytics%.gg/poe%-2/builds/([%w_%-]+)/?$")
	if slug and #slug <= 200 then
		return "https://mobalytics.gg/poe-2/builds/"..slug
	end
end

local function variant(name, skills, notes)
	local first, last = name:match("(%d+)%s*%-%s*(%d+)")
	return { name = name, minLevel = tonumber(first), maxLevel = tonumber(last), skills = skills, notes = notes }
end

function source.selectVariant(guide, level)
	local best, late, last = nil, nil, 0
	for i, entry in ipairs(guide.variants) do
		if entry.minLevel and entry.maxLevel then
			last = math.max(last, entry.maxLevel)
			if level >= entry.minLevel and level <= entry.maxLevel and (not best or guide.variants[best].minLevel < entry.minLevel) then
				best = i
			end
		elseif entry.name:lower() == "early endgame" then
			late = i
		end
	end
	local index = best or (level > last and late) or 1
	return guide.variants[index], index
end

local function skill(name, ...)
	return { name = name, supports = { ... } }
end

-- Public Skill Gems and Passive Tree panels checked on 13 December 2026.
function source.builtin()
	local guide = {
		title = "Cyclone / Charged Slash · Master at Arms",
		author = "Ronarray",
		updated = "2026-12-13",
		url = source.defaultURL,
		source = "builtin",
		variants = {
			variant("Lvl 1-23", {
				skill("Bloodied Blade", "Rage I", "Rapid Attacks I"),
				skill("Charged Slash", "Rapid Attacks I", "Elemental Armament I", "Lightning Attunement"),
				skill("Shroud"),
				skill("Intimidate", "Tireless"),
				skill("Sword Slash", "Concentrated Area", "Brutality I"),
				skill("Parry"),
				skill("Herald of Ash"),
			}, "Améliore Charged Slash en priorité. La note de Ronarray privilégie Overwhelm, puis Devastation et Finality, dans un ordre différent de sa liste numérotée."),
			variant("Lvl 23-46", {
				skill("Charged Slash", "Lightning Attunement", "Elemental Armament II", "Rapid Attacks I"),
				skill("Bloodied Blade", "Defensive Stance", "Rapid Attacks I", "Ancestral Advantage"),
				skill("Herald of Ash", "Magnified Area I"),
				skill("Intimidate", "Tireless"),
				skill("Shroud"),
				skill("Parry"),
			}, "Garde Charged Slash et Bloodied Blade jusqu’à obtenir Wake of Destruction, Greentusk et Ancestral Call I."),
			variant("Lvl 46-65", {
				skill("Cyclone", "Rapid Attacks I", "Burgeon I", "Ancestral Call I", "Close Combat I"),
				skill("Blade Conduit", "Rapid Attacks I"),
				skill("Intimidate", "Tireless"),
				skill("Shroud"),
				skill("Herald of Blood", "Magnified Area I"),
				skill("Echoing Strikes"),
				skill("Parry"),
				skill("Gladiator's Prowess", "Defensive Stance", "Rapid Attacks I", "Rage I", "Ancestral Advantage"),
				skill("Charged Slash", "Lightning Attunement", "Elemental Armament II", "Ancestral Call I", "Living Lightning"),
				skill("Attrition"),
				skill("Engage", "Rapid Attacks I", "Rage I"),
			}, "Vérifie Wake of Destruction, Greentusk et Ancestral Call I avant de passer à Cyclone."),
			variant("Early Endgame", {
				skill("Cyclone", "Rapid Attacks II", "Burgeon I", "Ancestral Call I", "Close Combat I"),
				skill("Intimidate", "Tireless"),
				skill("Herald of Blood", "Magnified Area I"),
				skill("Blood Rage", "Charge Profusion I"),
				skill("Gladiator's Prowess", "Defensive Stance", "Rapid Attacks I", "Ancestral Advantage"),
				skill("Engage", "Rapid Attacks I", "Rage I"),
				skill("Charged Slash", "Lightning Attunement", "Elemental Armament II", "Ancestral Call I", "Living Lightning"),
				skill("Attrition"),
			}),
			variant("Endgame", {
				skill("Trinity", "Clarity II"),
				skill("Herald of Blood", "Magnified Area II", "Execute II"),
				skill("Cyclone", "Rapid Attacks II", "Burgeon II", "Close Combat II", "Ancestral Call II", "Elemental Armament II"),
				skill("Intimidate", "Tireless"),
				skill("Blood Rage", "Charge Profusion II"),
				skill("Echoing Strikes"),
				skill("Shroud", "Rapid Attacks III", "Rage III"),
				skill("Engage", "Rapid Attacks I", "Rage I"),
				skill("Charged Slash", "Lightning Attunement", "Elemental Armament II", "Ancestral Call II", "Living Lightning"),
			}),
			variant("MY Character (Campaign End)", {
				{ name = "Parry", level = 1, supports = { } },
				{ name = "Attrition", level = 12, supports = { "Clarity II" } },
				{ name = "Herald of Blood", level = 12, supports = { "Magnified Area II" } },
				skill("Cyclone", "Burgeon II", "Ancestral Call II", "Elemental Armament II", "Close Combat II"),
				skill("Engage", "Rapid Attacks II", "Rage II"),
				skill("Charged Slash", "Lightning Attunement", "Elemental Armament II", "Ancestral Call II"),
				skill("Gladiator's Prowess", "Ancestral Advantage", "Rapid Attacks II", "Defensive Stance"),
				skill("Intimidate", "Tireless"),
			}),
		},
	}
	local trees = LoadModule("Modules/RonarrayPassives")
	for _, entry in ipairs(guide.variants) do
		local tree = trees[entry.name]
		entry.passives = tree.passives
		entry.passiveSteps = tree.passiveSteps
		entry.ascendancies = tree.ascendancies
		entry.ascendancySteps = tree.ascendancySteps
		entry.manifoldFirst = entry.name == "Lvl 23-46" or nil
		if entry.name == "MY Character (Campaign End)" then entry.ascendancyWeaponSets = { ["46444"] = 1 } end
		entry.alternatePriorities = tree.alternatePriorities
	end
	return guide
end

local function displayText(value, maxLength)
	if type(value) ~= "string" or #value > maxLength then return end
	local text = value:gsub("[%c%^]", ""):match("^%s*(.-)%s*$")
	if text ~= "" then return text end
end

local namesBySlug
local function supportName(slug)
	if not namesBySlug then
		namesBySlug = { }
		for _, gem in pairs(data.gems) do
			local key = gem.name:lower():gsub("'", ""):gsub("[^%w]+", "-")
			namesBySlug[key] = gem.name
		end
	end
	if namesBySlug[slug] then return namesBySlug[slug] end
	-- Preserve new names even when this version of PoB cannot yet match them.
	return (slug:gsub("%-", " "):gsub("%a+", function(word)
		if word:match("^[ivx]+$") then return word:upper() end
		return word:sub(1, 1):upper()..word:sub(2)
	end))
end

-- The public .build export uses string IDs. Resolve a complete variant against
-- PoB's tree, never passing a partial or mixed-version path to the coach.
local nodeIds, ascendancyIds, indexedTree
local function attachTree(target, entry, exported, ascendancy, weaponSets)
	if type(exported) ~= "table" or #exported > (ascendancy and 64 or 256) then return end
	if not ascendancy and (#exported == 0 or #exported ~= entry.mainPoints) then return end
	local tree = main.tree[latestTreeVersion]
	if not tree then return end
	if indexedTree ~= tree then
		nodeIds, ascendancyIds, indexedTree = { }, { }, tree
		for id, node in pairs(tree.nodes) do
			if node.stringId and node.type ~= "ClassStart" and node.type ~= "AscendClassStart" then
				local index = node.ascendancyName and ascendancyIds or nodeIds
				index[node.stringId] = id
			end
		end
	end
	local index = ascendancy and ascendancyIds or nodeIds
	local class
	local passives, selected = { }, { }
	for i, key in ipairs(exported) do
		local id = index[key]
		if not id or selected[id] then return end
		if class and class ~= tree.nodes[id].ascendancyName then return end
		class = tree.nodes[id].ascendancyName
		passives[i], selected[id] = id, true
	end
	local function checkedPriorities(list)
		if type(list) ~= "table" or #list == 0 or #list > #passives then return end
		local seen = { }
		for _, id in ipairs(list) do
			if not selected[id] or seen[id] then return end
			seen[id] = true
		end
		return list
	end
	if ascendancy then
		target.ascendancies = passives
		target.ascendancySteps = checkedPriorities(entry.ascendancySteps)
		target.manifoldFirst = entry.manifoldFirst == true or nil
		if type(weaponSets) == "table" then
			for i, key in ipairs(exported) do
				local set = weaponSets[key]
				if set == 1 or set == 2 or set == 3 then
					target.ascendancyWeaponSets = target.ascendancyWeaponSets or { }
					target.ascendancyWeaponSets[tostring(passives[i])] = set
				end
			end
		end
	else
		target.passives = passives
		target.passiveSteps = checkedPriorities(entry.passiveSteps)
		target.alternatePriorities = checkedPriorities(entry.alternatePriorities)
	end
end

function source.readBrowserGuide(result, url)
	if result.url ~= url or type(result.variants) ~= "table" or #result.variants == 0 or #result.variants > 32 then return end
	local guide = {
		url = url,
		title = displayText(result.title, 300) or "Mobalytics",
		author = displayText(result.author, 100) or "Mobalytics",
		updated = displayText(result.updated, 80),
		variants = { },
		source = "browser",
	}
	for _, entry in ipairs(result.variants) do
		if type(entry) ~= "table" or type(entry.skills) ~= "table" or #entry.skills == 0 or #entry.skills > 40 then return end
		local name = displayText(entry.name, 150)
		if not name then return end
		local target = variant(name, { })
		if type(result.passives) == "table" then
			attachTree(target, entry, result.passives[name])
		end
		if type(result.ascendancies) == "table" then
			local sets = type(result.ascendancyWeaponSets) == "table" and result.ascendancyWeaponSets[name]
			attachTree(target, entry, result.ascendancies[name], true, sets)
		end
		for _, row in ipairs(entry.skills) do
			if type(row) ~= "table" or type(row.supports) ~= "table" or #row.supports > 10 then return end
			local skillName = displayText(row.name, 120)
			if not skillName then return end
			local group = skill(skillName)
			if type(row.slug) == "string" and #row.slug <= 150 and row.slug:match("^[a-z0-9%-]+$") then
				group.slug = row.slug
			end
			if type(row.level) == "number" and row.level >= 1 and row.level <= 40 then group.level = row.level end
			for _, slug in ipairs(row.supports) do
				if type(slug) ~= "string" or #slug > 150 or not slug:match("^[%w_%-]+$") then return end
				table.insert(group.supports, supportName(slug))
				group.supportSlugs = group.supportSlugs or { }
				table.insert(group.supportSlugs, slug)
			end
			table.insert(target.skills, group)
		end
		table.insert(guide.variants, target)
	end
	return guide
end

-- A manual alternative for a copied, expanded "Skill Gems" panel. In the
-- rendered text each numbered row starts a skill, followed by its supports.
function source.parse(text, url, variantName)
	if type(text) ~= "string" or #text > 1024 * 1024 then return nil, "Copie uniquement le panneau Skill Gems." end
	local start = text:find("Collapse Skills", 1, true)
	if start then text = text:sub(start + #"Collapse Skills") end
	local entry = variant(variantName or "Gemmes collées", { })
	local current, expectingSkill
	for line in text:gmatch("[^\n\r\t]+") do
		line = displayText(line, 120)
		if line == "Gem Priority" or line == "Passive Tree" then break end
		if line and tonumber(line) == #entry.skills + 1 and not expectingSkill then
			expectingSkill = true
		elseif line and expectingSkill then
			if not line:find("%a") then return nil, "Vérifie la liste copiée." end
			current = skill(line)
			table.insert(entry.skills, current)
			expectingSkill = false
		elseif current and line then
			if line:match("^Level %d+$") then
				current.level = tonumber(line:match("%d+"))
			elseif not line:match("^Spirit %d+") and not line:match("^Set %d+") and line ~= "•" then
				if not line:find("%a") or #current.supports >= 10 then return nil, "Copie les lignes numérotées des gemmes." end
				table.insert(current.supports, line)
			end
		end
	end
	if #entry.skills == 0 or #entry.skills > 40 or expectingSkill then
		return nil, "Copie les lignes numérotées du panneau Skill Gems déplié."
	end
	return { title = "Gemmes collées", author = "Mobalytics", url = url, source = "clipboard", variants = { entry } }
end

-- Only the canonical public URL is passed to the reader. A unique channel
-- keeps simultaneous PoB instances and late responses from crossing over.
local channel, pending
local function writeFile(path, contents)
	local file = io.open(path, "wb")
	if not file then return false end
	local written = file:write(contents)
	return file:close() and written
end

function source.stop()
	pending = nil
	if channel then
		writeFile(channel..".stop", "")
		channel = nil
	end
end

function source.fetch(url, callback)
	url = source.normaliseURL(url)
	if not url then return callback(nil, "Lien de guide Mobalytics invalide.", 0) end
	if pending then return callback(nil, "Vérification en cours.", 30) end
	local directory = GetScriptPath().."/../tools/GuideReader/bin/Release/net10.0-windows/"
	local token
	if not channel then
		local binary = io.open(directory.."GuideReader.exe", "rb")
		if not binary then return callback(nil, "Lecteur WebView2 absent. Utilise Coller les gemmes.", 0) end
		binary:close()
		token = common.sha1(tostring({ })..os.time()..GetTime())
		channel = directory..token
	end
	local tmp = channel..".new"
	if not writeFile(tmp, url) or not os.rename(tmp, channel..".request") then
		os.remove(tmp)
		if token then channel = nil else source.stop() end
		return callback(nil, "Impossible de joindre le lecteur du guide.", 0)
	end
	pending = { url = url, callback = callback, nextCheck = GetTime(), expires = GetTime() + 45000 }
	if token then SpawnProcess(directory.."GuideReader.exe", token) end
end

function source.update()
	if not pending or GetTime() < pending.nextCheck then return end
	local request = pending
	request.nextCheck = GetTime() + 300
	local file = io.open(channel..".result", "rb")
	if not file then
		if GetTime() >= request.expires then
			source.stop()
			request.callback(nil, "Lecteur sans réponse. Réactive le suivi du guide.", 0)
		end
		return
	end
	local result = dkjson.decode(file:read(1024 * 1024) or "")
	file:close()
	os.remove(channel..".result")
	pending = nil
	if type(result) == "table" and result.error then
		os.remove(channel..".request")
		channel = nil
		local reason = result.error == "closed" and "Lecteur fermé." or "Guide inaccessible. Vérifie le site ou colle les gemmes."
		return request.callback(nil, reason, result.error == "timeout" and 60 or 0)
	end
	local guide = type(result) == "table" and source.readBrowserGuide(result, request.url)
	if not guide then
		source.stop()
		return request.callback(nil, "Contenu du guide incomplet. Vérifie le site.", 0)
	end
	request.callback(guide)
end

return source
