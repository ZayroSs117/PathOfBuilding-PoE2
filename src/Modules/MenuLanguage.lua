-- Only localise the presentation of navigation and character import controls.
-- Do not run game data, saved values or user-entered names through this module.
local plain = LoadModule("Modules/GuideText").plain
local menu = { frenchName = plain("Français") }

function menu.text(english, french)
	return main.menuLanguage == "fr" and plain(french) or english
end

function menu.label(english, french)
	return function() return menu.text(english, french) end
end

-- Keep the original label on the same control so switching back is lossless.
-- Checkbox hit areas include the displayed text and must be measured again.
function menu.apply(controls, labels, field)
	field = field or "label"
	for name, french in pairs(labels) do
		local control = controls[name]
		control.englishMenu = control.englishMenu or { }
		control.englishMenu[field] = control.englishMenu[field] or control[field]
		control[field] = menu.text(control.englishMenu[field], french)
		if field == "label" and control.labelWidth then
			control.labelWidth = DrawStringWidth(control.width - 4, "VAR", control.label) + 5
		end
	end
end

-- The import code stores its original status, including any API details.
-- Translate the UI copy only when rendering, even during a refresh.
local statuses = {
	["Not authenticated"] = "Non connecté",
	["Authenticated"] = "Connecté",
	["Retrieving character list..."] = "Chargement des personnages...",
	["Character list successfully retrieved."] = "Liste des personnages disponible.",
	["The account has no characters to import."] = "Aucun personnage à importer sur ce compte.",
	["Retrieving character data..."] = "Chargement du personnage...",
	["Sign-in is required."] = "Connexion requise.",
	["Account profile is private."] = "Le profil du compte est privé.",
	["Account name is incorrect."] = "Nom de compte incorrect.",
	["Passive tree and jewels successfully imported."] = "Arbre passif et joyaux importés.",
	["Items and skills successfully imported."] = "Objets et gemmes importés.",
	["Auto refresh stopped after changing character or build set."] = "Changement de personnage ou de configuration. Suivi arrêté.",
	["Auto refresh stopped. Sign in again to continue."] = "Suivi arrêté. Reconnecte-toi pour continuer.",
	["Waiting for the Path of Exile API rate limit."] = "En attente du prochain appel autorisé par Path of Exile.",
	["Character refresh failed. Retrying automatically."] = "Échec de la mise à jour. Nouvel essai automatique.",
	["Incomplete character data. Retrying automatically."] = "Données incomplètes. Nouvel essai automatique.",
	["Auto refresh stopped. Reselect your character to continue."] = "Suivi arrêté. Sélectionne à nouveau ton personnage.",
}

function menu.status(value)
	if main.menuLanguage ~= "fr" or not value then return value end
	local colour = value:match("^%^x%x%x%x%x%x%x") or value:match("^%^%d") or ""
	local status = value:sub(#colour + 1)
	if statuses[status] then return colour..plain(statuses[status]) end
	local level, time, details = status:match("^Level (%d+) %- checked at ([%d:]+)(.*)$")
	if level then
		local count = details:match("(%d+) unrecognised gem")
		local warning = count and (" ("..count..(count == "1" and " gemme non reconnue)" or " gemmes non reconnues)")) or ""
		return colour.."Niveau "..level.." / Synchro "..time..warning
	end
	local name = status:match("^Starting auto refresh for (.*)%.%.%.$")
	if name then return colour.."Activation du suivi de "..name.."..." end
	local seconds = status:match("^Logging in%.%.%. %((%d+)%)")
	if seconds then return colour.."Connexion... ("..seconds..plain(" s) / Lien copié") end
	return value
end

return menu
