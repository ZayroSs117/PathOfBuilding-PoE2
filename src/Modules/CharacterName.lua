-- SimpleGraphic's stock bitmap fonts have no Japanese glyphs. Rasterise a
-- character name locally with Windows' Japanese fonts, then cache the opaque
-- and antialiased runs in memory. No account data goes into a file or command.
local name = { }
local floor, min, max = math.floor, math.min, math.max

local function windowsRenderer()
	local ffi = require("ffi")
	ffi.cdef[[
		int __stdcall MultiByteToWideChar(unsigned int, unsigned long, const char*, int, uint16_t*, int);
		void* __stdcall CreateCompatibleDC(void*);
		int __stdcall DeleteDC(void*);
		void* __stdcall CreateFontW(int,int,int,int,int,unsigned long,unsigned long,unsigned long,
			unsigned long,unsigned long,unsigned long,unsigned long,unsigned long,const uint16_t*);
		void* __stdcall SelectObject(void*, void*);
		int __stdcall DeleteObject(void*);
		int __stdcall GetTextExtentPoint32W(void*, const uint16_t*, int, int32_t*);
		void* __stdcall CreateDIBSection(void*, const void*, unsigned int, void**, void*, unsigned long);
		unsigned long __stdcall SetBkColor(void*, unsigned long);
		unsigned long __stdcall SetTextColor(void*, unsigned long);
		int __stdcall TextOutW(void*, int, int, const uint16_t*, int);
		int __stdcall GdiFlush(void);
	]]
	local gdi = ffi.load("gdi32")
	local function wide(str)
		local out = ffi.new("uint16_t[?]", #str + 1)
		local length = ffi.C.MultiByteToWideChar(65001, 8, str, #str, out, #str)
		return out, length
	end
	local face = wide("Yu Gothic")
	return function(str, size)
		local chars, length = wide(str)
		if length == 0 then return end
		local dc = gdi.CreateCompatibleDC(nil)
		if dc == nil then return end
		local font, bitmap
		local function render()
			-- SHIFTJIS_CHARSET, ANTIALIASED_QUALITY, bold. Use grayscale
			-- antialiasing so the mask works on any background colour.
			font = gdi.CreateFontW(-size, 0, 0, 0, 700, 0, 0, 0, 128, 0, 0, 4, 0, face)
			if font == nil or gdi.SelectObject(dc, font) == nil then return end
			local extent = ffi.new("int32_t[2]")
			if gdi.GetTextExtentPoint32W(dc, chars, length, extent) == 0 then return end
			local w, h = extent[0] + 4, extent[1] + 4
			if w < 5 or w > 8192 or h < 5 or h > 180 then return end
			-- BITMAPINFOHEADER for a top-down 32-bit RGB surface, one plane.
			local header = ffi.new("int32_t[11]", { 40, w, -h, 0x00200001 })
			local bits = ffi.new("void*[1]")
			bitmap = gdi.CreateDIBSection(dc, header, 0, bits, nil, 0)
			if bitmap == nil or bits[0] == nil or gdi.SelectObject(dc, bitmap) == nil then return end
			local pixels = ffi.cast("uint8_t*", bits[0])
			ffi.fill(pixels, w * h * 4)
			gdi.SetBkColor(dc, 0)
			gdi.SetTextColor(dc, 0xFFFFFF)
			if gdi.TextOutW(dc, 2, 2, chars, length) == 0 or gdi.GdiFlush() == 0 then return end
			local runs, top, bottom = { }, h, -1
			for y = 0, h - 1 do
				local x = 0
				while x < w do
					local start, alpha = x, floor(pixels[(y*w+x)*4] / 17 + 0.5)
					repeat x = x + 1 until x == w or floor(pixels[(y*w+x)*4] / 17 + 0.5) ~= alpha
					if alpha > 0 then
						local row = runs[alpha] or { }
						row[#row+1], row[#row+2], row[#row+3] = start, y, x-start
						runs[alpha] = row
						top, bottom = min(y, top), max(y, bottom)
					end
				end
			end
			if bottom >= top then return { runs = runs, width = w, top = top, height = bottom - top + 1 } end
		end
		local ok, mask = pcall(render)
		gdi.DeleteDC(dc)
		if bitmap ~= nil then gdi.DeleteObject(bitmap) end
		if font ~= nil then gdi.DeleteObject(font) end
		if ok then return mask end
	end
end

local render = ... -- Optional mask provider for headless use.
local previous, masks
function name.draw(str, x, y, size, colour, width)
	if type(str) ~= "string" or not str:find("[\227-\244]") or #str > 192 or str:find("%c")
		or width <= 0 then return false end
	if render == nil then
		if not jit or jit.os ~= "Windows" then return false end
		local ok, result = pcall(windowsRenderer)
		render = ok and result or false
	end
	if not render then return false end
	if previous ~= str then previous, masks = str, { } end
	local scale = GetScreenScale()
	local pixels = min(96, max(10, floor(size * scale + 0.5)))
	if masks[pixels] == nil then
		local ok, mask = pcall(render, str, pixels)
		masks[pixels] = ok and mask or false
	end
	local mask = masks[pixels]
	if not mask then return false end
	local step = min(1 / scale, width / mask.width)
	y = y + (size - mask.height * step) / 2 - mask.top * step
	SetDrawColor(colour)
	local r, g, b = GetDrawColor()
	for opacity, row in pairs(mask.runs) do
		SetDrawColor(r, g, b, opacity / 15)
		for i = 1, #row, 3 do
			DrawImage(nil, x + row[i] * step, y + row[i+1] * step, row[i+2] * step, step)
		end
	end
	SetDrawColor(colour)
	return true
end

return name
