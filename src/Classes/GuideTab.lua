-- Compare the current character with a selected leveling guide.
local source = LoadModule("Modules/GuideSource")
local coach = LoadModule("Modules/GuideCoach")
local assistant = LoadModule("Modules/GuideAssistant")
local guideText = LoadModule("Modules/GuideText")
local passives = LoadModule("Modules/GuidePassives")
local ascendancy = LoadModule("Modules/GuideAscendancy")
local gemArt = LoadModule("Modules/GuideGemArt")
local gemTooltip = LoadModule("Modules/GuideGemTooltip")
local gemPlan = LoadModule("Modules/GuideGemPlan")
local ui = main.ui
local utf8 = require("lua-utf8")
local json = require("dkjson")
local GuideTab = newClass("GuideTab", "ControlHost", "Control")

local amber = "^xFFBF79"
local statuses = {
	missing = { "À ajouter", amber }, upgrade = { "À améliorer", amber },
	matched = { "Équipée", ui.accent }, locked = { "Plus tard", ui.muted },
	misplaced = { "À déplacer", "^xAFA9FF" }, unknown = { "À vérifier", ui.muted },
}

local function guideCachePath(url)
	return main.userPath.."GuideCache/"..common.sha1(url)..".json"
end

local function restoreTrees(guide, previous)
	if not previous or previous.url ~= guide.url then return end
	for _, entry in ipairs(guide.variants) do
		if not entry.passives or #entry.passives == 0 or not entry.ascendancies then
			for _, old in ipairs(previous.variants) do
				if old.name == entry.name then
					if (not entry.passives or #entry.passives == 0) and old.passives and #old.passives > 0 then
						entry.passives = old.passives
						entry.passiveSteps = old.passiveSteps
						entry.alternatePriorities = old.alternatePriorities
						entry.treeFallback = old.treeFallback or (previous.source == "builtin" and "Arbre intégré" or "Arbre en cache")
					end
					-- An explicit empty list means the author removed this stage's
					-- ascendancy. Only restore data missing from the response.
					if not entry.ascendancies and old.ascendancies then
						entry.ascendancies = old.ascendancies
						entry.ascendancySteps = old.ascendancySteps
						entry.ascendancyWeaponSets = old.ascendancyWeaponSets
						entry.manifoldFirst = old.manifoldFirst
						entry.ascendancyFallback = old.ascendancyFallback or (previous.source == "builtin" and "Guide intégré" or "En cache")
					end
					break
				end
			end
		end
	end
end

local function cachedGuide(url)
	local file = io.open(guideCachePath(url), "rb")
	if not file then return end
	local guide = json.decode(file:read(1024 * 1024) or "")
	file:close()
	if type(guide) ~= "table" or guide.url ~= url or type(guide.variants) ~= "table" or not guide.variants[1] then return end
	for _, variant in ipairs(guide.variants) do
		if type(variant) ~= "table" or type(variant.name) ~= "string" or type(variant.skills) ~= "table" then return end
		if variant.ascendancyWeaponSets and type(variant.ascendancyWeaponSets) ~= "table" then return end
		for _, field in ipairs({ "passives", "passiveSteps", "alternatePriorities", "ascendancies", "ascendancySteps" }) do
			local list = variant[field]
			if list then
				if type(list) ~= "table" or #list > 512 then return end
				for _, id in ipairs(list) do
					if type(id) ~= "number" or id % 1 ~= 0 or id < 0 then return end
				end
			end
		end
		for _, skill in ipairs(variant.skills) do
			if type(skill) ~= "table" or type(skill.name) ~= "string" or type(skill.supports) ~= "table" then return end
			for _, support in ipairs(skill.supports) do if type(support) ~= "string" then return end end
		end
	end
	return guide
end

local function saveGuide(guide)
	MakeDir(main.userPath.."GuideCache")
	local file = io.open(guideCachePath(guide.url), "wb")
	if file then
		file:write(json.encode(guide))
		file:close()
	end
end

function GuideTab:GuideTab(build)
	self:ControlHost()
	self:Control()
	self.build = build
	self.reader = source
	self.url = source.defaultURL
	self.showPath = false
	self.showChat = false
	self.interval = 0
	self.history = { }
	self.icons = new("Tooltip"):Tooltip()
	local controls = self.controls
	local anchor = { "TOPLEFT", self, "TOPLEFT" }
	local function button(name, label, action)
		local control = new("ButtonControl"):ButtonControl(anchor, { 0, 0, 100, 28 }, label, action)
		control.fontSize = 16
		controls[name] = control
		return control
	end
	button("character", "Mon perso", function()
		if build.home and build.home.active then build.home:Open("sync") else build.controls.modeImport:Click() end
	end)
	button("balance", "Mes points", function() passives.openBalance(self) end)
	button("gems", "Gemmes", function() self.showPath = false end)
	controls.gems.locked = function() return not self.showPath end
	button("path", "Passifs", function() self:ShowAscendancy(false) end)
	button("ascendancy", "Ascendance", function() self:ShowAscendancy(true) end)
	controls.ascendancy.locked = function() return self.showPath and self.showAscendancy end
	controls.ascendancy.tooltipText = "Voir les points et choix d’ascendance du guide pour cette étape."
	button("priority", "Liste", function()
		self.notesFirst = not self.notesFirst
		if self.report then passives.refresh(self, self.build.importTab.characterRefresh) end
	end)
	controls.priority.tooltipText = "La liste de priorités et la note du guide diffèrent. Clique pour changer l'ordre."
	controls.path.locked = function() return self.showPath and not self.showAscendancy end
	controls.path.tooltipText = "Voir les prochains points de passif et les branches du guide."
	button("tree", "Voir l'arbre", function() self:OpenGuideTree() end)
	controls.tree.enabled = function() return self:HasTreeOverlay() end
	controls.character.tooltipText = "Sélectionne ton personnage et active le suivi automatique (Auto Refresh)."
	button("source", "Guide", function() self:OpenSourcePopup() end)
	controls.source.tooltipText = "Ouvrir le guide, changer le lien ou importer les gemmes copiées."
	button("refresh", "Actualiser", function() self:Fetch() end)
	controls.refresh.enabled = function()
		return not self.pending and GetTime() >= (self.retryAt or 0)
	end
	controls.refresh.tooltipText = "Vérifier les gemmes et les passifs du guide dans le navigateur local."
	controls.frequency = new("DropDownControl"):DropDownControl(anchor, { 0, 0, 106, 24 }, {
		{ label = "Manuel", seconds = 0 }, { label = "30 s", seconds = 30 }, { label = "60 s", seconds = 60 },
	}, function(_, item) self:SetFrequency(item.seconds, true) end, "Fréquence de vérification du guide Mobalytics.")
	controls.stage = new("DropDownControl"):DropDownControl(anchor, { 0, 0, 210, 24 }, { }, function()
		self:InvalidateReport()
	end, "Automatique suit le niveau du personnage. Sélectionne une étape pour la préparer.")
	controls.stage.enableDroppedWidth = true
	controls.stage.ignoreClosedWheel = true
	button("previewGems", "Préparer", function()
		if not self.gemPlan or not self.gemPlan.future then return end
		self.previewGems = not self.previewGems
		self.wornOnly = false
		controls.stage.dropped = false
		controls.gemScroll:SetOffset(0)
		self.gemCard, self.gemHover = nil, nil
	end)
	controls.previewGems.tooltipText = "Compare les gemmes du palier suivant sans modifier le palier suivi ni l'arbre."
	button("gemSteps", guideText.plain("Détails"), function() self:OpenGemSteps() end)
	controls.previewGems.shown, controls.gemSteps.shown = false, false
	button("filter", "Actions", function()
		self.onlyChanges = not self.onlyChanges
		controls.filter.locked = self.onlyChanges
		controls.gemScroll:SetOffset(0)
	end)
	button("switch", "Coach", function()
		self.showChat = not self.showChat
	end)
	button("next", "Suite", function() self:Ask(self.showPath and (self.showAscendancy and "Mon ascendance ?" or "Mes prochains passifs ?") or "Quelle est ma prochaine étape ?") end)
	button("supports", "Soutiens", function()
		if self.showPath and self.showAscendancy then
			self:Ask("Combien de points d’ascendance ?")
		else
			self:Ask(self.showPath and "Combien de points libres ?" or "Quels soutiens me manquent ?")
		end
	end)
	button("ai", "IA locale", function() self:ToggleAI() end)
	controls.ai.tooltipText = "Utiliser un modèle déjà chargé dans LM Studio sur ce PC. Les réponses rapides fonctionnent aussi hors ligne."
	controls.ai.locked = function() return self.model ~= nil end
	controls.ai.enabled = function() return not self.checkingModel and not self.thinking end
	controls.question = new("EditControl"):EditControl(anchor, { 0, 0, 245, 26 }, "", nil, "%c", 500)
	controls.question:SetPlaceholder("Pose ta question...")
	controls.question.changeFunc = function(value)
		local plain = guideText.plain(value)
		if value ~= plain then
			local caret = #guideText.plain(value:sub(1, controls.question.caret - 1)) + 1
			controls.question.buf = plain
			controls.question.caret = caret
		end
	end
	controls.question.enterFunc = function(text) self:Ask(text) end
	button("send", "Envoyer", function() self:Ask(controls.question.buf) end)
	controls.send.enabled = function() return self.report and not self.thinking and controls.question.buf:match("%S") end
	controls.gemScroll = new("ScrollBarControl"):ScrollBarControl(anchor, { 0, 0, 14, 200 }, 58, "VERTICAL", true)
	controls.wornScroll = new("ScrollBarControl"):ScrollBarControl(anchor, { 0, 0, 14, 200 }, 58, "VERTICAL", true)
	button("worn", "Mes gemmes", function() self.wornOnly = not self.wornOnly end)
	controls.worn.shown, controls.wornScroll.shown = false, false
	controls.pathScroll = new("ScrollBarControl"):ScrollBarControl(anchor, { 0, 0, 14, 200 }, 57, "VERTICAL", true)
	controls.chatScroll = new("ScrollBarControl"):ScrollBarControl(anchor, { 0, 0, 14, 200 }, 54, "VERTICAL", true)
	for _, control in pairs(controls) do
		if type(control.tooltipText) == "string" then control.tooltipText = guideText.plain(control.tooltipText) end
	end
	return self
end

function GuideTab:Load(xml)
	self.url = source.normaliseURL(xml.attrib.url or "") or source.defaultURL
end

function GuideTab:Save(xml)
	xml.attrib = { url = self.url ~= source.defaultURL and self.url or nil }
end

function GuideTab:Shutdown()
	self.closed = true
	if self.started then self.reader.stop() end
end

function GuideTab:InvalidateReport()
	self.report = nil
	self.gemPlan, self.previewGems = nil, false
	self.gemCard, self.gemHover = nil, nil
	self.route = nil
	self.ascendancy = nil
	self.points = nil
	self.controls.gemScroll:SetOffset(0)
	self.controls.pathScroll:SetOffset(0)
end

function GuideTab:ShowAscendancy(enabled)
	if enabled and not self.ascendancy then return end
	self.showPath = true
	self.showAscendancy = enabled
	self.controls.pathScroll:SetOffset(0)
	self.overlayEnabled = true
	self.build.treeTab:FitGuide()
end

function GuideTab:HasTreeOverlay()
	local plan = self.showAscendancy and self.ascendancy or self.route
	return plan ~= nil and plan.total > 0 and not self.closed
end

function GuideTab:GetTreeOverlay()
	if self.overlayEnabled and self:HasTreeOverlay() then
		local plan = self.showAscendancy and self.ascendancy or self.route
		plan.guideOnly = self.guideOnly == true or (self.guideOnly == nil and plan.count == 0 and not plan.ascendancy)
		return plan
	end
end

function GuideTab:ShowTreeMode(guideOnly)
	self.guideOnly = guideOnly
	self.overlayEnabled = self:HasTreeOverlay()
	if self.overlayEnabled then self.build.treeTab:FitGuide() end
end

function GuideTab:ToggleTreeOverlay()
	self.overlayEnabled = self:HasTreeOverlay() and not self.overlayEnabled
	if self.overlayEnabled then self.build.treeTab:FitGuide() end
end

function GuideTab:OpenGuideTree(id)
	if not self:HasTreeOverlay() then return end
	self.overlayEnabled = true
	if self.build.home and self.build.home.active then
		self.build.home:Open("passives")
	else
		self.build.controls.modeTree:Click()
	end
	if self.build.treeTab.isComparing then
		main:OpenMessagePopup("Guide", "Decoche Compare dans l'arbre pour afficher le trajet.")
		return
	end
	if id then
		self.guideOnly = false
		self.build.treeTab:FocusGuideNode(id)
	else
		self.build.treeTab:FitGuide()
	end
end

local function stageOrder(variant)
	if variant.minLevel then return variant.minLevel end
	if variant.name:lower() == "early endgame" then return 101 end
	if variant.name:lower() == "endgame" then return 102 end
	return 103
end

function GuideTab:SetGuide(guide)
	local stage = self.controls.stage
	local previous = stage:GetSelValue()
	self.guide = guide
	if guide then guide.duelistOnly = guide.url == source.defaultURL end
	if not guide then self.variant = nil end
	local entries = { }
	for i, variant in ipairs(guide and guide.variants or { }) do
		table.insert(entries, { label = guideText.plain(variant.name), index = i, order = stageOrder(variant) })
	end
	-- The live guide can put Endgame first. Keep its original variant indices.
	table.sort(entries, function(a, b)
		if a.order == b.order then return a.index < b.index end
		return a.order < b.order
	end)
	table.insert(entries, 1, { label = "Automatique" })
	stage.selIndex = 1
	stage:SetList(entries)
	if previous and previous.index then stage:SelByValue(previous.label, "label") end
	self:InvalidateReport()
end

function GuideTab:OpenGuide(url)
	self:SetFrequency(0)
	self.overlayEnabled = false
	self.guideOnly = nil
	self.showAscendancy = false
	self.url = url
	self.history = { }
	self.notesFirst = false
	self.controls.stage.selIndex = 1
	self.retryAt = nil
	self.status = nil
	local cached = cachedGuide(url)
	local offline = url == source.defaultURL and source.builtin() or nil
	if cached then restoreTrees(cached, offline) end
	self:SetGuide(cached or offline)
end

function GuideTab:OpenSourcePopup()
	local controls = { }
	local width = math.min(620, main.screenW - 40)
	controls.url = new("EditControl"):EditControl(nil, { 0, 29, width - 46, 26 }, self.url, nil, "%c", 2048)
	controls.error = new("LabelControl"):LabelControl(nil, { 0, 66, 0, 16 }, "")
	controls.guide = new("ButtonControl"):ButtonControl(nil, { -143, 96, 142, 24 }, "Ouvrir le site", function()
		OpenURL(self.url)
	end)
	controls.default = new("ButtonControl"):ButtonControl(nil, { 0, 96, 120, 24 }, "Ronarray", function()
		controls.url:SetText(source.defaultURL)
	end)
	controls.paste = new("ButtonControl"):ButtonControl(nil, { 143, 96, 148, 24 }, "Coller les gemmes", function()
		local url = source.normaliseURL(controls.url.buf)
		if not url then
			controls.error.label = amber.."Lien de guide Mobalytics invalide."
			return
		end
		local guide, err = source.parse(Paste() or "", url, self.variant and self.variant.name)
		if not guide then
			controls.error.label = amber..guideText.plain(err or "Copie la section des gemmes du guide.")
			return
		end
		self:OpenGuide(url)
		self:SetGuide(guide)
		self.desiredInterval = 0
		self.status = "Gemmes collées • suivi manuel"
		self.build.modFlag = true
		main:ClosePopup()
	end)
	controls.save = new("ButtonControl"):ButtonControl(nil, { -69, 144, 130, 26 }, "Suivre ce lien", function()
		local url = source.normaliseURL(controls.url.buf)
		if not url then
			controls.error.label = amber.."Colle un lien https://mobalytics.gg/poe-2/builds/..."
			return
		end
		self:OpenGuide(url)
		self.build.modFlag = true
		main:ClosePopup()
		self:SetFrequency(60, true)
	end)
	controls.cancel = new("ButtonControl"):ButtonControl(nil, { 72, 144, 112, 26 }, "Annuler", function() main:ClosePopup() end)
	main:OpenPopup(width, 198, "Guide Mobalytics", controls, "save", "url", "cancel")
end

function GuideTab:SetFrequency(seconds, chosen)
	if chosen then
		self.desiredInterval = seconds
		self.trustedURL = self.url
	end
	self.autoGuidePending = nil
	self.interval = seconds
	self.controls.frequency:SelByValue(seconds, "seconds")
	if seconds == 0 then
		self.pending = nil
		self.nextAt = nil
		self.retryCount = 0
		self.reader.stop()
	elseif not self.pending then
		self:Fetch()
	end
end

function GuideTab:Fetch()
	if self.pending or self.closed then return end
	local now = GetTime()
	if self.retryAt and now < self.retryAt then
		self.nextAt = self.retryAt
		return
	end
	local request = { }
	self.pending = request
	self.status = nil
	self.reader.fetch(self.url, function(guide, err, retry)
		if self.closed or self.pending ~= request then return end
		self.pending = nil
		if self.interval > 0 and not guide and retry and retry > 0 then
			self.retryCount = (self.retryCount or 0) + 1
			if self.retryCount >= 3 and not self.build.followSession then
				retry = 0
				err = "Guide indisponible après trois essais. Réactive le suivi du guide."
			else
				retry = math.max(self.interval, retry) * math.min(5, self.retryCount)
				err = (err or "Guide indisponible.").." Nouvel essai dans "..retry.." s."
			end
		end
		local delay = math.max(self.interval, retry or 0)
		self.retryAt = GetTime() + math.max(5, retry or 0) * 1000
		if guide then
			self.retryCount = 0
			guide.url = self.url
			guide.checkedAt = os.time()
			restoreTrees(guide, self.guide)
			local changed = not self.guide or not (tableDeepEquals(self.guide.variants, guide.variants)
				and tableDeepEquals(guide.variants, self.guide.variants))
			if changed then
				self:SetGuide(guide)
				saveGuide(guide)
			else
				-- Keep the active comparison and any open chat request valid.
				guide.variants = self.guide.variants
				guide.duelistOnly = self.guide.duelistOnly
				self.guide = guide
			end
			self.status = (changed and "Guide actualisé à " or "Guide vérifié à ")..os.date("%H:%M:%S")
		else
			self.status = amber..(err or "Guide indisponible")
		end
		if self.interval == 0 or retry == 0 and err then
			self:SetFrequency(0)
		else
			self.nextAt = math.max(self.retryAt, now + delay * 1000)
		end
	end)
end

function GuideTab:Update()
	if self.closed or main.newMode then return end
	local refresh = self.build.importTab.characterRefresh
	if not self.started then
		-- The tree can show the cached guide without starting the browser reader.
		if self.build.viewMode ~= "GUIDE" and not (self.build.viewMode == "TREE"
			and self.build.spec.curClassName == "Duelist" and not self.route) then return end
		self.started = true
		self:OpenGuide(self.url)
		-- Never automatically open a URL supplied by an imported build.
		local preferences = self.followPreferences
		if preferences and preferences.guideURL == self.url then
			if preferences.stage then self.controls.stage:SelByValue(preferences.stage, "label") end
			self.desiredInterval = preferences.guideSeconds
		end
		self.autoGuidePending = self.url == source.defaultURL or self.url == self.trustedURL
	end
	if self.autoGuidePending and (refresh or self.build.followSession) and self.build.viewMode == "GUIDE" and not self.pending then
		self:SetFrequency(self.desiredInterval or 60)
	end
	if self.pending then
		self.reader.update()
	elseif self.nextAt and GetTime() >= self.nextAt then
		self:Fetch()
	end
	if self.waitForServer and GetTime() >= self.waitForServer then
		self.waitForServer = nil
		self:ConnectModel()
	end
	if self.build.viewMode ~= "GUIDE" and self.build.viewMode ~= "TREE" or not self.guide then return end
	local snapshot = refresh and refresh.snapshot
	-- A newly selected character may still be waiting for its first API reply.
	-- Do not present the previous build's route or budget under the new name.
	if refresh and not snapshot and not (self.build.cachedCharacterId and self.build.cachedCharacterId == refresh.id) then
		if self.report then self:InvalidateReport() end
		self.controls.balance.label = "Mes points"
		self.controls.balance.tooltipText = "En attente de l'arbre du personnage."
		return
	end
	local level = snapshot and snapshot.level or self.build.characterLevel
	local manual = self.controls.stage:GetSelValue().index
	self.autoVariant = source.selectVariant(self.guide, level)
	local variant = self.guide.variants[manual] or self.autoVariant
	if self.report and self.revision == self.build.outputRevision and self.snapshot == snapshot and self.currentSpec == self.build.spec
		and self.refreshIdentity == (refresh and refresh.id)
		and self.variant == variant and self.report.level == level then return end
	local resetScroll = not self.report or self.variant ~= variant or self.snapshot ~= snapshot or self.currentSpec ~= self.build.spec
	local offset = self.controls.pathScroll.offset
	if self.variant ~= variant or self.refreshIdentity ~= (refresh and refresh.id) then
		self.previewGems = false
		self.controls.gemScroll:SetOffset(0)
	end
	self.variant = variant
	self.snapshot = snapshot
	self.currentSpec = self.build.spec
	self.refreshIdentity = refresh and refresh.id
	self.revision = self.build.outputRevision
	self.report = coach.compare(self.build, variant, snapshot)
	self.gemPlan = gemPlan.build(self)
	self.report.gemAdvice = self.gemPlan.answer
	if not self.gemPlan.future then self.previewGems = false end
	self.ascendancy = ascendancy.calculate(self.build, self.guide, variant, snapshot)
	if self.showAscendancy and not self.ascendancy then
		self.showAscendancy = false
		self.build.treeTab:FitGuide()
	end
	passives.refresh(self, refresh)
	if not resetScroll then self.controls.pathScroll:SetOffset(offset) end
end

function GuideTab:Message(text, user)
	table.insert(self.history, { text = text, user = user })
	if #self.history > 24 then table.remove(self.history, 1) end
	self.scrollToEnd = true
end

function GuideTab:ConnectModel(offerStart)
	self.checkingModel = true
	assistant.findModel(function(model, err, offline)
		if self.closed then return end
		self.checkingModel = false
		self.model = model
		if model then
			self:Message("IA locale connectée à "..model..".")
		elseif offline and offerStart then
			main:OpenConfirmPopup("LM Studio", "Lancer le serveur LM Studio sur ce PC ?", "Lancer", function()
				if assistant.startServer() then
					self.checkingModel = true
					self.waitForServer = GetTime() + 4500
				else
					self:Message("Lance LM Studio et son serveur local sur le port 1234, puis réessaie.")
				end
			end)
		else
			self:Message(err.." Les conseils directs restent disponibles.")
		end
	end)
end

function GuideTab:ToggleAI()
	if self.model then
		self.model = nil
		self:Message("Les réponses utilisent maintenant la comparaison directe.")
	else
		self:ConnectModel(true)
	end
end

function GuideTab:Ask(question)
	if self.thinking or not self.report or not question:match("%S") then return end
	self.controls.question:SetText("")
	local q = question:lower()
	local askAscendancy = q:find("ascend") or q:find("ascension") or q:find("master at arms") or q:find("manifold master")
		or self.showPath and self.showAscendancy and q:find("point") and not q:find("passif")
	local askTree = askAscendancy or passives.matches(question)
	local fallback = askAscendancy and ascendancy.answer(self.ascendancy) or askTree and passives.answer(self, q)
		or gemPlan.matches(q, self.gemPlan) and self.gemPlan.answer or coach.answer(self.report, question)
	local history = copyTable(self.history)
	self:Message(question, true)
	if not self.model or askTree then
		self:Message(fallback)
		return
	end
	self.thinking = true
	local report = self.report
	assistant.ask(self.model, report, self.variant, history, question, function(answer, err)
		self.thinking = false
		if self.closed then return end
		if report ~= self.report then
			if self.report and #self.history > 0 then
				self:Message("Le build a changé. "..coach.answer(self.report, question))
			end
			return
		end
		if answer then
			self:Message(answer)
		else
			self.model = nil
			self:Message(err.." "..fallback)
		end
	end)
end

local function fill(colour, x, y, w, h)
	SetDrawColor(colour)
	ui.fill(x, y, w, h)
end

local function text(x, y, size, colour, value, width, bold, align)
	local font = bold and "VAR BOLD" or "VAR"
	local label = tostring(value or ""):gsub("%^", "")
	if width and DrawStringWidth(size, font, guideText.plain(label)) > width then
		local low, high = 0, utf8.len(label)
		while low < high do
			local mid = math.ceil((low + high) / 2)
			if DrawStringWidth(size, font, guideText.plain(utf8.sub(label, 1, mid)).."...") <= width then
				low = mid
			else
				high = mid - 1
			end
		end
		label = utf8.sub(label, 1, low).."..."
	end
	SetDrawColor(colour)
	guideText.draw(x, y, align or "LEFT", size, font, label)
end

local function place(control, x, y, w, h, show)
	control.x, control.y, control.width, control.height = x, y, w, h
	control.shown = show ~= false
end

local function wrap(str, width)
	local lines = { }
	for paragraph in str:gmatch("[^\n]+") do
		local line = ""
		for word in paragraph:gmatch("%S+") do
			local nextLine = line == "" and word or line.." "..word
			if line ~= "" and DrawStringWidth(17, "VAR", guideText.plain(nextLine)) > width then
				table.insert(lines, line)
				line = word
			else
				line = nextLine
			end
		end
		table.insert(lines, line)
	end
	return lines
end

function GuideTab:Layout(viewPort)
	self.x, self.y = viewPort.x, viewPort.y
	self.width, self.height = viewPort.width, viewPort.height
	local controls = self.controls
	controls.worn.shown, controls.wornScroll.shown = false, false
	controls.previewGems.shown, controls.gemSteps.shown = false, false
	local width = self.width - 32
	local compact = width < 820
	local narrow = width < 665
	local top = narrow and 166 or 124
	local gems = not compact or not self.showChat
	local chat = not compact or self.showChat
	local left = compact and width or math.floor(width * 0.56)
	local right = compact and 16 or left + 28
	local chatWidth = width + 16 - right
	local height = math.max(185, self.height - top - 14)
	self.gemPane = { x = 16, y = top, w = left, h = height, shown = gems }
	self.chatPane = { x = right, y = top, w = chatWidth, h = height, shown = chat }

	place(controls.character, width - 102, 14, 118, 28)
	place(controls.source, 16, 63, 84, 26)
	local stageWidth = narrow and width - 94 or math.min(width - 290, 252)
	place(controls.stage, 110, 64, stageWidth, 24)
	controls.stage.enabled = self.guide ~= nil
	local checkX, checkY = narrow and 16 or width - 173, narrow and 96 or 63
	place(controls.refresh, checkX, checkY, 86, 26)
	place(controls.frequency, checkX + 94, checkY + 1, 95, 24)
	place(controls.switch, width - 77, narrow and 96 or 14, 93, 26, compact)
	if compact and not narrow then controls.character.x = width - 205 end
	controls.switch.label = self.showChat and (self.showPath and "Passifs" or "Gemmes") or "Coach"
	place(controls.balance, controls.character.x - 136, 14, 127, 28, not (self.showPath and self.showAscendancy))
	controls.balance.enabled = self.points ~= nil
	place(controls.gems, 31, top + 11, 82, 26, gems)
	place(controls.path, 119, top + 11, 74, 26, gems)
	place(controls.ascendancy, 199, top + 11, 110, 26, gems and self.ascendancy ~= nil and left >= 430)
	place(controls.filter, left - 83, top + 11, 82, 26, gems and not self.showPath)
	place(controls.tree, left - 112, top + 11, 111, 26, gems and self.showPath)
	local priorityX = controls.ascendancy.shown and 315 or 199
	place(controls.priority, priorityX, top + 11, 68, 26, gems and self.showPath and not self.showAscendancy and left >= priorityX + 185 and self.variant and self.variant.alternatePriorities ~= nil or false)
	controls.priority.label = self.notesFirst and "Note" or "Liste"
	place(controls.gemScroll, left + 1, top + 88, 13, height - 94, gems and not self.showPath)
	place(controls.pathScroll, left + 1, top + 88, 13, height - 94, gems and self.showPath)
	place(controls.next, right + 14, top + 50, 80, 26, chat)
	place(controls.supports, right + 102, top + 50, 90, 26, chat)
	controls.supports.label = self.showPath and "Points" or "Soutiens"
	place(controls.ai, right + chatWidth - 109, top + 12, 95, 26, chat)
	place(controls.chatScroll, right + chatWidth - 15, top + 88, 13, height - 148, chat)
	place(controls.question, right + 14, top + height - 43, chatWidth - 121, 26, chat)
	place(controls.send, right + chatWidth - 99, top + height - 44, 85, 28, chat)
	for _, control in ipairs({ controls.next, controls.supports, controls.question }) do
		control.enabled = self.report ~= nil and not self.thinking
	end
end

function GuideTab:DrawHeader()
	local x, y = self.x + 16, self.y
	local width = self.width - 32
	local refresh = self.build.importTab.characterRefresh
	local player = refresh and refresh.name or self.build.spec.curClassName or self.build.buildName
	if guideText.plain(player):find("?", 1, true) then player = self.build.spec.curClassName end
	self.controls.character.label = refresh and ("Perso / "..refresh.seconds.." s") or "Mon perso"
	local report = self.report
	local level = report and report.level or self.build.characterLevel
	local available = self.controls.balance.x - 26
	local heading = refresh and not refresh.snapshot and player or player.."   ·   Niv. "..level
	text(x, y + 9, 25, ui.text, heading, available, true)
	local stats = report and string.format("%d compétence%s   ·   %d soutien%s", report.skillCount, report.skillCount > 1 and "s" or "", report.supportCount, report.supportCount > 1 and "s" or "") or (refresh and not refresh.snapshot and "Lecture du personnage" or "Choisis un guide")
	if refresh then
		local checked = refresh.checkedAt and os.date("%H:%M:%S", refresh.checkedAt) or "en attente"
		stats = stats.."   ·   "..checked
	else
		stats = stats.."   ·   Build ouvert"
	end
	if self.points and width > 830 then stats = stats.."   ·   "..self.points.display end
	text(x, y + 38, 16, ui.muted, stats, width)
	local guide = self.guide
	if guide then
		local name = guideText.plain(guide.author or "Mobalytics")
		self.controls.source.label = name
		if DrawStringWidth(16, "VAR", name) > 80 then self.controls.source.label = "Guide" end
		local stage = self.controls.stage
		if self.variant and not stage:GetSelValue().index then
			local label = "Auto / "..guideText.plain(self.variant.name)
			if DrawStringWidth(20, "VAR", label) > stage.width - 30 then label = "Automatique" end
			if label ~= stage.list[1].label then
				stage.list[1].label = label
				stage:CheckDroppedWidth(true)
			end
		end
		local title = guide.title or ""
		local gap = self.controls.refresh.x - stage.x - stage.width - 26
		if gap > 90 then text(self.x + stage.x + stage.width + 12, y + 68, 16, ui.muted, title, gap) end
	else
		self.controls.source.label = "Guide"
	end
	local status = self.status
	if self.pending then
		status = "Vérification du guide Mobalytics…"
	elseif not status and guide then
		if guide.checkedAt then
			status = "Dernière lecture du guide le "..os.date("%d/%m à %H:%M", guide.checkedAt)
		else
			status = "Guide intégré"..(guide.updated and " • "..guide.updated or "")
		end
	end
	if self.variant and self.variant.treeFallback and not self.pending then
		status = (status or "").."    ·    "..self.variant.treeFallback
	end
	local colour = status and status:match("^%^x%x%x%x%x%x%x") or ui.muted
	local label = (status or "Choisis un guide ou colle les gemmes de ton guide."):gsub("^%^x%x%x%x%x%x%x", "")
	text(x, y + self.gemPane.y - 27, 15, colour, label, width)
end

local function equippedRows(report)
	if report.wornRows then return report.wornRows end
	local rows = { }
	for _, group in ipairs(report.groups) do
		local level = group.level and ("Niveau "..group.level.."   ·   ") or ""
		local sockets = group.slots and (" / "..group.slots) or ""
		local detail = level..#group.supports..sockets.." soutien"..(#group.supports == 1 and "" or "s")
		table.insert(rows, { name = group.name, detail = detail, rawGem = group.rawGem, currentLevel = group.level, quality = group.quality })
		for _, gem in ipairs(group.supports) do
			table.insert(rows, { name = gem.name, support = true, skill = group.name, detail = group.name,
				rawGem = gem.rawGem, parentLevel = group.level })
		end
	end
	report.wornRows = rows
	return rows
end

function GuideTab:DrawGems(wornPane, preview)
	local pane = wornPane or self.gemPane
	local x, y = self.x + pane.x, self.y + pane.y
	local width = pane.w
	local report = preview or self.report
	fill(ui.panel, x, y, width, pane.h)
	if not report then
		text(x + 16, y + 49, 17, ui.muted, self.guide and "Lecture du personnage en cours…" or "En attente des gemmes du guide", width - 32)
		return
	end
	local summary = string.format("%d / %d en place   ·   À ajouter   %d compétence%s  ·  %d soutien%s", report.matched, report.total,
		report.missingSkills, report.missingSkills == 1 and "" or "s", report.missingSupports, report.missingSupports == 1 and "" or "s")
	if wornPane then
		summary = report.skillCount.." compétences   ·   "..report.supportCount.." soutiens équipés"
	end
	text(x + 16, y + 47, 16, (wornPane or report.matched == report.total) and ui.accent or amber, summary, width - 26)
	fill(ui.divider, x + 16, y + 73, width - 32, 4)
	if not wornPane and report.total > 0 then fill(ui.accent, x + 16, y + 73, math.floor((width - 32) * report.matched / report.total), 4) end

	local rows = { }
	if wornPane then
		rows = equippedRows(report)
	else
		for _, row in ipairs(report.rows) do
			if not self.onlyChanges or row.status ~= "matched" or row.suggestion then table.insert(rows, row) end
		end
	end
	local scroll = wornPane and self.controls.wornScroll or self.controls.gemScroll
	local height = pane.h - 94
	scroll:SetContentDimension(#rows * 58, height)
	scroll.shown = scroll.enabled
	local cursorX, cursorY = GetCursorPos()
	local contentW = width - 20
	SetViewport(x, y + 88, contentW, height)
	if #rows == 0 then
		text(16, 12, 17, ui.accent, wornPane and "Aucune gemme équipée dans cet import." or report.nextStep, contentW - 20)
	end
	for index, row in ipairs(rows) do
		local top = (index - 1) * 58 - scroll.offset
		if top > height then break end
		if top > -58 then
			local over = not main.popups[1] and cursorX >= x and cursorX < x + contentW and cursorY >= y + 88 and cursorY < y + 88 + height
				and cursorY >= y + 88 + top and cursorY < y + 88 + top + 58 and not self.controls.stage.dropped and not self.controls.frequency.dropped
			if over then
				fill(ui.hover, 6, top, contentW - 6, 56)
				self.gemHover = { row = row, x = x, y = y + 88 + top, width = width }
				if not wornPane then self.hoveredRow = row end
			elseif not row.support then
				fill(ui.button, 6, top, contentW - 6, 56)
			end
			local left = row.support and 30 or 14
			local state = wornPane and { "", ui.muted } or statuses[row.status] or statuses.unknown
			if not wornPane and row.suggestion then state = { "Améliorable", "^xAFC5FF" } end
			row.iconSource = gemArt.draw(row, self.icons, left - 3, top + 6, 44)
			local statusWidth = DrawStringWidth(15, "VAR BOLD", guideText.plain(state[1]))
			text(left + 46, top + 7, 18, ui.text, row.name, contentW - left - 62 - statusWidth, not row.support)
			text(contentW - 6, top + 9, 15, state[2], state[1], nil, true, "RIGHT_X")
			local detail = not wornPane and row.support and (row.skill.."  ·  "..row.detail) or row.detail
			if not wornPane and row.suggestion then
				detail = "Niv. "..row.currentLevel.." → "..row.maxLevel.."  ·  Gemme "..row.kind.." brute niv. "..row.maxLevel
			elseif not wornPane and row.replaceName then
				detail = row.skill.."  ·  Remplace "..row.replaceName.."  ·  "..row.detail
			end
			text(left + 46, top + 32, 15, ui.muted, detail, contentW - left - 52)
		end
	end
	SetViewport()
end

function GuideTab:OpenGemSteps()
	if not self.gemPlan then return end
	local lines = wrap(self.gemPlan.answer, math.min(620, main.screenW - 70))
	main:OpenMessagePopup("Progression des gemmes", guideText.plain(table.concat(lines, "\n")))
end

local function stageName(name)
	return (name:gsub("^Lvl ", "Niv. "))
end

-- This strip is outside both scroll areas. The preview only swaps the list
-- on the right, never the active guide or the character's equipped gems.
function GuideTab:DrawGemSteps(plan, split, left, right, height)
	local x, y, width = self.x, self.y, self.width
	local short = height < 120
	local accent, gold = ui.accent, "^xFFD179"
	local details, preview = self.controls.gemSteps, self.controls.previewGems
	fill(ui.panel, x, y, left, height)
	fill(accent, x, y, 4, height)
	if split then
		fill(ui.panel, x + right, y, width - right, height)
		fill(gold, x + right, y, 4, height)
	end
	local icon = not short and left >= 435 and plan.first
	if icon then gemArt.draw(icon, self.icons, x + 15, y + 39, 43) end
	local pad = icon and 68 or 16
	local title = self.variant == self.autoVariant and "Maintenant" or "Palier choisi"
	if short then
		text(x + 14, y + 12, 17, accent, plan.title, left - 126, true)
	else
		text(x + 16, y + 12, 16, accent, title.."   /   "..stageName(plan.stage), left - 124, true)
		text(x + pad, y + 37, 19, ui.text, plan.title, left - pad - 12, true)
		text(x + pad, y + 63, 15, ui.muted, plan.detail, left - pad - 12)
		if plan.second then
			local row = plan.second
			local tier = row.tier and ("   ·   Soutien brut niv. "..row.tier) or ""
			text(x + 16, y + 94, 15, gold, row.skill.."   /   "..row.replaceName.." → "..row.name..tier, left - 26, true)
		elseif plan.switch and plan.switch.ready then
			text(x + 16, y + 94, 15, accent, "Prérequis de Cyclone repérés", left - 26, true)
		end
	end
	place(details, left - 100, 7, 86, 26)
	local future = plan.future
	local nextLabel = future and stageName(future.variant) or "Dernier palier"
	if plan.focus then nextLabel = nextLabel.."   /   "..plan.focus.name end
	local checkCurrent = plan.switch and plan.focus ~= plan.switch.gem
	if checkCurrent then nextLabel = "Cyclone   /   Prérequis" end
	if short then
		text(x + right + 14, y + (split and 12 or 47), 16, gold, nextLabel, width - right - 148, true)
		if height >= 92 then
			local line = plan.switch and plan.switch.message or plan.links or plan.detail
			text(x + right + 14, y + (split and 44 or 73), 15, ui.muted, line, width - right - 25)
			if split then text(x + 14, y + 44, 15, ui.muted, plan.detail, left - 25) end
		end
	else
		local start = x + right + 16
		local available = width - right - 32
		text(start, y + 12, 16, gold, (future and not checkCurrent and "À préparer   /   " or "")..nextLabel, available - 130, true)
		local lead = plan.switch or plan.focus
		if lead then
			gemArt.draw(plan.switch and plan.switch.gem or plan.focus, self.icons, start, y + 40, 42)
			local line = plan.switch and plan.switch.message or plan.links ~= "" and plan.links or "Aucun soutien précisé"
			text(start + 54, y + 42, 16, ui.text, line, available - 56, true)
			if plan.switch then
				local offset = start + 54
				for _, item in ipairs(plan.switch.checks) do
					local label = (item.ok and "+ " or "? ")..item.name
					local size = available < 590 and 14 or 16
					text(offset, y + 67, size, item.ok and accent or gold, label, math.max(0, start + available - offset), true)
					offset = offset + DrawStringWidth(size, "VAR BOLD", label) + 18
				end
				local slots = plan.switch.slots and ("Cyclone   /   "..plan.switch.slots.." emplacements    ·    ") or ""
				text(start, y + 95, 15, ui.muted, slots.."+ Équipé    ·    ? À vérifier en jeu ou dans ton coffre", available)
			else
				text(start + 54, y + 68, 15, ui.muted, "L’aperçu conserve ton palier et tes passifs.", available - 56)
			end
		else
			text(start, y + 49, 16, ui.muted, "Aucune étape suivante indiquée par le guide.", available)
		end
	end
	preview.label = self.previewGems and "Retour" or "Voir la suite"
	preview.locked = self.previewGems
	place(preview, width - 126, split and 7 or 41, 112, 26, future ~= nil)
end

-- A compact list next to the read-only tree, or two gem lists side by side.
-- Reuse the comparison, icon atlas, scroll and stage selection from the coach.
function GuideTab:DrawHomePanel(view, events, path)
	self.x, self.y, self.width, self.height = view.x, view.y, view.width, view.height
	self.showPath = path
	local c = self.controls
	for _, control in pairs(c) do control.shown = false end
	local w, h = view.width, view.height
	local split = not path and w >= 870
	local width = split and math.floor(w * 0.39) or w
	local right = split and width + 12 or 0
	local plan = not path and self.gemPlan
	local gap = plan and (split and h >= 415 and 134 or h >= 325 and 106 or 80) or 0
	local preview = plan and self.previewGems and plan.future
	local worn = not path and (split or self.wornOnly)
	local target = not path and (split or not self.wornOnly)
	local pane = { x = right, y = gap, w = w - right, h = h - gap, shown = true }
	self.gemPane = pane
	if plan then self:DrawGemSteps(plan, split, width, right, gap - 10) end
	if path then
		local hasAsc = self.ascendancy ~= nil
		place(c.path, 12, 11, 74, 26, hasAsc)
		place(c.ascendancy, 92, 11, 112, 26, hasAsc)
		place(c.balance, w - 124, 11, 112, 26, not self.showAscendancy)
		c.balance.enabled = self.points ~= nil
		local notes = self.variant and self.variant.alternatePriorities
		place(c.priority, w - 198, 11, 68, 26, notes and not self.showAscendancy and w >= (hasAsc and 410 or 344) or false)
		c.priority.label = self.notesFirst and "Note" or "Liste"
		place(c.pathScroll, w - 14, 88, 13, h - 94)
	elseif target then
		place(c.stage, right + 14, gap + 11, math.min(232, pane.w - (split and 135 or 250)), 26, not preview)
		c.stage.enabled = self.guide ~= nil
		local auto = self.autoVariant and "Auto / "..guideText.plain(self.autoVariant.name) or "Automatique"
		if c.stage.list[1] and c.stage.list[1].label ~= auto then
			c.stage.list[1].label = auto
			c.stage:CheckDroppedWidth(true)
		end
		place(c.filter, w - 110, gap + 11, 94, 26)
		place(c.gemScroll, w - 14, gap + 88, 13, pane.h - 94)
	end
	if not path and not split then
		place(c.worn, w - (target and 228 or 132), gap + 11, 112, 26)
		c.worn.label = target and "Mes gemmes" or "Guide"
	end
	if worn then place(c.wornScroll, width - 14, gap + 88, 13, pane.h - 94) end
	local mx, my = GetCursorPos()
	local click
	if mx >= view.x and mx < view.x + w and my >= view.y + gap and my < view.y + h and not c.stage.dropped then
		for _, event in ipairs(events) do
			if event.type == "KeyDown" then
				if event.key == "WHEELDOWN" or event.key == "WHEELUP" then
					local scroll = path and c.pathScroll or worn and mx < view.x + width and c.wornScroll or c.gemScroll
					if path or not gemTooltip.scroll(self, event.key == "WHEELDOWN") then
						scroll:Scroll(event.key == "WHEELDOWN" and 1 or -1)
					end
				elseif event.key == "LEFTBUTTON" and my >= view.y + gap + 88 then click = true end
			end
		end
	end
	self:ProcessControlsInput(events, view)
	self.hoveredPassive, self.hoveredRow, self.gemHover = nil, nil, nil
	if path then
		if self.showAscendancy then ascendancy.draw(self, fill, text) else passives.draw(self, fill, text) end
		if not self.ascendancy then text(view.x + 15, view.y + 14, 19, ui.text, "À suivre", w - (c.priority.shown and 226 or 152), true) end
	elseif target then
		self:DrawGems(nil, preview)
		if preview then
			text(view.x + right + 16, view.y + gap + 15, 17, amber, "Aperçu   /   "..stageName(preview.variant), pane.w - (split and 136 or 249), true)
		elseif split then
			text(view.x + right + 256, view.y + gap + 15, 17, ui.text, "Guide", pane.w - 380, true)
		end
	end
	if worn then
		self:DrawGems({ x = 0, y = gap, w = width, h = pane.h })
		text(view.x + 16, view.y + gap + 14, 19, ui.text, "Mes gemmes", width - 150, true)
	end
	if click and self.hoveredPassive then self:OpenGuideTree(self.hoveredPassive) end
	if click and self.hoveredRow then
		local row = self.hoveredRow
		local prefix = preview and "Pour le prochain palier uniquement.\n" or ""
		local lines = wrap(prefix..row.action..(row.suggestion and (" "..row.suggestion) or ""), math.min(565, main.screenW - 70))
		local title = preview and ("Aperçu "..stageName(preview.variant).."   /   "..row.name) or row.name
		main:OpenMessagePopup(guideText.plain(title), guideText.plain(table.concat(lines, "\n")))
	end
	SetDrawColor(1, 1, 1)
	self:DrawControls(view)
	gemTooltip.draw(self, view, gemArt, text)
end

function GuideTab:DrawChat()
	local pane = self.chatPane
	local x, y = self.x + pane.x, self.y + pane.y
	local width = pane.w
	fill(ui.panel, x, y, width, pane.h)
	text(x + 15, y + 14, 20, ui.text, self.model and "Coach IA" or "Coach", width - 130, true)
	local scroll = self.controls.chatScroll
	local viewHeight = pane.h - 148
	local messages = { }
	local total = 0
	local function add(label, content, colour, cache)
		local lines = cache and cache.wrapWidth == width and cache.lines or wrap(content, width - 58)
		if cache then cache.wrapWidth, cache.lines = width, lines end
		local height = 41 + #lines * 21
		table.insert(messages, { top = total, height = height, label = label, lines = lines, colour = colour })
		total = total + height + 10
	end
	if self.report then
		if self.showPath and self.showAscendancy and self.ascendancy then
			add("Ascendance du guide", ascendancy.answer(self.ascendancy), amber, self.ascendancy)
		elseif self.showPath then
			add("Prochain passif", self.route.nextStep or self.route.reason, amber, self.route)
			add("Points disponibles", self.points.explanation, ui.accent, self.points)
			if self.variant.alternatePriorities then
				add("Deux ordres publiés", "La liste numérotée du guide et sa note écrite diffèrent. Utilise le bouton Liste / Note pour changer les priorités du trajet.", ui.muted)
			end
		else
			add("Prochaine étape", self.report.nextStep, amber, self.report)
		end
	end
	for _, message in ipairs(self.history) do
		add(message.user and "Toi" or "Coach", message.text, message.user and ui.muted or ui.accent, message)
	end
	if self.thinking or self.checkingModel then add("LM Studio", "En cours…", ui.muted) end
	scroll:SetContentDimension(total, viewHeight)
	scroll.shown = scroll.enabled
	if self.scrollToEnd then
		scroll:SetOffset(scroll.offsetMax)
		self.scrollToEnd = false
	end
	SetViewport(x, y + 88, width - 18, viewHeight)
	for _, message in ipairs(messages) do
		local top = message.top - scroll.offset
		if top + message.height >= 0 and top < viewHeight then
			fill(ui.field, 12, top, width - 32, message.height)
			text(23, top + 8, 15, message.colour, message.label, nil, true)
			for i, line in ipairs(message.lines) do
				text(23, top + 29 + (i - 1) * 21, 17, ui.text, line, width - 55)
			end
		end
	end
	SetViewport()
end

function GuideTab:Draw(viewPort, inputEvents)
	self:Layout(viewPort)
	local cursorX, cursorY = GetCursorPos()
	local function over(pane)
		local x, y = cursorX - self.x - pane.x, cursorY - self.y - pane.y
		return pane.shown and x >= 0 and x < pane.w and y >= 0 and y < pane.h
	end
	local clicked
	for _, event in ipairs(inputEvents) do
		if event.type == "KeyDown" and not self.controls.stage.dropped and not self.controls.frequency.dropped then
			if event.key == "WHEELDOWN" or event.key == "WHEELUP" then
				local scroll = over(self.gemPane) and (self.showPath and self.controls.pathScroll or self.controls.gemScroll) or over(self.chatPane) and self.controls.chatScroll
				if scroll and (scroll ~= self.controls.gemScroll or not gemTooltip.scroll(self, event.key == "WHEELDOWN")) then
					scroll:Scroll(event.key == "WHEELDOWN" and 1 or -1)
				end
			elseif event.key == "LEFTBUTTON" then
				clicked = true
			end
		end
	end
	self:ProcessControlsInput(inputEvents, viewPort)
	fill(ui.background, self.x, self.y, self.width, self.height)
	self:DrawHeader()
	self.hoveredRow = nil
	self.gemHover = nil
	self.hoveredPassive = nil
	if self.gemPane.shown then
		if self.showPath and self.showAscendancy then ascendancy.draw(self, fill, text)
		elseif self.showPath then passives.draw(self, fill, text) else self:DrawGems() end
	end
	if clicked and self.hoveredPassive then self:OpenGuideTree(self.hoveredPassive) end
	if clicked and self.hoveredRow then
		local row = self.hoveredRow
		self:Message(row.action..(row.suggestion and (" "..row.suggestion) or ""))
		self.showChat = true
	end
	if self.chatPane.shown then self:DrawChat() end
	SetDrawColor(1, 1, 1)
	self:DrawControls(viewPort)
	gemTooltip.draw(self, viewPort, gemArt, text)
end
