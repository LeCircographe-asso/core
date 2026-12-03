# Assets (Propshaft, Tailwind, Importmap)

> **Statut** : stable
> **Public cible** : contributeur
> **Dernière vérification** : 2026-12-03
> **Sources de vérité** : `app/assets/`, `config/importmap.rb`, `bin/dev`.

- **Tailwind v4** : pas de `tailwind.config.js`. Entrée `app/assets/tailwind/application.css`, sortie `app/assets/builds/tailwind.css`. Lancer `bin/dev`. Pas de Sass.
- **Styles neufs ignorés** : supprimer `public/assets` (reste d'une précompilation), puis redémarrer le serveur.
- **Admin** : le décalage du menu vient seulement du `padding-left` de `.admin-main` (260 px, 70 px replié). Pas de marge ni de largeur calculée.
- **CDN** : seulement Font Awesome, CSS Leaflet et Umami. Le reste est servi en local.
- **GSAP 3** : **un seul module ESM** servi via importmap (`vendor/javascript/gsap-bootstrap.js`), regénéré avec `bundle exec rake gsap:bootstrap` (*esbuild*) à partir des sources réduites sous `vendor/javascript/gsap/` (≈15 fichiers — uniquement le graphe d’imports du bootstrap ; pas tout le tarball npm). **Pourquoi bundle** : avec Propshaft, les imports relatifs multi-fichiers GSAP **404** sans fichier unique. Entrée du bundle : `app/javascript/lib/gsap/register.esbuild-entry.js`. **Pas de CDN GSAP.**
- **Swiper** : même principe, `bin/rails swiper:bundle`.
- **Animations** : respecter `prefersReducedMotion` (`lib/gsap/animation_prefs.js`).
