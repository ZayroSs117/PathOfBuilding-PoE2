# Suivre un personnage dans PoB 2

Dans **Options → Menu language / Langue**, choisis **Français** pour les menus principaux du build et l'import du personnage. **English** rétablit les menus d'origine. Le coach reste en français et les noms du jeu en anglais. Le reste de ce guide reprend les libellés anglais par défaut.

1. Sauvegarde une copie de ton build si tu y testes du matériel ou des passifs. **Auto Refresh** réimporte les données du personnage dans les ensembles actifs du build ouvert. Il ne modifie rien en jeu.
2. Dans **Import/Export Build**, autorise PoB sur le site de Path of Exile, sélectionne ton personnage et choisis **60 seconds** dans **Auto Refresh**. L'heure de la dernière lecture s'affiche après la première réponse. Les données du jeu peuvent arriver en décalé.
3. Ouvre **Guide & coach** avec **Ctrl + 8**. Garde **Auto** pour suivre ton niveau ou choisis une étape pour préparer la suite. Le bouton **Ronarray** permet de remplacer le lien du guide.
4. Quand le suivi du personnage est actif, ouvrir **Guide & coach** lance aussi la lecture de Ronarray toutes les **60 s**. En haut à droite, choisis **30 s**, **60 s** ou **Manuel** pour régler le guide indépendamment du personnage. La fenêtre réduite du lecteur doit rester ouverte. Les deux suivis continuent sur les autres onglets du même build et sont à réactiver à la prochaine session.

## Voir les prochains points de passif

1. Dans **Guide & coach**, clique sur **Passifs**, à droite de **Gemmes**. La fraction indique combien de passifs principaux de l'étape sont déjà pris. Le nombre de points investis dans ton personnage peut être différent.
2. Clique sur **Mes points** ou sur le solde en haut à droite, près de **Mon perso**. Si le jeu indique deux points disponibles, entre **2** puis confirme. Cette saisie reste en mémoire pour ce personnage, ce niveau et cet arbre. **Recalculer** l'efface.
3. Clique sur **Voir l'arbre** pour centrer le prochain point, ou sur une ligne pour voir un passif précis. Les anneaux turquoise indiquent les acquis, les anneaux corail les passifs manquants de l'étape. Les prochains points sont numérotés en or, jusqu'à cinq à la fois. À faible zoom, survole un anneau pour voir son rang. **Masquer** enlève cette superposition. Elle ne dépense aucun point.
4. Les groupes « Points 1 à 5 » partent de ta position actuelle. Ce sont les prochains points à placer dans l'ordre suggéré. Le coach suit les priorités numérotées de Ronarray et relie les objectifs par des chemins du guide. Il recalcule les étapes quand ton arbre change. Pour les niveaux 1 à 23, la note écrite de Ronarray donne un autre ordre. Clique sur **Liste** pour utiliser la **Note** et revenir ensuite à la liste.

L'[API de Path of Exile](https://www.pathofexile.com/developer/docs/reference) fournit les allocations et certaines récompenses. Elle ne donne pas le solde exact. **2+ libres** signifie « au moins deux ». **Solde à confirmer** signifie que PoB n'a pas assez d'informations pour garantir un point disponible. Les ensembles d'armes se partagent les points de spécialisation. Le trajet guidé couvre l'arbre principal et laisse de côté l'ascendance et les branches spécifiques aux ensembles.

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
