# Site de Nebula Launcher

Site statique : HTML, CSS et JavaScript, sans installation ni serveur particulier.

- **L'ouvrir sur ton PC** : `python -m http.server` dans ce dossier, puis http://localhost:8000
- **Changer la version, la taille, l'empreinte, les liens ou ajouter un .exe** : `config.js`. Avec une `url` vide, le bouton indique que le téléchargement est indisponible.
- **Changer les textes** : `gen.py`, puis `python gen.py` pour refaire les deux pages.
- **Changer les couleurs** : les variables en haut de `style.css`.
- **Images** : dossier `assets` (`embleme.webp`, `espace.webp`, captures en 1800 et 900 pixels de large). Les captures viennent du vrai launcher 1.40.1, lancé avec un dossier d'essai.
- **Le .exe** n'est pas dans ce dossier : il est dans les publications GitHub du projet.
