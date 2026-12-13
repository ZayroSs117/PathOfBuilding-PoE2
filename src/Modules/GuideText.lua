-- The stock SimpleGraphic bitmap fonts print Unicode code points in brackets.
-- Keep the source strings in UTF-8 for copying, matching and the local model.
local text = { }
local glyphs = {
	["à"]="a", ["â"]="a", ["ä"]="a", ["ç"]="c", ["é"]="e", ["è"]="e", ["ê"]="e", ["ë"]="e",
	["î"]="i", ["ï"]="i", ["ô"]="o", ["ö"]="o", ["ù"]="u", ["û"]="u", ["ü"]="u", ["ÿ"]="y",
	["À"]="A", ["Â"]="A", ["É"]="E", ["È"]="E", ["Ê"]="E", ["Ç"]="C", ["Ô"]="O",
	["Œ"]="OE", ["œ"]="oe", ["’"]="'", ["‘"]="'", ["“"]='"', ["”"]='"', ["«"]='"', ["»"]='"',
	[" "]=" ", [" "]=" ", ["…"]="...", ["·"]="/", ["•"]="/", ["–"]="-", ["—"]="-", ["→"]="->",
}
local codepoint = "[\194-\244][\128-\191]*"
-- main.unicode indicates that the input layer supports UTF-8. The renderer
-- can still use the old bitmap fonts, so check the width of an accented glyph.
local nativeAccents = DrawStringWidth(18, "VAR", "é") <= DrawStringWidth(18, "VAR", "ee")

function text.plain(str)
	if nativeAccents then return str end
	return (str:gsub(codepoint, function(ch) return glyphs[ch] or "?" end))
end

local function stroke(x1, y1, x2, y2, thickness)
	DrawImageQuad(nil, x1, y1, x2, y2, x2 + thickness, y2, x1 + thickness, y1)
end

-- Draw the marks above the lowercase x-height or the uppercase cap height.
function text.draw(x, y, align, size, font, str)
	local label = text.plain(str)
	DrawString(x, y, align, size, font, label)
	if str == label then return end
	if align == "RIGHT_X" then x = x - DrawStringWidth(size, font, label) end
	local delta = 0
	for index, ch in str:gmatch("()("..codepoint..")") do
		local letter = glyphs[ch] or "?"
		if #letter == 1 and letter:match("%a") then
			local left = x + DrawStringWidth(size, font, label:sub(1, index - delta - 1))
			local mid = left + DrawStringWidth(size, font, letter) / 2
			local top = y + size * (letter:match("%u") and -0.02 or 0.13)
			local r = math.max(1, size * 0.07)
			if ch == "ç" or ch == "Ç" then
				stroke(mid, y + size * 0.82, mid - r, y + size * 0.97, r)
			elseif ch == "é" or ch == "É" then
				stroke(mid + r, top, mid - r, top + r * 1.65, r)
			elseif ("àèùÀÈ"):find(ch, 1, true) then
				stroke(mid - r * 1.5, top, mid + r * 0.5, top + r * 1.65, r)
			elseif ("ëïäöüÿ"):find(ch, 1, true) then
				DrawImage(nil, mid - r * 2, top, r, r)
				DrawImage(nil, mid + r, top, r, r)
			else
				stroke(mid - r * 2, top + r * 1.5, mid - r / 2, top, r)
				stroke(mid - r / 2, top, mid + r, top + r * 1.5, r)
			end
		end
		delta = delta + #ch - #letter
	end
end

return text
