-- Render the guide beneath the node art and above the native connectors.
-- Leave PoB's shared connector data and the player's allocation untouched.
local links = { }
local missing, matched, gold, outline = "^xFF3038", "^x36F4D6", "^xFFD352", "^x080D16"
local sqrt, atan2, cos, sin = math.sqrt, math.atan2, math.cos, math.sin

local function colour(guide, a, b, startId)
	if not a or not b or a.ascendancyName ~= guide.ascendancy or b.ascendancyName ~= guide.ascendancy then return end
	if not guide.ascendancy and (a.isAscendancyStart or b.isAscendancyStart) then return end
	if a.id ~= startId and not guide.missing[a.id] and not guide.matched[a.id] then return end
	if b.id ~= startId and not guide.missing[b.id] and not guide.matched[b.id] then return end
	if guide.guideOnly then return gold end
	if guide.missing[a.id] or guide.missing[b.id] then return missing end
	return matched
end

local function line(x1, y1, x2, y2, width)
	local dx, dy = x2 - x1, y2 - y1
	local length = sqrt(dx * dx + dy * dy)
	if length == 0 then return end
	local nx, ny = -dy * width / length, dx * width / length
	DrawImageQuad(nil, x1 + nx, y1 + ny, x1 - nx, y1 - ny, x2 - nx, y2 - ny, x2 + nx, y2 + ny)
end

-- BuildArc clips a textured kite. Its first vertex is the orbit centre
-- and the two neighbouring corners point along the arc's boundary radii.
-- This also handles mirrored halves of an arc wider than 90 degrees.
local function arc(c, x1, y1, width)
	local cx, cy = c[1], c[2]
	local radius = sqrt((x1 - cx)^2 + (y1 - cy)^2)
	local ux, uy = c[3] - cx, c[4] - cy
	local vx, vy = c[7] - cx, c[8] - cy
	local length = sqrt(ux * ux + uy * uy)
	if radius == 0 or length == 0 then return end
	local sweep = atan2(ux * vy - uy * vx, ux * vx + uy * vy)
	-- Keep the maximum deviation from a circle below a quarter pixel.
	local count = math.max(1, math.ceil(math.abs(sweep) * sqrt((radius + width) / 2)))
	local cs, sn = cos(sweep / count), sin(sweep / count)
	local outer, inner = radius + width, math.max(0, radius - width)
	ux, uy = ux / length, uy / length
	for _ = 1, count do
		vx, vy = ux * cs - uy * sn, ux * sn + uy * cs
		DrawImageQuad(nil, cx + ux * inner, cy + uy * inner, cx + ux * outer, cy + uy * outer,
			cx + vx * outer, cy + vy * outer, cx + vx * inner, cy + vy * inner)
		ux, uy = vx, vy
	end
end

local function stroke(connector, x1, y1, x2, y2, width)
	if not connector or connector.type == "LineConnector" then
		line(x1, y1, x2, y2, width)
	else
		arc(connector.c, x1, y1, width)
	end
end

function links.draw(viewer, build, guide, treeToScreen, scale)
	local spec = build.spec
	local startId = guide.startId or spec.curClass.startNodeId
	local width = math.max(1.9, math.min(4, scale * spec.tree.scaleImage * 10))
	local function draw(a, b, connector)
		local tint = colour(guide, a, b, startId)
		if not tint then return end
		local x1, y1 = treeToScreen(a.x, a.y)
		local x2, y2 = treeToScreen(b.x, b.y)
		SetDrawLayer(nil, 21)
		SetDrawColor(outline)
		stroke(connector, x1, y1, x2, y2, width + 1.25)
		SetDrawLayer(nil, 22)
		SetDrawColor(tint)
		stroke(connector, x1, y1, x2, y2, width)
	end

	-- Reuse PoB's visible queue so hidden variants, locked passives and
	-- connections outside the viewport stay hidden in the guide as well.
	for _, queue in pairs(viewer.connectorQueue) do
		for i = 1, queue.n do
			local connector = queue[i]
			if not connector.ascendancyName or guide.ascendancy then
				draw(spec.nodes[connector.nodeId1], spec.nodes[connector.nodeId2], connector)
			end
		end
	end

	-- Class starts are part of the background art, not the connector queue.
	local start = spec.nodes[startId]
	if start and not guide.ascendancy then
		for _, other in ipairs(start.linked) do
			if (not other.variantRequirement or spec:IsNodeVariantVisible(other))
				and (not other.unlockConstraint or viewer:checkUnlockConstraints(build, other)) then
				draw(start, other)
			end
		end
	end
	SetDrawColor(1, 1, 1)
	SetDrawLayer(nil, 20)
end

return links
