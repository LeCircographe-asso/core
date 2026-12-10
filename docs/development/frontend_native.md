# Natif d'abord : HTML, CSS, puis Rails, puis un peu de JS

> **Statut** : stable
> **Public cible** : contributeur
> **Dernière vérification** : 2026-12-10
> **Sources de vérité** :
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
| `flash` | Fermeture automatique après 8 s, bouton ×, et animation de sortie avant de retirer le message. |
| `sortable` (listes admin : FAQ, partenaires, CA, galerie) | Le glisser-déposer natif (`draggable="true"`) ne marche ni au doigt ni au clavier. La poignée est un `<button>` : GSAP Draggable pour la souris et le doigt, flèches du clavier, GSAP Flip pour que les autres lignes glissent à leur place. |
| `lightbox` (galerie) | La visionneuse est une `<dialog>` ; le JS change de photo (flèches, clavier, balayage au doigt avec GSAP Observer) et fait grandir la photo depuis sa vignette (GSAP). Avec « mouvement réduit », elle s'ouvre et se ferme d'un coup. |
| `accordion` | Seulement l'animation GSAP de la hauteur. Sans JS ou avec « mouvement réduit », `<details>` s'ouvre d'un coup. |

**GSAP est gardé par choix** : on ne le remplace pas par des animations CSS. Toute animation respecte `prefersReducedMotion` (`lib/gsap/animation_prefs.js`).

## Pièges

- **Ne jamais donner de `display` à `dialog.modal`** (`flex`, `block`…) : fermée, une `<dialog>` n'est cachée que par le `display: none` du navigateur. La mise en page se fait dans le panneau intérieur.
- Une `<dialog>` ouverte avec un `translate` ou un `scale` autre que `none` devient le repère de ses enfants en `position: fixed` : l'état ouvert utilise `none`.
- **Case à cocher Rails** : `check_box` écrit avant la case un champ caché du même nom (la valeur envoyée quand elle est décochée). En JS, chercher `input[type="checkbox"][name="…"]`, sinon on lit le champ caché.
- **Lien actif et ancres** : le serveur ne voit jamais le `#ancre` d'une URL. Un lien vers une ancre n'est donc jamais surligné seul ; c'est le lien de la page qui l'est.
- **Apparition au défilement** : `data-gsap-reveal="self"` (le bloc monte), `data-gsap-reveal` (ses blocs montent en cascade), `data-gsap-reveal-line` (trait qui se déroule), dans `public_animations.js`. Ne jamais cacher un bloc en CSS (`opacity: 0`) en attendant le JS : sans JS ou avec « mouvement réduit », il resterait invisible.
- Pas de `onclick`, `onchange` ni `style="…"` dans une vue : la CSP les bloque sans message.
