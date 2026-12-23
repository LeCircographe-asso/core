# Rôles et permissions

> **Statut** : stable
> **Public cible** : contributeur
> **Dernière vérification** : 2026-12-14
> **Sources de vérité** : `app/models/user.rb` (enum `system_role`, `assignable_roles`, `can_change_role_of?`), `app/models/permissions.rb`, `app/models/concerns/roleable.rb`, `app/controllers/admin/base_controller.rb`, `app/controllers/admin/members_controller.rb`, `app/services/accounts/role_changer.rb`, `app/services/people/offer_policy.rb`, `app/services/people/payment_recorder.rb`, `spec/requests/admin/volunteer_permissions_spec.rb`.

---

## Rôles système

```ruby
enum :system_role, { super_admin: 0, admin: 1, volunteer: 2, no_role: 3 }
```

| Rôle | Valeur | Description |
|------|--------|-------------|
| `super_admin` | 0 | Accès total, y compris suppression et modification des formules |
| `admin` | 1 | Gestion complète membres, paiements, cotisations (sauf actions super_admin) |
| `volunteer` | 2 | Tient l'accueil : création et mise à jour des fiches membres (sans rôle staff), présences, vente d'adhésions et de cotisations, paiements et dons, bloc-notes. Le reste de la zone admin en lecture seule. |
| `no_role` | 3 | **Aucun rôle** (ex-`web_visitor`) — compte sans fonction staff, accès à son seul profil. Affiché « Aucun rôle », pas de badge de rôle sur la carte d'adhérent. |

### Convention de nommage (depuis 2026-08-10)

Deux familles de méthodes, jamais mélangées :

- **Rôle exact** (`super_admin?`, `admin?`, `volunteer?`, `no_role?`) — générés nativement par l'enum Rails, jamais redéfinis à la main (un override silencieux de `admin?` a existé par le passé et causait un vrai bug de permission — voir historique git de `app/models/user.rb`). `admin?` est `true` **uniquement** pour `admin`, pas pour `super_admin`.
- **Permission** (nommée par l'action) — `user.can?("blog.manage")`, voir le catalogue ci-dessous. **Toujours** dans les contrôleurs, services et vues ; jamais un test de rôle brut (`admin?`, `system_role == 'admin'`) pour décider d'un droit. Les prédicats de rôle restent pour l'affichage (badge, couronne) et les règles de rang (`has_higher_permissions?`, `can_change_role_of?`, `can_manage_account_of?`).

**`can_access_admin_zone?`** → `can?("admin_zone.access")` : `super_admin`, `admin`, `volunteer`.

---

## Catalogue de permissions (source de vérité)

`app/models/permissions.rb` liste toutes les permissions (`ressource.action`, ex. `blog.manage`, `sales.record`) et les **paquets** par rôle : `FRONT_DESK` (bénévole) ⊂ `ADMIN` ⊂ `SUPER_ADMIN`. La spec `spec/models/permissions_spec.rb` fige la matrice.

- Vérifier : `user.can?("blog.manage")` ; contrôleur : `require_permission "blog.manage", except: %i[index show]`.
- Permission inconnue = erreur (au chargement du contrôleur, ou à l'appel), jamais un refus silencieux.
- Ajouter un rôle : une entrée dans `Permissions::ROLES` + la valeur dans l'enum `system_role`.
- Contrôleurs (`require_permission`), services et vues (`can?`) passent tous par le catalogue (2026-12) ; `can_administer?`, `require_admin_rights` et les raccourcis `can_manage_*?` n'existent plus.

## Accès zone admin

La zone `/admin/` requiert `can_access_admin_zone?` via `Admin::BaseController#require_admin_zone_access`.  
Les `no_role` sont redirigés vers `/` avec une alerte.

## Assignation de rôle

`User#assignable_roles` est la source unique pour « quels rôles cet utilisateur a-t-il le droit d'attribuer à un autre compte » — `super_admin` peut tout distribuer sauf `super_admin` ; `admin` peut distribuer `volunteer`/`no_role` uniquement. Utilisée à la fois pour peupler les `<select>` de rôle (formulaires membre) **et** revalidée côté serveur dans `Accounts::Updater` et `Admin::MemberCreationForm` (`User#can_assign_role?(role)`) — avant le 2026-08-10, la règle n'existait qu'en vue, ce qui permettait à un `admin` de s'auto-promouvoir `super_admin` en forgeant la requête.

**Fiche sans compte (décision du 2026-12-22)** : choisir un rôle sur la fiche d'une personne qui n'a pas de compte web crée le compte avec ce rôle (`Accounts::TeamAccountOpener`, mêmes règles : `roles.assign` et `can_assign_role?`, jamais `no_role`). La personne reçoit le lien pour choisir son mot de passe (`UserMailer#welcome_by_admin`, 7 jours). Événement `user.role_changed` avec `account_created: true`.

**Emails d'accès** : lien d'activation et lien de mot de passe partent à tous les paliers de `MailAudienceGuard` (`ACCESS`), parce que la personne les demande pour entrer dans son propre compte.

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
| Inviter à activer l'espace (lien envoyé à l'email de la fiche, `accounts.invite`) | ✅ | ✅ | ✅ |
| Supprimer/archiver un membre | ✅ (si rôle inférieur) | ✅ (si rôle inférieur) | ❌ |
| Voir les coordonnées d'un membre (email, téléphone, adresse, date de naissance) — `members.read_contact` | ✅ | ✅ | Sur demande, fiche par fiche : bouton « Afficher les coordonnées », noté au journal (`member.contact_revealed`). Listes et registres : numéro d'adhérent à la place de l'email. La recherche par email ou téléphone reste possible. |
| Restaurer un compte archivé | ✅ | ❌ | ❌ |

> Un admin ne peut pas supprimer un user avec un rôle ≥ au sien (`has_higher_permissions?`).
>
> Email de connexion : `User#can_manage_account_of?` — rang strictement supérieur, jamais son propre compte (Mon espace, avec code). L'ancienne adresse est prévenue (`UserMailer#login_email_changed`), le compte est déconnecté partout, toute demande en cours dans Mon espace est annulée, événement `user.login_email_changed` (identifiants seulement).
>
> Création par un bénévole : `Admin::MemberCreationForm` accepte toujours `no_role` (« aucun rôle », pas un privilège) ; tout autre rôle passe par `User#can_assign_role?`.

### Adhésions (vente : Admin::FrontDesk::CheckoutsController ; correction : Admin::MembershipsController)

| Action | super_admin | admin | volunteer |
|--------|-------------|-------|-----------|
| Voir les adhésions | ✅ | ✅ | ✅ |
| Créer / upgrader / renouveler une adhésion (vente à l'accueil) | ✅ | ✅ | ✅ |
| Offrir une adhésion, avec une raison (`memberships.offer`) | ✅ | ✅ | ✅ |
| Corriger une adhésion en cours : type, dates (`memberships.correct`) | ✅ | ✅ | ❌ |
| Arrêter une adhésion sans toucher au paiement (`memberships.correct`) | ✅ | ✅ | ❌ |

### Cotisations (vente : Admin::FrontDesk::CheckoutsController ; formules : Admin::ContributionFormulasController)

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
| Enregistrer un paiement (vente à l'accueil) | ✅ | ✅ | ✅ |
| Enregistrer un don | ✅ | ✅ | ✅ |
| Modifier un paiement | ✅ | ✅ | ❌ |
| Annuler un paiement | ✅ | ✅ | ❌ |
| Restaurer un paiement annulé | ✅ | ✅ | ❌ |
| Valider un paiement en attente | ✅ | ✅ | ❌ |
| Émettre / renvoyer un reçu de don (`donation_receipts.issue`) | ✅ | ✅ | ❌ |
| Supprimer définitivement un message de contact, un rapport de bug ou un fichier d'import (`stored_data.delete`, 2026-12-22) | ✅ | ❌ | ❌ |
| Lire le journal des actions sensibles (`journal.read`) : l'admin voit le travail courant, le super admin voit tout | ✅ | ✅ | ❌ |

> Pas de création de paiement hors de l'accueil : l'ancienne route `POST /admin/payments` (jamais terminée, tout enregistré en don) a été retirée le 2026-12-14.
>
> Paiement offert (`payment_method: "offered"`) requiert un `offer_reason` obligatoire. Adhésions seules : `memberships.offer` ; tout le reste : `items.offer`. Vérifié par `People::OfferPolicy` à la vente, et par `People::PaymentRecorder` pour tous les paiements (y compris directs et dons).
>
> Modifier / annuler / restaurer sont refusés par les services (`PaymentUpdater`, `PaymentCanceller`, `PaymentRestorer`, permission `payments.correct`).

### Contenus (Admin::BlogsController, OpeningHoursController, NotepadsController)

| Action | super_admin | admin | volunteer |
|--------|-------------|-------|-----------|
| Voir le blog / les horaires | ✅ | ✅ | ✅ |
| Créer / modifier / supprimer un article | ✅ | ✅ | ❌ |
| Modifier les horaires | ✅ | ✅ | ❌ |
| Annoncer une fermeture exceptionnelle (`exceptional_closures.manage`, décision du 2026-12-22) | ✅ | ✅ | ❌ |
| Modifier la FAQ (`site_pages.manage`) | ✅ | ✅ | ❌ |
| Modifier les points de repère de la page À propos (`milestones.manage`) | ✅ | ✅ | ❌ |
| Écrire dans le bloc-notes | ✅ | ✅ | ✅ |

### Garde serveur et UI

Les actions ❌ du bénévole sont refusées **côté serveur** par `require_permission` (`Admin::BaseController`, redirection 303 vers le tableau de bord avec « Vous n'avez pas accès à cette page »), ou par le service concerné. Choix produit du 2026-12-01 : les boutons correspondants **restent visibles** pour le bénévole pour l'instant (le refus explique la limite), plutôt que d'être masqués.

### Présences (Admin::AttendancesController)

| Action | super_admin | admin | volunteer |
|--------|-------------|-------|-----------|
| Voir les présences | ✅ | ✅ | ✅ |
| Enregistrer une présence | ✅ | ✅ | ✅ |
| Supprimer une présence | ✅ | ✅ | ✅ |
| Créer / modifier une liste de présence | ✅ | ✅ | ✅ |
| Supprimer une liste entière, avec toutes ses présences (`attendance_lists.delete`) | ✅ | ✅ | ❌ |
| Rouvrir un registre fermé (même droit `attendance_lists.delete`) ; les registres dont la journée est finie sont fermés chaque nuit par `AttendanceListsClosingJob` (décision du 2026-12-22) | ✅ | ✅ | ❌ |

### Outils d'administration

| Écran | super_admin | admin | volunteer |
|--------|-------------|-------|-----------|
| Exports (`Admin::ExportsController`) | ✅ | ✅ | ❌ |
| Imports (`Admin::ImportsController`) | ✅ | ✅ | ❌ |
| Doublons (`Admin::DuplicatesController`) | ✅ | ✅ | ❌ |
| Rapport d'intégrité des données (`Admin::HealthReportsController`) | ✅ | ❌ | ❌ |
| Essai SumUp, provisoire (`Admin::SumupTrialsController`, `sumup_trial.run`) | ✅ | ❌ | ❌ |
| Rôles (`Admin::RolesController`, `Admin::Members::RolesController`) | ✅ | ✅ | ❌ |
| Messages reçus du formulaire de contact (`Admin::ContactMessagesController`, `contact_messages.manage`) | ✅ | ✅ | ❌ |
| Planning de la salle (`Admin::RoomBookingsController#planning`) : le bénévole n'y voit que les réservations confirmées, sans lien vers la demande | ✅ | ✅ | ✅ |
| Demandes de réservation : liste, fiche, message, besoins, coordonnées, notes, créer, modifier, valider, envoyer les emails au demandeur (`room_bookings.manage`) | ✅ | ✅ | ❌ |

> Règle métier du 2026-12-17 : un bénévole ne traite pas les demandes de salle des compagnies. Il garde le planning pour savoir, à l'accueil, si la salle est prise. L'accueil et les flux de personnes ont leurs propres droits.

---

## Attribution des rôles

| Qui peut assigner | Rôles assignables |
|-------------------|-------------------|
| `super_admin` | Tous sauf `super_admin` |
| `admin` | `volunteer`, `no_role` |
| `volunteer` / `no_role` | Aucun |

Deux conditions cumulatives pour changer le rôle d'un compte existant (`Accounts::RoleChanger`, et `Accounts::Updater` pour un changement de rôle) :

1. **Le compte visé** : `User#can_change_role_of?(other)`. Il faut être de rang strictement supérieur au rôle actuel du compte (`has_higher_permissions?`), et ce n'est jamais possible sur son propre compte. Un admin ne touche donc ni aux autres admins ni aux super_admins, et un super_admin n'est jamais rétrogradable depuis l'interface (ce qui protège aussi contre la perte du dernier super_admin).
2. **Le nouveau rôle** : `User#can_assign_role?(role)` (tableau ci-dessus).

Nommer un `super_admin` reste hors interface (console / `People::BootstrapSuperAdmin`).

### Où changer un rôle

- **Fiche membre** (`/admin/members/:id`, carte « Informations de base ») : liste déroulante + bouton « Changer », visible si `can_change_role_of?`, simple libellé sinon. Seulement si la personne a un compte web.
- **Page Rôles** (`/admin/roles`, menu Gestion, admin/super_admin) : liste des comptes `super_admin`/`admin`/`volunteer`, et recherche d'un compte `no_role` à promouvoir.

Les deux passent par `PATCH /admin/members/:member_id/role` (`Admin::Members::RolesController`, garde `roles.assign`). Retirer un rôle = repasser le compte en `no_role`. Chaque changement émet `user.role_changed` (`ActiveSupport::Notifications`, payload `user_id`, `person_id`, `changed_by_id`, `from`, `to`).

---

## Feature flags (complémentaire aux rôles)

Les rôles contrôlent *qui* peut faire quoi quand une fonctionnalité est ouverte.  
Les feature flags contrôlent *si* la fonctionnalité est disponible dans l'app.

**Interrupteurs** : un super admin les change sur `/admin/feature_flags` (permission `feature_flags.manage`), avec effet immédiat. Tant que personne n'y a touché, la valeur par défaut s'applique.

| Interrupteur | Clé | Valeur par défaut |
|------|----------------|--------|
| Inscriptions publiques | `public_registration` | `PUBLIC_REGISTRATION_ENABLED` (activé si absent) |
| Réservation de la salle | `room_booking` | `ROOM_BOOKING_ENABLED` (désactivé si absent) |
| Blog et actualités | `blog` | activé |
| Signalement de problèmes | `bug_report_widget` | désactivé |

- **Dans le code** : `FeatureFlag.enabled?(:room_booking)`. Un nouvel interrupteur s'ajoute dans `FeatureFlag::SWITCHES`, `FeatureFlag.default` et les textes `admin.feature_flags.index.flags`.
- **Journal** : chaque changement est une ligne de `FeatureFlagChange` (qui, quoi, quand), jamais modifiée. La dernière ligne d'un interrupteur est son état.
- **Attention** : une fois l'interrupteur utilisé, changer la variable d'environnement ne suffit plus, car le choix fait sur la page est prioritaire.
- **Réglés sur le serveur seulement** : l'envoi des emails (`MAILER_DELIVERIES_ENABLED`) et l'enregistrement de sessions Umami (staging). La page les affiche sans permettre de les changer.
