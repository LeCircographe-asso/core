# Front : natif d'abord, assets, Turbo

> **Statut** : stable
> **Public cible** : contributeur
> **Dernière vérification** : 2026-12-23 (recherche et boutons de l'admin ; assets.md et turbo.md fusionnés ici le 2026-12-14)
> **Sources de vérité** :
> - `app/assets/`, `config/importmap.rb`, `bin/dev`
> - `app/assets/tailwind/components/` (`modal.css`, `carousel.css`, `accordion.css`)
> - `app/javascript/controllers/`, `app/javascript/modal_dialogs.js`, `app/javascript/confirm_modal.js`
> - `app/helpers/navigation_helper.rb`

Le navigateur et Rails 8 savent déjà faire beaucoup de choses. Avant d'écrire du JavaScript, on se pose ces questions, dans l'ordre :

1. **HTML ou CSS le font-ils ?** (`<dialog>`, `<details>`, scroll-snap, `:has()`, validation HTML5…)
2. **Rails le fait-il côté serveur ?** (helper, `class_names`, `link_to`, `button_to`, `data-turbo-confirm`, Turbo Frames)
3. **Sinon**, un petit contrôleur Stimulus. Jamais de nouvelle bibliothèque npm.

Si le natif ne suffit pas, on garde le JS et on écrit **pourquoi** dans un commentaire en tête du contrôleur.

## Ce qui est natif aujourd'hui

| Besoin | Solution | Où |
| --- | --- | --- |
| Modale | `<dialog class="modal">` + `showModal()` : fond grisé, Échap, focus gardé puis rendu, toujours au-dessus | `modal.css`, `modal_dialogs.js` |
| Bouton « Annuler » d'une modale | `<form method="dialog">` ou `formmethod="dialog"` : ferme sans JS, Turbo l'ignore | vues des modales |
| Ouvrir une modale | `data-modal-open="id-de-la-dialog"` sur le bouton | `modal_dialogs.js` |
| Confirmation | `data-turbo-confirm`, affichée dans `#confirm-modal` | `confirm_modal.js` |
| Carrousel | CSS scroll-snap ; le contrôleur gère le glisser à la souris (GSAP Draggable), les flèches et les points | `carousel.css`, `carousel_controller.js` |
| Section repliable | `<details>`/`<summary>` : clavier, lecteurs d'écran, Ctrl+F ouvre la bonne section | `accordion.css` |
| Lien du menu actif | Calculé par le serveur : `nav_link_active?(path, section: true)` dans `class_names` | `navigation_helper.rb`, `_navbar.html.erb` |
| Bloquer le défilement sous une modale | `html:has(dialog.modal[open])` | `modal.css` |

## Ce qui reste en JS, volontairement

| Contrôleur | Pourquoi le natif ne suffit pas |
| --- | --- |
| `category_fields`, `offer_fields`, `form_toggle` | Ils rendent des champs `required` ou `disabled`. `:has()` peut cacher un champ, mais un champ caché resté obligatoire bloque l'envoi du formulaire. |
| `disclosure` (menu mobile, « Mon espace ») | `popover` place le panneau dans la couche du dessus ; sans *anchor positioning* (pas encore partout), il perd sa position sous le bouton. |
| `smooth_scroll` | Les animations GSAP d'apparition décalent les blocs : un saut d'ancre natif tombe à côté. |
| `clickable_row` (liste des adhérents) | Un lien « étiré » (`::after` sur toute la ligne) empêche de sélectionner un email ou un téléphone à la souris. Le contrôleur ignore le clic qui termine une sélection de texte. |
| `file_picker` (helper `file_picker form.file_field(…)`, tous les champs fichier) | Le navigateur écrit « Choose File / No file chosen » dans sa propre langue, sans moyen de le traduire. Le vrai champ reste, transparent, par-dessus notre bouton ; le JS écrit le nom du fichier choisi. |
| `flash` | Fermeture automatique après 8 s, bouton ×, et animation de sortie avant de retirer le message. |
| `sortable` (FAQ, partenaires, CA) | Glisser-déposer à la souris, et ↑ ↓ pour le doigt et le clavier (le glisser HTML ne marche pas au toucher). Chaque déplacement envoie l'ordre au serveur ; en cas d'échec la page se recharge. |
| `live_search` (listes de l'admin) | Lance la recherche 300 ms après la dernière frappe, à partir de 2 caractères (`requestSubmit()`, donc avec la validation du formulaire). Le champ reste hors de la `turbo-frame` des résultats : il garde son texte et le curseur. |
| `faq_search` (`/faq`) | Recherche instantanée, et un seul thème affiché à la fois. Les autres sont cachés par le CSS `@media (scripting: enabled)` : sans JS, toute la FAQ reste lisible. |
| `details_anchor` (FAQ hors de `/faq`) | Une ancre vers un `<details>` le fait défiler à l'écran mais le laisse fermé : le contrôleur l'ouvre. Sur `/faq`, `faq_search` le fait. |
| `accordion` | Seulement l'animation GSAP de la hauteur. Sans JS ou avec « mouvement réduit », `<details>` s'ouvre d'un coup. |
| `lightbox` (galerie) | La visionneuse est une `<dialog>` ; le JS change de photo (flèches, clavier, balayage au doigt avec GSAP Observer) et fait grandir la photo depuis sa vignette (GSAP). Avec « mouvement réduit », elle s'ouvre et se ferme d'un coup. |
| `milestones` (points de repère, `/about`) | La touche choisie montre la photo et le texte de son année. Le CSS ne sait ni rendre « choisie » l'année centrée au doigt, ni tenir les attributs ARIA. |

**GSAP est gardé par choix** : on ne le remplace pas par des animations CSS. Toute animation respecte `prefersReducedMotion` (`lib/gsap/animation_prefs.js`).

## Recherche et boutons de l'admin

- Champ de recherche : `render layout: "admin/shared/search_field"` autour du champ (loupe, croix qui efface). Le champ porte la classe `peer` et un `placeholder` : la croix n'apparaît qu'une fois quelque chose tapé. `clear_action:` pour une liste qui se rafraîchit sur place, `clear_path:` pour un formulaire simple.
- Résultats : dans une `turbo_frame_tag "<nom>_results", target: "_top"` ; le formulaire porte `data: { turbo_frame:, turbo_action: "advance" }`. Ne jamais recharger la page entière pendant la frappe.
- Recherche d'une personne : toujours `Person.search_by_contact` (nom, numéro, email, téléphone), jamais une requête écrite dans un contrôleur.
- Filtres rapides : helper `admin_filter_link(label, path, current:, count:)` (pastille violette quand le filtre est actif).
- Boutons, quatre niveaux (`app/assets/tailwind/components/buttons.css`) : `admin-btn-primary` (vert plein, une seule action principale par écran), `admin-btn-secondary` (contour), `admin-btn-quiet` (violet, icône + mot), `admin-btn-quiet-danger` (rouge, retirer ou supprimer). Pas de mot coloré nu en guise de bouton.
- Fiche adhérent : `Admin::Members::MemberActionsComponent` rend un emplacement à la fois (`slot:` `:main` sous le nom pour encaisser et pointer, `:edit` et `:delete` dans l'onglet Infos, `:account` dans la carte « Compte web », `:payments` dans l'onglet Paiements). Une nouvelle action va dans l'emplacement qui lui correspond, pas sous le nom.

## Listes de référence de l'admin

FAQ, partenaires, CA, types d'adhésion, formules de cotisation : une seule présentation.

- En-tête : `admin/shared/list_header` (titre, ligne de résumé, boutons dans le bloc).
- Lignes : `admin/shared/list_row`, dans un cadre blanc arrondi. Le contenu vient du bloc ; « Modifier » et « ✕ » restent visibles (pas d'apparition au survol). Passer `label:` : il nomme ↑ ↓ et ✕ pour les lecteurs d'écran.
- Points de repère : même présentation, mais classés par année (pas de `sortable`).
- Ordre manuel : `sortable: true`, et la liste dans `admin/shared/sortable_list` (action `reorder` du contrôleur).
- Anciennes versions d'un tarif : `admin/shared/archived_versions`.
- Prix : helper `euros(cents)` (« 1 € », « 7,50 € »). Pluriels : `pluralize`, règles françaises dans `config/initializers/inflections.rb`.

## Pièges

- **Ne jamais donner de `display` à `dialog.modal`** (`flex`, `block`…) : fermée, une `<dialog>` n'est cachée que par le `display: none` du navigateur. La mise en page se fait dans le panneau intérieur.
- Une `<dialog>` ouverte avec un `translate` ou un `scale` autre que `none` devient le repère de ses enfants en `position: fixed` : l'état ouvert utilise `none`.
- **Case à cocher Rails** : `check_box` écrit avant la case un champ caché du même nom (la valeur envoyée quand elle est décochée). En JS, chercher `input[type="checkbox"][name="…"]`, sinon on lit le champ caché.
- **Lien actif et ancres** : le serveur ne voit jamais le `#ancre` d'une URL. Un lien vers une ancre n'est donc jamais surligné seul ; c'est le lien de la page qui l'est.
- **Apparition au défilement** : `data-gsap-reveal="self"` (le bloc monte), `data-gsap-reveal` (ses blocs montent en cascade), `data-gsap-reveal-line` (trait qui se déroule), dans `public_animations.js`. Ne jamais cacher un bloc en CSS (`opacity: 0`) en attendant le JS : sans JS ou avec « mouvement réduit », il resterait invisible. C'est aussi ce qui retarde le plus l'affichage sur téléphone (accueil, Lighthouse mobile : LCP de 6 s à 2 s une fois le titre visible d'office). En haut de page, une animation JavaScript part de la position affichée et y revient (`home_animations.js`). Pour découvrir un titre, une animation CSS : elle démarre au premier affichage, sans attendre le JS (`home-title-reveal`, accueil). Pas sur un ancêtre d'une carte Leaflet ni d'une visionneuse (`position: fixed`) : le `transform` de l'apparition les décale.
- Pas de `onclick`, `onchange` ni `style="…"` dans une vue : la CSP les bloque sans message.

## Assets (Propshaft, Tailwind, Importmap)

- **Tailwind v4** : pas de `tailwind.config.js`. Entrée `app/assets/tailwind/application.css`, sortie `app/assets/builds/tailwind.css`. Lancer `bin/dev`. Pas de Sass.
- **Styles ou scripts neufs ignorés** : un dossier `public/assets` (reste d'une précompilation) passe avant `app/assets`. `bin/dev` le supprime à chaque démarrage : le relancer. Ne pas lancer `assets:precompile` en développement.
- **Largeur des pages et grands écrans** : `.page-container`, `.page-container-wide` et `.admin-short-list` prennent leur largeur dans les variables `--page-width*` de `components/layout.css` : les régler là, pas dans les vues. Une page plus étroite ajoute `max-w-*`.
  - Dès 2000 px de large (`--breakpoint-wide`, donc un écran 2560 même zoomé à 125 %), ces variables augmentent. Le site public grandit aussi en entier (`font-size: 112.5%` sur `html`) ; l'admin garde sa taille de texte.
  - La variante `wide:` sert à changer une disposition (ex. Accueil en deux colonnes, `components/front_desk.css`). Les formulaires et les textes longs restent étroits.
  - Pas de `min-h-screen` dans les vues admin : `.admin-layout` fait déjà la hauteur de l'écran, la page défilerait toujours (`spec/config/page_width_spec.rb`).
  - Une image sur une demi-page publique : `responsive_image_tag …, sizes: half_page_image_sizes`.
- **Admin** : le décalage du menu vient seulement du `padding-left` de `.admin-main` (260 px, 70 px replié). Pas de marge ni de largeur calculée.
- **CDN** : seulement le CSS de Leaflet, et Umami sur son propre domaine. Le reste est servi en local.
- **Font Awesome 6.0.0** (gratuit) est servi en local : `vendor/assets/stylesheets/font-awesome.css`, polices `fa-*.woff2` dans `app/assets/images/fonts/`. Le CDN bloquait l'affichage de chaque page et recevait l'adresse IP des visiteurs. Pour changer de version : reprendre `css/all.min.css` et les trois `.woff2`, avec les modifications notées en tête du fichier.
- **GSAP 3** : **un seul module ESM** servi via importmap (`vendor/javascript/gsap-bootstrap.js`), regénéré avec `bundle exec rake gsap:bootstrap` (*esbuild*) à partir des sources réduites sous `vendor/javascript/gsap/` (≈15 fichiers — uniquement le graphe d’imports du bootstrap ; pas tout le tarball npm). **Pourquoi bundle** : avec Propshaft, les imports relatifs multi-fichiers GSAP **404** sans fichier unique. Entrée du bundle : `app/javascript/lib/gsap/register.esbuild-entry.js`. **Pas de CDN GSAP.**
- **Modules lourds hors préchargement** : chaque page précharge les modules épinglés sans `preload: false`. Trix et Action Text (~550 Ko) ne sont chargés que par les formulaires à texte riche (`render "shared/rich_text_editor_js"`, module `rich_text_editor`) ; Leaflet (~160 Ko) est importé à la demande par `map_controller`. Un nouveau module lourd ou rare : `preload: false`. Mesure du 2026-12-14 : ~285 Ko de JS préchargé par page publique (contre ~1 Mo avant).
- **Carrousels** : plus de Swiper, du CSS scroll-snap (`components/carousel.css`) et `carousel_controller.js` pour les flèches.
- **Ton** : « tu » sur le site public, l'espace membre et leurs emails ; « vous » dans l'administration, les pages légales et les emails de réservation de la salle.
- **Polices** : fichiers dans `app/assets/images/fonts/`, déclarées par `@font-face` dans `application.css` avec `url("/fonts/…")` (Propshaft réécrit l'adresse). Familles dans `@theme` (`--font-sans`, `--font-circographe`…). Pas de Google Fonts. Le réglage « police dyslexie » applique OpenDyslexic via `.dyslexic-font-enabled`.
- **Mots-clés génériques sans guillemets** dans une pile de polices (`sans-serif`, `system-ui`) : entre guillemets, le navigateur cherche une police qui porte ce nom.

## Turbo et Importmap

Turbo d'abord, Stimulus ensuite.

### Exemples dans le code

- **Frame** chargée à la demande : `events_upcoming` (`home/index`, `EventsController#upcoming`).
- **Mise à jour en direct** : `admin/import_runs/show` (`broadcasts_refreshes` + `turbo_refreshes_with method: :morph`).
- **Confirmation** : `data-turbo-confirm` (affichée par `confirm_modal.js`). Un formulaire `DELETE` la demande toujours, sauf avec `data-confirm-ignore="true"` (déconnexion, bannière).
- **Message (flash) en Turbo Stream** : `turbo_stream.update("flash", partial: "shared/flash")`, jamais `replace` (le message suivant n'aurait plus de place). `flash[:info]` reste affiché jusqu'à ce qu'on le ferme.

### Règles

- La réponse à une frame contient le même `id`. Prévoir aussi la page complète quand `turbo_frame_request?` est faux.
- Un cadre dont les liens ouvrent d'autres pages (cartes chargées à la demande, carte d'événement admin) porte `target="_top"`. Seuls les liens qui doivent rester dans le cadre portent `data-turbo-frame` avec son `id`.
- Filet de sécurité (`turbo_frame_missing.js`) : si une réponse n'a pas le cadre attendu (erreur 500, jeton CSRF expiré, page de connexion), la page reçue s'affiche en entier au lieu de « Content missing ». Ce filet n'est pas une raison d'oublier la règle ci-dessus.
- Limiter chaque flux à son public (`turbo_stream_from [:events, current_user.id]`) pour ne pas montrer des données au mauvais rôle.
- Retirer dans `disconnect()` tout écouteur posé dans `connect()`. `bind(this)` crée une nouvelle fonction : la garder dans une variable, ou utiliser `data-action`.
- Importmap : `bin/importmap pin nom` / `unpin nom`, puis importer exactement ce nom.

### Pannes courantes

| Message | Cause | Solution |
| --- | --- | --- |
| `Failed to register controller … bare specifier` | Bibliothèque absente d'importmap | `bin/importmap pin …` |
| `response (200) did not contain the expected <turbo-frame>` (la page entière s'affiche alors) | `id` de frame absent | Ajouter la frame, ou `data-turbo-frame="_top"` |
| `NetworkError` pendant une visite | Route, erreur 500 ou CSP | Onglet Réseau, puis `log/development.log` |
| Barre de chargement sans fin | Requête de frame bloquée | Onglet Réseau, filtre Fetch |
