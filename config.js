/* Après chaque modification de ce fichier : python gen.py (sinon le navigateur le refuse).
   Tout ce qui change d'une version à l'autre est ici.
   Laisse url vide ("") et le bouton affiche « Téléchargement indisponible ». */
window.NEBULA = {
  nom: "Nebula Launcher",
  version: "1.41.0",
  depot: "https://github.com/lvblight/NebulaLauncher",
  // Avant cette heure, les boutons du .exe sont bloqués. Mets "" pour ouvrir tout de suite.
  ouverture: "2026-12-25T23:50:00+01:00",
  telechargements: [
    {
      nom: "Nebula Launcher",
      description: "Le launcher complet dans un seul fichier, avec le menu Zenix prêt à installer.",
      fichier: "NebulaLauncher.exe",
      url: "https://github.com/lvblight/NebulaLauncher/releases/download/v1.41.0/NebulaLauncher.exe",
      version: "1.41.0",
      taille: "31,4 Mo",
      systeme: "Windows",
      sha256: "7bf042347a014eae2507c2e0abbf01cb2801765b9e6b6942a2aa3a9597dade9f"
    }
  ],
  source: "https://github.com/lvblight/NebulaLauncher/archive/refs/tags/v1.41.0.zip",
  captures: {
    accueil:    { image: "assets/accueil",    legende: "L'accueil reconnaît ta carte graphique et propose trois façons de jouer." },
    graphiques: { image: "assets/graphiques", legende: "Cinq profils calculés pour ta carte et ton écran. Rien n'est écrit avant « Appliquer »." },
    mods:       { image: "assets/mods",       legende: "Zenix s'installe d'un clic. Chaque fichier est contrôlé par son empreinte." },
    outils:     { image: "assets/outils",     legende: "Les chemins, le matériel détecté et l'état du PC en direct, au même endroit." }
  }
};
