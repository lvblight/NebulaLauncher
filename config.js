/* Après chaque modification de ce fichier : python gen.py (sinon le navigateur le refuse).
   Tout ce qui change d'une version à l'autre est ici.
   Laisse url vide ("") et le bouton affiche « Téléchargement indisponible ». */
window.NEBULA = {
  nom: "Nebula Launcher",
  version: "1.40.1",
  depot: "https://github.com/lvblight/NebulaLauncher",
  // Avant cette heure, les boutons du .exe sont bloqués. Mets "" pour ouvrir tout de suite.
  ouverture: "2026-12-25T23:30:00+01:00",
  telechargements: [
    {
      nom: "Nebula Launcher",
      description: "Le launcher complet dans un seul fichier, avec le menu Zenix prêt à installer.",
      fichier: "NebulaLauncher.exe",
      url: "https://github.com/lvblight/NebulaLauncher/releases/download/v1.40.1/NebulaLauncher.exe",
      version: "1.40.1",
      taille: "31,3 Mo",
      systeme: "Windows",
      sha256: "200fb052895b8c36bf68445f5fbe71d829abfbd956be45abae24496f5bfb719a"
    }
  ],
  source: "https://github.com/lvblight/NebulaLauncher/archive/refs/tags/v1.40.1.zip",
  captures: {
    accueil:    { image: "assets/accueil",    legende: "L'accueil reconnaît ta carte graphique et propose trois façons de jouer." },
    graphiques: { image: "assets/graphiques", legende: "Cinq profils calculés pour ta carte et ton écran. Rien n'est écrit avant « Appliquer »." },
    mods:       { image: "assets/mods",       legende: "Zenix s'installe d'un clic. Chaque fichier est contrôlé par son empreinte." },
    outils:     { image: "assets/outils",     legende: "Les chemins, le matériel détecté et l'état du PC en direct, au même endroit." }
  }
};
