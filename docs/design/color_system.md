# Couleurs et règles de design

> **Statut** : stable
> **Public cible** : contributeur, design
> **Dernière vérification** : 2026-12-10
> **Sources de vérité** : `app/assets/tailwind/application.css`, `app/assets/tailwind/components/`.

Mantra : des pages simples, vivantes et fidèles à l'esprit collectif du Circographe. Viser 3 écrans de défilement au plus par page.

## Couleurs

| Rôle | Classe | Hex |
| --- | --- | --- |
| Vert : boutons principaux, navigation | `brand-primary` | `#1F5C55` |
| Vert foncé : survol | `brand-primary-dark` | `#194A45` |
| Violet : actif, sélectionné, focus, boutons secondaires | `brand-accent` | `#5836A5` |
| Orange : notifications seulement, jamais un bouton principal | — | `#FF9119` |

- Écrire `bg-brand-primary`, `text-brand-accent`, `border-brand-primary/20`… Jamais de hex dans une vue, sauf emails et couleurs d'autres marques. Les jetons vivent dans le `@theme` de `application.css`.
- Le focus des champs est **violet** : `focus:border-brand-accent` et `focus:ring-brand-accent`.
- Réutiliser `.btn-primary`, `.btn-secondary`, `.btn-tertiary`, `.badge-accent`, `.auth-field` ; dans l'admin, `.admin-field`, `.admin-btn-primary`, `.admin-btn-secondary`, avant d'écrire une nouvelle classe.

## Texte et photos

- `font-circographe` : titres (bandeaux, affiches, carte de membre, encarts avec `.panel-title`). Toujours en `font-bold` et jamais sous 20 px (16 px pour les années des « Points de repère ») : en normal, ses traits sont trop fins pour être lus. Pour un titre plus petit : `font-bold text-gray-900` en `font-sans`. `font-rough-typewriter` : citations, avec modération. Corps de texte : `font-sans`.
- Texte sur photo : `.hero-img-filter`, `.hero-overlay` et `.hero-panel`. L'accueil reste minimal, avec seulement `.text-shadow-hero`.

## Fond figé et encarts translucides (charte)

Les pages publiques ont une **photo de fond fixe** : elle ne défile pas, ce sont les encarts qui glissent par-dessus.

- Le fond est posé une seule fois par `layouts/application.html.erb` : `div.fixed.inset-0.-z-10.public-bg-image`. Chaque page choisit sa photo avec `content_for :background_image`.
- Les encarts sont **blancs à 95 %** pour que la photo transparaisse : `.public-surface` / `.public-surface-bordered` (`bg-white/95`, voir `components/layout.css`). Pour un nouvel encart public, réutiliser ces classes plutôt qu'un `bg-white` opaque.
- **À ne jamais faire** :
  - remplacer ou faire défiler ce fond ;
  - rendre les encarts opaques sur tout le site ;
  - mettre un `overflow`, un `transform` ou un `filter` sur `html`/`body` (ça casse le `position: fixed`/`sticky`, cf. l'ancien `overflow-x: auto` de `admin_table.css`).
- L'espace membre (`users#show`, réglages) garde un fond blanc uni : c'est voulu.
- **Le pied de page est blanc opaque**, jamais transparent : la transparence est réservée aux encarts au-dessus de lui. Sur téléphone, il forme une seule tuile de la hauteur de l'écran (`min-h-[100svh]`) : le dernier scroll montre tout le pied de page et rien d'autre.

## Comportement

- **JavaScript seulement si le natif ne suffit pas** : penser d'abord à Turbo, `<dialog>`, `<details>`, la validation HTML5 et le CSS. Détails et exceptions : [`../development/frontend.md`](../development/frontend.md).
- **Pas de `onclick`, `onchange` ni `style="…"`** dans une vue : la CSP les bloque sans message visible.
- Une modale est une `<dialog class="modal">` : ne jamais lui donner de `display` (`flex`, `block`…), sinon elle reste visible fermée.
- Téléphone d'abord : cibles d'au moins 44 px, champs à 16 px, `min-w-0` sur les `fieldset` (sinon ils débordent).

## Vérifier un changement

- Sur téléphone, avec de vraies captures d'écran défilé (le fond fixe n'apparaît pas sur une capture « page entière »).
- Contraste : Lighthouse ou `npx @axe-core/cli`, 4,5:1 au minimum pour le texte.
- Pas de petit texte en vert transparent (`text-brand-primary/70` : 3,7:1 sur blanc, trop pâle). Le vert plein donne 7,7:1. La transparence reste possible pour un pictogramme.
- Ménage CSS censé ne rien changer : comparer les styles calculés avant/après.
