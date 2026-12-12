# Nebula Launcher

Lanceur Windows autonome avec détection matérielle et profil graphique adaptatif. L'interface VODKA séparée n'est pas requise : Nebula démarre directement le moteur. Il n'embarque aucun exécutable du jeu, aucune sauvegarde personnelle ni DLL de mod; l'illustration du launcher est intégrée séparément.

## Installation

Téléchargez `NebulaLauncher.exe` depuis la dernière publication GitHub et placez-le dans un dossier utilisateur. Au premier lancement, Nebula réutilise la configuration VODKA existante si elle est présente. Sinon, il demande le dossier de jeu une seule fois, puis télécharge l'archive officielle du moteur VODKA et les runtimes nécessaires depuis leurs éditeurs. Nebula vérifie le SHA-256 du moteur et utilise le script de vérification officiel pour les runtimes. Le moteur est conservé dans `%LOCALAPPDATA%\NebulaLauncher\engine`; l'interface `vodka-launcher.exe` n'est pas installée. Une connexion Internet est nécessaire pour cette préparation initiale. Les fichiers du jeu restent fournis par l'utilisateur.

## Mises à jour

Nebula vérifie le manifeste HTTPS de la dernière publication à chaque démarrage, compare la version, vérifie le SHA-256 du nouvel exécutable, puis installe la mise à jour après fermeture. Les paramètres et caches locaux sont conservés. Une fois cette version initiale installée, les nouvelles publications s'appliquent automatiquement au lancement suivant.

Pour publier une version, créez une publication GitHub avec un tag `vX.Y.Z`; GitHub Actions compile l'exécutable, calcule le SHA-256 et ajoute le manifeste et le binaire à la publication.

## Limites

Le profil choisit les options disponibles dans le moteur récupéré par Nebula et selon le matériel détecté. Le frame generation peut augmenter le compteur affiché sans augmenter au même niveau les images rendues; il ne garantit pas l'absence de saccades, de flou ou de latence. Les performances dépendent du jeu, du pilote, des caches et de la scène.

## Profil conduite urbaine

Sur les cartes de 8 Go, le profil vise au plus 1440p lorsque l’écran le permet, avec DLSS Qualité, le modèle K, une limite de rendu de 60 FPS et les textures un cran plus bas. Il réduit légèrement la distance de dessin (90 %) et la densité de foule/trafic (75 %) pour limiter les pics pendant les trajets. Les réglages restent modifiables dans Nebula et dans le panneau F10 du moteur.

Sur RTX 30, DLSS Super Resolution reste disponible, mais la génération d’images NVIDIA n’est pas prise en charge nativement. Nebula laisse le MFG tiers désactivé sur ces cartes, sauf pour le profil ciblé RTX 3070 / Ryzen 7 5800X / 32 Go : il sélectionne DLSS et MFG 2× si l’Unlocker et les runtimes XeMFG sont vérifiés. Les images générées ne remplacent pas les images rendues et peuvent ajouter latence, contours ou saccades; aucun multiplicateur ne garantit un FPS fixe.

Sur une RTX 3070 8 Go avec Ryzen 7 5800X et au moins 32 Go de RAM, Nebula détecte cette configuration et applique le profil conduite une fois par version de profil : DLSS Qualité à 1440p au plus, modèle K, MFG 2× quand XeMFG est validé, plafond de rendu 60 FPS, textures un cran plus bas, distance 90 %, foule et trafic 75 %. Avant l’écriture, il archive l’ancienne configuration et le fichier de réglages du jeu dans `%LOCALAPPDATA%\NebulaLauncher\config-backups`. Les prochains démarrages ne réécrivent pas les choix faits ensuite par le joueur.

## Pipelines

Avec VODKA 0.6.3 ou ultérieur, le moteur prépare les pipelines au démarrage et affiche sa progression. Nebula conserve le cache existant, laisse le moteur gérer ses workers adaptatifs selon le CPU et la RAM, et ne force pas la rétention de pipelines supplémentaires qui peut augmenter l’usage mémoire. La RAM système ne remplace pas la VRAM dédiée. Attends la fin de la bannière avant de charger une partie pour réduire les saccades. Une compilation complète à froid ne peut pas être garantie en 1–2 minutes : le temps dépend du cache, du jeu, du pilote et du PC. Ne supprime pas le cache pour accélérer une mise à jour.

## XeMFG

Sur les GPU RTX 20 à 50, Nebula vérifie les runtimes Intel XeSS requis par XeMFG. S’ils manquent, il les télécharge depuis la publication officielle Intel, vérifie les SHA-256 de l’archive et des fichiers, puis place `libxess_fg.dll` et `libxell.dll` dans le dossier XeMFG attendu par MFG Unlocker. Les DLL ne sont pas redistribuées depuis GitHub Nebula. Le téléchargement initial peut prendre quelques minutes selon la connexion.

## Compilation locale

Sur Windows avec le compilateur .NET Framework fourni avec le système:

```powershell
    .\Build-Release.ps1 -Version 1.0.1 -Repository lvblight/NebulaLauncher
```

La compilation crée `dist\NebulaLauncher.exe` et `dist\NebulaUpdate.json`.
