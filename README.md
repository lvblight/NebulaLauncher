# Nebula Launcher

Lanceur Windows avec détection matérielle, réglages et profils Nebula locaux, options HDR, alertes de performance, mise à jour automatique et HUD FPS/VRAM intégré au moteur (F9). L'interface VODKA séparée n'est pas requise : Nebula récupère et démarre directement le moteur officiel. Il n'embarque aucun exécutable du jeu ni sauvegarde personnelle. Le menu Zenix de mode histoire est livré dans le lanceur et s'installe explicitement dans le dossier `mods` de VODKA.

## Installation

Téléchargez `NebulaLauncher.exe` depuis la dernière publication GitHub et placez-le dans un dossier utilisateur. Au premier lancement, Nebula réutilise la configuration VODKA existante si elle est présente. Sinon, il demande le dossier de jeu une seule fois, puis télécharge l'archive officielle du moteur VODKA et les runtimes nécessaires depuis leurs éditeurs. Nebula vérifie le SHA-256 du moteur et utilise le script de vérification officiel pour les runtimes. Le moteur est conservé dans `%LOCALAPPDATA%\NebulaLauncher\engine`; l'interface `vodka-launcher.exe` n'est pas installée. Une connexion Internet est nécessaire pour cette préparation initiale. Les fichiers du jeu restent fournis par l'utilisateur.

Sur une installation neuve, Nebula amorce un profil Qualité selon le matériel détecté uniquement si aucun `settings.ini` n'existe dans le dossier de données. Les réglages existants ne sont jamais réécrits au démarrage. Sur un PC déjà configuré, les profils restent un choix manuel et le bouton d'application sauvegarde d'abord les fichiers actuels.

## Profils graphiques

La page **Configuration** propose **Économie**, **Équilibré**, **Qualité**, **Qualité maximale** et **Performances**. Ils adaptent résolution, DLSS/FSR disponible, détails de textures, reflets, ray tracing, densités et plafond natif de 30/40/60 FPS à la VRAM détectée. Ils changent d'abord les contrôles à l'écran; le bouton **Appliquer au prochain lancement** sauvegarde réellement les valeurs après avoir créé une copie de sécurité. **Restaurer les défauts graphiques** remet les valeurs neutres dans l'interface sans écrire les fichiers.

Les profils laissent Frame Generation désactivée pour une base stable. Le réglage manuel reste possible quand le runtime et le GPU le prennent en charge; les images générées ne valent pas autant d'images calculées par le jeu. VODKA 0.7+ permet aussi de régler la qualité des reflets (Low, Medium, High ou Ultra), qui s'applique au prochain lancement.

Nebula n'impose pas de plafond VRAM : VODKA n'en expose pas. Les profils limitent plutôt la résolution, la qualité des textures, les reflets et le ray tracing. **Mémoire système** agit sur la RAM, pas sur la VRAM; les mesures réelles se consultent dans le HUD F9 du jeu. VODKA prend en charge les réglages qu'il expose; Nebula n'ajoute pas de faux curseurs pour l'anti-aliasing, le filtrage anisotrope ou la résolution dynamique.

## Mises à jour

Nebula vérifie le manifeste HTTPS de la dernière publication à chaque démarrage, compare la version, vérifie le SHA-256 du nouvel exécutable, puis installe la mise à jour après fermeture. Les paramètres et caches locaux sont conservés. Une fois cette version initiale installée, les nouvelles publications s'appliquent automatiquement au lancement suivant.

Pour publier une version, créez une publication GitHub avec un tag `vX.Y.Z`; GitHub Actions compile l'exécutable, calcule le SHA-256 et ajoute le manifeste et le binaire à la publication.

Dans Outils, **Installer la dernière version VODKA** récupère l'archive de la publication officielle, vérifie son SHA-256, installe le moteur à côté de l'ancien puis bascule Nebula vers celui-ci. Cette action est manuelle; elle conserve les dossiers de réglages, sauvegardes et cache.

## Limites

Le profil choisit les options disponibles dans le moteur récupéré par Nebula et selon le matériel détecté. Une préparation des shaders peut réduire les saccades de première visite, mais ne peut pas éliminer chaque freeze; pilotes, mods, stockage et scènes chargées comptent aussi. Frame Generation augmente les images affichées sans accélérer au même niveau le rendu du jeu et peut ajouter latence ou artefacts.

## Profil net / stable

Le profil Qualité conseillé pour une nouvelle installation choisit DLSS Qualité sur RTX ou FSR Qualité sur Radeon, limite le rendu natif à 60 FPS, règle une netteté modérée et désactive le flou de mouvement et la profondeur de champ. Sur une carte de 8 Go, il plafonne la sortie à 1440p, baisse les textures d'un niveau et réduit le ray tracing. Il réduit aussi légèrement la distance de dessin et la densité de foule/trafic. **Qualité maximale** adapte ces limites : jusqu'à 8 Go, pas de 4K avec textures et RT au maximum; à 6 Go ou VRAM inconnue, 1080p, textures réduites et RT désactivé. L'enregistrement d'une combinaison manuelle risquée affiche un avertissement, que l'utilisateur peut outrepasser. Cela ne constitue pas un plafond matériel strict : VODKA ne fournit pas cette API.

Sur RTX 20/30, le modèle DLSS K garde un bon équilibre de qualité et de coût GPU; M/L restent proposés pour comparaison, mais peuvent coûter davantage sans FP8. Sur RTX 40/50, Auto laisse le moteur et le pilote choisir un modèle selon le mode. DLSS propose Ultra Quality, Quality, Balanced, Performance, Ultra Performance et DLAA quand le runtime le permet. Le profil RTX 3070 / Ryzen 7 5800X / 32 Go garde MFG 2× en option seulement si Unlocker et XeMFG sont vérifiés.

Avec VODKA 0.7+, les Radeon RDNA 2 et ultérieures sont prises en charge à titre expérimental et le profil choisit FSR. Sur Intel Arc, Nebula choisit XeSS Super Resolution si le runtime `libxess.dll` est installé, avec FSR comme secours. Les GPU Intel restent à vérifier sur du matériel réel. La génération XeSS (2× sur NVIDIA/AMD, jusqu'à 4× sur Intel Arc) reste une option séparée, désactivée par défaut. Le HUD F9 intégré affiche FPS et mesures sans installer d'overlay tiers.

Sur une RTX 3070 8 Go avec Ryzen 7 5800X et au moins 32 Go de RAM, le profil manuel garde DLSS Quality à 1440p au plus, modèle K, textures un cran plus bas, ray tracing réduit, plafond 60 FPS, distance 90 %, foule/trafic 75 %, et MFG 2× seulement si XeMFG est validé. Cela peut afficher jusqu'à 120 FPS si le jeu maintient 60 FPS natifs; les images générées n'apportent pas la réactivité d'un rendu natif à 120. Il désactive le flou de mouvement et la profondeur de champ, règle une netteté modérée et utilise une préparation de shaders équilibrée. Rien n'est appliqué à une configuration existante sans action manuelle; un enregistrement crée d'abord une copie de sauvegarde.

## Pipelines

Avec VODKA 0.7+, Nebula peut préparer les shaders avant de lancer le jeu : **Équilibré** prépare les compute shaders et les pipelines déjà utilisés; **Complet** fait plus de travail en amont; **Rapide** traduit sans précompiler les pipelines. Le cache est conservé et les marqueurs sont propres au GPU, pilote, moteur et mode choisi. Nebula reconnaît maintenant le manifeste VODKA déjà présent et le réutilise; VODKA complète les shaders manquants si nécessaire. Nebula laisse VODKA adapter le travail de fond à la mémoire disponible et ne force aucun budget VRAM ni rétention supplémentaire.

## XeMFG

Sur les GPU RTX, Nebula vérifie les runtimes Intel XeSS requis par XeMFG. Sur Radeon, l'installation initiale récupère les runtimes officiels FSR et XeSS pour les options de VODKA 0.7+. Les téléchargements et composants sont vérifiés par le script officiel; Nebula ne redistribue pas ces DLL sur GitHub.

## Zenix — menu autonome en jeu

L'onglet **Mods** propose **Installer / mettre à jour Zenix**. Nebula vérifie les empreintes du paquet, de `Zenix.asi` et de `ViceHook.dll`, vérifie que VODKA et le jeu sont fermés, puis installe le menu et ses données dans le dossier `mods` du moteur sélectionné. Les réglages du jeu, de VODKA et de Menyoo restent intacts. Le vieux `Zenix.dll` Menyoo installé par une version précédente n'est déplacé vers `Nebula-Zenix-backups` que si son empreinte correspond exactement à cette ancienne version.

Zenix est sa propre interface de menu en jeu, indépendante de Menyoo. Pour l'ouvrir sous VODKA : **F4** au clavier ou **R1 + flèche gauche** sur une manette PlayStation. Le panneau de performances Zenix s'ouvre ou se ferme avec **Insert** et affiche FPS, temps par image, 1 % faible, CPU/RAM du processus, ainsi que l'utilisation VRAM attribuée au jeu lorsque Windows DXGI la fournit. **F10 reste au panneau de réglages VODKA.** Lors de la première utilisation sous VODKA, Nebula sauvegarde `ViceHook.ini` puis désactive seulement sa touche de rechargement Insert; le combo manette reste. Les raccourcis se changent dans **Zenix > Settings > Hotkeys**.

Zenix est un menu de mode histoire hors ligne basé sur Kerosene (MIT), avec ViceHook (MIT). Les crédits et licences tierces sont inclus dans le code source et `ZenixPackage.zip`. Il ne permet pas de tricher en ligne. Les options de graphismes/DLSS de Nebula restent liées aux fonctions que VODKA expose réellement; Zenix n'invente pas de réglages du moteur.

Zenix 1.17.7 conserve les fonctions publiées en 1.17.6 : **Delta Force** et **Ratnik** comme tenues complètes enregistrables pour Jason et Lucia dans **Wardrobe > Tactical Outfit Pack**. Les tirs réels CC0 optionnels sont dans **Weapons > Weapon Sound Mod**; ce sont des couches pour les tirs du personnage et les sons originaux restent audibles. **Vehicle Spawner > Sound Mods** garde le prototype moteur synthétique désactivé par défaut. Les profils graphiques nets/stables sont dans **Graphiques** et restent adaptés au GPU, à la VRAM et à l'écran détectés; Nebula ne promet pas un nombre fixe de FPS. Le thème par défaut de Nebula est maintenant violet, avec une planète au bandeau.

La version 1.10.0 pousse **Police Mode** plus loin : les appels mènent à des braquages de banque ou de commerce avec deux suspects et un otage à secourir. Un agent d'accueil apparaît au commissariat pour ouvrir le casier de service. Les modèles de police se chargent pendant le service, et les interventions ont des repères dédiés. Zenix ne peut pas sauter directement une mission ; l'action Mission force un échec normal pour que le jeu affiche ses propres choix de reprise ou de saut.

La version actuelle ajoute aussi une action facultative **Appliquer le style moderne** (elle ne remplace pas l'apparence enregistrée avant sélection), un accès direct à la recherche de PNJ et au modèle Mandy, un Dominator Buggy présent dans les données du jeu, et une bascule rapide des balles explosives. Les véhicules et skins personnalisés nécessitent leurs propres fichiers de modèle et de texture compatibles.
## Compilation locale

Sur Windows avec les assemblages de référence .NET Framework 4.8 (présents dans Visual Studio/Build Tools):

```powershell
    cmd /c "cd /d Zenix && build.bat < nul"
    .\Build-Release.ps1 -Version 1.17.7 -Repository lvblight/NebulaLauncher -ViceHookPath Zenix\build\ViceHook.dll
```

La compilation crée `dist\NebulaLauncher.exe`, `dist\ZenixPackage.zip` et `dist\NebulaUpdate.json`. `ViceHook.dll` doit provenir du paquet VODKA compatible publié et être vérifié par SHA-256; le workflow GitHub épingle sa source et contrôle l'empreinte.
Le script repère le compilateur .NET Framework classique, Roslyn dans Visual Studio ou le compilateur Roslyn du SDK .NET.
