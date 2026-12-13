# Suivre un personnage dans PoB 2

Dans **Options → Menu language / Langue**, choisis **Français** pour les menus principaux du build et l'import du personnage. **English** rétablit les menus d'origine. Le coach reste en français et les noms du jeu en anglais. Le reste de ce guide reprend les libellés anglais par défaut.

1. Sauvegarde une copie de ton build si tu y testes du matériel ou des passifs. **Auto Refresh** réimporte les données du personnage dans les ensembles actifs du build ouvert. Il ne modifie rien en jeu.
2. Dans **Import/Export Build**, autorise PoB sur le site de Path of Exile, sélectionne ton personnage et choisis **60 seconds** dans **Auto Refresh**. L'heure de la dernière lecture s'affiche après la première réponse. Les données du jeu peuvent arriver en décalé.
3. Ouvre **Guide & coach** avec **Ctrl + 8**. Garde **Auto** pour suivre ton niveau ou choisis une étape pour préparer la suite. Le bouton **Ronarray** permet de remplacer le lien du guide.
4. Quand le suivi du personnage est actif, ouvrir **Guide & coach** lance aussi la lecture de Ronarray toutes les **60 s**. En haut à droite, choisis **30 s**, **60 s** ou **Manuel** pour régler le guide indépendamment du personnage. La fenêtre réduite du lecteur doit rester ouverte. Les deux suivis continuent sur les autres onglets du même build et sont à réactiver à la prochaine session.

## Suivre le trajet de Ronarray

1. Ouvre **Arbre** avec **Ctrl + 1** sur le Duelliste. En haut, à côté de **Ronarray**, clique sur **Voir le trajet**. Le bouton **Aide** résume les couleurs et les commandes.
2. Ouvre le menu **Auto** de cette barre. Les étapes de campagne sont **1–23**, **23–46** et **46–65**. Au niveau 28, Auto sélectionne **23–46**. Tu peux examiner une autre étape, puis choisir à nouveau **Auto**. Le même choix s'applique aux gemmes et aux passifs du coach. Le menu **Default** en bas sert à changer d'arbre PoB.
3. Clique sur **Guide seul** pour isoler en or les passifs et les chemins du guide. Déplace la vue en maintenant le clic gauche. Utilise la molette pour zoomer et survole un passif pour lire son nom. Les clics sur les passifs ne changent rien dans cet aperçu.
4. Clique sur **Avec mon perso**. Les traits et anneaux turquoise signalent les passifs communs. Un chemin rouge mène à un passif encore à prendre. Les repères dorés donnent l'ordre suggéré. Le compteur « acquis » concerne toute l'étape. Les passifs que tu as investis ailleurs restent hors de ce compteur.
5. Clique sur **Prochain point** pour zoomer sur le premier choix conseillé. **Vue globale** cadre l'étape entière. **Masquer** enlève les couleurs. Ces commandes ne modifient aucune allocation. En mode comparaison, cliquer sur un passif peut modifier ton build local. Seul le jeu dépense tes points en jeu.

## Si tu as deux points à dépenser

1. Ouvre **Guide & coach** avec **Ctrl + 8**, puis **Passifs**. Clique en haut à droite sur **Mes points** ou sur le solde affiché. Si tu vois deux points libres dans le jeu, entre **2** et clique sur **Confirmer**. **Recalculer** efface cette saisie. Elle est aussi invalidée quand le personnage, le niveau ou l'arbre change.
2. Suis les lignes **1** puis **2**. Clique sur une ligne pour centrer ce passif dans l'arbre. **Voir l'arbre** montre l'étape entière. Le coach affiche jusqu'à cinq repères à la fois. À faible zoom, seul le premier numéro reste toujours visible. Survole un anneau ou zoome pour lire les autres.
3. Le coach relie les priorités du guide depuis ton arbre actuel. L'ordre entre deux objectifs est une suggestion. Pour les niveaux 1 à 23, la note écrite de Ronarray donne un autre ordre. Le bouton **Liste** permet de passer à **Note** puis de revenir à la liste.

L'[API de Path of Exile](https://www.pathofexile.com/developer/docs/reference) fournit les allocations et certaines récompenses. Elle ne donne pas le solde exact. **2+ libres** signifie « au moins deux ». Un **import partiel** peut contenir des identifiants absents de l'arbre PoB. Dans ce cas, le coach compare les passifs reconnus et te laisse préciser le solde en jeu sans l'estimer. Une allocation propre à un ensemble d'armes compte comme acquise pour cet ensemble. Elle ne sert pas de départ au trajet sur l'arbre commun. L'ascendance est exclue.

## Si les couleurs semblent incorrectes

- **Tout est rouge.** Clique sur **Vue globale** et vérifie le palier. Si le compteur reste à zéro, vérifie le personnage avec **Ctrl + I**. En import manuel, choisis **Arbre passif et joyaux** (*Passive Tree and Jewels*). **Objets et gemmes** seul ne charge pas les passifs.
- **Tout est doré.** Passe de **Guide seul** à **Avec mon perso**. En l'absence de point commun, PoB ouvre par défaut l'aperçu du guide.
- **La barre est absente.** Décoche **Compare** en bas de l'arbre. Vérifie que le personnage est un Duelliste. Dans **Guide & coach → Passifs**, regarde si le premier import est encore en cours ou si PoB signale une incompatibilité. Clique sur **Voir l'arbre** dès que le trajet est disponible.

Les indications de l'arbre proviennent de l'export public du guide. Si les panneaux restent inchangés, le lecteur peut réutiliser cet export pendant cinq minutes. En cas d'échec, il indique quand il utilise l'arbre intégré ou celui du cache. Les choix d'attribut ne figurent pas dans l'export. Le coach peut signaler les prérequis manquants calculés par PoB pour le build actif.

## Lire le résultat

- **Actions** masque les gemmes déjà conformes. Clique sur une ligne pour voir la compétence concernée, la gemme brute à utiliser et les conditions connues. Le palier de gravure peut différer du chiffre romain dans le nom du soutien.
- **Suite** propose la prochaine action. **Soutiens** liste les changements de soutien. Essaie aussi « Que mettre dans Charged Slash ? » ou « Quelles gemmes améliorer ? ».
- Les icônes de soutien facettées donnent le palier de gravure. Le rouge indique Strength, le vert Dexterity et le bleu Intelligence. Le comparateur suit les gemmes et les passifs principaux du guide. PoB importe aussi ton équipement et calcule les statistiques sur le PC. La comparaison du matériel du guide reste manuelle.
- Si le site est indisponible, la dernière lecture réussie reste visible. Une version intégrée du [guide de Ronarray](https://mobalytics.gg/poe-2/builds/cyclone-duelist-build-leveling-starter) fonctionne aussi hors ligne. Pour importer une seule étape à la main, copie les lignes numérotées de **Skill Gems** après les avoir dépliées, puis utilise **Coller les gemmes**.

Le coach répond par défaut avec les données du comparateur. Pour poser des questions plus libres, charge un modèle de conversation dans LM Studio et clique sur **IA locale**. Ce mode utilise le serveur local sur `127.0.0.1:1234`. Il reçoit le comparatif, la question et jusqu'à quatre messages précédents. L'historique reste en mémoire et ne figure pas dans les builds exportés.

## Installation depuis les sources sur un autre PC Windows

Pour le suivi automatique du guide, installe le SDK .NET 10 et WebView2, puis exécute cette commande depuis la racine du dépôt.

```powershell
dotnet build tools/GuideReader/GuideReader.csproj -c Release
```

Le lecteur utilise un profil WebView2 séparé pour lire les guides publics Mobalytics. Il ne reçoit ni les données du personnage ni les identifiants de connexion à Path of Exile.
