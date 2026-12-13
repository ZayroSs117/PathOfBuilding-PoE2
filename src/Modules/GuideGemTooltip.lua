-- Hover cards common to the equipped gems, guide and advanced coach.
local details = LoadModule("Modules/GuideGemDetails")
local summaries = LoadModule("Modules/GuideGemSummary")
local guideText = LoadModule("Modules/GuideText")
local ui = main.ui
local tip = { }
local floor, max, min = math.floor, math.max, math.min
local gold = "^xFFE1A6"
local colours = { effect = gold, requirement = "^xAFC5FF", meta = ui.muted, target = ui.accent, description = ui.text }

local function rect(x, y, w, h, colour)
	SetDrawColor(colour)
	ui.fill(x, y, w, h)
end

local function label(x, y, size, value, colour, bold)
	SetDrawColor(colour)
	guideText.draw(x, y, "LEFT", size, bold and "VAR BOLD" or "VAR", value)
end

local function layout(row, width, height)
	local raw = row.rawGem
	if not raw and not row.support then
		raw = { level = row.currentLevel or row.level, quality = row.quality }
	end
	local blocks = details.lines(row.name, raw, row.support and row.skill, row.parentLevel)
	local lines = { }
	local size = height < 530 and 15 or 17
	local function wrap(value, kind)
		local line = ""
		for word in value:gsub("%^", ""):gmatch("%S+") do
			local nextLine = line == "" and word or line.." "..word
			if line ~= "" and DrawStringWidth(size, "VAR", guideText.plain(nextLine)) > width - 46 then
				lines[#lines + 1] = { text = line, kind = kind }
				line = word
			else
				line = nextLine
			end
		end
		if line ~= "" then lines[#lines + 1] = { text = line, kind = kind } end
	end
	local meta = { }
	local function flush()
		if #meta > 0 then wrap(table.concat(meta, "    ·    "), "meta") end
		meta = { }
	end
	if summaries[row.name] then wrap(summaries[row.name], "description") end
	for _, block in ipairs(blocks) do
		if block.kind == "meta" then
			meta[#meta + 1] = block.text
		elseif block.kind == "target" then
			if block.text:find("do not match", 1, true) then
				flush()
				wrap("Vérifie la compatibilité avec "..row.skill.." dans le jeu.", "requirement")
			end
		else
			flush()
			wrap(block.text, block.kind)
		end
	end
	flush()
	local step = size + 6
	local overflow = #lines * step + 94 > height
	local capacity = min(#lines, max(1, floor((height - (overflow and 122 or 94)) / step)))
	return {
		row = row, lines = lines, width = width, height = (overflow and 122 or 94) + capacity * step,
		available = height, capacity = capacity, step = step, size = size, scroll = 0, limit = #lines - capacity,
	}
end

-- Preserve the list scroll unless the player explicitly scrolls a long card.
function tip.scroll(tab, down)
	local card = tab.gemCard
	if not card or card.limit == 0 or not IsKeyDown("CTRL") then return false end
	card.scroll = min(card.limit, max(0, card.scroll + (down and 3 or -3)))
	return true
end

function tip.draw(tab, view, art, text)
	local anchor = tab.gemHover
	if not anchor or main.popups[1] then tab.gemCard = nil return end
	local row = anchor.row
	local width, height = min(495, view.width - 18), view.height - 16
	if width < 220 or height < 156 then tab.gemCard = nil return end
	local card = tab.gemCard
	if not card or card.row ~= row or card.width ~= width or card.available ~= height then
		card = layout(row, width, height)
		tab.gemCard = card
	end
	local mx, my = GetCursorPos()
	local right = view.x + view.width
	local x
	if anchor.x + anchor.width + width + 10 <= right then
		x = anchor.x + anchor.width + 2
	elseif anchor.x - width - 12 >= view.x then
		x = anchor.x - width - 10
	else
		x = mx + 20 + width <= right and mx + 18 or mx - width - 18
	end
	x = floor(min(right - width - 7, max(view.x + 7, x)))
	local y = floor(max(view.y + 8, min(view.y + view.height - card.height - 8, anchor.y - 7)))
	if mx >= x and mx < x + width then
		if my + 24 + card.height <= view.y + view.height then y = my + 16
		elseif my - 24 - card.height >= view.y then y = my - 16 - card.height end
	end
	card.x, card.y = x, y
	SetDrawLayer(9, 80)
	rect(x + 4, y + 5, width, card.height, "^x070D14")
	rect(x, y, width, card.height, "^x46747D")
	rect(x + 1, y + 1, width - 2, card.height - 2, "^x0E1928")
	rect(x + 1, y + 1, width - 2, 67, "^x1C3241")
	rect(x, y, 3, 68, ui.accent)
	art.draw(row, tab.icons, x + 13, y + 9, 50)
	text(x + 76, y + 9, 21, ui.text, row.name, width - 88, true)
	local level = row.currentLevel or row.level
	local planned = row.status and row.status ~= "matched"
	local subtitle = row.support and ((planned and "Soutien prévu pour " or "Soutien de ")..row.skill)
		or (planned and "Objectif du guide" or "Compétence")..(level and ("   ·   Niv. "..level) or "")
	text(x + 76, y + 37, 16, ui.accent, subtitle, width - 88)
	for index = 1, card.capacity do
		local item = card.lines[index + card.scroll]
		local top = y + 80 + (index - 1) * card.step
		if item.kind == "effect" then rect(x + 12, top + 2, 2, card.size - 3, gold) end
		text(x + 21, top, card.size, colours[item.kind] or ui.text, item.text, width - 41)
	end
	if card.limit > 0 then
		local top = y + card.height - 33
		rect(x + 12, top, width - 24, 1, ui.divider)
		label(x + 18, top + 8, 14, "Ctrl + molette", ui.accent)
		text(x + width - 18, top + 8, 14, ui.muted, (card.scroll+1).."–"..(card.scroll+card.capacity).." / "..#card.lines, nil, false, "RIGHT_X")
	end
	SetDrawColor(1, 1, 1)
	SetDrawLayer(0, 0)
end

return tip
