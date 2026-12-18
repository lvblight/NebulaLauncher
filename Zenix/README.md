# Zenix 1.17.4

Zenix est un menu autonome pour le mode histoire de GTA VI sous VODKA. Il possède sa propre interface à l'écran et ne s'ouvre pas dans **Menyoo > Plugins**.

## Utilisation

- Clavier : **F4** pour ouvrir ou fermer le menu sous VODKA.
- Manette : **R1 + flèche gauche**.
- Navigation : flèches directionnelles, Entrée pour choisir, Retour arrière pour revenir.
- Les raccourcis sont configurables dans **Settings > Hotkeys**.
- Sous VODKA, **Insert** ouvre le panneau de performances Zenix; son rechargement clavier ViceHook est désactivé après sauvegarde de `ViceHook.ini`, et le combo manette reste disponible. **F10** demeure le panneau de réglages VODKA.

Zenix regroupe les réglages de joueur, les armes, les véhicules, l'apparence, les déplacements, les lieux, les PNJ, le monde, les outils de caméra et les raccourcis. Les fonctions sont limitées aux natives et aux adresses vérifiées pour le build Xbox Series **1.0.2.1**; certaines options expérimentales restent verrouillées dans le menu. L'argent, les modèles et les tenues sont des fonctions de mode histoire uniquement.

Dans **Wardrobe > Tactical Outfit Pack**, les préréglages multicam et Ratnik chargent de l'équipement militaire réservé aux PNJ, en dehors du catalogue normal de Jason et Lucia. Après l'application, sauvegarde la tenue dans **Wardrobe > Outfits > Save Current As...**. Chaque personnage a ses propres emplacements. Les armes assorties de style M4A1 et AK-12 se trouvent dans **Weapons > Loadouts**. Les ressources vestimentaires proviennent des kits présents dans les fichiers du jeu; aucun mesh externe n'est fourni.

Le mod de son se trouve dans **Vehicle Spawner > Sound Mods**. Activez **Nebula Turbo Layer**, puis conduisez : le son s'active automatiquement au volant. Réglez le volume sur cette page. Cette couche synthétique s'ajoute à l'audio du véhicule, qui peut rester audible en dessous. Elle ne modifie aucune archive audio protégée du jeu.

## Base et licences

Zenix est un fork personnalisé du menu open source [Kerosene](https://github.com/ACDevkit/Kerosene), sous licence MIT, et utilise [ViceHook](https://github.com/0x000NULL/vicehook), également sous licence MIT. Cette base apporte l'interface, le moteur de scripts, la navigation clavier/manette et les fonctionnalités testées. Zenix conserve les crédits, les avis de licence et les attributions tierces de Kerosene; consultez `LICENSE`, `sdk/vicehook/LICENSE`, `sdk/vicehook/NOTICE.md` et `release/THIRD-PARTY.txt`.

Le menu ne contient aucun fichier du jeu et n'ajoute pas de prise en charge du jeu en ligne.

## Compiler

Installe Visual Studio ou Build Tools avec **Desktop development with C++**, puis exécute `build.bat`. Il crée `build\Zenix.asi`; le SDK ViceHook fourni contient les interfaces de compilation. Pour jouer, VODKA charge `Zenix.asi` et `ViceHook.dll` depuis son dossier `mods`, puis ViceHook charge le menu. Nebula prépare et installe le paquet complet depuis l'onglet Mods.
