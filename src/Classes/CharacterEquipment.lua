-- Read-only equipment view. The weapon selector changes the preview only.
local ui = main.ui
local text = LoadModule("Modules/GuideText")
local utf8 = require("lua-utf8")
local floor, min, max = math.floor, math.min, math.max
local equipment = { }
equipment.__index = equipment

local gold, line, well = "^xE9BE79", "^x32435B", "^x0B1320"
local rarity = {
	NORMAL = "^xD7E1F0", MAGIC = "^x96B3FF", RARE = "^xFFE58B", UNIQUE = "^xF79F56",
}
local frames = { [0] = "NORMAL", "MAGIC", "RARE", "UNIQUE" }
local slots = {
	["Weapon 1"] = { "Arme", "weapon" }, ["Weapon 2"] = { "Main gauche", "shield" },
	Helmet = { "Casque", "helmet" }, ["Body Armour"] = { "Armure", "body_armour" },
	Gloves = { "Gants", "gloves" }, Boots = { "Bottes", "boots" },
	["Ring 1"] = { "Anneau I", "ring_left" }, ["Ring 2"] = { "Anneau II", "ring_right" },
	["Ring 3"] = { "Anneau III", "ring_right" }, Amulet = { "Amulette", "amulet" },
	Belt = { "Ceinture", "belt" }, ["Flask 1"] = { "Fiole de vie", "life" }, ["Flask 2"] = { "Fiole de mana", "mana" },
	["Charm 1"] = { "Charme I", "charm" }, ["Charm 2"] = { "Charme II", "charm" }, ["Charm 3"] = { "Charme III", "charm" },
}
local apiSlots = {
	Weapon = "Weapon 1", Offhand = "Weapon 2", Weapon2 = "Weapon 1 Swap", Offhand2 = "Weapon 2 Swap",
	Weapon3 = "Weapon 1 Set 3", Offhand3 = "Weapon 2 Set 3", Helm = "Helmet", BodyArmour = "Body Armour",
	Gloves = "Gloves", Boots = "Boots", Amulet = "Amulet", Belt = "Belt", Ring = "Ring 1", Ring2 = "Ring 2", Ring3 = "Ring 3",
}
local flaskSlots = { [0] = "Flask 1", "Flask 2", "Charm 1", "Charm 2", "Charm 3" }

local function fill(colour, x, y, w, h)
	SetDrawColor(colour)
	ui.fill(floor(x), floor(y), floor(w), floor(h))
end

local function label(x, y, size, colour, value, width, bold, centred)
	local font = bold and "VAR BOLD" or "VAR"
	local function measure(s) return DrawStringWidth(size, font, text.plain(s)) end
	if measure(value) > width then
		local low, high = 0, utf8.len(value)
		while low < high do
			local mid = math.ceil((low + high) / 2)
			if measure(utf8.sub(value, 1, mid).."...") <= width then low = mid else high = mid - 1 end
		end
		value = utf8.sub(value, 1, low).."..."
	end
	SetDrawColor(colour)
	if centred then x = x + (width - measure(value)) / 2 end
	text.draw(floor(x), floor(y), "LEFT", size, font, value)
end

local function over(box, x, y)
	return x >= box.x and x < box.x + box.w and y >= box.y and y < box.y + box.h
end

-- Cache only public PNG artwork. Never attach account headers or use a
-- character/item identifier as a filename. Limit concurrent CDN requests.
local icons, cache, downloads = { }, { }, 0
local maxBytes = 2097152
local function loadImage(path)
	local image = NewImageHandle()
	image:Load(path, "CLAMP", "MIPMAP")
	return image
end

local function validPNG(bytes)
	if type(bytes) ~= "string" or #bytes > maxBytes or #bytes < 57 or bytes:sub(1, 16) ~= "\137PNG\r\n\26\n\0\0\0\13IHDR"
		or bytes:sub(-12) ~= "\0\0\0\0IEND\174\66\96\130" then return false end
	for _, offset in ipairs({ 17, 21 }) do
		local a, b, c, d = bytes:byte(offset, offset + 3)
		if a + b > 0 or c + d == 0 or c * 256 + d > 1024 then return false end
	end
	return true
end

local function read(path, limit)
	local file = io.open(path, "rb")
	if not file then return end
	local bytes = file:read(limit + 1)
	file:close()
	return bytes
end

local function write(path, bytes)
	local file = io.open(path, "wb")
	if not file then return false end
	local wrote = file:write(bytes)
	return file:close() and wrote
end

local function loadArtwork(path)
	local ok, image = pcall(loadImage, path)
	if not ok then return end
	local w, h = image:ImageSize()
	if w and h and w > 0 and h > 0 then return image end
end

-- A saved PoB item retains its uniqueID but not the CDN URL. Store only
-- a digest pointing to a verified PNG, never a URL or an arbitrary path.
local function reference(id)
	if type(id) ~= "string" or id == "" or #id > 1024 then return end
	if not cache.refs[id] then
		local path = cache.folder.."/"..common.sha1(id)..".ref"
		local hash = read(path, 40)
		cache.refs[id] = { path = path, hash = hash and #hash == 40 and hash:match("^%x+$") and hash:lower() or nil }
	end
	return cache.refs[id]
end

local function remember(ref, hash)
	if not ref or ref.hash == hash or ref.target ~= hash or ref.retry and os.time() < ref.retry then return end
	if write(ref.path, hash) then
		ref.hash, ref.retry = hash, nil
	else
		ref.retry = os.time() + 120
	end
end

local function artwork(entry)
	if not main.userPath then return end
	if cache.root ~= main.userPath then
		cache = { root = main.userPath, folder = main.userPath.."EquipmentIcons", refs = { }, urls = { }, images = { } }
	end
	local ref = reference(entry.raw and entry.raw.id or entry.item and entry.item.uniqueID)
	local url = entry.raw and entry.raw.icon
	local hash = ref and ref.hash
	if type(url) == "string" and #url <= 4096 and not url:find("[%c%s\\]") and not url:find("..", 1, true)
		and (url:match("^https://web%.poecdn%.com/gen/image/") or url:match("^https://web%.poecdn%.com/image/")) then
		cache.urls[url] = cache.urls[url] or common.sha1(url)
		hash = cache.urls[url]
		if ref then ref.target = hash end
	else
		url = nil
	end
	if not hash then return end
	local folder, asset = cache.folder, cache.images[hash]
	if not asset then
		asset = { path = folder.."/"..hash..".png" }
		cache.images[hash] = asset
		if validPNG(read(asset.path, maxBytes)) then asset.image = loadArtwork(asset.path) end
	end
	if asset.image then
		remember(ref, hash)
		return asset.image
	end
	if not url or asset.busy or downloads >= 3 or asset.retry and os.time() < asset.retry then return end
	asset.busy = true
	downloads = downloads + 1
	launch:DownloadPage(url, function(response, err)
		downloads = downloads - 1
		asset.busy = nil
		local bytes = response and response.body
		if not err and validPNG(bytes) then
			MakeDir(folder)
			if write(asset.path, bytes) then asset.image = loadArtwork(asset.path) end
		end
		if asset.image then remember(ref, hash) else asset.retry = os.time() + 120 end
	end, { timeout = 10, header = "Accept: image/png", maxBinaryBytes = maxBytes })
	return asset.image
end

local function drawArt(entry, x, y, w, h)
	local image = artwork(entry)
	local tint = "^xFFFFFF"
	if not image then
		local icon = entry.icon
		local size = min(w, h, 42)
		tint = entry.filled and entry.colour or "^x4D6078"
		if icon == "life" or icon == "mana" then
			if entry.filled then tint = icon == "life" and "^xEF6278" or "^x65ACFF" end
			local s, cx, cy = size / 16, x + w / 2, y + h / 2
			fill(tint, cx - 3*s, cy - 8*s, 6*s, 2*s)
			fill(tint, cx - 2*s, cy - 6*s, 4*s, 4*s)
			SetDrawColor(tint)
			DrawImageQuad(nil, cx-2*s,cy-3*s, cx+2*s,cy-3*s, cx+6*s,cy+2*s, cx-6*s,cy+2*s)
			DrawImageQuad(nil, cx-6*s,cy+2*s, cx+6*s,cy+2*s, cx+3*s,cy+8*s, cx-3*s,cy+8*s)
			return
		elseif icon == "charm" then
			local r, cx, cy = size * 0.45, x + w / 2, y + h / 2
			for i = 1, 2 do
				SetDrawColor(i == 1 and tint or well)
				DrawImageQuad(nil, cx,cy-r, cx+r*0.68,cy, cx,cy+r, cx-r*0.68,cy)
				r = r * 0.62
			end
			return
		end
		if not icon then return end
		icons[icon] = icons[icon] or loadImage("Assets/icon_"..icon..".png")
		image, w, h, x, y = icons[icon], size, size, x + (w - size) / 2, y + (h - size) / 2
	end
	local iw, ih = image:ImageSize()
	if not iw or iw <= 0 or not ih or ih <= 0 then return end
	local ratio = min(w / iw, h / ih)
	SetDrawColor(tint)
	DrawImage(image, x + (w - iw * ratio) / 2, y + (h - ih * ratio) / 2, iw * ratio, ih * ratio)
	return true
end

local function clean(str)
	return type(str) == "string" and str:gsub("%^", ""):gsub("%[[^%[%]|]*|([^%]]+)%]", "%1"):gsub("[%[%]]", "") or ""
end

local function makeEntry(key, info, item, raw)
	local entry = { key = key, label = info[1], icon = info[2], item = item, raw = raw, filled = item ~= nil or raw ~= nil }
	local title = raw and clean(raw.name) or item and item.title
	local base = raw and clean(raw.typeLine or raw.baseType) or item and item.baseName
	entry.name = title and title ~= "" and title or (not raw and item and item.name) or base or ""
	entry.base = base ~= entry.name and base or ""
	entry.rarity = raw and frames[raw.frameType] or item and item.rarity or "NORMAL"
	entry.colour = rarity[entry.rarity] or rarity.NORMAL
	local kind = item and item.type or raw and raw.baseType or ""
	if kind:find("Bow") then entry.icon = "bow" end
	if kind:find("Quiver") then entry.icon = "quiver" end
	if entry.icon == "shield" and kind ~= "" and not kind:find("Shield") and not kind:find("Buckler") then entry.icon = "weapon_2" end
	return entry
end

function equipment.new(build)
	return setmetatable({ build = build, tooltip = new("Tooltip"):Tooltip(), scroll = 0 }, equipment)
end

function equipment:ReadItems()
	local tab, import = self.build.itemsTab, self.build.importTab
	local snapshot = import and (import.characterRefresh and import.characterRefresh.snapshot or import.manualCharacterSnapshot)
	local rawSlots = { }
	for _, raw in ipairs(snapshot and snapshot.equipment or { }) do
		local key = raw.inventoryId == "Flask" and flaskSlots[raw.x] or apiSlots[raw.inventoryId]
		if key then rawSlots[key] = raw end
	end
	self.inventory = snapshot and type(snapshot.inventory) == "table" and snapshot.inventory or nil
	if not self.inventory then self.bag = false end
	local oldSet = self.activeSet
	self.activeSet = tab.activeItemSet and tab.activeItemSet.weaponSet or 1
	local function itemAt(key)
		local slot = tab.slots[key] or tab.activeItemSet and tab.activeItemSet[key]
		return slot and tab.items[slot.selItemId]
	end
	self.setCount = (tab:GetWeaponSetCount() == 3 or itemAt("Weapon 1 Set 3") or itemAt("Weapon 2 Set 3")
		or rawSlots["Weapon 1 Set 3"] or rawSlots["Weapon 2 Set 3"]) and 3 or 2
	if oldSet ~= self.activeSet or not self.weaponSet or self.weaponSet > self.setCount then self.weaponSet = self.activeSet end
	self.entries = { }
	for key, info in pairs(slots) do
		local slot = key:match("^Weapon") and weaponSetSlotName(key, self.weaponSet) or key
		local item, raw = itemAt(slot), rawSlots[slot]
		if item and raw and item.uniqueID and raw.id and item.uniqueID ~= raw.id then raw = nil end
		self.entries[key] = makeEntry(slot, info, item, raw)
	end
end

function equipment:Layout(vp)
	local width, height = min(1710, vp.width - 24), vp.height - 20
	local x, y = floor(vp.x + (vp.width - width) / 2), vp.y + 10
	self.narrow = width < 828
	local left = self.narrow and width or floor(width * 0.61)
	self.board = { x = x, y = y, w = left, h = height }
	self.detail = self.narrow and self.board or { x = x + left + 14, y = y, w = width - left - 14, h = height }
	self.boxes, self.buttons, self.grid = { }, { }, nil
	local function button(key, title, offset, w, active)
		self.buttons[key] = { key = key, title = title, x = x + offset, y = y + 12, w = w, h = 30, active = active }
	end
	local edge = left - 16
	if self.inventory then
		edge = edge - 105
		button("bag", self.bag and "Équipement" or "Sac ("..#self.inventory..")", edge, 105, self.bag)
		edge = edge - 12
	end
	for set = self.setCount, 1, -1 do
		local active = self.activeSet == set
		local w = active and 108 or 68
		edge = edge - w
		button(set, "Jeu "..set..(active and " · actif" or ""), edge, w, not self.bag and self.weaponSet == set)
		edge = edge - 6
	end
	self.titleWidth = edge - 24
	if self.narrow and self.showDetails then
		self.buttons = { }
		button("back", "Retour", left - 104, 88)
	end
	local pad, gap = 14, height < 460 and 6 or 9
	local w, h = left - pad * 2, height - 99
	x, y = x + pad, y + 58
	local function place(entry, px, py, pw, ph)
		entry.x, entry.y, entry.w, entry.h = floor(px), floor(py), floor(pw), floor(ph)
		table.insert(self.boxes, entry)
	end
	if self.bag then
		local size = floor(min((w - 11 * 3) / 12, (h - 12) / 5))
		local bx = x + (w - size*12 - 33) / 2
		y = y + (h - 5 * size - 12) / 2
		self.grid = { x = bx, y = y, size = size }
		for _, raw in ipairs(self.inventory) do
			local cx, cy = tonumber(raw.x), tonumber(raw.y)
			local iw, ih = tonumber(raw.w) or 1, tonumber(raw.h) or 1
			if cx and cy and cx >= 0 and cy >= 0 and iw > 0 and ih > 0 and cx + iw <= 12 and cy + ih <= 5 then
				place(makeEntry("bag"..cx..":"..cy, { "Sac à dos" }, nil, raw), bx + cx*(size+3), y + cy*(size+3), iw*(size+3)-3, ih*(size+3)-3)
			end
		end
		return
	end
	local col = (w - gap*4) / 5
	local core = floor((h - gap*2) * 0.63)
	local upper = floor((core - gap) * 0.43)
	local lower = core - upper - gap
	local row = (h - core - gap*2) / 2
	local function cx(index) return x + (index - 1) * (col + gap) end
	local entries = self.entries
	place(entries["Weapon 1"], x, y, col, core)
	place(entries["Weapon 2"], cx(5), y, col, core)
	for i, key in ipairs({ "Ring 1", "Helmet", "Ring 2" }) do place(entries[key], cx(i + 1), y, col, upper) end
	for i, key in ipairs({ "Gloves", "Body Armour", "Boots" }) do place(entries[key], cx(i + 1), y + upper + gap, col, lower) end
	local middle = entries["Ring 3"].filled and { "Amulet", "Belt", "Ring 3" } or { "Amulet", "Belt" }
	local span = (w + gap) / #middle
	y = y + core + gap
	for i, key in ipairs(middle) do place(entries[key], x + (i - 1)*span, y, span - gap, row) end
	y = y + row + gap
	for i, key in ipairs({ "Flask 1", "Charm 1", "Charm 2", "Charm 3", "Flask 2" }) do place(entries[key], cx(i), y, col, row) end
end

function equipment:Describe(entry)
	local raw, item = entry.raw, entry.item
	local result = { }
	local function add(value, colour)
		for row in clean(value):gmatch("[^\r\n]+") do
			row = row:match("^%s*(.-)%s*$")
			if row ~= "" then result[#result + 1] = { row, colour or ui.text } end
		end
	end
	if raw then
		if raw.ilvl then add("Niveau d'objet  "..raw.ilvl, ui.muted) end
		for _, group in ipairs({ "properties", "requirements", "grantedSkills" }) do
			local colour = group == "properties" and ui.text or group == "grantedSkills" and ui.accent or ui.muted
			for _, prop in ipairs(raw[group] or { }) do
				if type(prop) == "table" then
					local values = { }
					for _, pair in ipairs(prop.values or { }) do
						if type(pair) == "table" and pair[1] then table.insert(values, tostring(pair[1])) end
					end
					add((prop.name or prop.description or "").."  "..table.concat(values, " / "), colour)
				else
					add(prop, colour)
				end
			end
		end
		for _, group in ipairs({ "enchantMods", "runeMods", "implicitMods", "fracturedMods", "explicitMods", "craftedMods", "mutatedMods", "desecratedMods" }) do
			for _, value in ipairs(raw[group] or { }) do
				-- PoE 2 sends both plain strings and { description, flags } modifiers.
				local flags = type(value) == "table" and (type(value.flags) == "table" and value.flags or value)
				local colour = group == "runeMods" and ui.accent
					or (group == "fracturedMods" or flags and flags.fractured) and gold
					or (group == "craftedMods" or flags and flags.crafted) and "^xABEBFF"
					or (group == "mutatedMods" or flags and flags.mutated) and "^xF69ADB"
					or (group == "desecratedMods" or flags and flags.desecrated) and "^xD2A9FF"
				add(flags and value.description or value, colour or "^xB3C4FF")
			end
		end
		for _, socket in ipairs(raw.socketedItems or { }) do add(socket.typeLine or socket.name, ui.accent) end
		if raw.corrupted then add("Corrupted", "^xFF7380") end
		if raw.identified == false then add("Unidentified", "^xFF7380") end
	elseif item and item.raw then
		for lineText in item.raw:gmatch("[^\r\n]+") do
			local value = lineText:gsub("{.-}", "")
			if not value:match("^Rarity:") and not value:match("^Implicits:") and not value:match("^Unique ID:")
				and not value:match("^Item Class:") and value ~= entry.name and value ~= entry.base and not value:find("^%-%-") then
				add(value, value:find(":") and ui.muted or "^xB3C4FF")
			end
		end
	end
	return result
end

function equipment:DrawSlot(box, hovered, selected)
	local x, y, w, h = box.x, box.y, box.w, box.h
	local tint = selected and ui.accent or hovered and gold or box.filled and box.colour or line
	fill(tint, x, y, w, h)
	fill(selected and "^x133737" or hovered and ui.button or box.filled and ui.panel or well, x + 1, y + 1, w - 2, h - 2)
	if box.filled then
		for _, edge in ipairs({x + 2, x + w - 12}) do
			fill(tint, edge, y + 2, 10, 1)
			fill(tint, edge, y + h - 3, 10, 1)
		end
	end
	if self.bag then
		if not drawArt(box, x + 4, y + 4, w - 8, h - 8) then label(x + 2, y + h/2 - 7, 14, tint, box.name, w - 4, true, true) end
		return
	end
	local slotColour = box.filled and ui.text or ui.disabled
	if w > 180 and h < 115 then
		local side = min(68, h - 12)
		drawArt(box, x + 10, y + 6, side, h - 12)
		label(x + side + 20, y + h/2 - (box.filled and 19 or 8), 16, slotColour, box.label, w - side - 28, true)
		if box.filled then label(x + side + 20, y + h/2 + 2, 16, box.colour, box.name, w - side - 28) end
	else
		local size = w < 108 and 14 or 16
		local caption = box.filled and h >= 89
		local bottom = caption and 27 or 6
		label(x + 4, y + 6, size, slotColour, box.label, w - 8, true, true)
		drawArt(box, x + 8, y + size + 8, w - 16, h - bottom - size - 8)
		if caption then label(x + 5, y + h - 23, size, box.colour, box.name, w - 10, false, true) end
	end
end

function equipment:DrawDetails(box, wheel, mouseX, mouseY)
	local area = self.detail
	local x, y, w, h = area.x, area.y, area.w, area.h
	fill(ui.panel, x, y, w, h)
	local heading = box and box.label or "Détails"
	label(x + 18, y + 15, 21, ui.text, heading, w - 160, true)
	if not self.narrow and box and box.filled then
		local names = { NORMAL = "Normal", MAGIC = "Magique", RARE = "Rare", UNIQUE = "Unique" }
		label(x + w - 114, y + 17, 16, box.colour, names[box.rarity] or "", 95, true, true)
	end
	fill(line, x + 16, y + 51, w - 32, 1)
	if not box or not box.filled then
		local empty = box and "Emplacement vide" or "Aucun objet équipé"
		label(x + 18, y + h/2 - 30, 21, ui.text, empty, w - 36, true, true)
		label(x + 18, y + h/2 + 4, 16, ui.muted, "Importe ton personnage pour afficher ses objets.", w - 36, false, true)
		return
	end
	local hero = min(146, floor(h * 0.26))
	fill(well, x + 16, y + 65, hero - 20, hero - 20)
	drawArt(box, x + 20, y + 69, hero - 28, hero - 28)
	local left, available = x + hero + 11, w - hero - 27
	local titleSize = available >= 260 and 22 or 18
	local titleLines = main:WrapString(text.plain(box.name), titleSize + 2, available)
	local rows = min(#titleLines, 2)
	local top = y + 55 + (hero - rows * (titleSize + 4) - (box.base ~= "" and 22 or 0)) / 2
	for row = 1, rows do
		label(left, top, titleSize, box.colour, titleLines[row], available, true)
		top = top + titleSize + 4
	end
	if box.base ~= "" then label(left, top + 2, 16, ui.muted, box.base, available) end
	y, h = y + hero + 59, h - hero - 75
	fill(line, x + 16, y, w - 32, 1)
	local font = w > 430 and 18 or 16
	local lines = { }
	for _, stat in ipairs(self:Describe(box)) do
		for _, str in ipairs(main:WrapString(text.plain(stat[1]), font, w - 52)) do
			lines[#lines + 1] = { str, stat[2] }
		end
	end
	local step, capacity = font + 7, floor((h - 12) / (font + 7))
	local limit = max(0, #lines - capacity)
	if over(area, mouseX, mouseY) then self.scroll = self.scroll + wheel * 3 end
	self.scroll = max(0, min(self.scroll, limit))
	for i = 1, capacity do
		local stat = lines[self.scroll + i]
		if not stat then break end
		label(x + 20, y + 12 + (i - 1) * step, font, stat[2], stat[1], w - 46)
	end
	if limit > 0 then
		local length = max(15, (h - 14) * capacity / #lines)
		fill(line, x + w - 14, y + 10, 4, h - 14)
		fill(ui.accent, x + w - 14, y + 10 + self.scroll * (h - 14 - length) / limit, 4, length)
	end
end

function equipment:DrawTooltip(box, vp)
	if not box.filled then return end
	local tooltip = self.tooltip
	if tooltip:CheckForUpdate(box.key, box.raw, box.item, self.build.outputRevision, vp.width) then
		tooltip.maxWidth = min(424, vp.width - 80)
		tooltip.tooltipHeader = box.rarity
		tooltip.center = true
		tooltip:AddLine(20, box.colour..text.plain(box.name), "FONTIN")
		if box.base ~= "" then tooltip:AddLine(16, box.colour..text.plain(box.base)) end
		tooltip:AddSeparator(12)
		local lines = self:Describe(box)
		for i = 1, min(5, #lines) do tooltip:AddLine(16, lines[i][2]..text.plain(lines[i][1])) end
		tooltip:AddSeparator(8)
		tooltip:AddLine(14, ui.accent..text.plain("Cliquer pour voir les détails"))
	end
	SetDrawLayer(nil, 90)
	tooltip:Draw(box.x, box.y, box.w, box.h, vp)
	SetDrawLayer(nil, 0)
end

local function drawStats(output, vp)
	local stats = {
		{ "Vie", "Life", "^xFA8085" }, { "Bouclier", "EnergyShield", "^x9BD5F6" },
		{ "Feu", "FireResist", "^xFF9861" }, { "Froid", "ColdResist", "^x71C4FF" },
		{ "Foudre", "LightningResist", "^xFFDA74" }, { "Chaos", "ChaosResist", "^xD3A5FF" },
	}
	local span = vp.width / #stats
	fill(ui.panel, vp.x, vp.y, vp.width, 45)
	for index, stat in ipairs(stats) do
		local x = vp.x + (index - 1) * span
		if index > 1 then fill(line, x, vp.y + 9, 1, 27) end
		local current = output[stat[2]]
		local value = current and tostring(floor(current))..(index > 2 and "%" or "") or "-"
		if span >= 132 then
			label(x + 5, vp.y + 13, 17, stat[3], stat[1].."  "..value, span - 10, true, true)
		else
			label(x + 2, vp.y + 3, 14, ui.muted, stat[1], span - 4, false, true)
			label(x + 2, vp.y + 21, 17, stat[3], value, span - 4, true, true)
		end
	end
end

function equipment:Draw(viewPort, inputEvents)
	local vp = viewPort
	local output = self.build.calcsTab and self.build.calcsTab.mainOutput
	if output and vp.height >= 436 then
		local width = min(1710, vp.width - 24)
		drawStats(output, { x = floor(vp.x + (vp.width - width) / 2), y = vp.y + 4, width = width })
		vp = { x = vp.x, y = vp.y + 52, width = vp.width, height = vp.height - 52 }
	end
	self:ReadItems()
	self:Layout(vp)
	local mx, my = GetCursorPos()
	local clicked, wheel = false, 0
	if not main.popups[1] then
		for id, event in ipairs(inputEvents) do
			if event.type == "KeyDown" then
				if event.key == "LEFTBUTTON" then clicked = true end
				if event.key == "WHEELDOWN" then wheel = 1 elseif event.key == "WHEELUP" then wheel = -1 end
				if event.key == "ESCAPE" and self.narrow and self.showDetails then
					self.showDetails = false
					inputEvents[id] = nil
					self:Layout(vp)
				end
			end
		end
	end
	if clicked then
		for key, button in pairs(self.buttons) do
			if over(button, mx, my) then
				if key == "back" then self.showDetails = false
				elseif key == "bag" then self.bag = not self.bag
				else self.weaponSet, self.bag = key, false end
				self.selected, self.scroll = nil, 0
				self:ReadItems()
				self:Layout(vp)
				clicked = false
				break
			end
		end
	end
	local active, hover, first
	local board = self.board
	for _, box in ipairs(self.boxes) do
		if box.filled and not first then first = box end
		if box.key == self.selected then active = box end
	end
	active = active or first
	if not self.narrow or not self.showDetails then
		fill(ui.panel, board.x, board.y, board.w, board.h)
		label(board.x + 16, board.y + 15, 22, ui.text, self.bag and "Sac à dos" or "Équipement", self.titleWidth, true)
		if self.grid then
			local g = self.grid
			for row = 0, 4 do
				for column = 0, 11 do fill(well, g.x + column * (g.size + 3), g.y + row * (g.size + 3), g.size, g.size) end
			end
		end
		for _, box in ipairs(self.boxes) do
			if over(box, mx, my) and not main.popups[1] then hover = box end
		end
		if clicked and hover and hover.filled then
			self.selected, self.scroll, active = hover.key, 0, hover
			self.showDetails = self.narrow
		end
		for _, box in ipairs(self.boxes) do self:DrawSlot(box, box == hover, not self.narrow and box == active) end
		local footer = self.inventory and "Clique sur un objet pour voir ses détails." or "Sac à dos indisponible sur l’API PoE 2"
		label(board.x + 16, board.y + board.h - 28, 15, ui.muted, footer, board.w - 32)
		if self.narrow and self.showDetails then self:Layout(vp) end
	end
	if not self.narrow or self.showDetails then self:DrawDetails(active, wheel, mx, my) end
	for _, button in pairs(self.buttons) do
		local hot = over(button, mx, my)
		ui.control(button.x, button.y, button.w, button.h, true, hot, button.active, nil, ui.button)
		label(button.x + 2, button.y + 7, 16, button.active and ui.accent or ui.text, button.title, button.w - 4, true, true)
	end
	if hover and not clicked and (self.narrow or hover ~= active) then self:DrawTooltip(hover, vp) end
end

return equipment
