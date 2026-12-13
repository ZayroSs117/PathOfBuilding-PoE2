-- Cache only public PNG artwork. Never attach account headers or use a
-- character/item identifier as a filename. Limit concurrent CDN requests.
local art, cache, downloads = { }, { }, 0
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

function art.get(id, url)
	if not main.userPath then return end
	if cache.root ~= main.userPath then
		cache = { root = main.userPath, folder = main.userPath.."EquipmentIcons", refs = { }, urls = { }, images = { } }
	end
	local ref = reference(id)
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

-- Only use local, validated images already seen by the public guide reader.
-- The reader can finish after the first frame, so retry misses occasionally.
local guides = { }
function art.guide(slug)
	if type(slug) ~= "string" or #slug > 96 or not slug:match("^[a-z0-9][a-z0-9%-]*$") then return end
	if slug == "con" or slug == "aux" or slug == "nul" or slug == "prn" or slug:match("^com%d$") or slug:match("^lpt%d$") then return end
	local entry = guides[slug]
	if entry and (entry.image or GetTime() < entry.retry) then return entry.image end
	local root = GetScriptPath and GetScriptPath()
	if not root then return end
	local path = root.."/../tools/GuideReader/bin/Release/net10.0-windows/GemIcons/"..slug..".png"
	entry = { retry = GetTime() + 5000 }
	guides[slug] = entry
	if validPNG(read(path, maxBytes)) then entry.image = loadArtwork(path) end
	return entry.image
end

art.loadImage = loadImage
return art
