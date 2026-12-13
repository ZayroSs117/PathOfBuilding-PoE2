# Mon personnage dans PoB 2

L'accueil regroupe le suivi dans quatre vues. Pour y accéder depuis l'interface classique, clique sur **Mon personnage** ou utilise **Ctrl + 0**. Clique sur **PoB avancé** pour retrouver l'éditeur et les calculs.

| Vue | Ce que tu peux faire |
|---|---|
| **Mon perso** | Clique sur un objet pour lire ses bonus. **Jeu 1** et **Jeu 2** montrent tes armes principales et secondaires. Le choix sert à prévisualiser le matériel. Les statistiques restent celles du jeu actif dans PoB. |
| **Passifs** | Clique sur une ligne à gauche pour localiser le point sur l'arbre. **Guide seul** affiche le parcours en or. **Avec mon perso** compare tes passifs au guide. Sur une petite fenêtre, bascule entre **Liste** et **Arbre**. |
| **Gemmes** | Survole l’image ou le nom dans **Mes gemmes** à gauche et dans **Guide** à droite. La fiche explique l’effet, les valeurs disponibles et les prérequis. **Ctrl + molette** fait défiler une fiche longue. Clique sur **Actions** pour isoler les changements, puis sur une ligne du guide pour afficher le conseil. Sur une petite fenêtre, utilise **Mes gemmes** et **Guide**. |
| **Coach** | Pose une question sur les gemmes ou les prochains points. Le coach utilise la même étape que les deux vues précédentes. |

### Démarrage et suivi

1. Clique en haut à droite sur **Suivi** ou **Connexion**. Autorise Path of Exile si nécessaire et utilise **Choisir mon personnage**. La fréquence initiale est de 60 secondes.
2. Dans **Suivi**, règle séparément la fréquence du personnage et celle du guide. Par exemple, choisis **30 secondes** sur la ligne du personnage. PoB enregistre ce choix aussitôt et affiche le temps restant avant la prochaine vérification. **En pause** suspend le suivi du personnage, y compris au prochain démarrage. **Manuel** arrête les vérifications automatiques du guide.
3. La prochaine ouverture normale restaure une copie de travail dédiée au personnage suivi. Une fois la réponse de PoE reçue, le nom et l'identifiant doivent correspondre avant que PoB actualise l'équipement, les gemmes et les passifs. Les liens de build ouverts explicitement gardent la priorité.
4. En cas de coupure, la dernière copie enregistrée reste consultable et le suivi réessaie. L'heure de la dernière lecture s'affiche après une réponse valide. Si Path of Exile exige une nouvelle autorisation, passe par **Connexion**. Le renouvellement automatique dépend de la [durée de validité de l'autorisation de GGG](https://www.pathofexile.com/developer/docs/authorization).

La [documentation de l'API](https://www.pathofexile.com/developer/docs/reference#type-Character) réserve le contenu du sac à dos à PoE 1. Pour PoE 2, tu vois l'équipement, les flacons et les charmes transmis. PoB utilise les icônes publiques des objets quand elles sont disponibles et des silhouettes locales sinon.

La sélection du personnage, les fréquences et la copie de travail restent dans le dossier local **GuideCache**. Les images des objets sont mises en cache dans **EquipmentIcons**. Le fichier de suivi ne contient aucun jeton de connexion. Garde une copie séparée de tes simulations avant d'activer le suivi dans un build avancé.

### Lire une fiche de gemme

Survole **Rapid Attacks I** sous **Bloodied Blade**. La première ligne résume son rôle en français. Les lignes dorées donnent les effets du jeu en anglais. Le bandeau indique quelle compétence reçoit le soutien, même si tu en as équipé plusieurs exemplaires. Le chiffre romain fait partie du nom du soutien. Le palier de gravure est indiqué séparément.

Le panneau privilégie les images et les valeurs fournies par le personnage. Le lecteur du guide conserve les miniatures publiques disponibles dans son dossier **GemIcons**. Pour une gemme absente du personnage, PoB utilise ses données locales et les visuels disponibles. Si une valeur varie selon le niveau, la fiche peut afficher une plage. Les résumés français couvrent les étapes du Duelliste de Ronarray.

## Utiliser l'interface avancée

Dans **Options → Menu language / Langue**, choisis **Français** pour les menus principaux du build et l'import du personnage. **English** rétablit les menus d'origine. Le coach reste en français et les noms du jeu en anglais. Le reste de ce guide reprend les libellés anglais par défaut.

1. Sauvegarde une copie de ton build si tu y testes du matériel ou des passifs. **Auto Refresh** réimporte les données du personnage dans les ensembles actifs du build ouvert. Il ne modifie rien en jeu.
2. Dans **Character Import**, autorise PoB sur le site de Path of Exile si nécessaire. Sélectionne ton personnage et choisis **30 seconds** dans **Auto Refresh**. La mention **Saved for next launch** confirme l’enregistrement sur ce PC. Tu peux recharger la liste, importer manuellement les passifs ou les objets de ce personnage et fermer PoB. Le suivi reprend à la prochaine ouverture. Laisse PoB ouvert pour les vérifications périodiques. En cas de coupure ou de limite imposée par le serveur, le délai peut dépasser 30 secondes.
3. Ouvre **Guide & coach** avec **Ctrl + 8**. Garde **Auto** pour suivre ton niveau ou choisis une étape pour préparer la suite. Le bouton **Ronarray** permet de remplacer le lien du guide.
4. Quand le suivi du personnage est actif, ouvrir **Guide & coach** lance aussi la lecture de Ronarray toutes les **60 s** par défaut. En haut à droite, choisis **30 s**, **60 s** ou **Manuel** pour régler le guide indépendamment du personnage. La fenêtre réduite du lecteur doit rester ouverte. Les deux suivis continuent sur les autres onglets du même build.

## Suivre le trajet de Ronarray

1. Ouvre **Arbre** avec **Ctrl + 1** sur le Duelliste. En haut, à côté de **Ronarray**, clique sur **Voir le trajet**. Le bouton **Aide** résume les couleurs et les commandes.
2. Ouvre le menu **Auto** de cette barre. Les étapes de campagne sont **1–23**, **23–46** et **46–65**. Au niveau 28, Auto sélectionne **23–46**. Tu peux examiner une autre étape, puis choisir à nouveau **Auto**. Le même choix s'applique aux gemmes et aux passifs du coach. Le menu **Default** en bas sert à changer d'arbre PoB.
3. Clique sur **Guide seul** pour isoler en or les passifs et les chemins du guide. Déplace la vue en maintenant le clic gauche. Utilise la molette pour zoomer et survole un passif pour lire son nom. Les clics sur les passifs ne changent rien dans cet aperçu.
4. Clique sur **Avec mon perso**. Les traits et anneaux turquoise signalent les passifs communs. Un chemin rouge mène à un passif encore à prendre. Les repères dorés donnent l'ordre suggéré. Le compteur « acquis » concerne toute l'étape. Les passifs que tu as investis ailleurs restent hors de ce compteur.
5. Clique sur **Prochain point** pour zoomer sur le premier choix conseillé. **Vue globale** cadre l'étape entière. **Masquer** enlève les couleurs. Ces commandes ne modifient aucune allocation. En mode comparaison, cliquer sur un passif peut modifier ton build local. Seul le jeu dépense tes points en jeu.

## Suivre ton ascendance

Dans **Passifs**, clique sur **Ascendance** en haut de la liste de gauche. Sur une petite fenêtre, ce bouton se trouve aussi dans la barre du guide sur l’arbre. Clique sur une ligne pour centrer le nœud, puis sur **Passifs** pour revenir à l’arbre principal. L’aperçu laisse ton personnage et ton build PoB intacts.

Le compteur compare les points d’ascendance investis sur le trajet avec l’objectif du palier. **2 / 2** signifie que les deux points sont placés. Une ligne marquée **+** est un choix gratuit. Si le jeu ne transmet pas ta sélection, vérifie-la en jeu. Le solde des épreuves ne se déduit pas de ton niveau.

Pour le Duelliste **Master at Arms**, la [note de campagne de Ronarray](https://mobalytics.gg/poe-2/builds/cyclone-duelist-build-leveling-starter?ws-ngf5-f7d82102-7e77-4a44-ad24-33b67e8ae7bf=activeVariantId%2C5) précise l’ordre. Le lecteur garde les nœuds du palier choisi et tient compte des prérequis. Une fois tes points gagnés en jeu, suis les étapes suivantes.

| Points | Trajet | Choix |
|---|---|---|
| 1 et 2 | Passive Points → Manifold Master | Determination sur le jeu d’armes principal |
| 3 et 4 | Armour and Evasion → Formative Years | Pit Fighter pour Blood of the Arena |
| 5 et 6 | Attack Damage → Traditions of Combat | Karui Artefacts |
| 7 et 8 | Armour and Evasion → Defensive Styles | La note ne précise pas l’option. |

**Auto** suit ton niveau. Pour explorer la suite, passe de **23–46** à **46–65**, puis à **Early Endgame**. La variante **Endgame** affiche Pinpoint dans l’export consulté. Le suivi distingue cette variante de la campagne. En cas d’indisponibilité du lecteur, la mention **Guide intégré** ou **En cache** indique l’origine des données.

### Vérifier Weapon Mastery: Determination

Dans **Passifs → Ascendance → Avec mon perso**, survole **Determination**. La ligne **Acquise** indique le jeu d’armes. Ce choix gratuit ne consomme aucun point de spécialisation. Les chiffres rouges sous **Si tu retires ce passif** indiquent ce que tu perdrais.

- **Vampiric Boost** renforce une frappe de type **Strike** toutes les 6 secondes. Le coup renforcé inflige 30 % de dégâts physiques en plus et vole 30 % des dégâts physiques sous forme de vie, avant les limites du vol de vie. [Détail de l’effet sur PoE2DB](https://poe2db.tw/us/Vampirically_Boosted).
- **Parried** dure une seconde de plus. Dans **PoB avancé**, sélectionne **Parry** pour vérifier la durée. Sans autre modificateur, elle passe de 2 à 3 secondes.
- **Intimidate** se déclenche après une élimination sur les ennemis dans ta zone de Présence. Pour simuler ce cas, coche **Have you Killed Recently?** dans **Configuration** et vérifie la distance à la cible. Laisse la case décochée pour un boss seul sans élimination récente.

Dans **Configuration → Boosted calc mode**, garde **Average** pour une estimation sur la durée. PoB suppose que tu répètes la compétence à sa vitesse d’attaque, y compris pendant la canalisation de **Cyclone**. **Max Hit** simule un coup renforcé isolé. Dans **Calcs**, survole **Vampiric Boost** pour voir le calcul.

## Vérifier les points et les récompenses de quête

Dans **Passifs**, ouvre **Mes points** au-dessus de la liste de gauche. Si un solde est déjà affiché, clique dessus. Les récompenses de quête gratuites apparaissent à part. Par exemple, avec 33 passifs investis et 4 récompenses, le jeu peut envoyer 37 entrées. Le compteur du guide indique combien des 33 passifs appartiennent à l’étape choisie.

Pour l’arbre 1.0, le suivi reconnaît les 19 récompenses gratuites de la famille `QuestFlagRewardPassive` dans les [données du jeu publiées par ExileData](https://data.exiledata.dev/poe2/1.0.0.3.3/passive_skill_trees/Default.json). Il active les bonus fixes correspondants dans PoB quand ils sont disponibles, même si le jeu omet leur description. Chaque bonus compte une seule fois. Pour **Clan Relics**, le nom seul ne donne pas ton choix. Vérifie-le en jeu si le détail manque.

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

- Dans **Gemmes**, **Maintenant** indique la première action conseillée pour le palier suivi. **Détails** explique quels soutiens déplacer et les conditions à remplir. **Voir la suite** compare ton personnage au palier suivant sans changer tes passifs ni le suivi automatique. Clique sur **Retour** pour retrouver la liste actuelle.
- **Actions** conserve les améliorations facultatives. La mention **Améliorable** se base sur ton niveau. Vérifie aussi tes attributs avant de graver la gemme. Un remplacement précis est proposé quand le comparateur repère un seul échange possible. Le palier de gravure peut différer du chiffre romain dans le nom du soutien.
- Sur [l’étape 23–46 de Ronarray](https://mobalytics.gg/poe-2/builds/cyclone-duelist-build-leveling-starter?ws-ngf5-f7d82102-7e77-4a44-ad24-33b67e8ae7bf=activeVariantId%2C5), améliore **Charged Slash** en priorité. **Cyclone** apparaît dans le palier 46–65. Pour cette transition, PoB vérifie les objets équipés **Wake of Destruction**, **Greentusk** et le soutien **Ancestral Call I** sur Cyclone. Le « ? » invite à vérifier l’objet ou le lien en jeu. PoB ignore le contenu du coffre.
- Dans **Coach**, **Suite** reprend la progression et **Soutiens** liste les changements de soutien. Les calculs et les conseils fonctionnent sans modèle. Si tu actives LM Studio, le modèle local reçoit aussi le résumé de la progression à chaque question.
- Les icônes de soutien facettées donnent le palier de gravure. Le rouge indique Strength, le vert Dexterity et le bleu Intelligence. Le comparateur suit les gemmes et les passifs principaux du guide. PoB importe aussi ton équipement et calcule les statistiques sur le PC. La comparaison du matériel du guide reste manuelle.
- Si le site est indisponible, la dernière lecture réussie reste visible. Une version intégrée du [guide de Ronarray](https://mobalytics.gg/poe-2/builds/cyclone-duelist-build-leveling-starter) fonctionne aussi hors ligne. Pour importer une seule étape à la main, copie les lignes numérotées de **Skill Gems** après les avoir dépliées, puis utilise **Coller les gemmes**.

Le coach répond par défaut avec les données du comparateur. Pour poser des questions plus libres, charge un modèle de conversation dans LM Studio et clique sur **IA locale**. Ce mode utilise le serveur local sur `127.0.0.1:1234`. Il reçoit le comparatif, la question et jusqu'à quatre messages précédents. L'historique reste en mémoire et ne figure pas dans les builds exportés.

## Installation depuis les sources sur un autre PC Windows

Pour le suivi automatique du guide, installe le SDK .NET 10 et WebView2, puis exécute cette commande depuis la racine du dépôt.

```powershell
dotnet build tools/GuideReader/GuideReader.csproj -c Release
```

Le lecteur utilise un profil WebView2 séparé pour lire les guides publics Mobalytics. Il ne reçoit ni les données du personnage ni les identifiants de connexion à Path of Exile.
