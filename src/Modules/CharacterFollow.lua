-- The follow target belongs to this installation, never to an exported build.
-- PoEAPI remains the sole owner of the authentication flow.
local json = require("dkjson")
local source = LoadModule("Modules/GuideSource")
local store = { }

local function interval(n)
	return n == 0 or n == 30 or n == 60
end

function store.validate(value)
	if type(value) ~= "table" or type(value.name) ~= "string" or not value.name:match("%S")
		or #value.name > 160 or value.name:find("[%c/\\?#]") or type(value.id) ~= "string"
		or #value.id ~= 64 or not value.id:match("^%x+$") or not interval(value.seconds) then return end
	local url = type(value.guideURL) == "string" and source.normaliseURL(value.guideURL)
	return {
		id = value.id, name = value.name, seconds = value.seconds,
		guideURL = url or source.defaultURL, guideSeconds = interval(value.guideSeconds) and value.guideSeconds or 60,
		stage = type(value.stage) == "string" and #value.stage <= 180 and value.stage or nil,
	}
end

local function read(path, limit)
	local file = io.open(path, "rb")
	if not file then return end
	local data = file:read(limit + 1)
	file:close()
	if data and #data <= limit then return data end
end

local function write(path, data)
	local file = io.open(path..".new", "wb")
	if not file then return false end
	local ok = file:write(data)
	if not file:close() or not ok then return false end
	-- Windows rename does not replace an existing file.
	os.remove(path..".bak")
	local previous = os.rename(path, path..".bak")
	if not os.rename(path..".new", path) then
		if previous then os.rename(path..".bak", path) end
		return false
	end
	os.remove(path..".bak")
	return true
end

function store.load(root)
	local path = root.."GuideCache/CharacterFollow.json"
	for _, file in ipairs({ path, path..".bak" }) do
		local data = read(file, 4096)
		local profile = data and store.validate(json.decode(data))
		if profile then return profile end
	end
end

function store.save(root, choice)
	local safe = store.validate(choice)
	if not safe then return false end
	MakeDir(root.."GuideCache")
	return write(root.."GuideCache/CharacterFollow.json", json.encode(safe))
end

local function cacheFile(root, id)
	return root.."GuideCache/Character-"..common.sha1(id)..".xml"
end

function store.startup(app, ignoreBuild)
	if ignoreBuild or not app.userPath or app.errorReadingSettings then return end
	local profile = store.load(app.userPath)
	app.followProfile = profile
	if not profile then return end
	-- Always restore a separate working copy. A command-line build, library
	-- file or imported link must never become the automatic import target.
	local path = cacheFile(app.userPath, profile.id)
	local xml = read(path, 16 * 1024 * 1024) or read(path..".bak", 16 * 1024 * 1024)
	if xml and not xml:find("</PathOfBuilding2>", 1, true) then xml = nil end
	app:SetMode("BUILD", false, "Mon personnage", xml or false, false, false, profile)
end

local function persist(build, profile)
	build.followSaveError = not store.save(main.userPath, profile)
	build.followRetryAt = build.followSaveError and GetTime() + 5000 or nil
end

function store.remember(build, event, choice)
	if event == "auth" or event == "mismatch" then return end
	local previous = main.followProfile
	if event == "stop" then
		if not previous or (choice and choice.id and choice.id ~= previous.id) then return end
		choice = { name = previous.name, id = previous.id, seconds = 0 }
	end
	local profile = store.validate(choice)
	if not profile or not main.userPath then return end
	if previous and previous.id == profile.id then
		profile.guideURL, profile.guideSeconds, profile.stage = previous.guideURL, previous.guideSeconds, previous.stage
		if event == "success" and previous.seconds == profile.seconds and previous.name == profile.name and not build.followSaveError then return end
	end
	main.followProfile = profile
	persist(build, profile)
end

function store.update(build)
	local profile = main.followProfile
	local refresh = build.importTab.characterRefresh
	if not profile or not main.userPath then return end
	if build.followRetryAt and GetTime() >= build.followRetryAt then persist(build, profile) end
	if (not refresh and not build.followSession) or (refresh and refresh.id ~= profile.id) then return end
	local guide = build.guideTab
	if guide.started and (guide.url == source.defaultURL or guide.trustedURL == guide.url) and not guide.autoGuidePending then
		local item = guide.controls.stage:GetSelValue()
		local stage = item and item.index and item.label or nil
		local interval = guide.desiredInterval or guide.interval
		if profile.guideURL ~= guide.url or profile.guideSeconds ~= interval or profile.stage ~= stage then
			profile.guideURL, profile.guideSeconds, profile.stage = guide.url, interval, stage
			-- A second window can have a newer character selection. Changing
			-- a guide in this window must not roll back that selection.
			local saved = store.load(main.userPath)
			if not saved or build.followSaveError or (saved.id == profile.id and saved.name == profile.name and saved.seconds == profile.seconds) then
				persist(build, profile)
			end
		end
	end
	if not build.followSession or not refresh or not refresh.snapshot or build.cachedSnapshot == refresh.snapshot then return end
	if build.followSnapshotRetryAt and GetTime() < build.followSnapshotRetryAt then return end
	local xml = build:SaveDB("code")
	if xml and write(cacheFile(main.userPath, profile.id), xml) then
		build.cachedSnapshot = refresh.snapshot
		build.followSnapshotRetryAt = nil
		build.cachedCharacterId = profile.id
		-- This working copy is already backed up. Avoid the normal development
		-- auto-save to ~~temp~~, which may contain a different, unsaved build.
		if build.home.active and not build.dbFileName then build:ResetModFlags() end
	else
		build.followSnapshotRetryAt = GetTime() + 5000
	end
end

return store
