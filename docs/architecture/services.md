# Architecture des Services - Le Circographe

> **Statut** : stable
> **Public cible** : contributeur
> **Dernière vérification** : 2026-08-10
> **Sources de vérité** : `app/services/people/`, `app/services/attendances/`, `app/services/accounts/`.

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
  - Donner un compte à une fiche : lien d'activation (`People::AccountInviter`, `People::AccountActivator`) ; fusionner deux fiches : `People::AccountMerger`.
  - Supprimer un `User` ne détruit pas la `Person`. Côté `Person`, `has_one :user, dependent: :restrict_with_error` empêche une suppression de fiche incompatible tant qu’un `User` existe — passer par archive / RGPD.
  - Supprimer une `Person` passe par `SoftDeletable` (`Person#archive!`) avec garde-fous financiers (`has_financial_data?`).
  - Toutes les opérations financières (`People::Payment*`, `People::Contribution*`, `People::Register`) travaillent **exclusivement** sur `Person`.

Cette séparation “Entity / Account” garantit :
- pas de perte d’historique quand un utilisateur supprime son compte web,
- la possibilité de gérer des personnes sans compte web (inscriptions papier, mineurs, bénévoles),
- un compte web créé seulement par la personne qui lit la boîte email de la fiche (lien d'activation).

## Organisation par Domaine

### Nommage (règles du 2026-12-14)
1. Le dossier porte le nom du domaine, au pluriel, sans « Management » : `AttendanceLists::`, `MemberNumbers::`, `Accounts::` (pas `Users::`, déjà pris par les vues).
2. La classe ne répète pas le dossier ; elle dit ce qu'elle fait : `AttendanceLists::Creator`, pas `AttendanceListManagement::AttendanceListCreator`.
3. Pas de suffixe `Service`, sauf si le nom devient ambigu sans lui.
4. Les anciens `*Management` ont été renommés (PR #775 à #779, une par dossier, sans alias). `Admin::DashboardStatisticsService` est devenu `Admin::MemberListStats` (repasse du dashboard admin).

### ✅ People::Membership* (Stable)
- `People::MembershipSale` - Choisit le service qui vend une adhésion (nouvelle, renouvellement, passage en Cirque) ; appelé par `FrontDesk::Checkout`
- `People::MembershipCreator` - Création d'adhésions
- `People::MembershipUpgrader` - Upgrade d'adhésions (Basic → Circus)
- `People::MembershipUpdater` - Correction de l'adhésion en cours (type, dates), depuis la fiche membre ; le paiement ne change pas ; si le type corrigé change la lettre du numéro (C/U), un nouveau numéro est émis et tracé (`MemberNumbers.reissue!`), comme pour un upgrade
- `People::MembershipDeactivator` - Désactivation d'adhésion (status: :inactive)

**Utilisé dans:** `FrontDesk::Checkout` (ventes), `Admin::MembershipsController` (update, destroy : corrections)

### ✅ People::Contribution* (Stable)

- `People::ContributionCreator` — création de cotisations.
- `People::ContributionUpgrader` — passage à une formule plus longue, plein tarif.
- `People::ContributionSale` — choisit entre les deux (`Person#contribution_purchase_kind`).

**Utilisé dans :** `FrontDesk::Checkout`

### ✅ People::Payment* (Stable)
- `People::PaymentRecorder` — paiements simples et multi-lignes (incluant don).
- `People::PaymentUpdater` / `PaymentCanceller` / `PaymentRestorer` — utilisés depuis l'admin.

**Utilisé dans :**
- `Admin::PaymentsController` (create, update, destroy)

**Donations — état actuel et cible**
- **Cible** : une donation est une `PaymentLine` avec `item_type: "Donation"` et `item_id` adapté (souvent `payment.id` pour les dons « libres »). Aucune nouvelle ligne ne doit utiliser `item_type: "Payment"` pour un don.
- **Code actuel** : `People::PaymentRecorder` garde `item_type: "Donation"` sur la ligne simple lorsque le flux est un don (`donation_line?`). Les anciennes lignes en base peuvent encore être `item_type: "Payment"` — backfill / reporting : voir [`../payments.md`](../payments.md) et `phase1-donation-fix`.
- **Comportement attendu côté appelant** : passer `item_type: "Donation"` (ou laisser le défaut du service) ; fournir montants cohérents avec `total_cents`.
- **Validation** : la somme des `payment_lines` doit égaler `total_cents` ; sinon, `failure`.

### ✅ Imports (v2, 2026-12-02, lot 1 S1–S4)
- `ImportRun` (fichier, auteur, statut, avancement) et `ImportRow` (donnée d'origine, résultat, fiche liée, arbitrage) : rapport persistant, page `/admin/import_runs/:id`, export CSV des lignes à reprendre (`Imports::RejectedRowsCsv`).
- `Imports::MemberImportJob` → `Imports::MemberImportService` : traitement en arrière-plan, ligne par ligne. La carte d'avancement (barre, compteurs, temps restant) est remplacée en direct au plus toutes les 0,5 s (`ImportRun#broadcast_progress`) ; la page entière se recharge à chaque changement d'étape, et la fin donne le lien vers les lignes à traiter.
- `Imports::MemberRow` lit une ligne par position (`COLUMNS`) ; `Imports::MemberRowImporter` classe (doublon, conflit, erreur) puis crée fiche + historique de numéro + adhésion Cirque + paiement daté, enregistré au nom de l'admin qui importe.
- **Dates** : la « Date paiement » du fichier date le paiement, l'adhésion (création et début, sauf renouvellement anticipé qui démarre le lendemain de la fin précédente) et la fiche (son plus ancien paiement importé), jamais le jour de l'import. Une date absente, illisible ou hors de l'année du numéro (`25C…` : du 1er décembre 2024 au 31 décembre 2025) refuse la ligne.
- **Corriger une ligne refusée** : bouton « Corriger la ligne » du rapport (`Admin::ImportRows::CorrectionsController`, `Imports::RowCorrection`) ; la ligne est réimportée avec les mêmes contrôles et tracée dans le journal (`import.row_corrected`). Le fichier source n'est pas modifié.
- **Historique sur plusieurs années (H1, H3, H5)** : le numéro change à chaque année civile d'adhésion (`25C…` puis `26C…`). Même personne avec un numéro d'une autre année → **renouvellement** (`renewed`) : adhésion, paiement et numéro ajoutés, la fiche garde le numéro le plus récent quel que soit l'ordre des imports (chaîne `member_number_histories` reconstruite). Même nom et même date de naissance avec d'autres contacts → conflit « même personne ? », jamais un second enregistrement. `ImportRun#years` liste les années du fichier. `People::MembershipTimeline` reconstitue le parcours (admin : onglet Adhésion de la fiche).
- Rien n'est résolu automatiquement : un conflit (email / téléphone d'une autre personne, ou même personne avec un autre numéro) s'arbitre ligne par ligne via `Imports::ConflictResolution` (créer sans le contact pris, rattacher à la fiche existante, ignorer).

### ✅ Intake (reprise unique des fiches papier)
- `Intake::Extraction` → `MembershipFormExtractor` → `OllamaClient` : lit les scans avec une IA locale vers un CSV hors du dépôt. `Intake::Checker` les compare au tableur des adhérents (`MembersFile`), une personne les relit à côté du scan (`ReviewApp`, petit serveur local hors des routes du site), puis `Intake::Exporter` écrit les lignes manquantes au format de l'import ci-dessus. Rien n'est écrit en base. Voir [`../operations/paper_forms_import.md`](../operations/paper_forms_import.md).

### ✅ PersonManagement — supprimé
- ~~Ancien namespace conservé uniquement pour compatibilité~~ : n'existe plus du tout dans `app/`. Les fusions passent par `People::AccountMerger`.

### ✅ Accounts (Stable)
- `Accounts::Deleter` - Archivage d'une fiche (Person), bloqué s'il existe des données financières (sauf super_admin)
- `Accounts::Updater` - Mise à jour User/Person (newsletter, rôles)
- `Accounts::RoleChanger` - Changement de rôle d'un compte
- `Accounts::LoginEmailChanger` - Changement de l'e-mail de connexion par le staff

### ❌ EventManagement (Retiré côté admin)
- Flux admin géré en CRUD inline par `Admin::EventsController` (validation au modèle, `Event#title` virtuel)

### ✅ Activation du compte (Stable)
- `People::AccountInviter` - Envoie le lien « Activer mon espace » et horodate l'envoi (fiche membre, comptoir, inscription, page de connexion)
- `People::AccountActivator` - Crée le `User` au clic sur le lien (email de la fiche, consentement horodaté). Voir `domain/happy_path_flows.md` §9

### ✅ Attendances (Stable)
- `Attendances::Creator` - Création de présences
- `Attendances::CheckIn` - Pointage : choisit la cotisation utilisable puis délègue à `Creator`
- `Attendances::Remover` - Suppression d'une présence (recrédite la séance)

**Utilisé dans:**
- `Admin::AttendancesController` (create, destroy), `FrontDesk::TrainingVisit`, `FrontDesk::EventVisit`
- À ne pas confondre avec `Exports::Attendances` (export CSV)

### ✅ AttendanceLists (Stable)
- `AttendanceLists::Creator` - Création de listes de présence (avec gestion dates par défaut)
- `AttendanceLists::Updater` - Mise à jour de listes de présence
- `AttendanceLists::Deleter` - Suppression de listes de présence
- `AttendanceLists::DailyGenerator` - Liste « training » du jour, créée au premier pointage (`Attendances::CheckIn`)

**Utilisé dans:**
- `Admin::AttendanceListsController` (create, update, destroy)

### ✅ MemberNumbers (Stable)
- `MemberNumbers::Suggester` - Suggestion de numéro d'adhérent
- `MemberNumbers::Changer` - Changement de numéro d'adhérent (avec validation format, unicité, historique)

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

### ✅ Newsletter
- Public: `People::NewsletterSignup` (instrumentation: `people.newsletter_signed_up`, `people.newsletter_signup.skipped`, `people.newsletter_signup.failed`)
- Authentifié: `People::NewsletterUpdater`

### Autres Services (Non-standard, Legacy)

**Services non-standard (pas dans *Management):**
- `Admin::PaymentsService` - Filtres et totaux de la liste des paiements (`Admin::PaymentsController#index`). Période via `Admin::PaymentPeriod` : semaine, mois (par défaut, sauf fiche d'une personne ou recherche : tout), trimestre, année, tout ou dates libres ; flèches vers la période voisine, totaux de la période.
- `Admin::MemberListStats` - Chiffres de la page Membres (`Admin::MembersController#index`) ; les totaux de personnes suivent les filtres. Les adhésions en cours viennent de `Membership.ongoing_counts`, comme pour `Admin::DashboardStatsBuilder` (accueil du tableau de bord)
- `Admin::RecentActivity` - Panneau « Activité récente » du tableau de bord : 8 dernières lignes toutes sources mêlées, triées par date, selon les permissions de la personne connectée (réservations, comptes web et imports : admins). Rechargé en direct : `BroadcastsRecentActivity` envoie un signal sans contenu, chaque page recharge sa propre liste (`Admin::RecentActivitiesController`), sans prolonger la session
- `FrontDesk::Checkout` - Passage au comptoir : adhésions/cotisations/don de plusieurs personnes en un `Payment`, puis pointage (s'appuie sur `#purchase!` de `MembershipCreator`, `MembershipUpgrader`, `ContributionCreator`). `FrontDesk::TrainingVisit` (accueil habituel) et `FrontDesk::EventVisit` (événement) disent ce qu'on y vend et où on pointe. Voir `domain/happy_path_flows.md` §8
- `MemberNumbers` - Numéros d'adhérent : `.generate`, `.assign` (première assignation), `.reissue!` (reprise), `.parse` / `.valid_format?` (règles dans `Policy`)
- `People::NewsletterSignup` - Inscription newsletter publique (remplace `NewsletterSignupService`)
- `Web::Signup` - Inscription publique : crée la fiche puis envoie le lien d'activation (`RegistrationsController`)

**Note:** Ces services ne suivent pas encore les règles de nommage ci-dessus mais sont acceptables car:
- Services helpers pour filtres/statistiques (Admin::PaymentsService, Admin::MemberListStats)
- Services legacy maintenus pour compatibilité
- Services web spécifiques (Web::Signup)

## Journal des actions sensibles

Les services émettent des événements (`ActiveSupport::Notifications.instrument("payment.cancelled", …)`). Ceux listés dans `JournalEntry::EVENTS` sont écrits dans `journal_entries` par `config/initializers/journal.rb`, avec leur public (`admin` ou `super_admin`).
- Auteur : la première clé trouvée parmi `JournalEntry::ACTOR_KEYS` (`actor_id`, `recorded_by_id`, `changed_by_id`…), sinon `Current.user`. Fiche : `person_id`, `target_person_id` ou `payer_id`.
- Le reste du payload va dans `data`, sans objets ni clés de secret (`password`, `digest`, `token`, `secret`).
- Une action sensible nouvelle : émettre un événement avec ces clés, puis l'ajouter à `JournalEntry::EVENTS`. L'écriture ne fait jamais échouer l'action.
- Effacement après 2 ans : `JournalPurgeJob`, chaque nuit en staging et en production.
- Lecture : `/admin/journal` (permission `journal.read`). `JournalEntry.visible_to(user)` : l'admin voit l'audience `admin`, le super admin voit tout. Pas d'accès bénévole.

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
module Resources
  class Creator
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
        Rails.logger.error "[Resources::Creator] Error: #{e.message}"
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
  creator = Resources::Creator.new(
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