# GSAP : quoi faire de plus, et mieux

> **Statut** : proposition (exploration du 11/12/2026, branche `gsap-explore`). Repris dans `dev` le 18/12/2026 : pistes 1 et 5, et le correctif du minuteur de l'accueil (§ 3). Les autres prototypes restent sur `gsap-explore`, à porter un par un : `dev` a bougé depuis.
> **Public cible** : toi, pour choisir ce qu'on construit
> **Base** : `chore/fonts-and-native-html` (modales `<dialog>`, carrousels scroll-snap, `<details>`). Les « Fichiers » cités renvoient à cette base ; `frontend_native.md` est devenu `frontend.md`.

## En bref

Deux prototypes sont **déjà faits et testés** sur la branche `gsap-explore` (3 commits) :

1. **Bundle GSAP minifié, avec seulement les plugins utilisés** : 491 Ko → 170 Ko (122 Ko → 65 Ko compressé), sur chaque page.
2. **Réordonner les listes admin au doigt et au clavier** (FAQ, partenaires, CA, galerie) avec Draggable + Flip.

En passant, j'ai trouvé et corrigé une fuite à la navigation Turbo (accueil → galerie). Ensuite, à ta demande, `.fade-in` a été remplacé par les apparitions GSAP (piste 3), puis la galerie a reçu son zoom et le balayage (piste 5). Le reste est classé ci-dessous, du plus utile au moins utile.

## Classement

| # | Piste | Gain | Effort | Risque | État |
|---|---|---|---|---|---|
| 1 | Bundle minifié + plugins utilisés seulement | −64 Ko compressés sur chaque page | fait | très faible | **dans `dev`** |
| 2 | Tri admin : Draggable + Flip + clavier | trier sur téléphone devient possible, et accessible | M (la liste triable de `dev` a été réécrite) | faible | prototype sur `gsap-explore` |
| 3 | Hygiène : `.fade-in` → révélations GSAP, `gsap.matchMedia` | « mouvement réduit » enfin respecté partout, un seul système | S (½ j) | faible | `.fade-in` : prototype sur `gsap-explore` ; correctif du minuteur **dans `dev`** ; reste `matchMedia` |
| 4 | SplitText pour le titre d'accueil et les titres de page | titre lisible par les lecteurs d'écran, moins de code maison | S | faible | proposé |
| 5 | Galerie : zoom depuis la vignette + balayage au doigt | effet « waouh » public, et navigation au doigt | M | moyen | **dans `dev`** |
| 6 | Frise (tambour d'années) : Draggable + Inertia | — | — | — | **sans objet** : le tambour a été remplacé par la grande scène des points de repère (19/12/2026) |
| 7 | Inertia sur les carrousels (souris) | un lancer fait passer plusieurs cartes | S | faible | à faire avec 6, sinon non |
| 8 | Easing « maison » | cohérence des mouvements | XS | nul | constantes d'abord, CustomEase seulement si besoin |
| 9 | Flip sur la recherche FAQ | filtrage plus fluide | M | moyen | pas maintenant |
| — | ScrollSmoother, MotionPath, TextPlugin | — | — | — | **non** (voir plus bas) |

Effort : XS < 1 h, S ≈ ½ jour, M ≈ 1 jour.

---

## 1. Bundle minifié, plugins utilisés seulement — prototype fait

**Constat** : le bundle enregistrait 8 plugins, mais l'app n'en utilise que 2 (ScrollTrigger, Draggable). Observer, Flip, MotionPath, CustomEase, TextPlugin et ScrollSmoother n'étaient importés nulle part. Le fichier n'était pas minifié non plus.

**Fait** : `register.esbuild-entry.js` n'enregistre plus que ScrollTrigger et Draggable, et `rake gsap:bootstrap` ajoute `--minify`. Observer (balayage de la galerie, piste 5) a été ajouté avec elle : 0 Ko, il est déjà dans ScrollTrigger. Flip (tri admin, piste 2) le sera avec sa piste.

| Variante | Brut | Compressé (gzip) |
|---|---|---|
| Avant | 491 Ko | 122 Ko |
| Seulement minifié | 211 Ko | 81 Ko |
| Minifié + 3 plugins (branche `gsap-explore`) | 170 Ko | 65 Ko |
| **Minifié + 2 plugins (`dev`, 18/12)** | **150 Ko** | **58 Ko** |

Ajouter un plugin plus tard coûte environ 3 Ko compressés (SplitText 3,1 ; Inertia 2,8 ; CustomEase 3,2). **Observer ne coûte rien** : il est déjà inclus dans ScrollTrigger.

**À savoir** :
- Les sources des plugins retirés restent dans `vendor/javascript/gsap/` (ScrollSmoother.js, Observer.js…). On peut les supprimer, ou les garder pour plus tard.
- SplitText et Inertia **ne sont pas** dans cette copie réduite : il faudra les prendre dans le paquet npm `gsap@3.15.0`.

**Fichiers** : `app/javascript/lib/gsap/register.esbuild-entry.js`, `lib/tasks/gsap_bootstrap.rake`, `vendor/javascript/gsap-bootstrap.js`.

## 2. Tri admin au doigt et au clavier — prototype fait

**Constat** : `sortable_controller.js` utilisait le glisser-déposer natif HTML5. Il ne marche **pas au doigt** (la poignée ⠿ était même cachée sur les écrans tactiles) ni **au clavier**. En plus, un échec d'enregistrement passait inaperçu.

**Fait** :
- la poignée devient un vrai `<button>` de 44 px. On la fait glisser à la souris ou au doigt (Draggable), et les autres lignes glissent à leur nouvelle place (Flip) ;
- au clavier, on se place sur la poignée et les flèches déplacent la ligne d'un cran (← → aussi dans la grille de la galerie). Le focus reste sur la poignée ;
- la nouvelle position est annoncée aux lecteurs d'écran (« Position 3 sur 6 ») ;
- si l'enregistrement échoue, un message rouge s'affiche ;
- la page défile toute seule quand on approche du bord.

**Testé dans Chrome** (sans fenêtre) : souris sur la liste FAQ et sur la grille de la galerie, doigt sur un écran de 390 px (liste et grille), clavier. Chaque fois, l'ordre est enregistré (PATCH 200) et retrouvé après rechargement. Les 44 tests des pages admin concernées passent.
**Pas testé** : un vrai iPhone (Safari) et Firefox.

**Fichiers** : `controllers/sortable_controller.js`, `admin/shared/_sortable_list` et `_sortable_row`, `admin/gallery_photos/_photo_grid`, `config/locales/{fr,en}.yml` (`admin.shared.sortable.*`), `docs/development/frontend_native.md`.

## 3. Hygiène Turbo et « mouvement réduit »

**Ce qui va bien** : les ScrollTriggers et les animations de page sont rangés dans des `gsap.context` et annulés sur `turbo:before-cache`. `turbo-cache-control: no-preview` évite une double animation. J'ai testé accueil → association → retour : le titre n'est pas découpé deux fois et il n'y a aucune erreur.

**Corrigé sur la branche** : `home_animations.js` lançait un minuteur de 4 s qui retirait `.opacity-0` de **toute la page**. En allant de l'accueil à la galerie en moins de 4 s, les 18 loupes « au survol » restaient affichées en permanence (vérifié : 18 → 0). Le minuteur ne touche plus que les blocs de l'accueil, et il est annulé quand on quitte la page.

**Fait sur la branche — `.fade-in` remplacé** : les 9 vues utilisent `data-gsap-reveal="self"` (le bloc monte, `ScrollTrigger.batch`), les tarifs de « Adhérer » `data-gsap-reveal` en cascade, les traits de « Nos activités » `data-gsap-reveal-line`. `global_animations.js`, la règle `.fade-in` et les deux blocs `<style>` qui cachaient `.tarif-quad` et `.projet-sep` sont supprimés. Vérifié dans Chrome sur 7 pages : avec animations, tout apparaît au défilement sans style résiduel ; avec « mouvement réduit » et sans JS, rien n'est jamais caché.

**C'était** :
- **`.fade-in`** (9 vues, `global_animations.js` + `animations.css`) est un deuxième système de révélation, en CSS, qui :
  - **ignore « mouvement réduit »** : il n'y a aucune règle `prefers-reduced-motion` pour lui ;
  - **cache le contenu sans JS** : `opacity: 0` est écrit dans le CSS. Si le JS ne charge pas, la galerie, l'adhésion, le contact… restent invisibles.

**Reste à faire (proposé)** :
- **`gsap.matchMedia()`** au lieu de tester `prefersReducedMotion()` dans chaque script : si l'utilisateur change le réglage, les animations s'annulent toutes seules, et le nettoyage est fait pour nous.
- Petit détail : `accordion`. Si on change de page pendant les 0,3 s d'animation, `globalTimeline.clear()` tue l'animation sans remettre la hauteur, et la copie gardée en cache par Turbo garde un `height` en dur. Il suffit d'ajouter un `clearProps` dans le nettoyage.

**Fichiers (reste)** : `public_animations.js`, `turbo_page_reveal.js`, `home_animations.js`, `accordion_controller.js`.

## 4. SplitText pour les titres

**Mise à jour du 20/12/2026** : le titre de l'accueil ne s'écrit plus lettre par lettre, une vague le traverse. Il porte un `aria-label` pendant la vague, puis retrouve son texte d'origine : le souci des lecteurs d'écran décrit ci-dessous est réglé sans SplitText.

**Constat** : `home_animations.js` découpe le titre « Le Circographe » en lettres à la main (`buildLetterSpans`). Les lecteurs d'écran reçoivent 13 `<span>` séparés, et certains peuvent épeler le titre lettre par lettre.

**Proposé** : SplitText (gratuit depuis GSAP 3.13).
- Il ajoute tout seul `aria-label` sur le titre et `aria-hidden` sur les morceaux.
- Il redécoupe quand la police Circographe finit de charger (`autoSplit`).
- Il sait faire des révélations « masquées » par ligne ou par mot. On peut s'en servir pour le `.public-hero-title` de chaque page, en gardant la sobriété actuelle.

**Coût** : +3 Ko compressés, et ajouter `SplitText.js` depuis npm. **Risque** : faible.
**Fichiers** : `home_animations.js`, `turbo_page_reveal.js` (ou un petit contrôleur `split-title`), `register.esbuild-entry.js`.

## 5. Galerie : zoom depuis la vignette, balayage au doigt — fait

**C'était** : la visionneuse (`<dialog>`) s'ouvrait d'un coup, et sur téléphone on ne changeait de photo qu'avec les boutons flèches.

**Fait sur la branche** :
- la photo **grandit depuis sa vignette** et **y retourne** à la fermeture (×, Échap, clic sur le fond). Les vignettes sont des carrés recadrés (400×400) alors que la photo garde ses proportions : un Flip classique l'aurait déformée. On part donc de la photo à l'échelle de la vignette, recadrée comme elle (`clip-path` avec les mêmes coins arrondis), puis on la déroule (GSAP seul) ;
- la photo suivante ou précédente arrive en glissant du côté demandé ;
- **au doigt**, balayer la photo à gauche ou à droite change de photo (GSAP Observer, 0 Ko : il est déjà dans ScrollTrigger) ;
- la photo en grand commence à charger dès que la souris ou le focus arrive sur la vignette ;
- avec « mouvement réduit », la visionneuse s'ouvre et se ferme d'un coup, comme avant.

**Vérifié dans Chrome** : au départ du zoom, la photo est centrée au pixel près sur sa vignette et la recouvre exactement. Souris (écran de 1280 px) : photo suivante, fermeture par Échap et par le fond. Doigt (écran de 390 px) : balayages gauche et droite, un balayage vertical ne fait rien, fermeture par ×. « Mouvement réduit » : aucun style laissé, fermeture immédiate. Aucune erreur JS.
**Pas testé** : un vrai iPhone (Safari).

**Fichiers** : `lightbox_controller.js`, `pages/_photo_grid.html.erb`, `modal.css` (pas de décalage ni d'échelle sur la modale plein écran, fond et boutons qui s'effacent pendant le retour), `register.esbuild-entry.js` (Observer).

## 6. Frise des années : Draggable + Inertia — sans objet

> Le tambour n'existe plus depuis le 19/12/2026 (`pages/about/_milestones`, `milestones_controller.js`). Texte gardé pour mémoire.

**Constat** : `timeline_drum_controller.js` refait à la main un glisser au pointeur (grab, drag, release, seuil de 6 px, capture du pointeur).

**Proposé** : Draggable sur le tambour, avec InertiaPlugin et `snap` sur les années. On lance la frise, elle ralentit et se pose sur une année. Le clavier, la molette et les boutons restent tels quels. On retire du code maison.

**Coût** : +2,8 Ko. **Risque moyen** : la rotation passe par des variables CSS (`--tl-angle`), il faut les piloter depuis `onDrag` / `onThrowUpdate`.
**Fichiers** : `timeline_drum_controller.js` (et peut-être `timeline_ribbon_controller.js`).

## 7. Inertia sur les carrousels

À la souris, le carrousel se pose déjà sur la carte suivante dans le sens du geste. Le doigt et le pavé tactile ont déjà l'élan du navigateur. Inertia ne servirait qu'à **lancer** plusieurs cartes d'un coup à la souris : c'est peu. **À faire seulement si on prend Inertia pour la frise (6).** Ce serait alors une vingtaine de lignes dans `carousel_controller.js`.

## 8. Un easing « maison »

Aujourd'hui, les easings et les durées sont éparpillés (`power2.out`, `power3.out`, `back.out(1.2)`, `elastic.out(1.3, 0.45)`…). Je propose un petit `lib/gsap/motion.js` avec 3 ou 4 constantes nommées (`enter`, `exit`, `settle`, `playful`) choisies parmi les easings intégrés : 0 Ko, et des mouvements cohérents. CustomEase (+3 Ko) seulement si tu veux une vraie courbe dessinée « Circographe ».

## 9. Flip sur la recherche FAQ

C'est faisable, mais le filtrage se fait à chaque touche, sur des `<details>`, avec des groupes qui apparaissent et disparaissent, et des raccourcis collants. Le risque d'à-coups est réel pour un gain modeste. **Pas maintenant.**

## Ce que je déconseille

- **ScrollSmoother** : il remplace le défilement natif. Ça casse les raccourcis collants de la FAQ, les ancres, Ctrl+F et le défilement au clavier ou au lecteur d'écran. C'est le contraire de « natif d'abord ».
- **TextPlugin** (effet machine à écrire) : mauvais pour l'accessibilité, et SplitText fait mieux.
- **MotionPath** : aucun usage réel pour l'instant (à reconsidérer seulement pour une illustration animée précise, par exemple un trajet de jongle).

## Pour reproduire les tests

Chrome sans fenêtre (`~/qa-browser`), avec `--blink-settings=primaryPointerType=4,…` pour simuler une souris. Base de dev du worktree : `bin/rails db:prepare` + `db/seeds/gallery_photos.rb`. Attention : la connexion est limitée à 10 essais en 3 minutes, alors réutilise un profil Chrome (`userDataDir`).
