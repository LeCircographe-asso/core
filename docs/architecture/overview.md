# 🏗️ Guide d'Architecture - Le Circographe

> **Statut** : stable
> **Public cible** : contributeur
> **Dernière vérification** : 2026-12-14 (conventions des contrôleurs fusionnées ici)
> **Sources de vérité** : `app/models/person.rb`, `app/models/user.rb`, `app/components/`, `app/services/people/`, `app/controllers/`, `config/routes.rb`.

> **Vocabulaire** : le composant `contribution_status_badge_component` et les services `People::Contribution*` sont la référence canonique. Voir [`../glossary.md`](../glossary.md).

## 📋 Vue d'Ensemble

Ce document consolide les bonnes pratiques et l'architecture mise en place lors du refactoring du système de gestion des utilisateurs du Circographe.

## 🎯 Objectifs de l'Architecture

- **Modularité** : Séparation claire des responsabilités
- **Réutilisabilité** : Composants réutilisables dans toute l'application
- **Maintenabilité** : Code facile à maintenir et étendre
- **Testabilité** : Tests unitaires isolés et efficaces
- **Performance** : Optimisation des requêtes et du rendu

---

## 👤 Person / User - Règles de Cycle de Vie

- **Person = source de vérité** pour l'identité et la finance.
- **User = compte web** (authentification + permissions). **Données : chaque User a une Person** (`person_id` NOT NULL) ; le compte web reste **optionnel au niveau métier** pour une Person donnée (CRM sans login).
- **Cas supportés** :
  - Person sans User (inscription IRL d'abord).
  - Inscription web : création d’un **couple User + Person** (personne minimale puis enrichissement / rattachement à une fiche existante).
- **Lien User ↔ Person** : le lien d'activation crée le compte sur la fiche (`People::AccountActivator`) ; jamais d'assign direct dans un controller.
- **Pas de reliaison implicite** : une Person qui a déjà un User ne peut pas être activée.
- **Pas d'orphelins financiers** : paiements et adhésions restent rattachés à la Person.

---

## 🧭 Service Entry Points (Flux Unifiés)

- **Création Person / User / Membership** : `People::Register`
- **Compte web d'une fiche** : `People::AccountInviter` (lien) puis `People::AccountActivator` (compte)
- **Fusion de fiches** : `People::AccountMerger`
- **Achat adhésion** : `People::MembershipCreator`
- **Achat cotisation** : `People::ContributionCreator`
- **Mise à jour User + Person** : `UserManagement::UserUpdater`
- **Paiement** : `People::PaymentCreator`, `People::PaymentUpdater`, `People::PaymentCanceller`

> Les contrôleurs doivent rester minces : valider les params, appeler un service, render/redirect.
>
> Le renouvellement d'adhésion est passé par `People::MembershipCreator` + `MemberNumberManagement.reissue!` ; l'ancien `Person#renew_membership!` (sans appelant) a été supprimé.

---

## 🧾 RGPD / Suppression et Anonymisation

- **Pas de suppression hard** pour les Person/Users avec historique financier.
- **Fermeture de compte web** (« Fermer mon compte », `User#archive!`) : réversible (super_admin, `members#restore`), connexion refusée, fiche membre et historique conservés. Interdite aux comptes d'équipe (fermés par un admin).
- **Anonymisation** : étape RGPD distincte et volontaire (`Payment#anonymize!`), jamais déclenchée par la fermeture du compte.
- **Traçabilité** : raison + acteur pour chaque action de suppression/annulation.
- **Pas d'orphelins** : paiements et adhésions conservent leurs liens.

---

## 🧩 View Components

### Structure réelle

```
app/components/
├── membership_status_badge_component.rb + .html.erb   (top-level)
├── contribution_status_badge_component.rb + .html.erb (top-level)
├── web_account_icon_component.rb + .html.erb          (top-level)
├── contextual_actions_component.rb + .html.erb        (top-level)
├── ui/                                                 (composants UI génériques)
├── admin/members/                                      (9 composants spécifiques fiche membre)
└── admin/payments/                                      (payment_display, payment_summary, payment_actions)
```

Les badges et actions génériques sont **top-level**, pas namespacés — réutilisables aussi bien en admin qu'en public. Seuls les composants propres à une vue admin précise (fiche membre, paiements) sont namespacés sous `Admin::Members::` / `Admin::Payments::`.

> **Hygiène** : `app/components/` a accumulé des composants créés puis jamais branchés (ex. anciens `MemberNumberHistoryComponent`, `AttendanceStatusComponent`, `MembershipTypeBadgeComponent`, supprimés du schéma ci-dessus le 2026-08-10 faute d'usage réel). Avant de considérer un composant comme référence, vérifier qu'il est bien rendu quelque part : `grep -rn "NomDuComponent" app/views app/components app/controllers` doit remonter autre chose que sa propre définition.

### Partial vs Component — comment choisir

Les deux coexistent volontairement dans ce projet, pour deux besoins différents — ce n'est pas une hésitation entre deux approches, chacun a son rôle :

- **Partial** (`_xxx.html.erb`) : fragment de HTML réutilisable, sans classe Ruby dédiée, sans contrat explicite sur ses `locals`. À réserver à l'assemblage pur (aucune décision/logique), ou comme **point d'adressage pour Turbo Streams** — `turbo_stream.replace("cible", partial: "...", locals: {...})` a besoin d'un nom de fichier, pas d'une classe Ruby.
- **Component** (`ViewComponent::Base`) : dès qu'il y a la moindre logique (formatage, `render?` conditionnel, statut calculé). Contrat explicite via `initialize(...)`, logique testable en isolation (`render_inline` en spec), sans polluer un helper global.

**Pattern « pont Turbo » légitime** — ex. `admin/payments/_payment_summary.html.erb` → `Admin::Payments::PaymentSummaryComponent` : la partial ne contient qu'un `render Admin::Payments::PaymentSummaryComponent.new(...)`, rien d'autre. C'est voulu : elle sert uniquement de nom adressable pour `turbo_stream.replace`, tout le contenu réel vit dans le component. Même chose pour `_payment_actions.html.erb` → `PaymentActionsComponent`. Ne pas « simplifier » ces paires, c'est le pont qui permet d'avoir à la fois un component testable et une cible Turbo Stream.

**Signal d'alerte (doublon mort, pas un pont voulu)** : une partial et un component au nom proche qui contiennent CHACUN leur propre HTML indépendant, au lieu que l'un délègue à l'autre. Dans ce cas l'un des deux ne sert plus à rien — vérifier avec le grep ci-dessus avant d'en garder deux, et supprimer celui qui n'a aucun usage réel plutôt que de le laisser trainer.

### Bonnes Pratiques View Components

- **Un composant = un fichier Ruby + un template ERB**
- **Nommage** : `snake_case_component.rb` + `snake_case_component.html.erb`
- **Namespace** uniquement si le composant est spécifique à une zone (`Admin::Members::`, `Admin::Payments::`) ; sinon top-level

```ruby
class MembershipStatusBadgeComponent < ViewComponent::Base
  def initialize(person:)
    @person = person
  end

  private

  attr_reader :person
end
```

```erb
<%= render MembershipStatusBadgeComponent.new(person: person) %>
```

---

## 🔧 Helpers Admin

### Structure réelle

```
app/helpers/admin/
├── members_helper.rb
├── memberships_helper.rb
└── payments_helper.rb
```

Un helper par ressource admin (pas de split Display/Status/Actions en sous-modules), inclus directement dans le contrôleur correspondant.

```ruby
class Admin::MembersController < BaseController
  include Admin::MembersHelper
  # ...
end
```

---

## 🎮 Hotwire et Stimulus

Voir [`../development/frontend.md`](../development/frontend.md).

---

## 🎛️ Contrôleurs

Référence courte des règles appliquées aux contrôleurs. La logique métier vit dans les modèles et services ([`services.md`](services.md)) ; un contrôleur lit les paramètres, appelle, puis redirige ou rend.

### Organisation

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

### Accès

| Zone | Garde |
|---|---|
| Public | `allow_unauthenticated_access only: …` (sinon `require_authentication` du concern `Authentication`) |
| Admin | `Admin::BaseController#require_admin_zone_access` (session + `User#can_access_admin_zone?`) |
| Action admin sensible | `require_permission "domain.action", only: …` : clé du catalogue `Permissions`, vérifiée au chargement de la classe |
| Formulaires publics exposés | `rate_limit` Rails natif (sessions, registrations, passwords, account_activations, bug_reports) |

Matrice rôles → permissions : [`../domain/role_permissions.md`](../domain/role_permissions.md). Pas de test de rôle (`admin?`) dans un contrôleur : passer par `can?`.

### Paramètres

- `params.expect(...)` avec la liste minimale des attributs éditables. Jamais d'attribut d'audit (`created_by_*`, `recorded_by_id`) ni de rôle dans les params : ils viennent de `Current.user`.
- Tri, filtres et dates venant de l'URL : liste blanche (`Admin::PaymentsService::SORTABLE_COLUMNS`), parsing tolérant (`Date.iso8601` + `rescue Date::Error`).

### Erreurs

- Le contrôleur branche sur le `Result` du service (`success?`) et ne rattrape **jamais** `StandardError` : un bug remonte en 500, est loggé et capté par le reporting automatique (`BugReport`).
- Seules les frontières externes gardent un `rescue` avec message générique : SMTP (`settings`, `contacts`), import CSV.
- `ActiveRecord::RecordNotFound` peut devenir une redirection propre (`rescue_from`, cf. `Admin::PaymentsController`) quand l'URL est saisissable à la main.

### Réponses

- Succès : `redirect_to …, notice:` (`status: :see_other` après `DELETE`). Échec de validation : `render …, status: :unprocessable_content`.
- Turbo Stream seulement quand une section se met à jour en place (`ProfileSectionTurboStreams`) ; sinon redirection.
- Messages via i18n (`t(".notice")`), fr + en.

### Tests des contrôleurs

Request specs uniquement (`spec/requests/`, `spec/requests/admin/`) : accès par rôle/permission, workflow nominal, échec de validation, code HTTP. Les règles métier se testent au niveau modèle/service. Voir [`../development/testing.md`](../development/testing.md).

---

## 🧪 Tests

Rails 8 / RSpec : **request specs**, pas de controller specs classiques.

```
spec/
├── requests/admin/
│   ├── members_spec.rb
│   ├── members/ (accounts, roles, attendances)
│   └── ... (un spec par ressource)
├── components/
│   ├── admin/payments/  (payment_display, payment_summary)
│   └── ui/               (disabled_button)
└── helpers/
    ├── application_helper_spec.rb
    └── membership_card_helper_spec.rb
```

Les component specs pour les badges top-level (`MembershipStatusBadgeComponent`, etc.) ne sont pas encore écrits — voir [`development/testing.md`](../development/testing.md) pour la philosophie de test complète et les gaps de couverture.

---

## 🔗 Ressources

- [ViewComponent Documentation](https://viewcomponent.org/)
- [Hotwire Documentation](https://hotwired.dev/)
- [Stimulus Documentation](https://stimulus.hotwired.dev/)
- [Rails 8 Best Practices](https://guides.rubyonrails.org/)
