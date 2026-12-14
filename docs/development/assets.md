# Assets (Propshaft, Tailwind, Importmap)

> **Statut** : stable
> **Public cible** : contributeur
> **Dernière vérification** : 2026-12-10
> **Sources de vérité** : `app/assets/`, `config/importmap.rb`, `bin/dev`.

- **Tailwind v4** : pas de `tailwind.config.js`. Entrée `app/assets/tailwind/application.css`, sortie `app/assets/builds/tailwind.css`. Lancer `bin/dev`. Pas de Sass.
- **Styles neufs ignorés** : supprimer `public/assets` (reste d'une précompilation), puis redémarrer le serveur.
- **Admin** : le décalage du menu vient seulement du `padding-left` de `.admin-main` (260 px, 70 px replié). Pas de marge ni de largeur calculée.
- **CDN** : seulement Font Awesome, CSS Leaflet et Umami. Le reste est servi en local.
- **GSAP 3** : **un seul module ESM** servi via importmap (`vendor/javascript/gsap-bootstrap.js`), regénéré avec `bundle exec rake gsap:bootstrap` (*esbuild*) à partir des sources réduites sous `vendor/javascript/gsap/` (≈15 fichiers — uniquement le graphe d’imports du bootstrap ; pas tout le tarball npm). **Pourquoi bundle** : avec Propshaft, les imports relatifs multi-fichiers GSAP **404** sans fichier unique. Entrée du bundle : `app/javascript/lib/gsap/register.esbuild-entry.js`. **Pas de CDN GSAP.**
- **Modules lourds hors préchargement** : chaque page précharge les modules épinglés sans `preload: false`. Trix et Action Text (~550 Ko) ne sont chargés que par les formulaires à texte riche (`render "shared/rich_text_editor_js"`, module `rich_text_editor`) ; Leaflet (~160 Ko) est importé à la demande par `map_controller`. Un nouveau module lourd ou rare : `preload: false`. Mesure du 2026-12-14 : ~285 Ko de JS préchargé par page publique (contre ~1 Mo avant).
- **Carrousels** : plus de Swiper, du CSS scroll-snap (`components/carousel.css`) et `carousel_controller.js` pour les flèches. Voir [`frontend_native.md`](frontend_native.md).
- **Polices** : fichiers dans `app/assets/images/fonts/`, déclarées par `@font-face` dans `application.css` avec `url("/fonts/…")` (Propshaft réécrit l'adresse). Familles dans `@theme` (`--font-sans`, `--font-circographe`…). Pas de Google Fonts. Le réglage « police dyslexie » applique OpenDyslexic via `.dyslexic-font-enabled`.
- **Mots-clés génériques sans guillemets** dans une pile de polices (`sans-serif`, `system-ui`) : entre guillemets, le navigateur cherche une police qui porte ce nom.
- **Animations** : respecter `prefersReducedMotion` (`lib/gsap/animation_prefs.js`).
