-- Focused mode for following one character. PoB's editors remain accessible
-- from the advanced button. The tree in this mode is a read-only preview.
local ui = main.ui
local text = LoadModule("Modules/GuideText")
local characterName = LoadModule("Modules/CharacterName")
local equipment = LoadModule("Classes/CharacterEquipment")
local follow = LoadModule("Modules/CharacterFollow")
local json = require("dkjson")
local utf8 = require("lua-utf8")
local Home = newClass("CharacterHome", "ControlHost")
local gold, red = "^xF1C580", "^xFF8984"
local floor, min, max = math.floor, math.min, math.max
local tabs = { { "gear", "Mon perso" }, { "passives", "Passifs" }, { "gems", "Gemmes" }, { "coach", "Coach" } }
local states = {
	starting = "Connexion en cours", syncing = "Actualisation en cours", waiting = "Nouvel essai prévu",
	auth = "Connexion requise", mismatch = "Vérifie le personnage", stopped = "Suivi en pause",
}

local function fill(colour, x, y, w, h)
	SetDrawColor(colour)
	ui.fill(x, y, w, h)
end

local function label(x, y, size, colour, str, width, bold)
	local font = bold and "VAR BOLD" or "VAR"
	str = tostring(str or ""):gsub("%^", "")
	if width and DrawStringWidth(size, font, text.plain(str)) > width then
		local length = utf8.len(str)
		repeat
			length = length - 1
			str = utf8.sub(str, 1, length)
		until length <= 0 or DrawStringWidth(size, font, text.plain(str).."…") <= width
		str = str.."…"
	end
	SetDrawColor(colour)
	text.draw(x, y, "LEFT", size, font, str)
end

local function displayName(x, y, size, str, width)
	if not characterName.draw(str, x, y, size, ui.text, width) then
		label(x, y, size, ui.text, str, width, true)
	end
end

local function place(button, x, y, w, h)
	button.x, button.y, button.width, button.height = floor(x), floor(y), floor(w), h
	button.shown = true
end

function Home:CharacterHome(build)
	self:ControlHost()
	self.build = build
	self.equipment = equipment.new(build)
	local c = self.controls
	local function button(key, title, action)
		c[key] = new("ButtonControl"):ButtonControl(nil, { 0, 0, 100, 30 }, title, action)
		c[key].fontSize = 17
	end
	for _, tab in ipairs(tabs) do
		local key = tab[1]
		button(key, tab[2], function() self:Open(key) end)
	end
	button("sync", "Suivi", function() self:Open("sync") end)
	button("advanced", text.plain("PoB avancé"), function() self:Close() end)
	button("list", "Liste", function() self.listOnly = not self.listOnly end)
	button("connect", "Connexion Path of Exile", function()
		local tab = build.importTab
		if not tab.authCheckPending then
			self.requestedLogin = true
			tab.controls.authenticateButton:Click()
		end
	end)
	button("choose", "Changer de personnage", function() self:ChooseCharacter() end)
	button("guide", "Changer de guide", function() build.guideTab:OpenSourcePopup() end)
	button("now", "Actualiser", function() build.guideTab:Fetch() end)
	button("minus", "-", function() main:StepInterfaceScale(-1) end)
	button("plus", "+", function() main:StepInterfaceScale(1) end)
	button("options", "Options", function() main:OpenOptionsPopup() end)
	local function frequency(key, action)
		c[key] = new("DropDownControl"):DropDownControl(nil, { 0, 0, 164, 28 }, {
			{ label = key == "rate" and "En pause" or "Manuel", seconds = 0 },
			{ label = "30 secondes", seconds = 30 }, { label = "60 secondes", seconds = 60 },
		}, function(_, item) action(item.seconds) end)
		c[key].ignoreClosedWheel = true
	end
	frequency("rate", function(seconds)
		local tab, profile = build.importTab, main.followProfile
		if seconds == 0 then
			if not tab.characterRefresh and build.followSession then follow.remember(build, "stop", profile) end
			tab:SetCharacterRefresh(0)
		elseif not tab:SetCharacterRefresh(seconds) then
			if profile and build.followSession then
				follow.remember(build, "start", { name = profile.name, id = profile.id, seconds = seconds })
				tab:ResumeCharacterRefresh({ name = profile.name, id = profile.id, seconds = seconds })
			else
				self:ChooseCharacter(seconds)
			end
		end
	end)
	frequency("guideRate", function(seconds) build.guideTab:SetFrequency(seconds, true) end)
	return self
end

function Home:Open(page)
	local build = self.build
	local guide = build.guideTab
	if not self.active then self.previousMode = build.viewMode end
	self:SelectControl()
	guide:SelectControl()
	guide.controls.stage.dropped, guide.controls.frequency.dropped = false, false
	build.treeTab.controls.guideStage.dropped = false
	self.controls.rate.dropped, self.controls.guideRate.dropped = false, false
	self.active, self.page = true, page
	build.viewMode = "GUIDE"
	if page == "passives" then
		self.listOnly = false
		guide.overlayEnabled = true
		guide.showPath = true
		build.treeTab:FitGuide()
	elseif page == "gems" then
		guide.showPath = false
	elseif page == "coach" then
		guide.showChat = true
	end
end

function Home:Close()
	self:SelectControl()
	self.active = false
	self.build.viewMode = self.previousMode or "TREE"
end

-- Use a separate picker so cancelling a change does not stop the old feed.
function Home:ChooseCharacter(seconds)
	local build, tab = self.build, self.build.importTab
	if self.loading or tab.characterRefreshPending or tab.authCheckPending then return end
	local function show(chars)
		local entries = { }
		for _, char in ipairs(chars or { }) do
			if not char.deleted and not char.expired and char.name and char.id then
				table.insert(entries, { char = char, label = char.name, detail = (char.class or "").."   /   Niv. "..(char.level or "?").."   /   "..(char.league or "") })
			end
		end
		if not entries[1] then self.problem = "Aucun personnage disponible. Vérifie ta connexion." return end
		local width = min(main.screenW - 40, 610)
		local pop = { }
		pop.pick = new("DropDownControl"):DropDownControl(nil, { 0, 33, width - 38, 28 }, entries)
		local refresh = tab.characterRefresh
		for i, entry in ipairs(entries) do
			if refresh and entry.char.id == refresh.id or not refresh and entry.char.current then pop.pick.selIndex = i end
		end
		local saved = build.followSession and main.followProfile
		local period = seconds or refresh and refresh.seconds or saved and saved.seconds > 0 and saved.seconds or 60
		pop.details = new("LabelControl"):LabelControl(nil, { 0, 78, 0, 16 },
			text.plain(build.followSession and "Le suivi reprendra sur ce personnage à chaque démarrage." or "Le suivi remplacera les objets, gemmes et passifs de ce build."))
		pop.start = new("ButtonControl"):ButtonControl(nil, { -80, 110, 150, 30 }, "Suivre / "..period.." s", function()
			local char = pop.pick:GetSelValue().char
			if tab.characterRefreshPending then return end
			tab.lastCharList = chars
			tab:BuildCharacterList(nil)
			for i, entry in ipairs(tab.controls.charSelect.list) do
				if entry.char.id == char.id then
					tab.controls.charSelect.selIndex = i
					tab.charImportMode = "SELECTCHAR"
					tab.controls.accountRealm:SelByValue("PoE2", "id")
					if tab:SetCharacterRefresh(period) then
						main:ClosePopup()
						self:Open("gear")
					end
					return
				end
			end
		end)
		pop.start.enabled = function() return not tab.characterRefreshPending end
		pop.cancel = new("ButtonControl"):ButtonControl(nil, { 80, 110, 140, 30 }, "Annuler", function() main:ClosePopup() end)
		main:OpenPopup(width, 158, "Choisir mon personnage", pop, "start", nil, "cancel")
	end
	if tab.lastCharList and #tab.lastCharList > 1 then show(tab.lastCharList) return end
	self.loading, self.problem = true, nil
	main.api:DownloadCharacterList("poe2", function(body, err, changed)
		if changed then tab:SaveApiSettings() end
		self.loading = false
		if build.home ~= self or main.newMode or not self.active then return end
		if err == main.api.ERROR_NO_AUTH then tab.charImportMode = "AUTHENTICATION" end
		local data = not err and type(body) == "string" and json.decode(body)
		if not data or type(data.characters) ~= "table" then
			self.problem = "Liste indisponible. Réessaie dans un instant."
		else
			show(data.characters)
		end
	end, true)
end

function Home:Status()
	local build = self.build
	local tab = build.importTab
	local refresh = tab.characterRefresh
	local profile = build.followSession and main.followProfile
	local cached = build.cachedCharacterId and (not refresh or refresh.id == build.cachedCharacterId)
	local name = refresh and refresh.name or profile and profile.name or build.buildName
	local status = states[tab.characterRefreshState] or "Build local"
	if tab.characterRefreshState == "ready" and refresh and refresh.checkedAt then
		status = "Actualisé à "..os.date("%H:%M:%S", refresh.checkedAt)
	elseif cached and (not refresh or not refresh.snapshot) then
		status = "Copie locale  ·  "..status
	end
	if build.followSnapshotRetryAt then status = "Copie locale indisponible" end
	if build.followSaveError then status = "Réglage non enregistré" end
	return name or "Mon personnage", status, cached
end

function Home:Layout(view)
	local c, tab = self.controls, self.build.importTab
	local w = view.width
	local narrow = w < 1080
	local top = narrow and 64 or 18
	local left = narrow and 14 or max(300, floor((w - 464) / 2))
	local width = narrow and min(134, floor((w - 28) / 4)) or 116
	for _, control in pairs(c) do control.shown = false end
	for i, entry in ipairs(tabs) do
		local button = c[entry[1]]
		place(button, left + (i - 1) * width, top, width - 6, 36)
		button.locked = self.page == entry[1]
	end
	local short = w < 660
	local right = w - (short and 217 or 295)
	place(c.sync, right, 18, short and 100 or 144, 34)
	c.sync.locked = self.page == "sync"
	local refresh = tab.characterRefresh
	c.sync.label = refresh and ("Suivi  /  "..refresh.seconds.." s") or (tab.charImportMode == "AUTHENTICATION" and "Connexion" or "Suivi")
	place(c.advanced, w - (short and 110 or 142), 18, short and 96 or 126, 34)
	c.advanced.label = text.plain(short and "Avancé" or "PoB avancé")
	local y = narrow and 112 or 74
	if self.page == "passives" and w < 1040 then
		c.list.label = self.listOnly and "Arbre" or "Liste"
		place(c.list, w - 105, y + 4, 88, 27)
		y = y + 38
	end
	self.top = y
	if self.page ~= "sync" then return end
	local guide = self.build.guideTab
	local compact = view.height - y < 473
	local cardWidth = min(850, w - 24)
	local x = floor((w - cardWidth) / 2)
	local base = y + (compact and 4 or 20)
	local gap = compact and 118 or 150
	self.settings = { x = x, y = base, width = cardWidth, gap = gap }
	local close = cardWidth < 690
	local col = cardWidth - (close and 144 or 190)
	local line = base + gap - 58
	local logged = tab.charImportMode ~= "AUTHENTICATION"
	local pending = tab.characterRefreshPending or tab.authCheckPending or self.loading or tab.charImportMode == "DOWNLOADCHARLIST"
	if logged then
		place(c.choose, x + 20, line, 213, 30)
		c.choose.enabled = not pending
		c.choose.label = self.loading and "Chargement..." or "Choisir mon personnage"
	else
		place(c.connect, x + 20, line, 240, 30)
		c.connect.enabled = not pending and type(tab.charImportStatus) ~= "function"
	end
	place(c.rate, x + col, line, cardWidth - col - 20, 30)
	c.rate.enabled = not pending and (logged or self.build.followSession)
	local saved = self.build.followSession and main.followProfile
	c.rate:SelByValue(refresh and refresh.seconds or saved and saved.seconds or 0, "seconds")
	place(c.guide, x + 20, line + gap, 176, 30)
	place(c.now, x + 206, line + gap, 110, 30)
	c.now.enabled = not guide.pending and GetTime() >= (guide.retryAt or 0)
	place(c.guideRate, x + col, line + gap, cardWidth - col - 20, 30)
	c.guideRate:SelByValue(guide.interval, "seconds")
	local row = base + gap * 2 + 14
	place(c.options, x + 20, row, 109, 30)
	place(c.minus, x + cardWidth - 103, row, 36, 30)
	place(c.plus, x + cardWidth - 58, row, 36, 30)
end

function Home:DrawSettings()
	local area, build = self.settings, self.build
	local x, y, w, gap = area.x, area.y, area.width, area.gap
	local guide, tab = build.guideTab, build.importTab
	local name, status = self:Status()
	local function card(top, heading, detail, note, person)
		fill(ui.panel, x, top, w, gap - 11)
		label(x + 20, top + 8, 21, ui.text, heading, w - 40, true)
		if person then
			local offset = DrawStringWidth(21, "VAR BOLD", heading)
			displayName(x + 20 + offset, top + 8, 21, person, w - 40 - offset)
		end
		label(x + 20, top + 34, 16, ui.muted, detail, w - 40)
		if gap >= 150 then label(x + 20, top + 58, 16, ui.accent, note, w - 40) end
	end
	local saved, refresh = main.followProfile, tab.characterRefresh
	local description = "Choisis ton personnage pour activer le suivi à chaque démarrage."
	if build.followSaveError then
		description = "Nouvelle tentative d’enregistrement dans quelques secondes."
	elseif saved and refresh and saved.id == refresh.id and saved.seconds == refresh.seconds then
		description = "Réglage enregistré. Le suivi reprendra à chaque ouverture de PoB."
		local left = tab:SecondsUntilRefresh()
		if left then status = status.."  ·  Prochaine vérification dans "..left.." s" end
	elseif saved and build.followSession then
		description = saved.seconds == 0 and "Pause enregistrée. Choisis une fréquence pour reprendre." or
			"Fréquence enregistrée de "..saved.seconds.." s. Vérifie le personnage et la connexion."
	end
	local progress = type(tab.charImportStatus) == "function" and tab.charImportStatus()
	if progress then status = "Valide la connexion dans ton navigateur." end
	card(y, "Personnage   /   ", self.problem or status, description, name)
	local title = guide.guide and ((guide.guide.author or "Mobalytics").."   /   "..(guide.guide.title or "")) or "Guide Mobalytics"
	local message = guide.pending and "Vérification en cours…" or guide.status or "La fréquence du guide est indépendante de celle du personnage."
	card(y + gap, "Guide de progression", title, StripEscapes(message))
	label(x + w - 328, y + gap * 2 + 21, 17, ui.muted, "Taille de l’interface", 212)
end

function Home:DrawHeader(view)
	local build = self.build
	local tab = build.importTab
	local name, status, cached = self:Status()
	local refresh = tab.characterRefresh
	local loading = refresh and not refresh.snapshot and not cached
	local w = view.width < 1080 and self.controls.sync.x - 26 or self.controls.gear.x - 30
	local spec = build.spec
	local class = spec.curClassName
	if spec.curAscendClassId ~= 0 and spec.curAscendClassName then
		class = w >= 390 and class.."  ·  "..spec.curAscendClassName or spec.curAscendClassName
	end
	local detail = loading and "Path of Exile 2" or (class.."  ·  Niv. "..build.characterLevel)
	local warning = build.followSaveError or build.followSnapshotRetryAt or tab.characterRefreshState == "auth" or tab.characterRefreshState == "mismatch"
	local colour = warning and red or tab.characterRefreshState == "ready" and ui.accent or gold
	fill(ui.panel, 0, 0, view.width, self.top - 4)
	fill(ui.divider, 0, self.top - 4, view.width, 1)
	fill(colour, 14, 14, 3, 42)
	displayName(28, 10, 22, name, w)
	label(28, 39, 15, colour, detail.."   ·   "..status, w)
	if self.controls.list.shown then label(15, self.top - 29, 17, ui.muted, "Trajet du guide", 250, true) end
end

function Home:Draw(view, events)
	local build = self.build
	local tab, guide = build.importTab, build.guideTab
	if self.requestedLogin and tab.charImportMode == "SELECTCHAR" and not tab.characterRefresh then
		self.requestedLogin = nil
		local profile = build.followSession and main.followProfile
		if profile and profile.seconds > 0 then
			for i, entry in ipairs(tab.controls.charSelect.list) do
				if entry.char.id == profile.id and entry.char.name == profile.name then
					tab.controls.charSelect.selIndex = i
					tab:SetCharacterRefresh(profile.seconds)
					self:Open("gear")
					break
				end
			end
		end
		if not tab.characterRefresh then self:ChooseCharacter() end
	end
	for i, event in ipairs(events) do
		if event.type == "KeyDown" and IsKeyDown("CTRL") then
			local key = ({ ["0"] = "gear", ["1"] = "passives", ["2"] = "gems", ["3"] = "gear", ["8"] = "coach", i = "sync" })[event.key]
			if key then self:Open(key) events[i] = nil end
		end
	end
	if tab.characterRefreshState == "auth" and not self.authShown then self.authShown = true self:Open("sync") end
	if tab.characterRefresh then self.authShown = nil end
	self:Layout(view)
	local page = self.page
	self:ProcessControlsInput(events, view)
	if not self.active then return end
	if page ~= self.page then self:Layout(view) events = { } end
	local area = { x = 0, y = self.top, width = view.width, height = view.height - self.top }
	local w, h = area.width, area.height
	SetDrawLayer(0)
	fill(ui.background, 0, 0, view.width, view.height)
	local refresh = tab.characterRefresh
	local waiting = refresh and not refresh.snapshot and build.cachedCharacterId ~= refresh.id
	if self.page == "sync" then
		self:DrawSettings()
	elseif waiting then
		local msg = tab.characterRefreshState == "waiting" and "Connexion interrompue. Nouvel essai automatique…" or "Chargement de ton personnage…"
		label(max(18, w / 2 - 210), self.top + floor(h * 0.4), 20, ui.accent, msg, w - 36, true)
	elseif self.page == "gear" then
		self.equipment:Draw(area, events)
	elseif self.page == "passives" then
		local wide = w >= 1040
		local list = wide and min(480, floor(w * 0.34)) or self.listOnly and w or 0
		local showTree = w > list
		if showTree then
			local frame = { x = list, y = area.y, width = w - list, height = h }
			if build.treeTab.isComparing then
				label(list + 26, area.y + 32, 18, gold, "Décoche Compare dans l’arbre avancé pour voir le guide.", w - list - 44)
			else
				build.treeTab:DrawHome(frame, events)
			end
		end
		if list > 0 then
			SetDrawLayer(2)
			fill(ui.background, 0, area.y, list, area.height)
			guide:DrawHomePanel({ x = 10, y = area.y + 8, width = list - 18, height = h - 18 }, events, true)
		end
	elseif self.page == "gems" then
		guide:DrawHomePanel({ x = 14, y = area.y + 8, width = w - 28, height = h - 22 }, events, false)
	else
		guide:Draw(area, events)
	end
	SetDrawLayer(5)
	self:DrawHeader(view)
	SetDrawColor(1, 1, 1)
	self:DrawControls(view)
end
