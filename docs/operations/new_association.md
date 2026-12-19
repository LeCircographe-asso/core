# Installer le logiciel pour une autre association

> **Statut** : stable
> **Public cible** : association qui reprend le code, contributeur
> **Dernière vérification** : 2026-12-13
> **Sources de vérité** : `config/association.yml`, `app/models/association_profile.rb`, `config/locales/`, `docs/domain/business_logic.md`, `config/deploy*.yml`.

Le logiciel sert **une seule association par installation** : une autre association copie le projet, l'installe sur son propre serveur, avec sa propre base. Il n'y a pas de multi-association dans une même base.

Ce document dit ce qui se change, et où : depuis l'admin, dans un fichier, ou seulement en modifiant le code.

---

## 1. Ce qui ne change pas : les règles métier

Les règles de gestion sont celles du Circographe et forment le **cœur fixe** du logiciel (décision du 2026-12-13). Elles sont décrites dans [`../domain/business_logic.md`](../domain/business_logic.md) :

- une adhésion de base (catégorie `basic`) d'un an, qui fait de la personne un membre de l'association ; 1 € minimum, ou offerte avec une raison ;
- une seconde catégorie de « pratique » (`circus`), qui ouvre l'achat de cotisations ; passage de la base à la pratique au plein tarif, sans prorata ;
- des cotisations journée, trimestre, annuel et carnet de 10 séances (Pack 10), avec prêt de carnet et passage d'une formule à une autre ;
- un seul « passage » à l'accueil pour vendre et pointer (`FrontDesk::Checkout`), un paiement par passage, une ligne par article ;
- un entraînement par personne et par jour, une liste de présence par événement ;
- des numéros d'adhérent `YYTNNN`, avec les lettres **`U`** (base) et **`C`** (pratique), fixes : les changer casserait l'historique des numéros ;
- les rôles `super_admin`, `admin`, `volunteer` et leurs permissions.

Une association qui veut d'autres règles (une autre durée, une troisième catégorie, d'autres formules) doit **modifier le code** et ses tests, en commençant par ce document de règles. Les noms affichés et les prix, eux, se changent sans code (voir plus bas).

## 2. Ce qui se change, module par module

| Module | Depuis l'admin | Dans un fichier | Code à modifier |
| --- | --- | --- | --- |
| **Identité** (nom, adresse du lieu, siège social, email, site, SIRET, carte, réseaux) | — | `config/association.yml` | — |
| **CRM** : fiches, comptes, import CSV, exports | fiches, rôles, import et exports (`/admin/members`, `/admin/imports`) | — | colonnes du fichier d'import (`Imports::MemberImportService`) si le tableur source est différent |
| **Adhésions** | types, prix et versions (`/admin/membership_types`) | noms des catégories : `membership_types.categories` dans `config/locales/fr.yml` et `en.yml`, puis les phrases qui les citent (étape 3) | règles (§1) |
| **Cotisations** | formules, prix et versions (`/admin/contribution_formulas`) | — | durées et types de formule (§1) |
| **Paiements et dons** | enregistrement, annulation, reçus de don | émetteur et adresse du reçu (siège social) : `config/association.yml`, ou `ASSOCIATION_RECEIPT_ISSUER` / `ASSOCIATION_RECEIPT_ADDRESS` | moyens de paiement (`Payment`) |
| **Accueil et présences** | passage, listes de présence, accueil d'événement | — | règles (§1) |
| **CMS** : événements, blog, galerie, FAQ, conseil d'administration, partenaires, points de repère, horaires, fermetures exceptionnelles, bloc-notes | tout (`/admin`) | contenu de départ : `db/seeds/faq.rb`, `board_members.rb`, `partners.rb`, `milestones.rb` | — |
| **Pages publiques** (accueil, le lieu, activités, adhérer, contact) | — | textes : `views.pages.*` dans `config/locales/` ; images : `app/assets/images/` | mise en page (`app/views/pages/`) |
| **Pages légales** (CGU, confidentialité) | — | identité et SIRET viennent de `config/association.yml` | le reste du texte, à faire relire : `app/views/pages/terms*.html.erb`, `privacy_policy*.html.erb` ; leurs dates (mise à jour, accord à redemander) dans `app/models/legal_texts.rb` |
| **Emails** | messages de contact reçus | expéditeur, contact et compte Gmail commun (`gmail_account`) : `config/association.yml` ; textes : `config/locales/` et `app/views/*_mailer/` | — |
| **Interrupteurs** (inscription publique, réservation de salle, blog) | `/admin/feature_flags` | valeur par défaut : `PUBLIC_REGISTRATION_ENABLED`, `ROOM_BOOKING_ENABLED` dans `config/deploy.*.yml` | — |
| **Apparence** | — | logo `app/assets/images/logo.webp`, icône `public/icon.png` et `icon.svg`, couleurs `--color-brand-*` dans `app/assets/tailwind/application.css`, police `app/assets/images/fonts/` | — |
| **Appli installable** | — | nom et description : `config/association.yml` ; page hors ligne : `app/views/pwa/service-worker.js` (fichier fixe, texte à réécrire) | — |
| **Serveur et déploiement** | — | voir §3 | — |

Les prix ne sont **jamais** écrits dans le code : ils se saisissent dans l'admin, avec un historique de versions (un prix déjà vendu ne change pas). Les seeds `db/seeds/membership_types.rb` et `contribution_formulas.rb` ne servent qu'en développement.

## 3. Installer une nouvelle association, dans l'ordre

1. **Copier le projet** dans le dépôt de l'association.
2. **Identité** : remplir `config/association.yml` (nom, nom court, description, emails, site, adresse du lieu, siège social (celui de l'INSEE : pages légales et reçus de don), SIRET, coordonnées de la carte, réseaux). Un SIRET vide affiche un texte d'attente dans les CGU.
3. **Noms des catégories** : `membership_types.categories` dans `config/locales/fr.yml` et `en.yml` si « Basique » et « Cirque » ne conviennent pas. Ces clés donnent le nom seul (listes, compteurs, formulaires, erreurs des services) ; une dizaine de phrases de l'accueil, de la fiche et de l'espace membre citent encore la catégorie en toutes lettres (« adhésion Cirque », « Passage en Cirque », « cotisation cirque ») et sont à réécrire aussi, de même que les pages publiques. Pour les trouver :

   ```bash
   grep -nEi "\b(cirque|basique|circus|basic)\b" config/locales/fr.yml config/locales/en.yml
   ```
4. **Textes et images** des pages publiques et légales (§2), logo, icône, couleurs.
5. **Serveur** (une installation = son propre serveur et ses propres accès) :
   - `config/deploy.yml`, `deploy.staging.yml`, `deploy.production.yml` : nom de l'image, domaine (`proxy.host`), adresse du serveur, `CONTACT_EMAIL_GENERAL`, dossiers montés ;
   - `.github/workflows/deploy-*.yml` : nom de l'image et adresse vérifiée après déploiement ;
   - `config/application.rb` (`config.hosts`), `config/initializers/action_cable.rb` (origines autorisées), `config/initializers/content_security_policy.rb` (domaine des statistiques Umami, ou rien) ;
   - accès et clés à créer : liste complète dans [`production_checklist.md`](production_checklist.md) (serveur, stockage, sauvegardes, envoi d'emails, DNS) ; jamais dans le dépôt, toujours dans `credentials` ou les secrets Kamal.
6. **Premier démarrage** : base vide, seeds de contenu seulement, puis création du premier super-admin : [`deployment.md` §10](deployment.md#10-premier-démarrage-et-seeds-dev--staging--production).
7. **Depuis l'admin** : types d'adhésion et formules de cotisation avec leurs prix, horaires, FAQ, conseil d'administration, partenaires, points de repère, interrupteurs.

## 4. Pour les contributeurs : garder le code duplicable

- N'écris pas le nom de l'association, son adresse ou ses liens dans le code : utilise `association.name` dans les vues et les emails, `AssociationProfile.name` ailleurs.
- N'écris pas « Cirque » ou « Basique » dans un texte affiché : utilise `MembershipType.category_name(:circus)` ou la traduction `membership_types.categories.*` (dans une traduction, passe le nom en `%{category}`, comme `membership_types.circus_required`).
- Les clés stockées (`basic`, `circus`, `event`) et les valeurs de `MemberNumberHistory.membership_type` (« Cirque », « Basique ») sont des données : elles ne changent pas avec les noms affichés.
- Un prix ne s'écrit jamais dans le code : il vient de `MembershipType` ou `ContributionFormula`.
