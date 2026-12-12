# Nebula Launcher

Lanceur Windows autonome avec détection matérielle et profil graphique adaptatif. Le programme conserve les réglages et caches locaux de VODKA; il n'embarque aucun fichier du jeu, de VODKA, de sauvegarde ou de mod.

## Installation

Téléchargez `NebulaLauncher.exe` depuis la dernière publication GitHub et placez-le dans un dossier utilisateur. Au premier lancement, le lanceur détecte le matériel et demande le chemin du cœur VODKA si nécessaire.

## Mises à jour

Nebula vérifie le manifeste HTTPS de la dernière publication à chaque démarrage, compare la version, vérifie le SHA-256 du nouvel exécutable, puis installe la mise à jour après fermeture. Les paramètres et caches locaux sont conservés. Une fois cette version initiale installée, les nouvelles publications s'appliquent automatiquement au lancement suivant.

Pour publier une version, créez une publication GitHub avec un tag `vX.Y.Z`; GitHub Actions compile l'exécutable, calcule le SHA-256 et ajoute le manifeste et le binaire à la publication.

## Limites

Le profil choisit les options disponibles dans l'installation VODKA et selon le matériel détecté. Le frame generation peut augmenter le compteur affiché sans augmenter au même niveau les images rendues; il ne garantit pas l'absence de saccades, de flou ou de latence. Les performances dépendent du jeu, du pilote, des caches et de la scène.

## Profil conduite urbaine

Sur les cartes de 8 Go, le profil garde DLSS Qualité, DLSS Model Preset K, Frame Generation 2×, une netteté modérée, une limite de rendu de 60 FPS et les textures un cran plus bas. Il réduit aussi légèrement la distance de dessin (90 %) et la densité de foule/trafic (75 %) pour diminuer la charge quand la ville défile. Ces trois réglages restent ajustables dans Nebula et dans le panneau F10 de VODKA.

Les multiplicateurs MFG 3× à 6× apparaissent si le MFG-Unlocker est détecté. Nebula sauvegarde le multiplicateur choisi dans sa configuration. Ils augmentent les images générées, pas le rythme du rendu réel; un faible FPS rendu peut donc toujours provoquer latence, flou ou saccades. Le profil de conduite revient à 2×.

## Compilation locale

Sur Windows avec le compilateur .NET Framework fourni avec le système:

```powershell
    .\Build-Release.ps1 -Version 0.1.3 -Repository owner/NebulaLauncher
```

La compilation crée `dist\NebulaLauncher.exe` et `dist\NebulaUpdate.json`.

