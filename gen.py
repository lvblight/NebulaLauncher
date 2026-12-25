import base64, hashlib


def sri(p):
    """Empreinte lue par le navigateur : un fichier modifié ailleurs qu'ici n'est pas exécuté. Relance gen.py après chaque changement."""
    b = open(p, 'rb').read()
    return 'sha384-' + base64.b64encode(hashlib.sha384(b).digest()).decode()


def ver(p):
    return hashlib.sha256(open(p, 'rb').read()).hexdigest()[:10]


# Fabrique index.html et developpeurs.html (même en-tête, même pied). Usage : python gen.py
URL="https://lvblight.github.io/NebulaLauncher/"; DEPOT="https://github.com/lvblight/NebulaLauncher"
def page(fichier,titre,desc,corps,plus=""):
    dev=fichier!="index.html"; b="./" if dev else ""
    canon=URL+(fichier if dev else "")
    open(fichier,"w",encoding="utf-8",newline="\n").write(f'''<!doctype html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; font-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'none'; object-src 'none'; upgrade-insecure-requests">
<meta name="referrer" content="no-referrer">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{titre}</title>
<meta name="description" content="{desc}">
<link rel="canonical" href="{canon}">
<meta name="theme-color" content="#080711">
<meta property="og:type" content="website"><meta property="og:locale" content="fr_FR">
<meta property="og:title" content="{titre}"><meta property="og:description" content="{desc}">
<meta property="og:url" content="{canon}"><meta property="og:image" content="{URL}assets/partage.jpg">
<meta name="twitter:card" content="summary_large_image">
<link rel="icon" href="assets/icone.png" type="image/png">
<link rel="stylesheet" href="style.css?v={ver('style.css')}" integrity="{sri('style.css')}">{plus}
</head>
<body>
<a class="saut" href="#contenu">Aller au contenu</a>
<header class="nav"><div class="zone">
  <a class="marque" href="{b or '#contenu'}"><img src="assets/embleme-160.webp" width="160" height="160" alt="">Nebula</a>
  <nav aria-label="Navigation principale" id="liens">
    <a href="{b}#visite">Le launcher</a><a href="{b}#fonctions">Fonctions</a><a href="{b}#telecharger">Téléchargement</a><a href="developpeurs.html"{' aria-current="page"' if dev else ''}>Développeurs</a>
  </nav>
  <a class="direct" href="{b}#telecharger">Télécharger</a>
  <button class="menu" aria-label="Menu" aria-expanded="false" aria-controls="liens"><i></i><i></i></button>
</div></header>
<main id="contenu">{corps}</main>
<footer><div class="zone">
  <p>Projet de fans indépendant, sans lien avec Rockstar Games ni Take-Two Interactive. Aucun fichier du jeu n'est fourni. Zenix est basé sur Kerosene et ViceHook (licence MIT).</p>
  <ul><li><a href="{b}#telecharger">Téléchargement</a></li><li data-ouvert hidden><a data-depot="">Code source</a></li><li data-ouvert hidden><a data-depot="/blob/main/CHANGELOG.md">Notes de version</a></li><li data-ouvert hidden><a data-depot="/issues">Signaler un problème</a></li><li><a href="developpeurs.html">Développeurs</a></li></ul>
</div></footer>
<script src="config.js?v={ver('config.js')}" integrity="{sri('config.js')}"></script><script src="site.js?v={ver('site.js')}" integrity="{sri('site.js')}"></script>
</body>
</html>
''')
ic=dict(accueil='<path d="M4 11l8-7 8 7v9h-5.500v-6h-5v6H4z"/>',graphiques='<rect x="5" y="5" width="14" height="10" rx="1.500"/><path d="M2.500 19h19"/>',mods='<path d="M9 4c-3 0-2 3.500-2 5s-1 3-2.500 3C6 12 7 13.500 7 15s-1 5 2 5m6-16c3 0 2 3.500 2 5s1 3 2.500 3C18 12 17 13.500 17 15s1 5-2 5"/>',outils='<path d="M14.500 6.500a4.500 4.500 0 0 1 5.500-2l-3 3 .5 2.500 2.500.5 0 0a4.500 4.500 0 0 1-6 3L7.500 20 4 16.500l6.500-6.500a4.500 4.500 0 0 1 4-3.500z"/>')
noms=dict(accueil="Accueil",graphiques="Graphiques",mods="Mods",outils="Outils")
ong="".join(f'<button role="tab" id="o-{k}" data-vue="{k}" aria-controls="ecran" aria-selected="{"true" if k=="accueil" else "false"}"{"" if k=="accueil" else " tabindex=-1"}><span><svg viewBox="0 0 24 24" aria-hidden="true">{ic[k].replace(".500",".5")}</svg></span>{noms[k]}</button>' for k in noms)
SECOURS='<noscript><p>Active JavaScript pour afficher le téléchargement.</p></noscript>'
fct=[("Il reconnaît ton matériel","Carte graphique, mémoire vidéo et écran sont détectés au démarrage. Les choix proposés tiennent compte de ce que ta carte sait faire."),
("Des profils, pas des devinettes","Économie, Performances, Équilibré, Qualité et Qualité max. Chacun affiche son effet sur la fluidité et sur l'image."),
("Une copie avant chaque changement","Tu vois les réglages, puis tu décides. Nebula garde l'ancien fichier avant d'écrire le nouveau."),
("Des sauvegardes à l'abri","Crée un point de restauration de ta progression et reviens-y quand tu veux. Le launcher bloque la restauration si le jeu tourne."),
("Les crashs expliqués","L'accueil lit les journaux des derniers jours et donne la cause probable : ray tracing, carte graphique, mod ou jeu."),
("DLSS, FSR et XeSS selon ta carte","Seules les options lues par le moteur apparaissent. La prise en charge des cartes Radeon et Intel reste expérimentale."),
("Des mises à jour contrôlées","Nebula demande ton accord, vérifie l'empreinte du fichier, puis s'installe. Tes réglages restent en place.")]
page("index.html","Nebula Launcher, le launcher qui règle ton jeu pour ton PC","Télécharge Nebula Launcher pour Windows : profils graphiques adaptés à ta carte, sauvegardes, mods et code source public.",f'''
<section class="hero"><div class="ciel"></div><div class="zone">
  <div>
    <p class="etiquette">Nebula Launcher pour Windows</p>
    <h1>Ton jeu, réglé pour ton PC.</h1>
    <p class="suite">Nebula reconnaît ta carte graphique, prépare les bons réglages et garde une copie de tes fichiers avant d'y toucher.</p>
    <div data-bouton>{SECOURS}</div>
    <p class="infos"><span>Version <span data-version>1.42.0</span></span><span>Un seul fichier</span><a data-depot="" data-ouvert hidden>Code source public</a></p>
  </div>
  <div class="scene"><div class="objet"><div class="flotte">
    <div class="lueur"></div><div class="ombres"></div>
    <div class="fenetre"><img src="assets/accueil.webp" srcset="assets/accueil-900.webp 900w, assets/accueil.webp 1800w" sizes="(max-width:1100px) 92vw, 62vw" width="1800" height="1166" fetchpriority="high" alt="Accueil de Nebula Launcher : carte RTX 4060 détectée, bouton Jouer et trois styles de jeu"></div>
    <img class="planete" src="assets/embleme.webp" width="512" height="512" alt="">
  </div></div></div>
</div></section>

<section class="visite zone" id="visite">
  <header class="monte"><h2>Fais le tour du launcher.</h2><p class="suite">Ce sont ses vraies pages, telles qu'elles s'affichent sur ton écran. Choisis-en une dans la barre, comme dans l'application.</p></header>
  <div class="pupitre monte">
    <div class="onglets" role="tablist" aria-label="Pages du launcher">{ong}</div>
    <figure><div class="ecran" id="ecran" role="tabpanel" aria-labelledby="o-accueil"><img id="vue" src="assets/accueil.webp" srcset="assets/accueil-900.webp 900w, assets/accueil.webp 1800w" sizes="(max-width:860px) 92vw, 72vw" width="1800" height="1166" loading="lazy" alt="Page Accueil de Nebula Launcher"></div>
    <figcaption class="legende" aria-live="polite">L'accueil reconnaît ta carte graphique et propose trois façons de jouer.</figcaption></figure>
  </div>
</section>

<section class="fonctions" id="fonctions"><div class="zone">
  <header class="monte"><h2>Il s'occupe du compliqué.</h2><p class="suite">Tu choisis comment tu veux jouer. Nebula traduit ce choix en réglages, te les montre, et n'écrit rien sans toi.</p></header>
  <ul class="liste">{"".join(f'<li class="monte"><h3>{a}</h3><p>{b}</p></li>' for a,b in fct)}</ul>
</div></section>

<section class="zenix"><div class="zone">
  <figure class="carte monte"><img src="assets/zenix.webp" width="960" height="1494" loading="lazy" alt="Menu principal de Zenix : accès rapide, joueur, armes, véhicule, téléportation, monde"><figcaption>Rendu du menu, hors du jeu</figcaption></figure>
  <div class="monte"><h2>Zenix, le menu dans le jeu.</h2>
    <p class="suite">Véhicules, météo, tenues, téléportation, caméra libre : tout est dans un menu en huit langues, avec tes favoris et une recherche. Il fonctionne uniquement en mode histoire, hors ligne.</p>
    <div class="touches"><div><kbd>F4</kbd>Ouvrir Zenix au clavier</div><div><kbd>R1 + ←</kbd>Ouvrir Zenix à la manette</div><div><kbd>Inser</kbd>Afficher les performances</div></div>
  </div>
</div></section>

<section class="obtenir zone" id="telecharger">
  <h2 class="monte">Télécharge Nebula.</h2>
  <div data-fichiers>{SECOURS}</div>
  <div class="savoir">
    <div class="monte"><h3>Ce qu'il te faut</h3><p>Un PC sous Windows, ta propre copie du jeu et un moteur compatible déjà présent. Ni le jeu ni le moteur ne sont fournis avec le launcher.</p></div>
    <div class="monte"><h3>Au premier lancement</h3><p>Le fichier n'est pas signé : Windows peut afficher un avertissement. Compare l'empreinte ci-dessus avant de continuer.</p></div>
    <div class="monte" data-ouvert hidden><h3>Le code est ouvert à tous</h3><p>Lis-le, compile-le toi-même ou propose une amélioration.</p><a class="lien" data-depot="">Voir le code sur GitHub</a><br><a class="lien" data-source>Télécharger les sources (.zip)</a></div>
  </div>
</section>

<section class="fin"><div class="zone"><img src="assets/embleme.webp" width="512" height="512" loading="lazy" alt=""><div><h2>Installe Nebula, puis joue.</h2><div data-bouton>{SECOURS}</div></div></div></section>
''',f'''
<script type="application/ld+json">{{"@context":"https://schema.org","@type":"SoftwareApplication","name":"Nebula Launcher","operatingSystem":"Windows","applicationCategory":"UtilitiesApplication","softwareVersion":"1.42.0","url":"{URL}","image":"{URL}assets/partage.jpg"}}</script>''')
postes=[("Moteur graphique","Rendu, traduction de shaders, mémoire vidéo et fluidité.","Rust, Direct3D 12, HLSL"),
("Menu Zenix","Nouvelles pages, stabilité et outils pour le mode histoire.","C++, Windows"),
("Launcher","Interface, détection du matériel, installation et mises à jour.","PowerShell, WPF, C#"),
("Essais Radeon et Intel","Lancer, mesurer et décrire ce qui marche ou non sur ces cartes.","Une carte AMD ou Intel Arc, de la rigueur"),
("3D et interface","Décors, icônes et objets originaux.","Blender, design d'interface"),
("Traduction","Relire et compléter les huit langues de Zenix.","Allemand, anglais, chinois, espagnol, français, portugais, russe, turc")]
page("developpeurs.html","Nebula cherche des développeurs","Rejoins Nebula : moteur graphique, menu en C++, launcher Windows, essais AMD et Intel, 3D et traduction. Projet au code source public.",f'''
<section class="dev-tete"><div class="zone"><h1>Viens construire Nebula.</h1><p class="suite">Le launcher et son menu ont leur code source public. On cherche des gens qui aiment comprendre comment ça marche, et qui veulent le rendre meilleur.</p></div></section>
<section class="postes zone" id="postes"><h2>Là où on a besoin de toi</h2><ul>{"".join(f'<li class="monte"><h3>{a}</h3><p>{b}<b>{c}</b></p><button class="choisir" type="button" data-poste="{a}" aria-label="Postuler : {a}">Postuler</button></li>' for a,b,c in postes)}</ul></section>
<section class="candidature" id="candidature"><div class="zone">
  <div><h2>Présente-toi.</h2><p class="suite">Le bouton ouvre GitHub avec ton message déjà rempli. Tu le relis, puis tu l'envoies toi-même. Il te faut un compte GitHub.</p><p class="suite">Ton message sera public : n'y mets ni téléphone, ni adresse.</p></div>
  <form><label>Domaine<select name="poste">{"".join(f"<option>{a}</option>" for a,_,_ in postes)}</select></label>
  <label>Ce que tu sais faire<textarea name="fait" required placeholder="Un projet dont tu es fier, un problème que tu as résolu"></textarea></label>
  <label><span>Un lien vers ton travail <small>(facultatif)</small></span><input name="lien" type="url" placeholder="https://"></label>
  <button class="touche" type="submit"><span class="ombre"></span><span class="tranche"></span><span class="dessus"><span class="rond"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12h13m-5.500-5.500L18 12l-5.500 5.500"/></svg></span><span><b>Continuer sur GitHub</b><small>Rien n'est envoyé avant ta relecture</small></span></span></button></form>
</div></section>
<section class="commencer zone" data-ouvert hidden><h2>Commencer sans attendre</h2><p class="suite" data-espace>Récupère le code, choisis un problème ouvert et propose ta correction.</p>
<pre><code>git clone <span data-clone></span>
cd NebulaLauncher</code></pre><a class="lien" data-depot="/issues">Voir les problèmes ouverts</a></section>
'''.replace(".500",".5"))
open("sitemap.xml","w",newline="\n").write(f'<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9"><url><loc>{URL}</loc></url><url><loc>{URL}developpeurs.html</loc></url></urlset>\n')
open("robots.txt","w",newline="\n").write(f"User-agent: *\nAllow: /\nSitemap: {URL}sitemap.xml\n"); open(".nojekyll","w").close()
