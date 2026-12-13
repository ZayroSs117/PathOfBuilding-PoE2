# Suivre un personnage dans PoB 2

1. Sauvegarde une copie de ton build si tu y testes du matériel ou des passifs. **Auto Refresh** réimporte les données du personnage dans les ensembles actifs du build ouvert. Il ne modifie rien en jeu.
2. Dans **Import/Export Build**, autorise PoB sur le site de Path of Exile, sélectionne ton personnage et choisis **60 seconds** dans **Auto Refresh**. L'heure de la dernière lecture s'affiche après la première réponse. Les données du jeu peuvent arriver en décalé.
3. Ouvre **Guide & coach** avec **Ctrl + 8**. Garde **Auto** pour suivre ton niveau ou choisis une étape pour préparer la suite. Le bouton **Ronarray** permet de remplacer le lien du guide.
4. Quand le suivi du personnage est actif, ouvrir **Guide & coach** lance aussi la lecture de Ronarray toutes les **60 s**. En haut à droite, choisis **30 s**, **60 s** ou **Manuel** pour régler le guide indépendamment du personnage. La fenêtre réduite du lecteur doit rester ouverte. Les deux suivis continuent sur les autres onglets du même build et sont à réactiver à la prochaine session.

## Lire le résultat

- **Actions** masque les gemmes déjà conformes. Clique sur une ligne pour voir la compétence concernée, la gemme brute à utiliser et les conditions connues. Le palier de gravure peut différer du chiffre romain dans le nom du soutien.
- **Suite** propose la prochaine action. **Soutiens** liste les changements de soutien. Essaie aussi « Que mettre dans Charged Slash ? » ou « Quelles gemmes améliorer ? ».
- Le comparateur suit la rubrique **Skill Gems** du guide. Il ne compare ni les passifs ni le matériel du guide. PoB importe ceux du personnage et calcule les statistiques sur le PC.
- Si le site est indisponible, la dernière lecture réussie reste visible. Une version intégrée du [guide de Ronarray](https://mobalytics.gg/poe-2/builds/cyclone-duelist-build-leveling-starter) fonctionne aussi hors ligne. Pour importer une seule étape à la main, copie les lignes numérotées de **Skill Gems** après les avoir dépliées, puis utilise **Coller les gemmes**.

Le coach répond par défaut avec les données du comparateur. Pour poser des questions plus libres, charge un modèle de conversation dans LM Studio et clique sur **IA locale**. Ce mode utilise le serveur local sur `127.0.0.1:1234`. Il reçoit le comparatif, la question et jusqu'à quatre messages précédents. L'historique reste en mémoire et ne figure pas dans les builds exportés.

## Installation depuis les sources sur un autre PC Windows

Pour le suivi automatique du guide, installe le SDK .NET 10 et WebView2, puis exécute cette commande depuis la racine du dépôt.

```powershell
dotnet build tools/GuideReader/GuideReader.csproj -c Release
```

Le lecteur utilise un profil WebView2 séparé pour lire les guides publics Mobalytics. Il ne reçoit ni les données du personnage ni les identifiants de connexion à Path of Exile.
