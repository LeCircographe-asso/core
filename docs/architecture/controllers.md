# Contrôleurs — conventions

> **Statut** : stable
> **Public cible** : contributeur
> **Dernière vérification** : 2026-12-01
> **Sources de vérité** : `app/controllers/`, `config/routes.rb`, `app/models/permissions.rb`, `spec/requests/`.

Référence courte des règles appliquées aux contrôleurs. La logique métier vit dans les modèles et services ([`services.md`](services.md)) ; un contrôleur lit les paramètres, appelle, puis redirige ou rend.

## Organisation

```
app/controllers/
├── application_controller.rb   # Authentication, robots, widgets globaux
├── concerns/                   # authentication, newsletter_param_parser, profile_section_turbo_streams
├── sessions, registrations, passwords, account_activations, settings, users …   # public / espace membre
└── admin/
    ├── base_controller.rb      # accès zone admin + require_permission
    ├── members_controller.rb   # liste et fiche membre
    ├── members/                # sous-ressources d'un membre : profile, account, role, attendances
    └── … un contrôleur plat par ressource (payments, memberships, contributions, events …)
```

- Admin **plat** (un fichier par ressource), sauf les sous-ressources d'un membre (`Admin::Members::*`, routes `members/:member_id/...`). Les paiements restent plats, filtrés par `person_id`.
- L'adhésion d'un membre est une ressource singulière imbriquée (`members/:member_id/membership`) servie par `Admin::MembershipsController` pour les corrections seulement (`update`, `destroy`). Les ventes passent par `Admin::FrontDesk::CheckoutsController`.
- Routes REST (`resources`, `only:` explicite). Une action hors CRUD justifie d'abord une sous-ressource.

## Accès

| Zone | Garde |
|---|---|
| Public | `allow_unauthenticated_access only: …` (sinon `require_authentication` du concern `Authentication`) |
| Admin | `Admin::BaseController#require_admin_zone_access` (session + `User#can_access_admin_zone?`) |
| Action admin sensible | `require_permission "domain.action", only: …` : clé du catalogue `Permissions`, vérifiée au chargement de la classe |
| Formulaires publics exposés | `rate_limit` Rails natif (sessions, registrations, passwords, account_activations, bug_reports) |

Matrice rôles → permissions : [`../domain/role_permissions.md`](../domain/role_permissions.md). Pas de test de rôle (`admin?`) dans un contrôleur : passer par `can?`.

## Paramètres

- `params.expect(...)` avec la liste minimale des attributs éditables. Jamais d'attribut d'audit (`created_by_*`, `recorded_by_id`) ni de rôle dans les params : ils viennent de `Current.user`.
- Tri, filtres et dates venant de l'URL : liste blanche (`Admin::PaymentsService::SORTABLE_COLUMNS`), parsing tolérant (`Date.iso8601` + `rescue Date::Error`).

## Erreurs

- Le contrôleur branche sur le `Result` du service (`success?`) et ne rattrape **jamais** `StandardError` : un bug remonte en 500, est loggé et capté par le reporting automatique (`BugReport`).
- Seules les frontières externes gardent un `rescue` avec message générique : SMTP (`settings`, `contacts`), import CSV.
- `ActiveRecord::RecordNotFound` peut devenir une redirection propre (`rescue_from`, cf. `Admin::PaymentsController`) quand l'URL est saisissable à la main.

## Réponses

- Succès : `redirect_to …, notice:` (`status: :see_other` après `DELETE`). Échec de validation : `render …, status: :unprocessable_content`.
- Turbo Stream seulement quand une section se met à jour en place (`ProfileSectionTurboStreams`) ; sinon redirection.
- Messages via i18n (`t(".notice")`), fr + en.

## Tests

Request specs uniquement (`spec/requests/`, `spec/requests/admin/`) : accès par rôle/permission, workflow nominal, échec de validation, code HTTP. Les règles métier se testent au niveau modèle/service. Voir [`../development/testing.md`](../development/testing.md).
