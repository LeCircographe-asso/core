# TODO — Le Circographe

> **Statut** : internal
> **Public cible** : équipe dev
> **Dernière vérification** : 2026-12-11 (tri : éléments faits retirés, parcours mobile ajoutés, données de membres retirées)
> **Sources de vérité** : `app/`, historique git, `docs/`.

*Liste des éléments **ouverts** uniquement. Un élément fait est retiré (le commit/PR le trace), pas coché. Dépôt public : jamais de nom, d'email ou d'adresse de membre ici.*

## Now
- [ ] **Scaleway, photos HD (staging)** : la clé de staging avait été collée avec « < > » ; corrigé par la PR #717, à fusionner puis vérifier (envoi et suppression). Pas de vraies photos avant.
- [ ] **`GalleryPhoto#discard_blobs`** : si le bucket refuse, la suppression bloque un thread de jobs 60 s par essai. À passer en tâche de fond.
- [ ] **Avant la production** : accès Scaleway (photos, Litestream). Depuis #700, Litestream et le snapshot de nuit démarrent vraiment ; si Litestream s'arrête, Puma s'arrête aussi.
- [ ] **Solid Queue** : migrations en attente (avertissement au démarrage), à ajouter à `db/queue_schema.rb`.
- [ ] **Déploiement production** : même accélération que staging (`--skip-push` + label `service`).
- [ ] **Variables GitHub de staging** : `STAGING_MAILER_FROM` et `STAGING_MAIL_REDIRECT_TO` sont des *variables*, donc affichées dans les logs publics des déploiements ; les passer en *secrets*. Changer aussi `STAGING_PASSWORD`, apparu en clair le 2026-11-26.
- [ ] **Pagy 6 → 9** : PR Dependabot isolée (majeure hors groupe) ; `pagy/extras/items` n'existe plus, migrer l'initializer et les appels `items:`.
- [ ] **Laissé de côté volontairement** : `People::MembershipUpdater` (édition directe du type sur adhésion existante, ne touche pas au numéro) ; rattrapage des numéros déjà désynchronisés (~184/314 en dev le 19/08, à revérifier, dry-run avant toute correction de masse).

## Un seul « passage » pour vendre et pointer (décidé le 2026-12-12)
La liste sert à trouver, la fiche à consulter et corriger, le passage (`FrontDesk::Checkout`) à vendre et pointer. Une étape par PR ; la règle de vente d'une adhésion est déjà commune (`People::MembershipSale`).
- [ ] **Création d'une personne, une seule règle** : adhérer demande nom, prénom et date de naissance. Aujourd'hui la liste accepte sans date de naissance, et l'accueil exige en plus un email ou un téléphone. À trancher : contact d'urgence d'un mineur.
- [ ] **Passage « événement »** (ex. marché de Noël) : registre relié à son `Event` ; un adhérent en cours, Cirque compris, est seulement pointé ; sinon adhésion Basique d'un an, 1 € minimum ou offerte avec une raison. Un bénévole peut offrir, avec une raison (aujourd'hui réservé aux admins, `items.offer`).
- [ ] **Compléter le passage** (tarif réduit déclaré sur place, changement de formule, prêt de carnet), puis retirer les formulaires de vente de la fiche.
- [ ] **Code duplicable** : une installation par association, pas de multi-association. Dans le code nouveau, éviter d'écrire en dur « Cirque » / « Basique » ou le nom de l'association.

## Parcours utilisateurs (mobile, 2026-12-11)
À dérouler de bout en bout sur un vrai téléphone, un parcours par PR.
- [ ] **Adhérent** : inscription, première connexion (consentement), espace membre.
- [ ] **Public** : adhérer / payer, formulaire de contact, galerie.
- [ ] **Jamais testés sur staging** : changement de formule, packs, 3ᵉ reçu, deux comptes (seule la formule journée existe là-bas).
- [ ] Menu mobile ouvert/fermé et hiérarchie des états actifs, sur vrai appareil.
- [ ] **Restes admin (vus le 2026-12-12)** : onglets de la fiche membre et des actualités inaccessibles au clavier (`tabs_controller.js`) ; bouton « Ajouter un participant » bleu, hors charte ; pagination « Prev / Next » en anglais ; icônes d'action de 24 px dans `/admin/members` ; fil d'Ariane des registres coupé sur mobile ; après un ajout au registre, revenir à la recherche.
- [ ] Ratio des sliders `about` / `news` / galeries : lesquels méritent un ratio dédié.

## Feuille de route (ordre décidé le 2026-12-01)
2. **Connexion / première connexion** : reste la version des CGU (redemander le consentement quand le texte change).
3. **Événements** : reste la suppression de `picture_url` et l'API HelloAsso (voir Later).
5. **Contact & emails** (C1–C8) : PR A faite (messages conservés, boîte admin, anti-spam) ; PR B en cours (objets `[Le Circographe]` / `[Contact · Sujet]`, From / Reply-To, `CONTACT_EMAIL_GENERAL` dans le déploiement, filtres Gmail documentés).
6. **Staging avec vraies données → prod** (S1–S8) : import réel des CSV 2025/2026 sur staging ; historique multi-années (H1, H3, H5 + parcours admin, en cours) ; archive HD de la galerie (#670, répétition staging à faire). Suite et ouverture : [`production_checklist.md`](../operations/production_checklist.md).
7. **Réservation de la salle** : étape 1 faite (`RoomBooking`, derrière `ROOM_BOOKING_ENABLED`, conflits et jours particuliers). Reste : vue planning ; email de confirmation ; envoi vers Google Agenda (accès du compte technique à tester) ; disponibilités publiques si utile. Durée de conservation des demandes à fixer avec le RGPD.

**Audit du site public (2026-12-01), reste** : `content_for :description` par page ; `<h1>` des pages légales ; `rel="noopener"` sur les liens CGU/confidentialité de l'inscription ; titres de `/events/upcoming` et de la désinscription newsletter ; `PagesController#show` charge horaires/bloc-notes/`@blogs` (inutilisé) pour toutes les pages ; CSS Leaflet chargée partout (seule la page contact l'utilise) ; `gsap-bootstrap.js` non minifié (491 Ko, réglé sur la branche `gsap-explore`) ; code mort : contrôleurs Stimulus `checklist`, `product_container`, `search`, `membership-container` appelé mais absent, `blogs/save/`, vues JSON blogs, `pages/blog_newsletter`, `app/assets/images/archived/`, polices `.woff2`/`.otf` inutilisées.

**RGPD** (en pause ; décisions proposées R1–R10 le 2026-12-01, non validées) : anonymisation définitive (pas de suppression physique), paiements gardés et `Payment#anonymize!` déclenché, reçus de don conservés 6 ans, compte web supprimé, permission `members.anonymize` (super_admin), motif + auteur dans une table `audit_logs`, à la demande + liste des fiches inactives > 3 ans, export JSON des données d'une personne, politique de confidentialité avec durées concrètes. Ouvert : garder ville/code postal ? qui peut exporter ? conservation des messages de contact (proposé : 2 ans) ? État du code : voir « Flux RGPD » dans Later.

## Retours utilisateurs (2026-08-19)
- [ ] **Colonnes sensibles visibles sur `/admin/payments` et `/admin/members`** : accès bénévole voulu (`docs/domain/role_permissions.md`), mais sur-affichage possible sur un écran d'accueil partagé. À traiter avec une repasse UI/UX du dashboard admin, pas isolément.
- [ ] **« Content is missing » (Turbo Frame) par intermittence** : un cas connu (`users/_coordinates_form.html.erb`, voir « Turbo Streams » dans Later), le reste demande un audit dédié.

## Sécurité
- [ ] **Audit sécurité complet (prod + staging + code)** : Brakeman approfondi, dépendances, secrets, mass assignment, validations d'upload ActiveStorage ; config prod (`production.rb`, `deploy.yml`, en-têtes, TLS/HSTS réel) ; staging (`StagingAuth`, `config.hosts.clear` dans `staging.rb`). Préalable à CSP / Permissions-Policy.
- [ ] **Flux d'authentification sensibles** : reset password, changement d'email, création de session, contre OWASP ASVS (expiration des tokens, énumération d'email, invalidation des sessions au changement de mot de passe/email, notification du changement). À traiter avec le rate limiting.
- [ ] Umami : revue vie privée avant d'activer le recorder en prod ; sauvegarde `pg_dump` séparée ; rétention des pageviews ([`analytics.md`](../operations/analytics.md)).

Accès, comptes, sauvegardes et ouverture de la prod : **[`production_checklist.md`](../operations/production_checklist.md)**, document unique, à ne pas dupliquer ici.

## Import membres & historique
- [ ] **Doublons entre personnes** : à remonter pour **arbitrage manuel**, jamais résolus automatiquement (décision actée). Deux cas vus à l'import réel du 2026-08-18 : deux fiches distinctes (parent et enfant) partageant un email, que la contrainte unique `people.email` fait rejeter en entier ; deux adhésions Cirque la même année pour une même personne (deux numéros, deux paiements à une semaine d'écart). Suite : `MemberImportService` classe ces lignes en « conflit », avec les fiches en collision, et l'admin choisit ligne par ligne (créer quand même / fusionner / ignorer).
- [ ] **Rapport d'import persistant** : les erreurs ne vivent aujourd'hui que dans la modale. Constat du 2026-08-19 (27 numéros manquants sur 400) : aucune erreur de notre parseur ; un trou de numérotation dans le fichier source, des emails mal saisis dans le tableur (adresse postale dans la cellule, espace ou `€` à la place de `@`), une ligne vide, un doublon. Il faut un rapport qui liste chaque ligne rejetée et pourquoi, pour corriger le tableur.
- [ ] Import des séances antérieures et des présences (`AttendanceList` / `Attendance` en écriture directe, pas via `CheckInService`). À trancher : décrémentent-elles un Pack 10 rétroactivement, ou tracent-elles seulement le fait ?
- [ ] Import rétroactif des cotisations (le fichier actuel ne couvre que l'adhésion Cirque).
- [ ] Exports CRM ([`data_exports.md`](../operations/data_exports.md)) : aligner les colonnes sur l'import pour un cycle export → correction → réimport.

## UI / DRY
- [ ] **Admin à harmoniser** : quatre façons de gérer une petite liste de référence (boutons outline, liens texte, glisser-déposer sans action visible…) à unifier sur un composant. Repasse UI/UX du dashboard à cadrer (voir « Colonnes sensibles »).
- [ ] **Migrer les modales restantes vers `<dialog>`** : fait dans la PR #726 ; retirer cette ligne à sa fusion.
- [ ] Shells / layouts : une seule autorité de scroll par shell, pas de logique hauteur / overflow dupliquée dans les sous-vues ; ajouter ici les patterns repérés à chaque passe.
- [ ] **Passe de performance** : poids CSS/JS, latence des pages publiques, requêtes lentes.

## To verify
- [ ] En production : plus aucune `PaymentLine` de don en `item_type: "Payment"` ; plus de `payments.user_id`, présence de `payments.recorded_by_id` ; aucune donnée ou export ne dépend encore de `people.newsletter_subscribed`.
- [ ] Clavier / focus / navigation par ancre de la FAQ, mobile et desktop.
- [ ] Rendu des horaires compacts sur toutes les vues qui embarquent `shared/_opening_hours`.
- [ ] Derniers termes legacy du renommage DDD-light (hors « newsletter subscription ») : correspondance dans [`glossary.md`](../glossary.md) §1.7.
- [ ] Noms de services qui répètent leur namespace (`OpeningHoursManagement::OpeningHoursUpdater`, `AttendanceListManagement::AttendanceListCreator` / `DailyListGenerator`) : passe de renommage dédiée ; ne pas reproduire le pattern.

## Later
- [ ] **Création directe d'un paiement** (`Admin::PaymentsController#create`) : enregistre toujours une ligne `Donation` (« Paiement direct ») ; bouton désactivé, mais la route répond sans contrôle de droits propre. Laissé tel quel (2026-12-03).
- [ ] Ancien backlog : dire « adhérent » plutôt qu'« utilisateur » dans les textes ; regrouper « Le lieu » et « À propos » (à décider) ; protéger le mot de passe Docker sur le VPS (`docker-credential-pass`).
- [ ] **Galerie, phase 2/3** : modération des photos de profil membres (pas la galerie admin).
- [ ] **Billetterie HelloAsso** : l'API publique ne crée pas de formulaire (double saisie obligatoire : `Event` chez nous + formulaire HelloAsso, liés à la main). Paiement via `POST /v5/organizations/{slug}/checkout-intents` (`metadata` : `event_id`, `person_id`) puis webhook signé HMAC-SHA256, avec idempotence (jusqu'à ~16 essais). Table de réservations propre (`event_id`, `person_id`, `payment_id`, référence HelloAsso) ; en attendant, `Event#ticketing_url`. À lever avant : places restantes non exposées par l'endpoint public ; paiement invité ou compte HelloAsso obligatoire (tester en sandbox). Client HTTP maison (Faraday), pas de gem communautaire.
- [ ] **Flux RGPD d'anonymisation `Person` / `User`** (audité 2026-08-26, rien codé) : la fermeture de compte est un archivage réversible (`User#archive!`) ; `Person#archive!` ne pose que `deleted_at`, aucune donnée personnelle n'est effacée. `UserManagement::UserDeleter` exige `reason` / `deleted_by_id` mais ne les écrit nulle part, et `Admin::MembersController#destroy` passe une raison générique. La politique de confidentialité promet un droit à l'effacement non implémenté. `has_financial_data?` bloque l'archivage (sauf super_admin) sans jamais anonymiser ; `Payment#anonymize!` existe mais n'est jamais appelé. Pas de journal d'audit dédié (généraliser `PaymentAuditLog`). Décisions préalables : voir « RGPD » plus haut.
- [ ] **Connexion Google (OAuth)** : PR #539 en brouillon ; cadrer le flux de rattachement `User` / `Person` et les points d'entrée avant l'UI.
- [ ] **Hub d'événements admin en temps réel** : nouveaux adhérents, paiements, événements en direct sur le dashboard (Turbo Streams + `ActiveSupport::Notifications` ou SolidCable). À cadrer : quels événements, où, rétention.
- [ ] **Journal des actions sensibles pour super admin** : généraliser `PaymentAuditLog` (`Membership`, `Contribution`, changements de rôle) + écran filtrable réservé super_admin.
- [ ] **Turbo Streams** : sur les formulaires d'édition (ex. `users/_coordinates_form.html.erb`), le rendu renvoyé n'a pas la même structure que le rendu initial. Auditer cibles et réponses (partielles vs complètes) avant toute refonte du rendu.
- [ ] **PWA avancée** : notifications Web Push, hors-ligne (Background Sync), manifest enrichi, Web Share. `service_worker.js` reste minimal. À cadrer : priorités, navigateurs, coût (VAPID maison vs FCM), impact du Service Worker.
