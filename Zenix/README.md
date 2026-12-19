# Zenix 1.17.10

Zenix est un menu autonome pour le mode histoire de GTA VI sous VODKA. Il possède sa propre interface à l'écran et ne s'ouvre pas dans **Menyoo > Plugins**.

## Utilisation

- Clavier : **F4** pour ouvrir ou fermer le menu sous VODKA.
- Manette : **R1 + flèche gauche**.
- Navigation : flèches directionnelles, Entrée pour choisir, Retour arrière pour revenir.
- Les raccourcis sont configurables dans **Settings > Hotkeys**.
- Sous VODKA, **Insert** ouvre le panneau de performances Zenix; son rechargement clavier ViceHook est désactivé après sauvegarde de `ViceHook.ini`, et le combo manette reste disponible. **F10** demeure le panneau de réglages VODKA.

Zenix regroupe les réglages de joueur, les armes, les véhicules, l'apparence, les déplacements, les lieux, les PNJ, le monde, les outils de caméra et les raccourcis. Les fonctions sont limitées aux natives et aux adresses vérifiées pour le build Xbox Series **1.0.2.1**; certaines options expérimentales restent verrouillées dans le menu. L'argent, les modèles et les tenues sont des fonctions de mode histoire uniquement.

Dans **Wardrobe > Tactical Outfit Pack**, **Zenix 3D Operator** charge un modèle externe `.glb` pour le personnage choisi, via l'hôte VIper et Model Replacement. Le modèle doit être présent dans `mods\models` et les deux modules VIper dans `viper\mods`; Zenix vérifie ces fichiers avant de demander l'application à chaud. Les entrées Multicam et Ratnik plus bas utilisent les vêtements natifs du jeu et sont marquées comme tels. Les tenues enregistrées par le jeu se trouvent dans **Wardrobe > Outfits > Save Current As...**.

Les enregistrements d'armes se trouvent dans **Weapons > Weapon Sound Mod**. Active **Recorded Firearm Audio** et règle **Recorded Shot Volume**. Ils couvrent les familles de pistolets, revolvers, SMG, fusils, mitrailleuses, fusils à pompe, snipers et armes lourdes. C'est une couche audio additionnelle pour les tirs de Jason/Lucia; les effets originaux du jeu restent audibles, donc le volume peut être baissé ou coupé. Sources CC0 et détail des familles dans `data/soundmods/weapons/README.md`.

**Vehicle Spawner > Sound Mods** garde un prototype moteur synthétique séparé, désactivé par défaut. Ce n'est pas un remplacement du son d'une voiture précise et il ne nécessite pas de Golf.

## Base et licences

Zenix est un fork personnalisé du menu open source [Kerosene](https://github.com/ACDevkit/Kerosene), sous licence MIT, et utilise [ViceHook](https://github.com/0x000NULL/vicehook), également sous licence MIT. Cette base apporte l'interface, le moteur de scripts, la navigation clavier/manette et les fonctionnalités testées. Zenix conserve les crédits, les avis de licence et les attributions tierces de Kerosene; consultez `LICENSE`, `sdk/vicehook/LICENSE`, `sdk/vicehook/NOTICE.md` et `release/THIRD-PARTY.txt`.

Le menu ne contient aucun fichier du jeu et n'ajoute pas de prise en charge du jeu en ligne.

## Compiler

Installe Visual Studio ou Build Tools avec **Desktop development with C++**, puis exécute `build.bat`. Il crée `build\Zenix.asi`; le SDK ViceHook fourni contient les interfaces de compilation. Pour jouer, VODKA charge `Zenix.asi` et `ViceHook.dll` depuis son dossier `mods`, puis ViceHook charge le menu. Nebula prépare et installe le paquet complet depuis l'onglet Mods.
