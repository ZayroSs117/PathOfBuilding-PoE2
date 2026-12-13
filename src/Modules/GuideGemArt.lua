local art = { }
local artwork = LoadModule("Modules/ItemArtwork")

-- Shadow, table, deep bevel, half-tone, body, reflected light, highlight.
local ruby     = { "^x230C1B", "^x660F30", "^x8E0C30", "^xCA1740", "^xFF3C56", "^xFF7880", "^xFFD2C0" }
local emerald  = { "^x051D1B", "^x034637", "^x00664D", "^x009A70", "^x1DDB94", "^x6DFFC7", "^xCAFFE2" }
local sapphire = { "^x080E29", "^x102B6B", "^x183F97", "^x205ECC", "^x3794FF", "^x7BCBFF", "^xD3F2FF" }
local silver   = { "^x121826", "^x303951", "^x465574", "^x697F9F", "^xA1B4D2", "^xD0DFF5", "^xF3F8FF" }

local function palette(gem)
	if gem then
		local str, dex, int = tonumber(gem.reqStr) or 0, tonumber(gem.reqDex) or 0, tonumber(gem.reqInt) or 0
		if str > dex and str > int then return ruby end
		if dex > str and dex > int then return emerald end
		if int > str and int > dex then return sapphire end
	end
	return silver
end

-- Clockwise faces of an octagonal cut, lit from the upper left. The first
-- column is the shade. Repeated vertices make triangles in SimpleGraphic.
local faces = {
	-- Dark rim and inset table
	{ 1, 10,1, 26,1, 35,10, 1,10 },
	{ 1, 1,10, 35,10, 35,25, 1,25 },
	{ 1, 1,25, 35,25, 25,35, 11,35 },
	{ 2, 2,11, 34,11, 34,24, 2,24 },
	{ 2, 11,2, 25,2, 34,11, 2,11 },
	{ 2, 2,24, 34,24, 24,33, 12,33 },
	-- Crown and shoulder facets
	{ 6, 11,2, 25,2, 23,9, 13,9 },
	{ 7, 11,2, 25,2, 13,9, 13,9 },
	{ 5, 25,2, 34,11, 27,13, 23,9 },
	{ 4, 25,2, 34,11, 34,11, 23,9 },
	{ 3, 34,11, 34,24, 27,23, 27,13 },
	{ 5, 34,11, 34,24, 27,23, 27,23 },
	-- Light reflected from the lower edges
	{ 4, 34,24, 24,33, 23,27, 27,23 },
	{ 6, 34,24, 24,33, 27,23, 27,23 },
	{ 3, 24,33, 12,33, 13,27, 23,27 },
	{ 5, 24,33, 12,33, 13,27, 13,27 },
	{ 4, 12,33, 2,24, 9,23, 13,27 },
	{ 6, 12,33, 2,24, 9,23, 9,23 },
	{ 5, 2,24, 2,11, 9,13, 9,23 },
	{ 6, 2,24, 2,11, 9,13, 9,13 },
	{ 5, 2,11, 11,2, 13,9, 9,13 },
	{ 6, 2,11, 11,2, 13,9, 13,9 },
	-- Small glint where the two brightest facets meet
	{ 7, 8,3, 9,8, 8,14, 7,8 },
	{ 7, 3,8, 8,7, 14,8, 8,9 },
}

function art.drawSupport(gem, tier, left, top, size)
	local colours, scale = palette(gem), size / 36
	for _, face in ipairs(faces) do
		SetDrawColor(colours[face[1]])
		DrawImageQuad(nil,
			left + face[2] * scale, top + face[3] * scale, left + face[4] * scale, top + face[5] * scale,
			left + face[6] * scale, top + face[7] * scale, left + face[8] * scale, top + face[9] * scale)
	end
	tier = tonumber(tier)
	if tier and tier > 0 then
		local label = tostring(tier)
		local fontSize = math.floor((tier < 10 and 18 or 14) * scale + 0.5)
		local x, y = left + size / 2, top + (size - fontSize) / 2
		SetDrawColor(colours[1])
		DrawString(x, y + 1, "CENTER_X", fontSize, "VAR BOLD", label)
		SetDrawColor(1, 1, 1)
		DrawString(x, y, "CENTER_X", fontSize, "VAR BOLD", label)
	else
		SetDrawColor(1, 1, 1)
	end
end

-- Use the inventory icon, not the generic socket indicator or the
-- action-bar art. Names include the support rank and survive a restart.
function art.resolve(row, atlas)
	if not row.artKey then
		local name = row.name:lower()
		row.artKey = (row.support and "support:" or "skill:")..name
		row.artSlug = row.slug or (name == "frantic rapid attacks" and "rapid-attacks-iii")
			or name:gsub("'", ""):gsub("[^%w]+", "-")
		row.gemInfo = data.gems[data.gemForBaseName[name..(row.support and " support" or "")]]
	end
	local url = row.rawGem and row.rawGem.icon or row.iconURL
	local image = artwork.get(row.artKey, url)
	if image then return image, "inventory" end
	local guide = artwork.guide(row.artSlug)
	if guide then return guide, "guide" end
	local gem = row.gemInfo
	local icon = gem and gem.grantedEffect and atlas:GetSkillAsset(gem.grantedEffect.icon)
	if icon and icon.found then return icon, "atlas" end
end

function art.draw(row, atlas, x, y, size)
	local image, source = art.resolve(row, atlas)
	SetDrawColor(1, 1, 1)
	if source == "atlas" then
		DrawImage(image.handle, x, y, size, size, unpack(image))
	elseif image then
		local w, h = image:ImageSize()
		local ratio = math.min(size / w, size / h)
		DrawImage(image, x + (size-w*ratio)/2, y + (size-h*ratio)/2, w*ratio, h*ratio)
		local rank = row.rawGem and row.rawGem.iconTierText or row.support and row.name:match(" ([IV]+)$")
		if type(rank) == "string" and rank:match("^[IV]+$") and #rank <= 4 then
			local font = size > 44 and 16 or 13
			local width = math.max(font, DrawStringWidth(font, "VAR BOLD", rank) + 6)
			SetDrawColor("^x0A111C")
			DrawImage(nil, x + size - width, y + size - font, width, font + 1)
			SetDrawColor("^xFFE0A0")
			DrawString(x + size - width/2, y + size - font, "CENTER_X", font, "VAR BOLD", rank)
		end
	elseif row.support then
		art.drawSupport(row.gemInfo, row.tier, x, y, size)
	else
		SetDrawColor(main.ui.muted)
		DrawString(x + size/2, y + size/2 - 9, "CENTER_X", 18, "VAR BOLD", "A")
	end
	SetDrawColor(1, 1, 1)
	return source
end

return art
