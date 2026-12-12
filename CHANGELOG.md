# Notes de version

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
