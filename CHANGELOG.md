# Notes de version

## 1.42.2 — Un seul moteur : Nebula Engine Beta

- La page Moteurs ne propose plus que Nebula Engine Beta; les textes ne citent plus les anciennes versions.
- Nebula cherche tout seul le moteur sur le PC : Nebula Engine Beta est utilisé dès qu'il est trouvé; un autre moteur est proposé, à accepter en un clic.

## 1.42.1 — Nebula s'ouvre même sans moteur

- Corrigé : sur un PC sans moteur, Nebula affichait « Nebula ne peut pas démarrer » et se fermait. Il s'ouvre maintenant, dit ce qui manque, et le bouton « Choisir mon moteur » permet d'indiquer un moteur déjà présent sur le PC.
- Rappel : Nebula ne fournit ni le jeu ni le moteur. Zenix s'installe une fois le moteur choisi.

## 1.42.0 — Mode police refait (Zenix 1.36.0)

- Braquages vivants : un braqueur menace les otages, un autre remplit le sac, les autres font le guet. Ils te voient arriver, répondent, puis se rendent, tirent ou partent en voiture. À l'intérieur dans les banques et magasins où l'on peut entrer, devant le bâtiment ailleurs.
- Corrigé : personnages enfoncés dans le trottoir, suspects immobiles et tournés n'importe où.
- Courses-poursuites : le conducteur te fuit par la route, des voitures de police te rejoignent, et ça finit par un accident, un arrêt ou une fuite à pied.
- Contrôle routier : le véhicule se gare au bord, tu parles au conducteur, tu juges ses papiers (vrais ou faux) et tu fouilles le véhicule. L2 ou Alt avec les flèches, sans ouvrir le menu.
- Pistolet paralysant, armes et radar donnés dès la prise de service ou l'uniforme. 23 véhicules de police et 28 tenues ou personnages de plus, dont Mendez.
- Policiers de la ville en bleu sur la carte : on peut leur parler et les emmener. Commissariats : arrivée dans la rue, entrée quand le jeu a un intérieur.
- Menottage et mise en cellule joués avec le suspect : il se retourne, tu lui passes les menottes, puis tu le pousses en cellule au commissariat.
- Tout sans ouvrir le menu : maintiens L2 / LT ou Alt, choisis avec Haut / Bas, valide avec Droite.
- Périmètre de police autour des scènes : une à trois voitures et leurs policiers, en bleu sur la carte. On peut leur parler de l'opération, et ils rejoignent la poursuite.
- Corrigé : une seule arme de service sur quatre quand tes places étaient prises. Tes pistolets te sont rendus à la fin du service.
- Moins de travail par image sur toutes les cartes quand « Diagnostic des crashs GPU » est allumé : le moteur n'écrit plus un texte pour chaque objet dessiné et regroupe de nouveau ses barrières. Le rapport de crash reste, sans le nom du programme de chaque dessin. Mesuré hors du jeu (11 000 dessins) : de 4,7 à 3,5 ms, contre 2,0 ms éteint.
- Contrôlé hors du jeu, pas encore en partie.

## 1.41.0 — Mise à jour depuis l'accueil et bilan de fin de partie

- Quand une nouvelle version est publiée, l'accueil l'affiche en haut : « Une nouvelle mise à jour est disponible. Voulez-vous la faire ? ». Oui la télécharge avec sa progression, vérifie son empreinte, l'installe et rouvre Nebula. Non laisse la version actuelle jusqu'au prochain démarrage.
- Nebula s'ouvre sans attendre la réponse d'internet. La fenêtre qui s'affichait avant l'ouverture n'existe plus.
- Si le téléchargement échoue ou n'est pas complet, rien n'est remplacé et l'accueil le dit.
- Quand le jeu se ferme, Nebula lit son journal et dit combien de saccades il y a eu, leur cause, et ce qui a fait crasher la partie.
- S'il connaît une correction, il propose de l'essayer à la partie suivante, puis compare : elle est gardée si elle aide, retirée sinon. Tes réglages ne sont jamais modifiés. Une case permet de le laisser corriger sans demander.
- Quand aucune correction n'est connue, l'accueil le dit.

## 1.40.1 — x3 et x4 de nouveau possibles, DLSS 5 corrigé

- RTX 40 : MFG-Unlocker (fichier vérifié) est chargé tout seul. Frame Generation 2×, 3× et 4× au choix, dans Nebula et dans F10.
- Au-dessus de 2×, le moteur met DLSS 5 en pause, car la carte peut planter. En 2×, les deux marchent ensemble.
- Nebula Engine 1.3 : DLSS 5 n'écrase plus les noirs et ne colore plus les bords. Contrôlé par le calcul, pas encore en jeu.

## 1.40.0 — Nebula Engine 1.1, sans Vodka

- Nebula Engine 1.1 : nouveau compteur F9 et nouveau panneau F10, en français, dessinés par Nebula. Le compteur ajoute la température et la fréquence de la carte NVIDIA. Contrôlé hors du jeu, pas encore en partie.
- Vodka est fermé : Nebula ne contacte plus aucune de ses adresses et ne cherche plus de moteur en ligne. Les moteurs sont ceux gardés sur le PC, vérifiés par leur empreinte.
- Si l'ancien launcher Vodka est ouvert, Nebula demande de le fermer et de le supprimer.
- Page Moteurs : ce que contient Nebula Engine, dont larp-more-better.
- Zenix 1.34.1 : les textes parlent de Nebula Engine.

## 1.39.0 — DLSS 5 plus visible et Zenix 1.34.0

- DLSS 5 : la différence calculée par le modèle est amplifiée, jusqu'à environ trois fois avec la Force à 100 % (F10). À 50 %, c'est la réponse du modèle telle quelle. Concerne Nebula Fusion 0.9.2.2 et Nebula Engine 1.0. Effet vérifié par le calcul, pas encore en jeu.
- Zenix 1.34.0 : page Délire (roulette du chaos, foule, circulation, bowling humain), carrière de policier, radar, éthylotest, améliorations et commandes spéciales du labo, une couleur et une icône par section.

## 1.38.0 — Nebula Engine 1.0 et réglage NVIDIA anti-crash

- Réglage NVIDIA perdu : une mise à jour du pilote peut effacer la mémoire réservée aux shaders du jeu, ce qui peut faire décrocher la carte (0x887A0005). L'accueil le signale et un bouton le remet, pour ce jeu seulement, avec l'autorisation de Windows.
- Nouveau moteur NEBULA ENGINE 1.0 : Tequila 0.6.0 (GPL-3.0, recompdev) compilé depuis son code source, avec la correction du crash du ray tracing. Les shaders sont à refaire une fois avec lui.
- Un moteur d'une autre famille a son propre dossier de shaders et de cache : changer de moteur ne touche plus aux shaders des autres.

## 1.37.0 — Moteur Nebula Fusion et crashs expliqués

- Nouveau moteur NEBULA FUSION : Vodka 0.9.2 (construit sur larp), les protections de Nebula, et la correction d'un crash du ray tracing présent dans les moteurs 0.21.2, 0.9.1 et 0.9.2. Le moteur ouvrait une donnée 3D disparue sans vérifier; il répond maintenant « échec » et le jeu passe à la suite. Vérifié hors du jeu, pas encore en partie. Aucun shader à refaire.
- L'accueil retrouve les crashs des 7 derniers jours dans les journaux du moteur et en donne la cause : ray tracing, jeu bloqué, carte graphique, mod ou jeu. Avant, il lisait un fichier qui n'était plus rempli et n'affichait rien.
- La page Moteurs montre ce que contient vraiment le moteur choisi.

## 1.36.0 — Moteur Vodka 0.9.2 et manette DualSense

- Moteur Vodka 0.9.2, sans refaire les shaders : images plus régulières quand le nombre de FPS est limité, et DLSS 5 attend plus longtemps avant de se rallumer quand la mémoire vidéo manque. La 0.9.1 reste disponible dans MOTEUR.
- Nouveau panneau MANETTE DUALSENSE (20 réglages) : gâchettes, vibrations, haut-parleur, barre lumineuse, pavé tactile, en USB et en Bluetooth.
- Plafond de 120 FPS rétabli : la 1.34.4 le ramenait à 60 par erreur.
- Filtre de netteté NIS de NVIDIA ajouté. Les modèles DLSS A à E, retirés par le moteur 0.9.2, ne sont plus proposés avec lui.
- Changer de moteur copie aussi les sous-dossiers de shaders.

## 1.35.0 — DLSS 5 sans redémarrage et nouvelles options du moteur

- DLSS 5 sur RTX 40 : la Frame Generation 2x de NVIDIA reste chargée. Avant, Nebula la coupait au lancement et F10 répondait « Restart required ».
- DLSS 5 sur 8 Go : calé tout seul au lancement (modèle à 50 %, une passe, modèle B plus léger, textures un niveau en moins). À 100 %, le moteur le mettait en pause aussitôt, faute de mémoire vidéo.
- Frame Generation coupée : Nebula demande quand même au moteur de charger le module NVIDIA, pour l'activer avec F10 (non vérifié en jeu sur RTX 40).
- Jusqu'à 13 options du moteur dans GRAPHIQUES : netteté des textures, filtrage 16x, reflets en pleine finesse, reflets bruts DLSS, voile jaune, et huit réglages DLSS 5.
- Garde-fou mémoire vidéo : un programme lourd comme Roblox Studio n'est plus oublié dans la liste.

## 1.34.4 — Plafond de 30 caché et mémoire

- Une limite d'images refusée par le moteur (par exemple 120) plafonnait le jeu à 30 vraies images par seconde sans le dire : Nebula la remplace par la valeur valide la plus proche (60).
- L'avertissement sur la mémoire de Windows s'affiche toujours : en 1.34.3 il était sauté quand la carte graphique avait encore de la place.
- Le réglage du mode DLSS explique qu'il vaut mieux le choisir avant de jouer : changé en pleine partie, il garde environ 700 Mo de mémoire vidéo jusqu'au redémarrage du jeu (mesuré sur RTX 4060).

## 1.34.3 — Corrections trouvées en jouant

- MFG-Unlocker : ses raccourcis posés sur les touches du jeu (Entrée = 4x, flèche bas = 2x) sont retirés avant le lancement. Mesuré sur RTX 4060 : 23 vraies images par seconde en 4x, 27 en 2x. Son panneau s'ouvre avec la touche Fin, plus avec Retour arrière.
- Nebula prévient quand la mémoire réservable de Windows est trop juste pour le jeu (environ 19 Go en ville) et nomme les programmes qui en prennent le plus.

## 1.34.2 — Textures à grande vitesse et mémoire vidéo

- Moteur 0.9.1 : la limite que le jeu met aux textures en conduite est assouplie quand la mémoire a de la place (option expérimentale du moteur, pas encore essayée en jeu).
- Avant de jouer, Nebula nomme aussi les gros programmes qui occupent la carte (Roblox Studio, par exemple). Il ne les ferme jamais lui-même.

## 1.34.1 — Nebula sur la base Vodka 0.9.1

- Le moteur Vodka 0.9.1 reçoit la protection de Nebula contre les pertes de carte graphique (RTX 20, 30 et 40).
- Les protections de mémoire pour les cartes de 8 Go restent propres à Nebula Engine 0.21.2.
- Pas encore essayé en jeu.

## 1.34.0 — choisis ton moteur

- Page Moteurs : passe de Nebula Engine à Vodka 0.9.1 et retour, en un clic. Réglages, mods et sauvegardes restent les mêmes.
- Image : route sans anneaux sous les phares et ombres sans carrés noirs (corrections de Vodka 0.9.1), avec les deux moteurs.
- Pas encore essayé en jeu.

## 1.33.1 — l'équipe arrive tout de suite

- Police : l'équipe et les suspects sont armés en un instant. La 1.33.0 perdait environ 8 secondes par personne.

## 1.33.0 — nouveau visage, police refaite, Aster en 3D

- Launcher : décor 3D fait dans Blender, bouton Jouer en dégradé, panneaux de verre, une couleur par page.
- Police : l'équipe est faite des vrais policiers du jeu (patrouille, SWAT, unité tactique, motards, plages). Tes balles ne les blessent plus. Ils mettent en joue, ordonnent de se rendre et passent les menottes tout seuls.
- Trois nouvelles interventions : collègues en danger, bagarre de rue, vol à l'arraché. Raid du SWAT avec assaut sur ton ordre et grenade assourdissante. Réglages : nombre de suspects, reddition, temps entre deux appels.
- Aster : armure refaite, gestes pour chaque pouvoir, planètes qui se fissurent et volent en morceaux.
- Menu Zenix plus beau, et véhicule préparé dès que tu le regardes dans la liste.
- Pas encore essayé en jeu.

## 1.32.1 — la vraie Sanchez 2 temps

- Tenues 3D : le jeu ne plante plus quand la tenue se pose pendant que le personnage se charge. Pas encore essayé en jeu.
- Apparition > Motocross > Sanchez 2 temps : celle du jeu (mission Child's Play), avec son propre moteur et son propre bruit. Pas encore essayée en jeu.

## 1.32.0 — vraies interventions, labo où l'on marche, assistant vocal

- Crash du 16 et du 22 décembre : la lecture qui faisait tomber le jeu est maintenant interceptée.
- Police : braquages avec alarme, cris et otages, récupération de drogue, descentes, attaques armées, raids du SWAT. Les scènes sont toujours dans la rue, là où l'on peut aller. Ta propre équipe te suit et monte avec toi.
- Labo mobile : l'achat prend l'argent liquide, puis BuckMe, sinon il va sur une ardoise. On entre debout dans le van, avec un poste pour chaque tâche.
- Assistant vocal hors ligne : maintiens B (L2 + Gauche) et parle.
- Radio du véhicule : ta musique Spotify, ou celle de tout lecteur du PC.
- Snapmatic : photos, filtres, légendes, publication dans un fil local.
- Pas encore essayé en jeu.

## 1.31.0.1 — stabilité, et le choc des mondes

- Moteur 0.21.1 : la compression des données de ray tracing est coupée sur les RTX 20, 30 et 40. C'est la dernière action notée avant la perte d'une RTX 4060, et elle avait déjà causé des pertes de carte sur RTX 50. La cause n'est pas prouvée.
- RTX 20 et 30 : le profil conseillé est allégé en 1440p (DLSS Équilibré ou Performance selon la carte), et le générateur d'images non officiel n'est plus activé d'office sur RTX 20. Tes réglages déjà enregistrés ne changent pas.
- Aster, L1 + R2 : il s'envole avec une aura noire, deux planètes apparaissent (L1 et R1 pour les changer), R2 les fait se percuter.
- Aster, L1 + Carré : trou noir. L1 + Triangle : pluie de météores.
- L'armure (à installer à part, elle n'est pas dans la mise à jour) existe pour Lucia, et elle est assez légère pour que le jeu ne la réduise plus.
- Les effets s'allègent seuls quand le jeu ralentit, et les explosions ne partent plus toutes dans la même image.
- Pas encore essayé en jeu.

## 1.31.0 — Aster, le combattant d'énergie

- Zenix, page Aster : un héros original en armure 3D, avec trois formes (Calme, Nova, Éclipse) de plus en plus fortes.
- À la manette, menu fermé : R2 + R1 maintenus puis relâchés pour le rayon stellaire, R1 + Carré pour le poing comète, R1 + Rond pour le dard, R1 + Triangle pour l'onde de choc, R1 + Croix pour le saut éclair, R2 + Triangle pour l'étoile filante, L1 + R1 pour se transformer.
- Les gens frappés s'envolent. Ceux que le rayon touche brûlent, perdent la tête puis disparaissent. Jamais Jason, Lucia, tes gardes du corps ou un personnage de mission.
- Modèle, images et sons fabriqués par Zenix. L'armure est pour Jason ; les pouvoirs marchent pour tout le monde.
- Pas encore essayé en jeu.

## 1.30.0 — police : radio, sommations, menottes

- Manette, sans ouvrir le menu : L2 maintenu + Droite fait l'étape suivante (sommation, menottes, escorte, voiture, cellule). L'étape est écrite en bas de l'écran.
- Trois sommations dites à voix haute. La personne se rend, refuse ou s'enfuit ; un braqueur armé qui refuse la troisième ouvre le feu.
- Radio : le central appelle avec ton numéro RIO (modifiable), avec les voix françaises de Windows, sans connexion. Se coupe dans Mode police > Radio et voix.
- Les interventions arrivent toutes seules : la première 20 secondes après la prise de service, puis l'une après l'autre.
- Braquages à l'intérieur quand le bâtiment est ouvert : deux braqueurs tiennent en joue les gens présents. Sinon la scène est devant.
- Les menottes du jeu. S'il les refuse, la personne garde les mains en l'air et le journal le dit.
- Corrigé : les braqueurs et les conducteurs en fuite étaient pris pour des personnages de l'histoire, donc impossibles à arrêter. Un suspect assis dans ta voiture était relâché à 450 m du braquage ; il reste maintenant assis, et il est remis à sa place s'il sort.
- Moteur 0.21.0. Pas encore essayé en jeu.

## 1.29.0 — police réparée, vraies motos cross, argent

- Zenix, mode police : les braqueurs, l'otage et l'agent d'accueil apparaissaient sur les toits. Ils sont maintenant dans la rue, devant le bâtiment. Hors des villes, la centrale propose les trois banques ou magasins les plus proches.
- Une seule ligne, « Étape suivante », fait toute l'arrestation. Les ordres sont répétés avant d'expirer, un suspect armé pose vraiment les mains en l'air, et l'arrestation assistée le fait monter avec toi puis le met en cellule.
- Zenix, Apparition > Motocross : les vraies motos tout-terrain du jeu (Sanchez, Manchez, Enduro) dans leurs 93 versions, à essayer et à enregistrer. Le son deux-temps fabriqué est coupé d'office.
- Argent : montant au choix, remplir le portefeuille, déposer son liquide, paie automatique, payé au kilomètre.
- Lanceur : l'analyse de la dernière partie dit enfin juste que ces attentes viennent du processeur, et de quoi. Pendant le jeu, Nebula rend sa part de mémoire de la carte.
- Pas encore essayé en jeu.

## 1.28.0 — téléphone en troisième personne et boutique

- Zenix : la caméra reste derrière le personnage quand le téléphone est sorti. Réglage : Joueur > Première personne > Téléphone en troisième personne, activé d'office.
- Zenix, Apparition > Boutique : voitures à acheter avec l'argent du jeu et rappelables depuis Mon garage, maisons, et cinq cryptos inventées dont le cours bouge toutes les 10 secondes.
- Maisons : la première fois, il faut entrer à pied et retenir l'endroit ; ensuite « Entrer » mène à l'intérieur.
- Tenues 3D : correction d'un plantage du jeu quand le chargeur remettait les textures d'un personnage que le jeu avait déjà libéré.
- Pas encore essayé en jeu. Les applications ne sont pas encore sur l'écran du téléphone.

## 1.27.0 — mode RTX 4060 et DLSS 5 visible

- Nouveau profil « MODE RTX 4060 » (GRAPHIQUES > profils spéciaux) : DLSS 5 à 50 %, DLSS Performance et Frame Generation NVIDIA 2× ensemble.
- Le rendu DLSS 5 choisi dans Nebula fonctionne avec le moteur 0.9 : ce moteur ne lisait plus l'ancien réglage et prenait son style le plus discret.
- Nouveau rendu « Très visible (cinéma) ». Les réglages DLSS 5 changés en jeu avec F10 sont gardés.
- Sur RTX 40, DLSS 5 et la Frame Generation 2× sans MFG-Unlocker ne sont plus signalés comme incompatibles. De 3× à 6×, le moteur met toujours DLSS 5 en pause.

## 1.26.1 — le bon multiplicateur d'images

- Le multiplicateur choisi dans Nebula (2x à 6x) est maintenant écrit dans le fichier que MFG-Unlocker lit vraiment, à côté du moteur. Avant, il partait dans le dossier du jeu et restait sans effet.
- Avec le générateur DLSS, le générateur XeSS de MFG-Unlocker est coupé : les deux étaient chargés en même temps sur la carte.
- Les autres valeurs du fichier sont gardées, et une sauvegarde est faite avant chaque changement.

## 1.26.0 — la Sanchez deux temps

- Spawner > Two-Stroke Sanchez : la Sanchez du jeu avec un moteur deux temps. Le son est fabriqué par Zenix (aucun enregistrement), la puissance arrive d'un coup à haut régime, et trois forces sont au choix.
- Convert the Bike You Ride : le même moteur sur la moto que tu conduis.

## 1.25.1 — les modèles 3D s'affichent vraiment

- Correction : Zenix écrivait les réglages des tenues 3D et du yacht dans un dossier que le chargeur ne lit pas. Aucune tenue 3D ne pouvait apparaître.
- Correction : les mesures du sol du yacht ne touchaient rien ; un sol de secours est prévu.

## 1.25.0 — un yacht et deux tenues 3D

- Zenix, Spawner > Yacht (expérimental) : un yacht de 72 m modélisé pour Zenix. Cinq ponts reliés par des escaliers, salon, cabine, bar, passerelle, deux hélipads, piscine ouverte sur la mer, bandes LED de six couleurs. Tu peux monter à bord et prendre la barre.
- Zenix, Garde-robe > tenues tactiques (expérimental) : deux tenues 3D pour Jason seulement. « Quay Guard » (bonnet, cache-cou, blason V) et « Forest Recon » (casque, vision nocturne, micro, lunettes, cagoule, bâtons lumineux).
- « Take the 3D Outfit Off » rend à Jason et Lucia leur propre corps.
- Chargeur de modèles modifié (LGPL-2.1, source fournie) : il peut poser un modèle 3D sur le bateau de ton choix.
- Limites : les murs et les rambardes du yacht n'arrêtent pas le joueur. Pas encore essayé en jeu.

## 1.24.0 — l'accueil en plein écran et le moteur en image

- Accueil : l'illustration occupe toute la largeur, jusque derrière la barre de titre, et se fond dans la page. Les chiffres de ta dernière partie sont posés dessus.
- Moteur : un schéma remplace les cartes. La planète Nebula est au centre, et chaque moteur repris est placé autour avec ce qu'il apporte.
- Un seul bouton « Jouer » par page.

## 1.23.0 — plus chic, et une alerte quand un programme ralentit le PC

- Nouveau style : fond presque noir, grands titres fins, boutons ivoire, cartes sobres. Le violet ne sert plus que de touche.
- L'accueil montre les chiffres de ta dernière partie : FPS moyens et au plus bas, saccades, mémoire vidéo. Les menus et chargements ne gonflent plus la moyenne.
- Nouvelle alerte sur l'accueil et avant le lancement : si un autre programme prend au moins 15 % du processeur, Nebula donne son nom et son pourcentage. Nebula ne ferme jamais rien lui-même.
- Le profil matériel est maintenant dans Outils.

## 1.22.1 — un seul moteur

- Retrait des boutons de la 1.22.0 qui installaient larp-more-better, VODKA et Tequila à côté, et de la carte Victory Bogdy. Nebula n'utilise qu'un moteur, Nebula Engine, qui reprend du code des autres.
- La page s'appelle maintenant **Moteur** et montre ce que Nebula Engine reprend de chacun.
- Si tu avais installé un de ces moteurs avec la 1.22.0, son dossier n'est pas supprimé.

## 1.22.0 — nouvelle interface et page Moteurs

- **Interface refaite** : plus de contours violets partout. Cartes unies aux coins arrondis, textes blancs et gris lisibles, titres en écriture normale, menu à gauche avec un bouton Jouer toujours visible, grande illustration à l'accueil.
- **Page Moteurs** : ce que Nebula Engine reprend de chaque moteur, et les versions officielles à installer à côté pour comparer : larp-more-better 0.8.1, VODKA 0.8.1 et Tequila 0.5.2. Chaque téléchargement vient de la page GitHub du projet et son empreinte SHA-256 est vérifiée. Chaque moteur garde son propre dossier, ses réglages, ses shaders et ses sauvegardes : rien ne change dans Nebula Engine.
- **Victory Bogdy** est affiché, mais il est réservé aux cartes AMD Radeon : Nebula donne seulement sa page officielle.
- **Graphiques** : les réglages d'écran et HDR ont leur propre groupe, et les deux colonnes ont à peu près la même longueur.
- Aucun réglage du jeu n'est modifié par cette version.

## 1.21.0 — nouveau look 3D et menu Zenix refait

- **Nouveau logo** : une planète 3D à anneaux remplace le « N » (icône du programme, en-tête, photo de profil et accueil).
- **Accueil refait** : gros bouton JOUER dans la bannière, planète qui bouge à part de l'illustration quand tu bouges la souris, cartes en relief bleu / violet / rose, barres de défilement fines à la couleur du thème.
- **Menu Zenix refait** : panneaux arrondis, icônes, interrupteurs, curseurs et touches dessinées, avec des animations douces. L'ancien look reste disponible (Paramètres > Apparence > Style du menu > Classique).
- **Accès rapide** (nouvelle page Zenix) : tes favoris (touche F sur n'importe quelle ligne), une recherche dans toutes les options, les dernières utilisées, et cinq profils qui remettent toutes tes options d'un coup.
- **Apparence Zenix** : taille du menu, nombre de lignes, opacité du fond, côté de l'écran, icônes, animations et cinq nouvelles couleurs.
- **Un seul moteur, le meilleur de chacun** : l'accueil montre ce que Nebula Engine reprend de Tequila, larp-more-better, VODKA, VODKA RDNA et Clancy.
- **Pour Nebula Engine 0.17.0** : l'eau et la mousse ne scintillent plus et cinq accélérations du processeur (larp-more-better 0.8.1); deux protections contre des fermetures brutales du jeu (Clancy 1.11.0). Vérifié contre le fichier du jeu 1.0.2.1, pas encore mesuré en jeu.
- **Correction de la 1.19.0** : la vérification de mémoire vidéo accusait Discord et l'overlay NVIDIA à tort. Elle se fiait à un compteur Windows faux (« 10 Go » pour Discord sur une carte de 8 Go qui n'en utilisait que 0,9 au total). Nebula lit maintenant l'occupation réelle de la carte et ne dit rien sous 1,5 Go.
- Le garde-fou DLSS 5 précise que les 4 à 9 images par seconde viennent du grand modèle, et propose le modèle à 50 %.
- Nouvelle option de diagnostic, coupée par défaut : mesurer ce qui coûte des FPS (`LARP_CARD_TIMES`).
- Pour Nebula Engine 0.16.0 : la protection des textures pour cartes de 8 Go ne s'appliquait jamais avec le profil Series S; elle s'applique maintenant. Pas encore mesuré en jeu.

## 1.20.0 — météo variée de larp-more-better

- Nouveau choix **Météo** dans Avancé : « Corrigée » (comme avant, par défaut) ou « Variée ». La météo variée vient de larp-more-better 0.8.1, qui l'a reprise de Beer 0.13.0. Elle ajoute plus de pluie, de brouillard, de nuages et d'orages en balade, par épisodes de 4 à 48 heures de jeu; 40 % du temps, le jeu garde sa propre météo, et les missions gardent la leur. Elle ne coûte pas de FPS. Elle demande Nebula Engine 0.15.0.
- Rien ne change dans tes réglages tant que tu ne choisis pas « Variée ».

## 1.19.0 — libérer la mémoire vidéo

- **Avant de jouer, sur une carte de 8 Go ou moins**, Nebula regarde quels programmes gardent de la mémoire de la carte graphique (les mêmes chiffres que la colonne « Mémoire GPU dédiée » du Gestionnaire des tâches). Si Discord ou l'overlay NVIDIA en gardent, il propose de les fermer avant le lancement : Oui (fermer puis lancer), Non (lancer sans rien fermer) ou Annuler. Rien n'est fermé sans ton Oui. Le navigateur est seulement nommé, jamais fermé, pour ne pas perdre tes onglets. `NEBULA_VRAM_CHECK=0` coupe cette vérification.
- (Explication fausse, corrigée en 1.21.0 : Discord et l'overlay n'étaient pas la cause.) Sur une RTX 4060 8 Go avec Discord et l'overlay NVIDIA ouverts, Windows ne laissait que 4,9 Go de la carte au jeu au lieu d'environ 6,5. Le jeu débordait de 1,4 Go dans la mémoire du PC et tombait à 14 vraies images par seconde.
- **Résolution « Auto / Comme l'écran »** : Nebula envoie maintenant la taille de ton écran (par exemple 2560×1440). Avant, il n'envoyait rien et le jeu reprenait sa propre résolution enregistrée, souvent 1920×1080, donc une image plus floue.
- Pour Nebula Engine 0.14.0, qui libère les pipelines inutilisés sur les cartes de moins de 10 Go (environ 1,3 Go de mémoire vidéo en jeu).

## 1.18.4 — mode léger pour les petits PC

- Le launcher passe tout seul en **mode léger** sur les petites configs : moins de 12 Go de RAM, 4 threads processeur ou moins, pas d'accélération graphique complète pour WPF, ou animations Windows coupées. Il retire alors les lueurs, les transitions de page, la parallaxe et l'inclinaison 3D. Toutes les pages et tous les boutons restent les mêmes, et rien n'est changé dans tes réglages.
- Le pied de page affiche « MODE LÉGER » et la raison. `NEBULA_LIGHT_UI=1` force le mode léger, `NEBULA_LIGHT_UI=0` le coupe.

## 1.18.3 — Nebula Engine 0.9.1

- Pour Nebula Engine 0.9.1 : le filtrage 16× et le DLSS 5 « Visible » sont maintenant le comportement normal du moteur; Nebula n'envoie plus rien par défaut. « Filtres d'origine du jeu » et « Discret (ancien rendu) » restent possibles.
- Avec un moteur plus ancien, Nebula envoie toujours les valeurs nécessaires.

## 1.18.2 — interface 3D réactive

- L'image d'accueil, les choix **QUE VEUX-TU ?** et les cartes de profils s'inclinent vers la souris, avec une lumière qui suit le curseur sur l'image d'accueil. Rien ne bouge quand la souris est immobile.
- Les trois choix de l'accueil sont maintenant des cartes orange (plus de survol bleu Windows).
- Prêt pour Nebula Engine 0.9.0 (base Tequila 0.5.1) : le nom et la version du moteur sont lus dans son dossier.

## 1.18.1 — correctif de démarrage et choix simples

- Corrige la 1.18.0 qui ne démarrait pas (apostrophe non échappée dans un texte).
- Accueil : bloc **QUE VEUX-TU ?** avec trois choix (Fluide, Équilibré, Le plus beau). Chacun ouvre GRAPHIQUES avec les réglages adaptés à ta carte; rien n'est écrit avant **Appliquer**.

## 1.18.0 — DLSS 5 plus visible et textures nettes au loin

- Nouveau réglage **Rendu DLSS 5** (Discret / Équilibré / Visible) dans le panneau DLSS 5. Il règle le « ton local » du modèle (`LARP_NR_LOCAL_TONE`) : 0 dans le moteur d'origine, 1 dans le kit NVIDIA Streamline. Le profil **DLSS 5 visible** le met sur Visible.
- Nouveau réglage **Filtrage des textures** : Auto ou 16× anisotrope (`LARP_ANISOTROPY`), pour des routes et des sols nets vus de biais. Les profils Qualité l'activent. La première partie en 16× recompile une fois les pipelines concernés.
- Ces deux réglages demandent le moteur Nebula Engine avec réglages DLSS 5 / filtrage 16× ; avec un moteur plus ancien, Nebula l'indique et le réglage n'a pas d'effet.
- Non vérifié en jeu : l'effet à l'écran et le coût en FPS restent à juger en partie.

## 1.17.12 — MFG jusqu'à 6× dans le dossier du jeu

- Le panneau MFG garde les modes 1× à 6×; choisir 5× ou 6× configure le jeu en 2× de base puis applique le multiplicateur MFG fixe.
- Corrige le chemin de `RTXMFG-Universal.json` : MFG-Unlocker le lit à côté de l'exécutable du jeu, pas dans le dossier du moteur.
- Crée ce fichier au premier **Appliquer** si le MFG-Unlocker vérifié est installé, avec une sauvegarde préalable lorsqu'il existe déjà.
- Ne modifie pas DLSS Super Resolution ni les autres réglages graphiques.

## 1.17.11 — confirmation explicite des mises à jour

- Une mise à jour du launcher propose maintenant **Oui / Non** avec **Non** sélectionné par défaut. Elle ne s'installe que si l'utilisateur choisit Oui.
- La page d'accueil garde un avis visible pour les nouvelles versions de Nebula Engine, avec **Mettre à jour** et **Plus tard**.
- Le paquet Zenix porte la même version que le launcher.

## 1.17.9 — MFG suit le réglage du jeu

- Corrige le mode **Comme la Frame Generation** : l'Unlocker suit maintenant le multiplicateur DLSS 2×/3×/4× demandé par le jeu, y compris les changements faits dans F10.
- À l'application, Nebula répare aussi un ancien `RTXMFG-Universal.json` resté en mode fixe même si les réglages affichés n'ont pas changé.
- Les modes fixes 5×/6× restent configurés séparément dans MFG-Unlocker.

## 1.17.8 — Nebula Engine 0.8.2 et profil local

- Le launcher installe, vérifie et met à jour le moteur Nebula depuis `lvblight/NebulaEngine`.
- Répare les shaders depuis la même version du moteur; les anciens fichiers sont sauvegardés avant mise à jour.
- Ajoute un avatar local et harmonise le HUD F9/F10 avec le thème violet planète.
- XeSS Super Resolution est choisi automatiquement sur Intel Arc quand la DLL est installée; FSR reste le repli.

## 1.17.7 — Correctif du démarrage Nebula

- Corrige le type WPF de la planète de la bannière (Shapes.Ellipse), qui empêchait le lanceur de démarrer.
- Garde le thème violet, les profils graphiques adaptatifs et les packs Zenix publiés en 1.17.6.

## 1.17.6 — Nebula Violet, tenues complètes et tirs enregistrés

- **Launcher Nebula Violet** : planète et lueur violettes dans la bannière, palette d'interface harmonisée, activée par défaut. L'ancien balayage animé en boucle est supprimé pour garder le launcher plus calme au repos.
- **Tenues tactiques complètes** : Delta Force et Ratnik utilisent maintenant des vêtements du vestiaire jouable de Jason/Lucia, appliqués séparément (haut camouflage, gilet, cargo, bottes, tour de cou et casque). Les tenues peuvent ensuite être enregistrées dans le jeu.
- **Armes** : option **Weapons > Weapon Sound Mod**, avec de vrais enregistrements CC0 de pistolet, fusil, mitrailleuse, fusil à pompe et sniper, mappés aux familles d'armes.
- **Niveau sonore** : le mod d'arme est une couche superposée et réglable; les sons du jeu restent actifs. La couche moteur synthétique des véhicules est désactivée par défaut.
- Les profils graphiques nets/stables, adaptatifs au matériel, restent accessibles dans **Graphiques**; Nebula ne promet pas un nombre fixe de FPS.

## 1.17.4 — Tenues tactiques et Sound Mods

- **Tenues tactiques chargées par Zenix** : préréglages d'inspiration Delta Force et Ratnik pour Jason et Lucia. Ils équipent de l'équipement militaire réservé aux PNJ, hors du catalogue normal des deux personnages, depuis les kits de vêtements du jeu.
- **Enregistrement en jeu** : après avoir essayé une tenue, ouvrez **Wardrobe > Outfits > Save Current As...** et choisissez un emplacement. Les sauvegardes de Jason et Lucia sont séparées.
- **Armes assorties** : deux préréglages de style M4A1 et AK-12 sont disponibles dans **Weapons > Loadouts** avec les armes présentes dans le jeu.
- **Sound Mods visible et fonctionnel** : l'overlay turbo Nebula suit maintenant le véhicule conduit et se règle depuis **Vehicle Spawner > Sound Mods**. Les sons sont des créations synthétiques et s'ajoutent à l'audio du jeu, qui peut rester audible en dessous.
- La Golf est retirée du spawner. Les ressources vestimentaires proviennent des kits présents dans les fichiers du jeu; aucun mesh externe n'est fourni.

## 1.17.3 — Sound mod Golf 7R

- **Sound mod original** : moteur turbo 4 cylindres synthétisé, sifflement turbo, passages DSG et crépitements à la décélération; aperçu WAV de 11 secondes, activation et volume dans le menu Zenix.
- **Menu mod** : la page Golf 7R expose l'état du modèle et du son; le spawn n'apparaît qu'après enregistrement de `golf7r` dans le jeu.
- Le modèle compatible doit être fourni séparément et enregistré sous le nom `golf7r`; le sound mod peut se superposer à l'audio donneur et n'écrase aucun fichier du jeu.

## 1.17.2 — Graphiques Ember et raccourci Golf 7R

- **Page Graphiques plus lisible** : cartes de profils, panneaux d'état DLSS 5 et MFG-Unlocker, descriptions et avertissements regroupés dans la nouvelle présentation Ember.
- **Interface plus légère au repos** : les animations de carte ne tournent qu'au survol et l'accueil n'entretient plus la bannière animée en boucle.
- **Menu Zenix amélioré** : le spawner regroupe les réglages, le nettoyage et la bibliothèque, avec une page dédiée Golf 7R et un contrôle de disponibilité avant de proposer le spawn.
- **Golf 7R conditionnelle** : l'entrée `golf7r` apparaît dans le catalogue add-on; le véhicule n'est spawnable qu'après détection du modèle par le jeu.
- **Modèle et audio non inclus** : aucun paquet Golf 7R compatible n'est présent dans le projet ou sur le PC. Le mod menu n'écrase aucun fichier audio du jeu; un pack de modèle et de son compatible reste nécessaire.

## 1.17.1 — Interface : état réel, profondeur, cartes vivantes

- **État réel au lieu de mots figés** :
  - l'en-tête affiche « GTA VI // VODKA 0.7.7 // PRÊT À LANCER » ou « JEU EN COURS » (vérifié toutes les 5 s, pas quand la fenêtre est réduite) ;
  - la barre latérale indique « JEU FERMÉ » ou « JEU EN COURS » ;
  - le pied de fenêtre donne la version de VODKA, la version de Zenix installée, la carte graphique et les fichiers de sauvegarde.
  - Ces zones affichaient avant « ONLINE », « SYSTÈME EN LIGNE » et « GARDE-FOU ACTIF », toujours pareil quoi qu'il arrive.
- **Parallaxe à la souris** : l'illustration de la bannière d'accueil et le fond suivent la souris, la lueur part dans l'autre sens pour donner de la profondeur. C'est calculé seulement quand la souris bouge, sans minuterie. Testé : souris immobile, 0 pixel de la bannière ne bouge ; souris de gauche à droite, 236 points de mesure sur 8 100 changent.
- **Cartes vivantes** : la bordure d'une carte s'éclaire en 150 ms au survol.
- **Textes corrigés** : plusieurs textes annonçaient « VODKA 0.7.6 » alors que la 0.7.7 est installée. Ils lisent maintenant la version installée.
- **Mesures** : fenêtre affichée en 3,4 s ; au repos, 0,08 % du processeur et 245 Mo de RAM (environ 254 Mo avant).
- Zenix : code inchangé. Seul son numéro de version suit celui de Nebula (la publication l'exige, sinon Zenix afficherait « mise à jour disponible »). La 1.17.0 n'a pas été publiée pour cette raison.

## 1.16.0 — Moniteur matériel en direct

- **Moniteur en direct** (page Outils), mis à jour toutes les 2 secondes :
  - processeur (%), RAM utilisée sur RAM totale ;
  - carte graphique : charge, température, fréquence et consommation, via `nvidia-smi` ;
  - VRAM utilisée sur VRAM totale ;
  - état du jeu, avec les vraies images par seconde lues dans le journal de VODKA pendant la partie ;
  - RAM utilisée par Nebula.
- **Léger** : le moniteur ne tourne que tant que la page Outils est ouverte. Il s'arrête, `nvidia-smi` compris, dès que tu changes de page, réduis la fenêtre ou fermes Nebula, et se coupe après 3 erreurs. Mesuré : 254 Mo de RAM pour Nebula avec le moniteur, contre 257 Mo avant.
- **Température du processeur** : affichée comme non disponible, car Windows ne la donne pas sans pilote du fabricant.
- **Sound Mod** : pas fait. VODKA n'a aucun moyen de remplacer les sons, et ceux du jeu sont dans `audio.rpf`, une archive protégée. Les remplacer voudrait dire modifier des fichiers protégés du jeu.

## 1.15.1 — Moins de saccades avec le profil « Net + fluide »

- Le profil « Net + fluide 8 Go » met maintenant NVIDIA Reflex sur « Activé » au lieu de « Boost ». Dans une partie d'une heure sur la RTX 4060 (Frame Generation 2×), Reflex Boost a causé 512 des 797 saccades : il retenait chaque fois l'image environ 37 ms.

## 1.15.0 — Zenix : Labo mobile

- **Labo mobile** (menu Zenix, à côté de « Mode Police ») : un mini-jeu d'empire criminel.
  - **Appli Concessionnaire** : achète un camping-car (Journey, Youga XL) ou un van (Taco, Boxville), payé avec ton argent du jeu. « Faire venir mon van » le ramène gratuitement.
  - **Labo** : monte à l'arrière du van (un siège arrière) et cuisine, à l'arrêt.
  - **Ta propre recette** : trois ingrédients inventés, une température et un temps de cuisson, comparés à une recette secrète propre à ta partie. Chaque fournée donne un indice, et la pureté fixe le prix. Tu peux nommer ton produit.
  - **Appli Fournisseur** pour acheter les ingrédients.
  - **Appli Serre** : six pots à planter, arroser et récolter.
  - **Appli Ventes** : un acheteur t'attend sur la carte. Certains sont des flics en civil.
  - **Appli Livreurs** : jusqu'à 3 livreurs, qui reviennent avec l'argent sauf s'ils se font arrêter.
  - **Police** : cuisiner près des gens fait monter les soupçons. À 100 %, descente au labo avec 3 étoiles de recherche.
- **Limites de cette version du jeu, annoncées dans le menu** :
  - pas d'intérieur où marcher dans le van, seulement ses sièges ;
  - pas de plantes en 3D, car aucune fonction ne permet de créer des objets ;
  - les gains passent par l'argent de poche, plafonné à 20 000 $ par le jeu.
- Compilé et traductions vérifiées sur GitHub. **Pas encore testé en jeu.**

## 1.14.2 — DLSS 5 vraiment actif dans le profil « Essai DLSS 5 »

- **Bug corrigé** : avec la Frame Generation et le MFG-Unlocker activés, VODKA 0.7.7 met DLSS 5 en pause pour toute la partie (« paused for openNR with DLSS FG and MFG Unlocker »). Le profil « Essai DLSS 5 » coupe maintenant aussi le MFG-Unlocker, et le ray tracing reste en Matériel.
- **Garde-fou au lancement** : si DLSS 5 est activé en même temps que la Frame Generation ou le MFG-Unlocker, Nebula prévient que VODKA le mettra en pause. Il propose de couper la Frame Generation et le MFG-Unlocker, de lancer quand même sans DLSS 5, ou d'annuler.
- **Accueil** : une partie où DLSS 5 a été mis en pause sans reprendre n'est plus présentée comme « DLSS 5 a tenu ». Nebula précise aussi que les FPS de cette partie ont été obtenus sans DLSS 5.
- **Bilan de partie** : le bilan se lit maintenant même quand le journal de VODKA est encore ouvert, alors qu'il affichait avant « Analyse de session impossible ».

## 1.14.1 — Le ray tracing n'est plus coupé par Nebula

- **Bug corrigé** : les profils « Net + fluide 8 Go » et « Essai DLSS 5 » coupaient le ray tracing, comme Économie, Performances, DLSS 5 sur 8 Go et Qualité maximale sur 6 Go. Or VODKA prévient que le jeu compte sur son ray tracing matériel pour l'éclairage. Coupé, il donne des intérieurs noirs pleins de points blancs, des portes et des meubles qui grésillent, et un bloom qui brûle l'image (CHANGELOG de VODKA, 0.4.5). Aucun profil ne le coupe plus.
- **Garde-fou** : choisir « Désactivé » dans Graphiques > Ray tracing demande maintenant confirmation, avec l'explication de VODKA.
- **Accueil** : après une partie jouée sans ray tracing, Nebula le signale en premier et propose le bouton « Remettre le ray tracing (Matériel) ». Ce bouton sauvegarde la configuration avant de la changer.

## 1.14.0 — Profil « Essai DLSS 5 » pour les cartes de moins de 16 Go

- **Essai DLSS 5** (Graphiques, cartes NVIDIA RTX de moins de 16 Go) : le vrai DLSS 5 de VODKA, pas une imitation.
  - Son modèle tourne à 25 % de résolution (`neural_rendering_scale`). Dans tes parties précédentes, il tournait en 2560×1440 et laissait 4 à 9 vraies images par seconde, quand VODKA ne le coupait pas faute de VRAM.
  - Pour lui faire de la place : DLSS Équilibré, ray tracing coupé, Frame Generation coupée, textures 1 niveau en moins, Reflex.
  - La jauge VRAM estime 6,70 Go sur 7,04 Go utilisables (8 Go). Rien n'est écrit avant « Appliquer ».
- **Garde-fou au lancement** : il ne bloque plus DLSS 5 quand le modèle est à 25 % ou 50 %. Son avertissement avait été mesuré avec le modèle à 100 %.
- **Après la partie** : l'accueil dit si DLSS 5 a tenu toute la partie, à quelle taille de modèle, et avec combien de vraies images par seconde.
- **Pas encore testé en jeu** : rien ne garantit que DLSS 5 soit jouable sur une RTX 4060.

## 1.13.1 — Bilan des crashs

- **Crashs** : l'Accueil indique les crashs des 7 derniers jours, lus dans `crashes.log` de VODKA.
  - Il donne la date du dernier, et dit si un mod (Zenix, ViceHook, Menyoo) est dans la pile ou seulement le code du jeu.
  - Il donne un conseil honnête : le garde anti-crash de VODKA 0.7.7 corrige une cause connue, sans garantir que ce soit la tienne.

## 1.13.0 — Compatible VODKA 0.7.7

- **VODKA 0.7.7** : toutes les variables utilisées par Nebula existent toujours dans cette version (vérifié dans `vodka.exe`). D'après le CHANGELOG de VODKA, la 0.7.7 utilise environ 0,9 Go de VRAM en moins sur une carte de 8 Go et fait beaucoup moins de saccades en conduite rapide.
- **Premier lancement** : il sera plus long. VODKA retraduit les shaders une seule fois. Le cache est gardé, Nebula ne le vide pas.
- **Jauge VRAM** : elle ignore les mesures des parties jouées avec une ancienne version de VODKA, et se recale à la prochaine partie. Sinon, elle aurait surestimé la VRAM nécessaire avec la 0.7.7.
- **Nouvelles options VODKA 0.7.7** (Graphiques > Performances, coupées par défaut) :
  - **Garde anti-crash : liste d'instances** (`LARP_INSTANCE_LIST_GUARD=1`). Le jeu 1.0.2.1 remplit une liste de taille fixe sans vérifier sa capacité, et plante quand elle déborde. Ce garde l'en empêche.
  - **Reflets sans rayures** (`LARP_P11_SPLIT=0`). Retire les rayures que la découpe « phase 11 » peut laisser dans les reflets.
- **Mode photo** : dans Outils, le nouveau bouton « Ouvrir mes photos » ouvre le dossier des PNG pleine taille de VODKA 0.7.7.

## 1.12.0 — Garde-fou VRAM sur mesures réelles, saccades par cause, nouvelles options

- **Garde-fou VRAM calé sur ta vraie partie** :
  - La jauge ajoute ce que la carte a réellement utilisé dans ta dernière partie, au-delà de l'estimation de VODKA (textures, monde).
  - Elle prend aussi le budget mémoire réellement mesuré par Windows.
  - Elle affiche sa source.
  - Exemple sur la partie du 16/12 à 20:32 : 7,31 Go prévus au lieu de 6,35 Go, pour 7,49 Go réellement utilisés.
  - Si tu changes la qualité des textures, l'écart mesuré est recalculé.
- **Saccades par cause** : après chaque partie, l'Accueil classe les saccades par cause :
  - affichage, chargement du monde, processeur, carte graphique, Reflex, shaders ou mémoire ;
  - pour chacune, le nombre et la durée moyenne ;
  - une explication et un conseil en français pour les deux causes principales.
- **Tes changements F10 sont gardés** : si Nebula était resté ouvert pendant une partie où tu as changé un réglage avec F10, il réécrivait ses anciennes valeurs au lancement suivant. Il relit maintenant le fichier avant d'écrire.
- **MFG-Unlocker** : le profil « Net + fluide » le remet sur « Comme la Frame Generation ». Sinon, un réglage en 6× passait par-dessus le 2× du profil.
- **Nouvelles options VODKA 0.7.6** (coupées par défaut, à cocher si tu veux les essayer) :
  - « Textures rattrapées plus vite » (`LARP_ADAPTIVE_MIP_LIMITS`) ;
  - « Priorité du chargement disque » (`LARP_DSTORAGE_PRIORITY=match`).
- Aucun de tes réglages actuels n'est modifié par la mise à jour.

## 1.11.2 — Interventions de braquage réparées

- **Braquages** : la scène demandait un modèle d'otage qui n'existe pas dans cette version du jeu. Elle échouait donc à chaque fois, et le braqueur déjà apparu était retiré : on n'entendait que l'appel de la centrale. Désormais :
  - les modèles utilisés existent bien dans le jeu ;
  - un second modèle sert de secours pour chaque rôle ;
  - le chargement a plus de temps et la scène est retentée 3 fois avant d'abandonner ;
  - s'il manque le second braqueur ou l'otage, l'intervention se joue quand même avec le suspect armé.
- **Appels aléatoires** : s'il n'y a pas de voiture pour une poursuite, la centrale envoie un braquage au lieu de ne rien donner.
- **Textes de la centrale** : textes de poursuite corrigés en français.
- **Pas encore testé en jeu.**

## 1.11.1 — Moins de RAM

Mesuré sur la RTX 4060 de test, sans le jeu.

- **Image de fond** : décodée à la taille de la fenêtre au lieu de 3840×2160 (environ 32 Mo économisés).
- **Version de Zenix** : `Zenix.asi` (3,6 Mo) n'est plus relu en entier à chaque page. Il est lu par morceaux une seule fois par version.
- **Analyse de la dernière session** : elle n'est refaite que si le journal VODKA a changé.
- **Pendant le jeu** : Nebula rend sa mémoire à Windows dès le lancement. Ta dernière session était tombée à 2 Go de RAM libre.
- **Résultat** :
  - au démarrage : 263 → 237 Mo ;
  - après plusieurs pages : 309 → 251 Mo de mémoire active, et 351 → 257 Mo de mémoire privée ;
  - pendant le jeu : environ 12 Mo de mémoire active.
- Aucun réglage du jeu ni de Nebula n'est modifié.

## 1.11.0 — Style VODKA, jauge VRAM et Mode Police étendu

- **Nouveau look « Ember »**, repris du launcher VODKA 0.7.6 : fond noir chaud, bordures fines, un seul accent orange, cartes arrondies, bouton principal orange plein. Grille, balayage et halos de l'hologramme sont retirés. Toutes les pages suivent, sans réglage à refaire. Le thème Hologramme reste disponible dans Outils > Apparence du launcher. Le compteur FPS garde ses couleurs (cyan, jaune, rouge).
- **Jauge VRAM en Go**, comme le launcher VODKA 0.7.6, dans Graphiques :
  - Chaque réglage lourd a son coût : base console, taille de sortie, Ray Reconstruction, DLSS 5, Frame Generation, Frame Warp, mode DLSS. Le total est comparé à 88 % de la mémoire de la carte, avec une barre par facteur et un repère de limite.
  - Verdict TIENT, JUSTE ou DÉPASSE.
  - **Ajuster pour tenir en VRAM** coupe dans l'ordre de VODKA ce qui dépasse : DLSS 5, Ray Reconstruction, Frame Warp, Frame Generation, mode Performance. Le DLSS lui-même n'est jamais coupé.
  - **Annuler l'ajustement** remet les valeurs d'avant. Rien n'est écrit avant « Appliquer ».
- **Profil « Net + fluide 8 Go »** (Graphiques, cartes NVIDIA de 8 Go). Il vise moins de VRAM, une image plus nette, plus de vraies images et moins de latence :
  - ray tracing coupé : c'est le plus gros poids en VRAM et en temps GPU sur 8 Go ;
  - textures 1 niveau en moins au lieu de 2, donc plus nettes ;
  - DLSS Quality gardé, avec une netteté de 0,3 au lieu de 1 : pas de halos ni de scintillement ;
  - Frame Generation 2× au lieu de 3× ou 4×, Reflex Boost, réserve VRAM de 1 Go, flous coupés.
  - L'éclairage est plus simple sans ray tracing. Rien n'est écrit avant « Appliquer ».
- **Mode Police** :
  - **Contrôle routier** : le véhicule devant toi s'arrête. Tu peux faire sortir le conducteur, le fouiller, lui mettre une amende (150 $) ou l'arrêter.
  - **Renforts** : deux agents arrivent et te suivent, jusqu'à quatre. Ils partent seuls sur le braqueur armé d'un braquage, et tu peux les envoyer sur ton suspect ou les rappeler.
  - **Poursuite en voiture** : un conducteur proche s'enfuit. Il faut l'arrêter puis l'écrouer, avec une prime de 1 500 $. Les interventions automatiques alternent braquages et poursuites.
  - Le mode Police est entièrement en français.
- VODKA : 0.7.6 reste la dernière version publiée. Ses réglages HDR, ses alertes F11 et ses empreintes de runtimes sont déjà dans Nebula depuis la 1.9.0.

## 1.10.0 — Braquages et interventions Police

- **Braquages jouables** : appels de banque ou de commerce vers un lieu proche, avec deux suspects, un otage, des repères dédiés sur la carte et un objectif affiché dans Mode Police. Il faut secourir l'otage et maîtriser les suspects; les arrestations se terminent toujours au commissariat.
- **Commissariat vivant** : fais apparaître un agent d'accueil sur place, approche-toi de son repère bleu et parle-lui pour accéder au casier d'uniformes, d'armes et de véhicules.
- **Moins d'attente** : les modèles de police et de braquage commencent à charger en arrière-plan dès la prise de service. Les véhicules commencent leur chargement dès la demande, même s'ils attendent déjà dans la file. Les uniformes utilisent directement la tenue par défaut du modèle au lieu de refaire le même habillage.
- **Repères plus lisibles** : objectif rose pour le commerce, suspects rouges, otage bleu; le menu Police affiche les suspects restants et l'état de l'otage.

## 1.9.0 — Mode Police et réglages VODKA 0.7.6

- **Mode Police dans Zenix** : service, sélection de personnes, mains en l'air, fouille, arrestation simulée, escorte, placement dans un véhicule, dépôt au commissariat, interventions aléatoires, uniforme, armes et véhicules de service.
- **Stations** : liste des postes de police et commissariats du fichier de lieux, triée par distance, avec téléportation et casier de service. Le casier peut rester limité aux environs d'une station ou être autorisé partout.
- **Mission** : le jeu n'expose pas de commande fiable pour passer directement une mission. « Forcer l'échec » ouvre l'écran d'échec du jeu, qui propose les options de reprise ou de saut lorsqu'elles existent.
- **Graphismes HDR** : quatre nouveaux réglages du moteur VODKA 0.7.6 : luminosité de crête, luminosité générale, niveau des noirs et luminosité du HUD.
- **Alertes de performance F11** : choix Auto / Toujours / Désactivé repris du moteur VODKA 0.7.6, avec la bannière de limiteur en jeu.
- Le profil DLSS 5 reste facultatif et désactivé dans le profil net pour les cartes de moins de 16 Go ; le garde-fou de lancement de la 1.8.3 prévient avant toute session à risque.

## 1.8.4 — Frame Generation 5× et 6×

- **Multiplicateur MFG-Unlocker** : nouveau choix dans Graphiques, juste sous « Frame Generation » : « Comme la Frame Generation », 5× ou 6×.
  - VODKA s'arrête à 4×, MFG-Unlocker va jusqu'à 6×.
  - Il faut « DLSS » comme générateur, une Frame Generation de 2× à 4× et MFG-Unlocker coché.
  - Nebula écrit le multiplicateur dans la configuration de MFG-Unlocker, après une sauvegarde, seulement quand tu le changes dans Nebula.
  - Le choix s'affiche sur les RTX 20, 30 et 40 qui ont MFG-Unlocker. Les RTX 50 ont la génération multiple native.

## 1.8.3 — Garde-fou DLSS 5 au lancement

- **Garde-fou DLSS 5** : sur une carte de moins de 16 Go, si DLSS 5 Neural Rendering est encore activé, Nebula s'arrête avant de lancer le jeu et propose trois choix :
  - le couper puis lancer, sans changer le reste des réglages ;
  - lancer quand même avec DLSS 5 ;
  - ne pas lancer.

  Mesuré sur une RTX 4060 8 Go en 1440p : 4 à 9 vraies images par seconde, ce qui donne un jeu au ralenti qui ne répond plus. Avant, Nebula lançait le jeu sans rien dire.

## 1.8.2 — Petit compteur FPS

- **Petit compteur FPS Nebula** : un seul chiffre, en haut à droite de l'écran pendant la partie, qui montre les images que tu vois vraiment.
  - Avec Frame Generation (MFG-Unlocker compris), c'est le nombre d'images affichées. Sans, ce sont les vraies images.
  - Calcul : vraies images par seconde × images affichées pour chaque vraie image (`presented_each`). Les deux valeurs viennent du journal VODKA. Mesuré en 6× : 15,2 × 6 = 91, le même chiffre que le « (91) » du HUD F9.
  - Mis à jour toutes les 5 secondes, au rythme du journal VODKA. Couleur cyan à 60 FPS et plus, jaune à partir de 30, rouge en dessous.
  - Les clics passent au travers, et il se ferme avec le jeu.
  - Il est activé par défaut. Pour le couper : Graphiques > « Petit compteur FPS Nebula ». Il demande l'affichage du jeu en fenêtre sans bordure, comme le lancement par défaut de Nebula.

## 1.8.1 — Image nette et Frame Generation qui reste

- **Le bouton DLSS 5 n'abîme plus l'image sur les cartes de moins de 16 Go.**
  - Mesuré sur une RTX 4060 8 Go en 1440p : avec DLSS 5 Neural Rendering, il faut 95 à 134 ms de GPU par image, soit 6 à 9 vraies images par seconde. VODKA finit par le couper faute de mémoire vidéo, et les routes et les passants se chargent en retard.
  - Sur ces cartes, le bouton applique maintenant le profil le plus beau qui reste fluide : DLSS Qualité, textures nettes (1 niveau en moins sur 8 Go au lieu de 2), distance de vue, foule et trafic à 100 %, reflets hauts, DLSS 5 coupé.
  - DLSS 5 reste proposé à partir de 16 Go de mémoire vidéo.
- **« Revenir à mes réglages d'avant » remet les vrais réglages d'avant DLSS 5.** Avant, chaque clic sur le bouton DLSS 5 sauvegardait l'image DLSS 5 elle-même, et le retour remettait donc DLSS 5.
- **Le multiplicateur choisi dans MFG-Unlocker est gardé.** Avant, Nebula le remettait à sa propre valeur (2×) à chaque lancement, et le 3× ou le 4× choisi en jeu ne restait pas. Nebula ne l'écrit maintenant que si tu changes la Frame Generation dans Nebula.
- **Accessibilité** : les boutons du menu de gauche ont à nouveau un nom lisible par les lecteurs d'écran. Il avait disparu en 1.8.0 avec l'ajout des icônes.

## 1.8.0 — Nouvelle direction artistique et garde-fou renforcé

- **Nouvelle direction artistique « hologramme cyber »** :
  - fond noir bleuté avec une grille lumineuse et un balayage animé ;
  - cadre néon cyan et violet ;
  - logo hexagonal lumineux ;
  - police Bahnschrift ;
  - menu avec icônes et onglet actif lumineux ;
  - boutons à angles vifs avec un halo au survol ;
  - panneaux en verre sombre ;
  - titres en dégradé holographique ;
  - témoin « système en ligne » animé.
- **Garde-fou** :
  - **Résolution d'écran** : Nebula lit la résolution native de l'écran et prévient si Windows l'affiche plus bas (par exemple 1440×1080 sur un écran 2560×1440). Dans ce cas, le jeu sort à cette taille et l'image est étirée et floue.
  - **DLSS 5 coupé par VODKA** : l'analyse de session le détecte (« mémoire vidéo insuffisante ») et le dit clairement. Avant de réessayer, le bouton DLSS 5 prévient, puis libère plus de mémoire vidéo : textures 2 niveaux en moins et réserve VRAM à 0 sur les cartes de 8 Go.
  - **Mémoire du PC presque pleine** : signalée avant le lancement (moins de 3 Go libres) et dans l'analyse de session, quand VODKA a ralenti la préparation des pipelines.
  - **Frame Generation 4× à 6× sans génération multiple native** : Nebula prévient que chaque fausse image coûte des vraies images et de la latence.
- **Zenix** : nouveau thème futuriste « Nebula Hologram » (cyan électrique et violet, cadre lumineux), dans Paramètres > Apparence > Couleur d'accent.

## 1.7.0 — Graphismes DLSS 5 en un clic

- **Bouton « GRAPHISMES DLSS 5 + FPS »** sur l'accueil et dans Graphiques, pour les cartes NVIDIA RTX. Un clic, une confirmation, et Nebula fait le reste :
  - **il télécharge DLSS 5 Neural Rendering si nécessaire** : la bonne version pour ta carte (RTX 50 signée NVIDIA, ou openNR pour RTX 20/30/40), depuis la même source et avec la même empreinte SHA-256 que VODKA 0.7.5, en arrière-plan ;
  - **puis il applique le profil DLSS 5** :
    - DLSS 5 activé, à 25 % sur 8 Go, 50 % sur 12 Go et 75 % au-delà ;
    - DLSS en Équilibré (Qualité en 1080p) ;
    - Frame Generation DLSS 2× et Reflex ;
    - image sans flou ;
    - ray tracing coupé sur les cartes de 8 Go pour payer le coût du DLSS 5.
- **« Revenir à mes réglages d'avant »** remet en un clic les réglages sauvegardés juste avant (`config-backups\avant-dlss5-*`).
- DLSS 5 n'est pas inclus dans le fichier de Nebula : la DLL fait environ 270 Mo et vient de NVIDIA, qui ne permet pas de la redistribuer ainsi. VODKA aussi la télécharge à part. Nebula la récupère tout seul, sans rien à faire à la main.

## 1.6.0 — Nebula autonome

- **Plus besoin du launcher VODKA.** Nebula vérifie à chaque démarrage si une nouvelle version de VODKA est sortie et l'annonce sur l'accueil. Le bouton « Mettre à jour VODKA » installe la nouvelle version **dans ton dossier actuel** :
  - l'archive officielle est vérifiée avec l'empreinte SHA-256 publiée par GitHub, et une empreinte fausse n'écrit rien ;
  - seuls les fichiers de l'archive sont remplacés, après une copie dans `Nebula-engine-backups` ;
  - mods, Zenix, runtimes DLSS, caches de shaders et de pipelines, sauvegardes et réglages restent tels quels : **aucune recompilation des pipelines**.
  - L'ancienne mise à jour installait VODKA dans un nouveau dossier, ce qui laissait les mods et Zenix derrière.
- **Gestionnaire de runtimes** dans Outils, avec l'état de chaque runtime (vérifié, autre version ou absent) contrôlé avec les empreintes de VODKA 0.7.5 :
  - Direct3D 12 Agility SDK ;
  - DLSS (upscaler), DLSS Ray Reconstruction, Streamline (DLSS Frame Generation et Reflex), MFG-Unlocker et DLSS INT8 ;
  - FSR et XeSS ;
  - SDL3 ;
  - Reflex 2 Frame Warp ;
  - DLSS 5 Neural Rendering.
- **« Installer ce qui manque »** utilise le script officiel de VODKA (empreintes et signatures), en arrière-plan. Seuls les runtimes absents et utiles à ta carte sont installés, et un fichier déjà présent n'est jamais remplacé. L'accueil signale ceux qui manquent.
- **Détection automatique du jeu** : `game_scarlett_master.exe` est cherché dans le réglage du launcher VODKA, le Bureau, les Téléchargements, les Documents et chaque disque, avant de te demander le dossier.
- **Détection des mods** : Zenix (avec sa version), son chargeur ViceHook, Menyoo, TrueKeys et le nom ou la version des autres modules. Les dossiers de données sont aussi listés, et l'accueil montre ce qui a été détecté.
- **Zenix 1.6.0** : trois heures prédéfinies dans « Heure et météo » (lever du soleil 06:00, heure dorée 18:30, heure bleue 20:15), traduites en français.
- Le texte sur DLSS 5 indique enfin le fichier pour RTX 20/30/40 (openNR, pilote 610.88 ou plus) en plus de celui des RTX 50.

## 1.5.0

- **Analyse de ta dernière session** sur l'accueil : Nebula lit le journal de VODKA et donne les images calculées par le jeu (moyenne et minimum, avant Frame Generation), la VRAM maximale, les saccades, puis ce qui a limité (carte graphique, processeur ou mémoire) avec les réglages à changer. VODKA ne fait pas ce bilan.
- **Vérification avant lancement** : Nebula signale avant le départ ce que VODKA refuserait ou ignorerait, alors que VODKA ne l'écrit que dans son journal. Par exemple : DLSS 5 ou Frame Warp activés sans leur fichier ou sans upscaler, Frame Warp avec la Frame Generation FSR ou XeSS, 3×/4× sans RTX 50 ni MFG-Unlocker.
- **DLSS 5 Neural Rendering et Reflex 2 Frame Warp installables depuis Nebula** : mêmes paquets, adresses et empreintes SHA-256 que « Get Runtimes » de VODKA 0.7.5. Le téléchargement se fait en arrière-plan, après confirmation. Une empreinte fausse n'écrit rien, et aucun fichier existant n'est remplacé.
- **VODKA 0.7.4 et 0.7.5** :
  - Reflex 2 Frame Warp et sa portée (1,0° à 4,0°).
  - DLSS 5 à 25 %.
  - Correctif pluie (`LARP_RAIN_FIX`).
  - Workers de rendu en Auto, que VODKA choisit selon le processeur.
  - Envoi GPU direct en test (`LARP_HEAP_DIRECT`).
- Zenix passe en 1.5.0 pour rester aligné avec Nebula ; son menu n'a pas changé dans cette version.

## 1.4.0

- **VODKA 0.7.3** : les libellés et la validation des réglages suivent la 0.7.3. Les carrés noirs de 16×16 pixels sur le sol étaient un bug de VODKA 0.7.2 sur les RTX 40 (deux shaders d'ombres du soleil), corrigé dans la 0.7.3. Nebula ne met plus ces carrés sur le compte de Ray Reconstruction : le profil Qualité max l'active de nouveau avec le DLSS, et le profil Qualité aussi au-delà de 8 Go.
- **DLSS 5 Neural Rendering sur RTX 20, 30 et 40** : comme dans VODKA 0.7.3, la ligne se déverrouille quand le chargeur openNR (`dlss-nr-compat\nvngx_dlssnr.dll`) est installé et que le pilote NVIDIA est en version 610.88 ou plus récente. Sur RTX 50, il faut le fichier signé de NVIDIA. Sinon, Nebula indique exactement ce qui manque (carte, pilote ou fichier, à récupérer avec « Get Runtimes »).
- **Workers de rendu** réglés comme dans VODKA 0.7.3 selon le nombre de threads : 6 jusqu'à 12 threads, 7 à 14, 8 à partir de 16.
- **Deux options en test de VODKA 0.7.3** dans Moteur VODKA : décompression des textures par vagues (`VODKA_BATCH_DETILE`) et barrières GPU ciblées (`VODKA_SCOPED_BARRIERS`). Elles sont désactivées par défaut ; leur effet se compare avec F9.
- Zenix passe en 1.4.0 pour rester aligné avec Nebula ; son menu n'a pas changé.

## 1.3.9

- **F10, la touche Suppr de MFG-Unlocker et les touches de Zenix fonctionnent de nouveau** : Nebula lançait `vodka.exe` avec une fenêtre console. Sous Windows 11, elle s'ouvrait dans Windows Terminal, devant le jeu, et prenait le clavier (ViceHook notait « another program covers the game »). Le cœur VODKA démarre maintenant sans fenêtre, et ses journaux sont toujours écrits. La boîte « Lancement direct », qui s'ouvrait par-dessus le jeu, n'apparaît plus quand Nebula se réduit.
- **Moins de charge GPU avec Ultrawide** : une résolution enregistrée plus grande que l'écran (4K sur un écran 1440p) était quand même envoyée au jeu, qui préparait ses images en 4K. Avec Ultrawide, Nebula envoie maintenant la taille de l'écran, comme l'indique la page. L'estimation VRAM compte la taille réellement envoyée.
- **Carrés noirs sur le sol éclairé** : ils sont apparus lors de la première session avec Ray Reconstruction activé. Les profils Qualité et Qualité max ne l'activent plus, et sa ligne ainsi que le garde-fou VRAM le déconseillent.
- Zenix passe en 1.3.9 pour rester aligné avec Nebula ; son menu n'a pas changé.

## 1.3.8

- **VODKA 0.7.2** : tables de réglages reprises de sa source (`v0.7.2`). Ajoute DLSS 5 Neural Rendering et sa résolution (bloqués avec explication hors RTX 50 ou sans `dlss\nvngx_dlssnr.dll`), Frame Warp, gamma, intervalle de synchro, échelle de rendu, TAA et réglages du flou de mouvement.
- **Les 81 champs internes du jeu** que VODKA 0.7.2 expose (distances de textures, reflets de l'eau, ombres RT, arbres, cheveux, biais de texture…) sont réglables dans Graphiques, dans une section qui ne se construit qu'à l'ouverture pour garder la page fluide.
- **Valeurs ignorées par VODKA → converties** : `upscaler = S` devient DLSS (ou FSR), une Frame Generation au-delà de 4× devient 4×, `ray_tracing`, `graphics = ultra` et `fullscreen` deviennent leurs équivalents VODKA 0.7.2. C'est appliqué dès le lancement sans toucher au fichier ; « Convertir » l'écrit avec une copie de sécurité. `memory_saver` et `prompts` n'ont pas d'équivalent dans VODKA : Nebula l'indique.
- **Réparation des shaders optimisés** : l'updater de VODKA 0.7.1 n'installe pas les fichiers de liaison (`.cbvs`, `.srvs`, `.tsrvs`, `.tuavs`) des 4 shaders optimisés de 0.7.2, et VODKA retombe alors sur des shaders traduits, plus lents. Nebula le détecte et n'ajoute que les fichiers manquants, depuis la publication officielle vérifiée par SHA-256.
- **Garde-fou VRAM pour les cartes de 8 Go ou moins** : nouveau bouton qui garde le ray tracing et l'image nette, mais met les textures un niveau en dessous, la sortie à la taille de l'écran, Quality au lieu de DLAA, coupe Ray Reconstruction, passe les reflets ultra en élevés, abaisse le budget VRAM du moteur de 1 Go (`--card-budget`) et règle la netteté des textures NVIDIA. L'estimation compte aussi Neural Rendering et une distance de dessin au-delà de 100 %.
- **Plus de choix** : distance de dessin de 50 % à 150 %, densités de foule et de trafic de 25 % à 150 %. Les valeurs sont validées comme VODKA les lit (sans tenir compte de la casse, ou par leur valeur numérique).
- **Repris du launcher VODKA 0.7.2** : lecture de la manette PlayStation (Auto, Natif, SDL), compatibilité TrueKeys (`LARP_MOUSE_RAW_THREAD`), F9, F10 et bannière des pipelines aux couleurs de Nebula (`LARP_OVERLAY_THEME`).
- **Interface** : listes déroulantes sombres (celles de Windows restaient blanches), illustration nette et animée en douceur sur l'accueil, panneaux en verre, boutons principaux en dégradé, transition entre les pages, fond assorti à l'illustration.
- Zenix passe en 1.3.8 pour rester aligné avec Nebula ; son menu n'a pas changé.

## 1.3.7

- Corrige la liste « Upscaler » de la page Graphismes : un aplatissement de tableau PowerShell écrivait `upscaler = S` dans `settings.ini`, valeur que VODKA refuse; le DLSS n'était donc jamais appliqué depuis Nebula.
- N'envoie plus au lancement des variables que VODKA 0.7.1 ne lit pas (`LARP_RAY_TRACING`, `LARP_MEMORY_SAVER`, `LARP_ALLOW_TEARING`) ni de valeurs refusées (`LARP_UPSCALER_SCALE=quality`). Les réglages d'image viennent de `settings.ini`, ce qui laisse F10 les modifier en jeu. Le ray tracing passe par `LARP_RT` et l'anti-déchirement par `LARP_NO_TEARING`, comme dans le launcher VODKA officiel.
- Valide chaque valeur avant écriture d'après la table de réglages de VODKA 0.7.1; lit `settings.ini` comme VODKA (la dernière ligne d'une clé l'emporte) et remplace la bonne ligne. Les clés inconnues de VODKA sont commentées, pas supprimées.
- Nouvelle page Graphismes : état des valeurs ignorées, profils matériels, préréglage « Image nette (sans flou) », Ray Reconstruction, netteté, filtre de netteté, qualité des reflets, ombres, volumétrie, eau, particules, LOD, priorité processeur du jeu.
- Garde-fou VRAM transparent : estimation par points expliquée (sortie, rendu interne, DLAA, RT, textures, Frame Generation), mise à jour en direct et confirmation avant d'enregistrer un ensemble à risque. Il prévient sans rien modifier.
- Page Outils : affiche le dossier de données de Nebula et celui du launcher VODKA officiel, avec un bouton pour utiliser le même (aucune sauvegarde déplacée, retour possible). Remplace le texte erroné sur « DLSS 5 » : le SDK DLSS public le plus récent est 310.9.16.
- `Build-Release.ps1` vérifie que `Zenix\src\version.h`, le marqueur du binaire `Zenix.asi` et la version Nebula concordent, pour qu'une publication ne déclenche plus le message « mise à jour disponible » de Zenix.
- Reprend les options du launcher VODKA 0.7.1 déjà présentes dans la configuration : langue du jeu (`LARP_GAME_LANGUAGE`), éditions possédées (`LARP_OWNED`), vibrations et gâchettes DualSense, budgets de streaming. Nebula les ignorait jusque-là.
- N'envoie plus `LARP_DS_TRIGGERS=1`, qui forçait la courbe de vibration PS5 sur les manettes Xbox; comme le launcher officiel, la variable n'est posée que pour désactiver.
- Corrige la Frame Generation XeSS lancée depuis Nebula : `LARP_XESS_PATH` et `LARP_XESS_FG` sont transmis, et le MFG-Unlocker DLSS n'est plus chargé en même temps.
- La préparation des shaders et le jeu utilisent le même environnement et les mêmes options que le launcher officiel (`--pipelines`, `--prepare-mode balanced`), pour que le mode Équilibré retrouve les pipelines du jeu.
- Nouvelles options : netteté des textures sous DLSS/FSR (`LARP_MIP_BIAS` auto, formule NVIDIA), champ de vision 1re personne, taille du HUD F9, illumination globale et éclairage, réserve VRAM pour les autres programmes (`--card-budget`), garde-fou de la mission parachute, diagnostics de crash GPU, deux options CPU expérimentales de VODKA 0.7.1. Toutes restent sur leur valeur par défaut tant qu'on ne les choisit pas.
- Le garde-fou VRAM donne des conseils précis pour les cartes de 8 Go ou moins. Une valeur réglée ailleurs (F10, launcher VODKA) que la liste ne propose pas reste affichée telle quelle au lieu d'être remplacée.
- Journal `logs\nebula.log` (enregistrements, lancements, changement de dossier) avec le profil utilisateur masqué.

## 1.3.6

- Aligne la version affichée par le menu Zenix sur celle de la publication Nebula afin que son vérificateur de mises à jour ne signale plus une version déjà installée comme obsolète.

## 1.3.5

- Déplace le panneau de performances Zenix sur Insert sous VODKA et laisse F10 au panneau de réglages du runtime.
- Sauvegarde `ViceHook.ini` avant de libérer Insert; le rechargement clavier ViceHook passe à « aucun », tandis que son combo manette reste disponible.
- Borne à 0,75 ms par image la validation des catalogues de véhicules et PNJ pour lisser les pointes lors du chargement; les entrées arrivent progressivement.
- Applique aux nouvelles installations seulement un profil Qualité détecté selon le GPU, la VRAM et la RAM; les configurations existantes ne sont pas réécrites au démarrage.
- Renforce le garde-fou des profils haute qualité : réserve les réglages lourds sur les cartes de 8 Go ou moins, désactive Frame Generation par défaut et avertit avant d'enregistrer un ensemble à risque VRAM.
- Sauvegarde une copie d'une configuration Nebula JSON illisible avant de recréer ses chemins, sans modifier l'ancien `settings.ini` du jeu.

## 1.3.4

- Ajoute à Zenix un panneau de performances en jeu propre au projet, activé par F10, avec FPS, temps par image, 1 % faible, CPU/RAM du processus et VRAM attribuée au processus quand DXGI peut la mesurer.
- Évite le travail du panneau quand il est fermé; les mesures se rafraîchissent une fois par seconde et le panneau peut aussi être activé depuis Visuals > Info Panel.
- Ajoute un profil graphique Qualité maximale, sélectionnable manuellement, sans écriture de paramètres avant l'action d'application.
- Ajoute une action facultative pour appliquer l'apparence moderne Zenix et un raccourci de bascule des balles explosives.
- Accélère la validation incrémentale des modèles PNJ et véhicules avec un index par modèle; ajoute le Dominator Buggy du jeu au choix de véhicules insolites.
- Le panneau Zenix réserve F10 au menu si le filtre clavier du runtime le permet; sinon, Zenix affiche un avertissement et le menu du runtime peut aussi s'ouvrir.
- Lors de la mise à jour Zenix, ajoute les nouvelles clés de traduction aux fichiers de langue existants et en sauvegarde une copie, sans remplacer les traductions ni les réglages personnels.

## 1.3.3

- Corrige l'installation et la mise à jour de Zenix lorsque `Zenix.asi` ou `ViceHook.dll` existe déjà : le remplacement atomique conserve l'ancien fichier dans la sauvegarde au lieu de transmettre un chemin de sauvegarde vide à Windows.
- Nettoie le fichier temporaire `.new` si le remplacement échoue, sans écraser l'ancien module.

## 1.3.2

- Modernise l'interface Nebula avec une palette graphite, cyan et indigo, des panneaux plus sobres et une fenêtre WPF opaque pour un rendu plus fluide.
- Allège la page d'accueil : illustration statique, sans animations en boucle ni animations recréées à chaque mouvement de souris; retire les ombres coûteuses des cartes.
- Affiche la version compilée dans l'en-tête au lieu d'un numéro ancien codé en dur.
- Modernise Zenix avec l'accent Zenix Pulse et conserve exactement l'accent déjà enregistré dans settings.ini.
- N'affiche les particules et éclairages festifs Zenix que lorsque leur option est active, pour réduire le travail de dessin du menu.
- Ajoute un raccourci direct vers la recherche de PNJ, une transformation rapide en Mandy (modèle cs_mandy) et une page de véhicules insolites fondée sur des modèles réellement présents dans les données du jeu.
- Ajoute un téléporteur automatique temporaire, désactivé au démarrage, qui réagit une seule fois à chaque nouveau marqueur.
- Ne fournit pas de nouveaux skins ou véhicules personnalisés : ils nécessitent leurs fichiers de modèles et textures compatibles.

## 1.3.1

- Rend la compilation de Nebula compatible avec les runners Windows récents en détectant Roslyn dans Visual Studio ou le SDK .NET quand le compilateur .NET Framework classique est absent.
- Vérifie explicitement la présence des assemblages .NET Framework requis avant de construire l'exécutable.

## 1.3.0

- Remplace l'extension Menyoo `Zenix.dll` par un menu Zenix autonome en jeu, chargé par ViceHook sous VODKA.
- Fournit son interface, les réglages de joueur, véhicules, apparence, monde et raccourcis sans ouvrir Menyoo.
- Accès par F4 sur le clavier ou R1 + flèche gauche sur manette; les commandes restent configurables dans Zenix.
- Installe les fichiers du menu et du moteur de hook après contrôle SHA-256; sauvegarde les DLL remplacées et migre uniquement l'ancien `Zenix.dll` vérifié.
- Préserve les paramètres existants du jeu, de VODKA et de Menyoo; la configuration de Zenix vit dans son propre dossier.
- Conserve les avis MIT de Kerosene et de ViceHook, ainsi que les crédits et licences tierces dans le dépôt et l'archive.
- Le workflow Windows compile le menu natif, exécute les validations disponibles puis publie l'archive Zenix avec Nebula.

## 1.2.1

- Corrige l'URL de téléchargement de l'exécutable dans le manifeste de mise à jour automatique.

## 1.2.0

- Ajoute Zenix, un plugin séparé pour le menu Plugins de Menyoo DX12, compilé par GitHub Actions et distribué avec Nebula.
- Ajoute dans Mods l'installation et la mise à jour manuelles de Zenix vers Menyoo Trainer; contrôle version, mode histoire, chargeur activé, SHA-256 et fermeture du jeu.
- Construit les catégories à partir des capacités SDK v5 réellement déclarées; aucune option DLSS, argent ou vêtement n'est inventée.
- Bloque les commandes hors du mode Trainer/histoire; garde les raccourcis Menyoo existants et ne modifie aucun fichier de configuration du jeu ou de Menyoo.

## 1.1.3

- Ajoute les profils Économie, Équilibré, Qualité et Performances, adaptés à la VRAM détectée; ils ne modifient les fichiers VODKA quʼaprès une action explicite.
- Ajoute la restauration des valeurs graphiques neutres sans écriture immédiate.
- Ajoute Qualité des reflets pour VODKA 0.7+ et lʼenregistre dans `[Picture]` pour application au prochain lancement.
- Clarifie la différence entre mémoire système et VRAM; nʼaffiche pas de faux plafond VRAM et garde le streaming mémoire VODKA en automatique.
- Laisse la génération dʼimages désactivée dans les profils rapides pour éviter de confondre FPS natifs et images générées; le réglage manuel reste disponible.

## 1.1.2

- Détecte le manifeste de pipelines VODKA déjà compilé et réutilise le cache au lieu de relancer la préparation à chaque session.
- Précise que le profil RTX 3070 vise 60 FPS natifs avec Frame Generation 2×; 120 affichés dépendent du maintien de 60 FPS natifs.

## 1.1.1

- Corrige une erreur de syntaxe PowerShell au démarrage causée par les apostrophes typographiques dans les textes de l’interface.

## 1.1.0

- Ajoute une mise à jour VODKA manuelle, vérifiée par SHA-256 et installée à côté de l'ancien moteur; les réglages, sauvegardes et caches gardent leurs chemins.
- Ajoute le profil Radeon RDNA 2+ expérimental de VODKA 0.7+, FSR en upscaler, et les générateurs FSR/XeSS 2× en option quand les runtimes sont présents.
- Étend la détection VRAM aux valeurs du registre Windows et à davantage de modèles NVIDIA, AMD et Intel Arc pour choisir une résolution et des textures adaptées.
- Ajoute les modes DLSS/FSR et modèles DLSS Auto, K, L et M; K est choisi pour RTX 20/30, tandis qu'Auto laisse le moteur/pilote décider sur RTX 40/50.
- Remplace le profil automatique sur fichiers existants par une action manuelle. Le profil vise une image plus nette, un coût VRAM réduit sur 8 Go, et désactive flou de mouvement / profondeur de champ.
- Ajoute la préparation de shaders VODKA 0.7+ en modes Équilibré, Complet et Rapide; retire le plafond fixe de workers en jeu afin que VODKA adapte la charge à la mémoire disponible.
- Ne promet pas la suppression de tous les freezes; conserve un avertissement sur les limites liées aux pilotes, mods, stockage et scènes.

## 1.0.6

- Profils automatiques RTX 30/40/50 pour installations neuves; sauvegarde les réglages avant application et conserve les profils déjà personnalisés.
- Supprime XeSS des choix d’upscaling et de génération quand le cœur ne l’expose pas; les DLL XeSS restent identifiées comme dépendance XeMFG/Unlocker.
- Aligne les options avec les valeurs VODKA documentées : FPS natifs 30/40/60, ray tracing réel, échelle DLSS/FSR, netteté et mémoire Auto.
- Garde le HUD FPS/VRAM intégré sur F9 et nomme clairement le panneau Nebula.
- Limite les multiplicateurs de génération aux capacités détectées; profil RTX 50 natif jusqu’à 6×, Unlocker tiers jusqu’à 4×.

## 1.0.5

- RTX 3070 8 Go / Ryzen 7 5800X / 32 Go : profil actualisé avec DLSS Qualité et MFG 2× si XeMFG est vérifié.
- La mise à jour du profil est appliquée une seule fois après création d’une sauvegarde des réglages précédents.
- Maintient la sortie au plus à 1440p, les textures un cran plus bas et les réglages de trafic/distance pour préserver la VRAM en ville.

## 1.0.4

- Remplace la dépendance à Get-FileHash par SHA-256 .NET pour démarrer même si le module PowerShell Utility est absent.

## 1.0.3

- Correctif : retire un caractère interprété comme guillemet par Windows PowerShell, qui empêchait l’interface de s’ouvrir.

## 1.0.2

- Ajout du profil automatique RTX 3070 8 Go / Ryzen 7 5800X / 32 Go RAM, appliqué une fois avec sauvegarde des réglages précédents.
- RTX 30 garde DLSS Super Resolution, mais Frame Generation est désactivée par défaut; l’option MFG tierce reste manuelle.
- Le lancement avec MFG-Unlocker exige maintenant le runtime XeMFG vérifié.
- Précision des recommandations VRAM, RAM et pipelines pour limiter les à-coups sans promettre un FPS fixe.

## 1.0.1

- Refonte visuelle rose et violette du launcher.
- Ajout d’un indicateur informatif de mémoire vidéo; le budget de streaming reste automatique.
- Les réglages graphiques et la progression du joueur ne sont pas inclus dans la publication.
- Cette version ne promet pas d’augmentation des FPS ni la suppression des saccades.
