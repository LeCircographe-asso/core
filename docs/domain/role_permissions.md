# Rôles et permissions

> **Statut** : stable
> **Public cible** : contributeur
> **Dernière vérification** : 2026-12-01
> **Sources de vérité** : `app/models/user.rb` (enum `system_role`, `assignable_roles`, `can_change_role_of?`), `app/models/permissions.rb`, `app/models/concerns/roleable.rb`, `app/controllers/admin/base_controller.rb`, `app/controllers/admin/members_controller.rb`, `app/services/user_management/role_changer.rb`, `app/services/people/offer_policy.rb`, `app/services/people/payment_recorder.rb`, `spec/requests/admin/volunteer_permissions_spec.rb`.

---

## Rôles système

```ruby
enum :system_role, { super_admin: 0, admin: 1, volunteer: 2, web_visitor: 3 }
```

| Rôle | Valeur | Description |
|------|--------|-------------|
| `super_admin` | 0 | Accès total, y compris suppression et modification des formules |
| `admin` | 1 | Gestion complète membres, paiements, cotisations (sauf actions super_admin) |
| `volunteer` | 2 | Tient l'accueil : création et mise à jour des fiches membres (sans rôle staff), présences, vente d'adhésions et de cotisations, paiements et dons, bloc-notes. Le reste de la zone admin en lecture seule. |
| `web_visitor` | 3 | **Aucun rôle** (code actuel : `web_visitor`) — compte sans fonction staff, accès à son seul profil. Affiché « Aucun rôle », pas de badge de rôle sur la carte d'adhérent. Renommage prévu (voir `docs/migrations/vocabulary_migration.md`). |

### Convention de nommage (depuis 2026-08-10)

Deux familles de méthodes, jamais mélangées :

- **Rôle exact** (`super_admin?`, `admin?`, `volunteer?`, `web_visitor?`) — générés nativement par l'enum Rails, jamais redéfinis à la main (un override silencieux de `admin?` a existé par le passé et causait un vrai bug de permission — voir historique git de `app/models/user.rb`). `admin?` est `true` **uniquement** pour `admin`, pas pour `super_admin`.
- **Capacité** (nommée par l'action, cumulative sur plusieurs rôles) — `User#can_access_admin_zone?` (super_admin/admin/volunteer), `Roleable#can_administer?` (super_admin/admin), `Roleable#can_manage_payments?`, `can_manage_events?`, etc. **Toujours privilégier ces méthodes** dans les contrôleurs/vues plutôt qu'un test de rôle brut (`system_role == 'admin'`) ou une combinaison `super_admin? || admin?` recopiée en dur.

**`can_access_admin_zone?`** → `true` pour `super_admin`, `admin`, `volunteer` — donne l'accès à la zone admin.  
**`can_administer?`** → `true` pour `super_admin` et `admin` uniquement.

---

## Catalogue de permissions (source de vérité)

`app/models/permissions.rb` liste toutes les permissions (`ressource.action`, ex. `blog.manage`, `sales.record`) et les **paquets** par rôle : `FRONT_DESK` (bénévole) ⊂ `ADMIN` ⊂ `SUPER_ADMIN`. La spec `spec/models/permissions_spec.rb` fige la matrice.

- Vérifier : `user.can?("blog.manage")` ; contrôleur : `require_permission "blog.manage", except: %i[index show]`.
- Permission inconnue = erreur (au chargement du contrôleur, ou à l'appel), jamais un refus silencieux.
- Ajouter un rôle : une entrée dans `Permissions::ROLES` + la valeur dans l'enum `system_role`.
- Contrôleurs : tous gardés par `require_permission` (plus de `require_admin_rights` / `require_super_admin`). Reste à migrer (2026-12) : `can_administer?` et les raccourcis `can_manage_*?` dans les vues et services ; les raccourcis délèguent déjà au catalogue.

## Accès zone admin

La zone `/admin/` requiert `can_access_admin_zone?` via `Admin::BaseController#require_admin_zone_access`.  
Les `web_visitor` sont redirigés vers `/` avec une alerte.

## Assignation de rôle

`User#assignable_roles` est la source unique pour « quels rôles cet utilisateur a-t-il le droit d'attribuer à un autre compte » — `super_admin` peut tout distribuer sauf `super_admin` ; `admin` peut distribuer `volunteer`/`web_visitor` uniquement. Utilisée à la fois pour peupler les `<select>` de rôle (formulaires membre) **et** revalidée côté serveur dans `UserManagement::UserUpdater` et `Admin::MemberCreationForm` (`User#can_assign_role?(role)`) — avant le 2026-08-10, la règle n'existait qu'en vue, ce qui permettait à un `admin` de s'auto-promouvoir `super_admin` en forgeant la requête.

---

## Matrice des permissions par action

### Gestion des membres (Admin::MembersController)

| Action | super_admin | admin | volunteer |
|--------|-------------|-------|-----------|
| Lister les membres | ✅ | ✅ | ✅ |
| Voir la fiche d'un membre | ✅ | ✅ | ✅ |
| Créer un membre (avec ou sans compte web sans rôle) | ✅ | ✅ | ✅ |
| Créer un membre avec un rôle staff | ✅ (selon `assignable_roles`) | ✅ (selon `assignable_roles`) | ❌ |
| Modifier la fiche d'un membre (coordonnées, infos personnelles) | ✅ | ✅ | ✅ |
| Modifier l'email de connexion d'un membre (`Admin::Members::AccountsController`) | ✅ (rang inférieur) | ✅ (rang inférieur) | ❌ |
| Créer un compte web depuis la fiche membre | ✅ | ✅ | ❌ |
| Supprimer/archiver un membre | ✅ (si rôle inférieur) | ✅ (si rôle inférieur) | ❌ |
| Restaurer un compte archivé | ✅ | ❌ | ❌ |

> Un admin ne peut pas supprimer un user avec un rôle ≥ au sien (`has_higher_permissions?`).
>
> Email de connexion : `User#can_manage_account_of?` — rang strictement supérieur, jamais son propre compte (Mon espace, avec code). L'ancienne adresse est prévenue (`UserMailer#login_email_changed`), toute demande en cours dans Mon espace est annulée, événement `user.login_email_changed` (identifiants seulement).
>
> Création par un bénévole : `Admin::MemberCreationForm` accepte toujours `web_visitor` (« aucun rôle », pas un privilège) ; tout autre rôle passe par `User#can_assign_role?`.

### Adhésions (Admin::MembershipsController)

| Action | super_admin | admin | volunteer |
|--------|-------------|-------|-----------|
| Voir les adhésions | ✅ | ✅ | ✅ |
| Créer / upgrader / renouveler une adhésion (vente à l'accueil) | ✅ | ✅ | ✅ |
| Offrir une adhésion (`offered`) | ✅ | ✅ | ❌ |
| Modifier une adhésion | ✅ | ✅ | ❌ |
| Désactiver une adhésion | ✅ | ✅ | ❌ |

### Cotisations (Admin::ContributionsController, Admin::ContributionFormulasController)

| Action | super_admin | admin | volunteer |
|--------|-------------|-------|-----------|
| Voir les formules | ✅ | ✅ | ✅ |
| Acheter une cotisation pour un membre (vente à l'accueil) | ✅ | ✅ | ✅ |
| Offrir une cotisation (`offered`) | ✅ | ✅ | ❌ |
| Créer / modifier / changer le prix / archiver une formule | ✅ | ✅ | ❌ |

> Même règle pour les types d'adhésion (`Admin::MembershipTypesController`) : gestion réservée à admin/super_admin (`pricing.manage`).

### Paiements (Admin::PaymentsController)

| Action | super_admin | admin | volunteer |
|--------|-------------|-------|-----------|
| Voir les paiements | ✅ | ✅ | ✅ |
| Enregistrer un paiement | ✅ | ✅ | ✅ |
| Enregistrer un don | ✅ | ✅ | ✅ |
| Modifier un paiement | ✅ | ✅ | ❌ |
| Annuler un paiement | ✅ | ✅ | ❌ |
| Restaurer un paiement annulé | ✅ | ✅ | ❌ |
| Valider un paiement en attente | ✅ | ✅ | ❌ |
| Créer un paiement "offert" | ✅ | ✅ | ❌ |
| Émettre / renvoyer un reçu de don (`donation_receipts.issue`) | ✅ | ✅ | ❌ |

> Paiement offert (`payment_method: "offered"`) requiert un `offer_reason` obligatoire. Réservé à `can_offer_items?` : `People::OfferPolicy` pour les adhésions/cotisations, `People::PaymentRecorder` pour tous les paiements (y compris directs et dons).
>
> Modifier / annuler / restaurer sont refusés par les services (`PaymentUpdater`, `PaymentCanceller`, `PaymentRestorer`, garde `can_administer?`).

### Contenus (Admin::BlogsController, OpeningHoursController, NotepadsController)

| Action | super_admin | admin | volunteer |
|--------|-------------|-------|-----------|
| Voir le blog / les horaires | ✅ | ✅ | ✅ |
| Créer / modifier / supprimer un article | ✅ | ✅ | ❌ |
| Modifier les horaires | ✅ | ✅ | ❌ |
| Annoncer une fermeture exceptionnelle (`exceptional_closures.manage`) | ✅ | ✅ | ✅ |
| Modifier la FAQ (`site_pages.manage`) | ✅ | ✅ | ❌ |
| Écrire dans le bloc-notes | ✅ | ✅ | ✅ |

### Garde serveur et UI

Les actions ❌ du bénévole sont refusées **côté serveur** par `require_permission` (`Admin::BaseController`, redirection 303 vers le tableau de bord avec « Vous n'avez pas accès à cette page »), ou par le service concerné. Choix produit du 2026-12-01 : les boutons correspondants **restent visibles** pour le bénévole pour l'instant (le refus explique la limite), plutôt que d'être masqués.

### Présences (Admin::AttendancesController)

| Action | super_admin | admin | volunteer |
|--------|-------------|-------|-----------|
| Voir les présences | ✅ | ✅ | ✅ |
| Enregistrer une présence | ✅ | ✅ | ✅ |
| Supprimer une présence | ✅ | ✅ | ✅ |

### Outils d'administration

| Écran | super_admin | admin | volunteer |
|--------|-------------|-------|-----------|
| Exports (`Admin::ExportsController`) | ✅ | ✅ | ❌ |
| Imports (`Admin::ImportsController`) | ✅ | ✅ | ❌ |
| Doublons (`Admin::DuplicatesController`) | ✅ | ✅ | ❌ |
| Rapport d'intégrité des données (`Admin::HealthReportsController`) | ✅ | ✅ | ❌ |
| Rôles (`Admin::RolesController`, `Admin::Members::RolesController`) | ✅ | ✅ | ❌ |

---

## Attribution des rôles

| Qui peut assigner | Rôles assignables |
|-------------------|-------------------|
| `super_admin` | Tous sauf `super_admin` |
| `admin` | `volunteer`, `web_visitor` |
| `volunteer` / `web_visitor` | Aucun |

Deux conditions cumulatives pour changer le rôle d'un compte existant (`UserManagement::RoleChanger`, et `UserManagement::UserUpdater` pour un changement de rôle) :

1. **Le compte visé** : `User#can_change_role_of?(other)`. Il faut être de rang strictement supérieur au rôle actuel du compte (`has_higher_permissions?`), et ce n'est jamais possible sur son propre compte. Un admin ne touche donc ni aux autres admins ni aux super_admins, et un super_admin n'est jamais rétrogradable depuis l'interface (ce qui protège aussi contre la perte du dernier super_admin).
2. **Le nouveau rôle** : `User#can_assign_role?(role)` (tableau ci-dessus).

Nommer un `super_admin` reste hors interface (console / `People::BootstrapSuperAdmin`).

### Où changer un rôle

- **Fiche membre** (`/admin/members/:id`, carte « Informations de base ») : liste déroulante + bouton « Changer », visible si `can_change_role_of?`, simple libellé sinon. Seulement si la personne a un compte web.
- **Page Rôles** (`/admin/roles`, menu Gestion, admin/super_admin) : liste des comptes `super_admin`/`admin`/`volunteer`, et recherche d'un compte `web_visitor` à promouvoir.

Les deux passent par `PATCH /admin/members/:member_id/role` (`Admin::Members::RolesController`, garde `roles.assign`). Retirer un rôle = repasser le compte en `web_visitor`. Chaque changement émet `user.role_changed` (`ActiveSupport::Notifications`, payload `user_id`, `person_id`, `changed_by_id`, `from`, `to`).

---

## Feature flags (complémentaire aux rôles)

Les rôles contrôlent *qui* peut faire quoi quand une fonctionnalité est ouverte.  
Les feature flags contrôlent *si* la fonctionnalité est disponible dans l'app.

| Flag | Variable d'env | Défaut |
|------|----------------|--------|
| Inscriptions publiques | `PUBLIC_REGISTRATION_ENABLED` | `true` |

> Les feature flags sont gérés par des constantes / variables d'env pour l'instant. Une évolution vers un dashboard admin est envisagée (voir [`../internal/todo.md`](../internal/todo.md) §1).
