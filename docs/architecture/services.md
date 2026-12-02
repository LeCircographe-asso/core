# Architecture des Services - Le Circographe

> **Statut** : stable
> **Public cible** : contributeur
> **Dernière vérification** : 2026-08-10
> **Sources de vérité** : `app/services/people/`, `app/services/attendance_management/`, `app/services/user_management/`.

**Création initiale:** 2025-01-31  
**Dernière revue contenu:** 2025-11-09  
**Services:** Consolidés (`People::*` pour adhésions/paiements/cotisations ; plusieurs `*Management` retirés côté admin)  
**Controllers:** Admin simplifiés (CRUD inline pour `Events`, `MembershipTypes`, `ContributionFormulas`)

## Principe Fondamental

**Les controllers sont MINIMALISTES et délèguent TOUT vers les services.**

Les services suivent le pattern **Service Object avec ActiveModel::Model** :
- Validation des paramètres
- Délégation vers la logique métier dans les modèles (Person, etc.)
- Instrumentation pour audit (ActiveSupport::Notifications)
- Gestion d'erreurs standardisée

### Person (Entity) vs User (Account)

- **Person = Entity CRM** : fiche métier unique qui contient l'identité, l'historique financier (adhésions, cotisations, paiements) et tous les attributs d’usage.
- **User = Account** : accès web (email, mot de passe, rôle) qui délègue tous ses attributs de profil à `Person` via `delegate`. **Données : tout `User` a une `Person`** (`belongs_to :person`, NOT NULL) ; à la création web sans fiche existante, une `Person` minimale est créée par callback sur `User`.
- **Règles clés** :
  - Créer/éditer la fiche métier via `People::Register` / `People::PersonCreator` ; le compte web est créé via `People::UserAccountCreator` si besoin.
  - Rattacher un compte existant à une fiche CRM : **`People::AttachUserToPerson`** (nominal) ; **`People::AccountLinker`** encapsule attach + nettoyage éventuel (`People::AccountMerger`).
  - Supprimer un `User` ne détruit pas la `Person`. Côté `Person`, `has_one :user, dependent: :restrict_with_error` empêche une suppression de fiche incompatible tant qu’un `User` existe — passer par archive / RGPD.
  - Supprimer une `Person` passe par `SoftDeletable` (`Person#archive!`) avec garde-fous financiers (`has_financial_data?`).
  - Toutes les opérations financières (`People::Payment*`, `People::Contribution*`, `People::Register`) travaillent **exclusivement** sur `Person`.

Cette séparation “Entity / Account” garantit :
- pas de perte d’historique quand un utilisateur supprime son compte web,
- la possibilité de gérer des personnes sans compte web (inscriptions papier, mineurs, bénévoles),
- une liaison explicite et auditée (`AttachUserToPerson` / `AccountLinker`) quand un compte web doit être relié à une fiche existante.

## Organisation par Domaine

### ✅ People::Membership* (Stable)
- `People::MembershipCreator` - Création d'adhésions
- `People::MembershipUpgrader` - Upgrade d'adhésions (Basic → Circus)
- `People::MembershipUpdater` - Mise à jour d'adhésion (type, dates)
- `People::MembershipDeactivator` - Désactivation d'adhésion (status: :inactive)

**Utilisé dans:** `Admin::MembershipsController` (create, update, destroy)

### ✅ People::Contribution* (Stable)

- `People::ContributionCreator` — création de cotisations.
- `People::ContributionUpgrader` — upgrade / prorata Trimestre → Annuel.

**Utilisé dans :**
- `Admin::ContributionFormulasController` — `create`
- `Admin::ContributionsController` — `upgrade`

### ✅ People::Payment* (Stable)
- `People::PaymentCreator` — paiements simples et multi-lignes (incluant don).
- `People::PaymentUpdater` / `PaymentCanceller` / `PaymentRestorer` — utilisés depuis l'admin.

**Utilisé dans :**
- `Admin::PaymentsController` (create, update, destroy)
- `Admin::DonationsController` (create)

**Donations — état actuel et cible**
- **Cible** : une donation est une `PaymentLine` avec `item_type: "Donation"` et `item_id` adapté (souvent `payment.id` pour les dons « libres »). Aucune nouvelle ligne ne doit utiliser `item_type: "Payment"` pour un don.
- **Code actuel** : `People::PaymentCreator` garde `item_type: "Donation"` sur la ligne simple lorsque le flux est un don (`donation_line?`). Les anciennes lignes en base peuvent encore être `item_type: "Payment"` — backfill / reporting : voir [`../payments.md`](../payments.md) et `phase1-donation-fix`.
- **Comportement attendu côté appelant** : passer `item_type: "Donation"` (ou laisser le défaut du service) ; fournir montants cohérents avec `total_cents`.
- **Validation** : la somme des `payment_lines` doit égaler `total_cents` ; sinon, `failure`.

### ✅ Imports (v2, 2026-12-02, lot 1 S1–S4)
- `ImportRun` (fichier, auteur, statut, avancement) et `ImportRow` (donnée d'origine, résultat, fiche liée, arbitrage) : rapport persistant, page `/admin/import_runs/:id`, export CSV des lignes à reprendre (`Imports::RejectedRowsCsv`).
- `Imports::MemberImportJob` → `Imports::MemberImportService` : traitement en arrière-plan, ligne par ligne ; la page du rapport se rafraîchit seule (`broadcasts_refreshes`).
- `Imports::MemberRow` lit une ligne par position (`COLUMNS`) ; `Imports::MemberRowImporter` classe (doublon, conflit, erreur) puis crée fiche + historique de numéro + adhésion Cirque + paiement daté, enregistré au nom de l'admin qui importe.
- **Historique sur plusieurs années (H1, H3, H5)** : le numéro change à chaque année civile d'adhésion (`25C…` puis `26C…`). Même personne avec un numéro d'une autre année → **renouvellement** (`renewed`) : adhésion, paiement et numéro ajoutés, la fiche garde le numéro le plus récent quel que soit l'ordre des imports (chaîne `member_number_histories` reconstruite). Même nom et même date de naissance avec d'autres contacts → conflit « même personne ? », jamais un second enregistrement. `ImportRun#years` liste les années du fichier. `People::MembershipTimeline` reconstitue le parcours (admin : onglet Adhésion de la fiche).
- Rien n'est résolu automatiquement : un conflit (email / téléphone d'une autre personne, ou même personne avec un autre numéro) s'arbitre ligne par ligne via `Imports::ConflictResolution` (créer sans le contact pris, rattacher à la fiche existante, ignorer).

### ✅ People::AttachUserToPerson & People::AccountLinker (liaison CRM)
- **`People::AttachUserToPerson`** : rattache un `User` à une `Person` cible (refuse si la cible a déjà un autre `User`), instrumentation `people.user_attached`.
- **`People::AccountLinker`** : orchestration (attach via `AttachUserToPerson`, merge optionnel de l’ancienne fiche avec `People::AccountMerger`). Événement `people.account_linked`.
- Utilisé aussi par des scripts (`scripts/fix_person_user_merge.rb`).

### ✅ PersonManagement — supprimé
- ~~Ancien namespace conservé uniquement pour compatibilité~~ : n'existe plus du tout dans `app/`. Fusions / liaisons passent par `People::AttachUserToPerson`, `People::AccountLinker` ou `People::AccountMerger`.

### ✅ UserManagement (Stable)
- `UserDeleter` - Suppression d'utilisateurs (Person)
- `UserUpdater` - Mise à jour User/Person (newsletter, rôles)

### ❌ EventManagement (Retiré côté admin)
- Flux admin géré en CRUD inline par `Admin::EventsController` (validation au modèle, `Event#title` virtuel)

### ✅ Activation du compte (Stable)
- `People::AccountInviter` - Envoie le lien « Activer mon espace » et horodate l'envoi (fiche membre, comptoir, inscription, page de connexion)
- `People::AccountActivator` - Crée le `User` au clic sur le lien (email de la fiche, consentement horodaté). Voir `domain/happy_path_flows.md` §9

### ✅ AttendanceManagement (Stable)
- `AttendanceCreator` - Création de présences

**Utilisé dans:**
- `Admin::AttendancesController` (create)

### ✅ AttendanceListManagement (Stable)
- `AttendanceListCreator` - Création de listes de présence (avec gestion dates par défaut)
- `AttendanceListUpdater` - Mise à jour de listes de présence
- `AttendanceListDeleter` - Suppression de listes de présence

**Utilisé dans:**
- `Admin::AttendanceListsController` (create, update, destroy)

### ✅ MemberNumberManagement (Stable)
- `MemberNumberSuggester` - Suggestion de numéro d'adhérent
- `MemberNumberChanger` - Changement de numéro d'adhérent (avec validation format, unicité, historique)

**Utilisé dans:**
- `Admin::MemberNumbersController` (suggest, change)

### ❌ ContributionFormulaManagement (Removed)
- Flux admin géré en CRUD inline par `Admin::ContributionFormulasController`

### ❌ BlogManagement (Retiré côté admin)
- Flux admin géré en CRUD inline par `Admin::BlogsController`

### ❌ MembershipTypeManagement (Removed)
- Géré directement par `Admin::MembershipTypesController` (CRUD inline)

### ✅ OpeningHours (Modèle `OpeningHour`, DB)
- `Admin::OpeningHoursController#update` délègue à `OpeningHour.replace_schedule!(schedule_hash:, updated_by_user:)`.
- Persisté en base (table `opening_hours`, un enregistrement par jour), plus de `Rails.cache.fetch("opening_hours")`.
- Service `OpeningHoursManagement::OpeningHoursUpdater` (`app/services/opening_hours_management/`).

### ✅ Newsletter
- Public: `People::NewsletterSignup` (instrumentation: `people.newsletter_signed_up`, `people.newsletter_signup.skipped`, `people.newsletter_signup.failed`)
- Authentifié: `NewsletterManagement::NewsletterUpdater`

### Autres Services (Non-standard, Legacy)

**Services non-standard (pas dans *Management):**
- `Admin::PaymentsService` - Helper service pour filtres et statistiques (utilisé dans `Admin::PaymentsController#index`)
- `Admin::DashboardStatisticsService` - Service pour calculer les statistiques du dashboard admin (utilisé dans `Admin::MembersController#index`)
- `FrontDesk::Checkout` - Passage au comptoir : adhésions/cotisations/don de plusieurs personnes en un `Payment`, puis pointage (s'appuie sur `#purchase!` de `MembershipCreator`, `MembershipUpgrader`, `ContributionCreator`). Voir `domain/happy_path_flows.md` §8
- `MemberNumberManagement` - Numéros d'adhérent : `.generate`, `.assign` (première assignation), `.reissue!` (reprise), `.parse` / `.valid_format?` (règles dans `Policy`)
- `People::NewsletterSignup` - Inscription newsletter publique (remplace `NewsletterSignupService`)
- `Web::Signup` - Inscription publique : crée la fiche puis envoie le lien d'activation (`RegistrationsController`)

**Note:** Ces services ne suivent pas le pattern DomainManagement standard mais sont acceptables car:
- Services helpers pour filtres/statistiques (Admin::PaymentsService, Admin::DashboardStatisticsService)
- Services legacy maintenus pour compatibilité
- Services web spécifiques (Web::Signup)

## View Components & Helpers

L'application utilise **ViewComponent** pour les composants réutilisables (20 composants actifs).

**Structure:**
- `app/components/admin/members/` - Composants admin members (badges, actions, display)
- `app/components/admin/payments/` - Composants payments (summary, display, actions)
- `app/components/ui/` - Composants UI réutilisables

**Bonnes pratiques:**
- Un composant = un fichier Ruby + un template ERB
- Namespace par domaine (Admin::Members::, Admin::Payments::)
- Logique de présentation uniquement (pas de logique métier)

**Helpers communs:**
- `PaymentMethodsHelper#payment_method_options(include_pending: false)` — source unique des options de paiement (réutilisée dans les vues admin).

**Voir:** [`overview.md`](overview.md) pour détails complets sur ViewComponents.

## Pattern Service Object

```ruby
module DomainManagement
  class ResourceCreator
    include ActiveModel::Model
    include ActiveModel::Attributes

    attribute :resource
    attribute :param_id, :integer
    attribute :recorded_by_id, :integer

    validates :resource, presence: true
    validates :param_id, presence: true
    validates :recorded_by_id, presence: true

    def call
      return failure("Invalid data") unless valid?

      begin
        # 1. Trouver les ressources
        param = Param.find(param_id)
        recorded_by = User.find(recorded_by_id)

        # 2. Déléguer vers la logique métier dans le modèle
        result = resource.create_something!(
          param,
          recorded_by: recorded_by
        )

        # 3. Instrumentation pour audit
        ActiveSupport::Notifications.instrument(
          "something.created",
          resource_id: resource.id,
          param_id: param.id,
          recorded_by_id: recorded_by_id
        )

        success(result[:something], result[:payment])
      rescue ActiveRecord::RecordNotFound => e
        failure("Record not found: #{e.message}")
      rescue => e
        Rails.logger.error "[ResourceCreator] Error: #{e.message}"
        failure("Error: #{e.message}")
      end
    end

    private

    def success(resource, payment)
      OpenStruct.new(
        success?: true,
        resource: resource,
        payment: payment,
        message: "Resource created successfully"
      )
    end

    def failure(message)
      OpenStruct.new(
        success?: false,
        errors: [message],
        message: message
      )
    end
  end
end
```

## Règles Importantes

1. **Les services NE font PAS de logique métier complexe** - Ils délèguent vers les modèles
2. **La logique métier reste dans les modèles** (`Person#create_membership!`, `Person#create_contribution!`, etc.)
3. **Les services ajoutent uniquement:**
   - Validation des paramètres
   - Instrumentation (audit)
   - Gestion d'erreurs standardisée
   - Interface cohérente pour les controllers

4. **NE PAS créer de services qui dupliquent la logique métier** - Toujours déléguer vers les modèles

## Controllers - Pattern Minimaliste

```ruby
def create
  creator = DomainManagement::ResourceCreator.new(
    resource: @resource,
    param_id: params[:param_id],
    recorded_by_id: Current.user.id
  )
  
  result = creator.call
  
  if result.success?
    redirect_to path, notice: "Success"
  else
    redirect_to path, alert: result.message
  end
end
```