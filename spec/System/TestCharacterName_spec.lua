describe("Native character name", function()
	local old, calls, strokes, scale, name
	local sample = "春風の剣士"
	local function draw(value, size, width)
		return name.draw(value, 20, 10, size or 22, "^xFFFFFF", width or 260)
	end

	before_each(function()
		old = { scale = _G.GetScreenScale, colour = _G.GetDrawColor, draw = _G.DrawImage }
		calls, strokes, scale = { }, { }, 1.5
		_G.GetScreenScale = function() return scale end
		_G.GetDrawColor = function() return 1, 1, 1 end
		_G.DrawImage = function(_, x, y, w, h)
			table.insert(strokes, { x = x, y = y, width = w, height = h })
		end
		name = LoadModule("Modules/CharacterName", function(value, pixels)
			table.insert(calls, { value, pixels })
			return { width = 90, height = 20, top = 3, runs = { [15] = { 0, 3, 10, 70, 22, 20 } } }
		end)
	end)

	after_each(function()
		_G.GetScreenScale, _G.GetDrawColor, _G.DrawImage = old.scale, old.colour, old.draw
	end)

	it("keeps the original UTF-8 name for the header and settings, caching by physical size", function()
		assert.is_true(draw(sample))
		assert.is_true(draw(sample, 21))
		assert.is_true(draw(sample))
		scale = 1
		assert.is_true(draw(sample))
		assert.is_true(draw("桜"))
		assert.are.same({ { sample, 33 }, { sample, 32 }, { sample, 22 }, { "桜", 22 } }, calls)
	end)

	it("fits antialiased strokes within the available space", function()
		assert.is_true(draw(sample, 22, 45))
		assert.are.equal(2, #strokes)
		for _, stroke in ipairs(strokes) do
			assert.is_true(stroke.x >= 20 and stroke.x + stroke.width <= 65)
			assert.is_true(stroke.y >= 10 and stroke.y + stroke.height <= 32)
		end
	end)

	it("leaves Latin names and invalid input to the standard label and tolerates missing font support", function()
		for _, value in ipairs({ "Duelist", "Étoile", sample.."\0", sample.."\n", sample:rep(14) }) do
			assert.is_false(draw(value))
		end
		assert.are.equal(0, #calls)
		name = LoadModule("Modules/CharacterName", function() error("Unavailable") end)
		assert.is_false(draw(sample))
		assert.are.equal(0, #strokes)
	end)
end)
