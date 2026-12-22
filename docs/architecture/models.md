# Modèles, concerns et zones de stabilité

> **Statut** : stable
> **Public cible** : contributeur
> **Dernière vérification** : 2026-12-11 (tableau des concerns recroisé avec `app/models/` ; dettes résolues retirées)
> **Sources de vérité** : `app/models/`, `app/models/concerns/`, `db/schema.rb`, `spec/models/`.

Ce que chaque modèle représente, ses liens et ses cycles de vie : [`../domain_model.md`](../domain_model.md). Vocabulaire : [`../glossary.md`](../glossary.md). Ce document-ci couvre les concerns, le niveau de stabilité de chaque zone et les dettes techniques connues.

## 1. Choix structurants

- **Auth séparée du profil** : `User` (authentification) appartient toujours à une `Person` (`person_id` NOT NULL) ; une `Person` peut exister sans `User`. `Person has_one :user, dependent: :restrict_with_error`.
- **Paiement polymorphique** : `Payment` → `PaymentLine` (adhésion, cotisation, don dans un même paiement). Pas de clé étrangère sur l'item : flexibilité choisie, à garder en tête lors des migrations (voir [`../payments.md`](../payments.md)).
- **Catalogues versionnés** : `MembershipType` et `ContributionFormula` (`version`, `effective_from/until`, `change_reason`, `created_by_user_id`), voir §4.3.
- **Audit** : `PaymentAuditLog` (paiements), `PriceChangeLog` (tarifs), `MemberNumberHistory` (numéros d'adhérent).

## 2. Concerns

Treize concerns dans `app/models/concerns/` :

- `Dateable` — formatage et scopes temporels.
- `Priceable` — conversion centimes / euros, et `Priceable.format_euros` (helper `euros`), seule méthode qui écrit un montant pour un lecteur.
- `Statusable` — humanization et helpers de statuts.
- `Categorizable` — humanization des catégories.
- `Humanizable` — humanization d'enums divers.
- `Roleable` — rôles utilisateur.
- `Versionable` — versioning des catalogues : changement de prix, archivage, historique (§4.3).
- `SoftDeletable` — soft delete avec `deleted_at`.
- `EmailNormalizable` — normalisation email.
- `RateKindable` — lien vers le tarif (`Rate`), le plein tarif par défaut.
- `CatalogueDefault` — lignes du catalogue connues du code par une clé fixe (`MembershipCategory`, `Rate`).
- `PersonPaymentReporting` — lecture de l'abonnement newsletter d'une personne (les agrégats de paiements, jamais appelés, ont été retirés).
- `BroadcastsDashboardStats` — diffusion des stats du dashboard admin (Turbo Streams).
- `AttachedImageValidatable` — type et poids des images jointes.

### Tableau d'inclusion (vérifié le 2026-12-11)

| Modèle | Concerns |
| --- | --- |
| `Person` | PersonPaymentReporting, BroadcastsDashboardStats, SoftDeletable, Humanizable, Dateable, EmailNormalizable |
| `User` | Roleable, Dateable, BroadcastsDashboardStats |
| `Membership` | Statusable, Dateable, BroadcastsDashboardStats |
| `MembershipType` | RateKindable, Priceable, Humanizable, Versionable |
| `MembershipCategory`, `Rate` | CatalogueDefault |
| `GroupOffer` | Priceable, Versionable |
| `Contribution` | Statusable, Dateable, BroadcastsDashboardStats |
| `ContributionFormula` | RateKindable, Priceable, Humanizable, Versionable, ContributionTerms |
| `Payment` | Priceable, Humanizable, Statusable, Dateable, BroadcastsDashboardStats |
| `PaymentLine` | Priceable |
| `Attendance` | Dateable |
| `AttendanceList` | Statusable, Dateable |
| `Event` | Categorizable, Dateable, AttachedImageValidatable |
| `NewsletterSubscriber` | Dateable, EmailNormalizable |
| `GalleryPhoto`, `BoardMember`, `Partner`, `Milestone`, `BugReport` | AttachedImageValidatable |

### Règles de tenue

- Un modèle avec `enum :status` inclut `Statusable` (exception connue : `Event`).
- Un modèle avec des dates métier considère `Dateable`.
- Le soft delete passe par `SoftDeletable`, pas par des helpers ad hoc.

## 3. Classification par zones

Cadre de **stabilité / risque** pour prioriser les tests. Les priorités du moment sont dans [`../internal/todo.md`](../internal/todo.md).

- **Zone 1 (stable)** — comportement défini, tests requis.
- **Zone 2 (en cours)** — logique en évolution, tests après stabilisation.
- **Zone 3 (future ou hors périmètre)** — pas de tests prioritaires.

### Modèles

- **Zone 1, cœur** : `User`, `Person`, `Membership`, `Payment`, `PaymentLine`, `MembershipType`, `Contribution`, `ContributionFormula`.
- **Zone 1, à compléter** : `Event` (cas limites), `Attendance` (logique quotidienne).
- **Zone 1, support** : `MemberNumberHistory`, `PaymentAuditLog`, `PriceChangeLog`.
- **Zone 2** : `AttendanceList`.
- **Zone 3** : `Blog`, `Tag`, `TagBlog` (CMS basique), `PriceCatalog`, `PriceEntry`, `Session` (Rails).

### Services

- **Zone 1, testés** : `MemberNumbers`, `People::PaymentRecorder`, `People::MembershipUpgrader`.
- **Zone 1, à couvrir** : `Admin::PaymentsService`, `People::NewsletterSignup`.
- **Zone 2** : `Web::Signup`, `People::Register`, `People::PaymentUpdater`, `People::PaymentCanceller`, `People::PaymentRestorer`, `Accounts::Deleter`, `People::AccountMerger`.

Contrôleurs : [`overview.md`, section Contrôleurs](overview.md#️-contrôleurs).

## 4. Dettes techniques

### 4.1 `Contribution` — deux validations de `sessions_remaining`

`app/models/contribution.rb` a une validation `presence` (`if: :has_session_limit?`) **et** `sessions_remaining_validation`, qui revérifie présence/absence selon `has_session_limit?`. À relire : doublon inoffensif ou contradiction.

### 4.2 `Membership#skip_overlap_validation` — attribut mort

Plus aucun code de `app/` ne le pose ; seule la validation `no_overlapping_active_memberships` le lit encore. À retirer (vérifier specs et seeds avant).

### 4.3 Versioning `MembershipType` / `ContributionFormula`

`#update` n'accepte que les champs cosmétiques (`name`, `description`). `price_cents` (et pour `ContributionFormula` : la durée, `sessions_count`, `lendable`, le tarif, `membership_type_id`) sont hors des strong params : les modifier en place réinterpréterait des achats passés.

- **Changement de prix** : action `change_price` (`create_price_change!`). Version jamais vendue → prix corrigé en place. Version déjà vendue → elle est fermée (`effective_until`) et une nouvelle est créée ; les achats gardent leur prix. Tout ou rien : un prix refusé laisse la version en vente. Ce code vit dans `Versionable`, commun aux deux modèles.
- **Traçabilité** : chaque changement est écrit dans `PriceChangeLog` (`action: "merged" | "versioned" | "archived" | "unarchived"`, `change_data`, `user`).
- **Archivage** : `archive!` ferme la version courante sans en ouvrir d'autre ; les index admin n'affichent que `current_versions`, l'historique est replié.
- **Suppression** : `dependent: :restrict_with_error` sur les deux catalogues : une formule ou un type déjà acheté ne se supprime pas.

## 5. Documentation liée

- [`../domain_model.md`](../domain_model.md) — agrégats, liens, cycles de vie.
- [`overview.md`](overview.md) — architecture générale, RGPD, ViewComponents.
- [`services.md`](services.md) — services `People::*`.
- [`../domain/business_logic.md`](../domain/business_logic.md) — règles métier.
- [`../development/testing.md`](../development/testing.md) — guide tests.
