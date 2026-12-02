# Site ARENA — version ULTRA

Site statique sans build. Remplace `landing-src/` au déploiement (mêmes URL,
mêmes pages légales, mêmes APK dans `downloads/`).

- `index.html` : contenu français ; `js/i18n.js` traduit (clé = texte français exact).
- `css/ultra.css` : toute la mise en forme. `js/site.js` : langue, téléchargement, mouvement.
- `img/`, `video/` : visuels Kling compressés (originaux dans `Documents/Arena-visuels-ultra`).
- Paquet pour cPanel : `build-zip.ps1` (à lancer depuis ce dossier), sans les APK.
- Aperçu local : `python -m http.server 8123 -d landing-ultra`.
