# Modèle de Domaine — Le Circographe

> **Statut** : stable
> **Public cible** : contributeur
> **Dernière vérification** : 2026-05-01
> **Sources de vérité** : `db/schema.rb`, `app/models/person.rb`, `app/models/membership.rb`, `app/models/payment.rb`, `app/models/payment_line.rb`.

> Vocabulaire utilisé : voir [glossary.md](glossary.md). Cette doc emploie le vocabulaire canonique.
> **Pattern** : Person-Based / DDD-light.

---

## 1. Vue d'ensemble

```mermaid
erDiagram
  Person ||--o| User : "≤1 compte web par Person"
  Person ||--o{ Membership : "souscrit"
  Person ||--o{ Contribution : "achète"
  Person ||--o{ Attendance : "présence"
  Person ||--o{ Payment : "règle"
  Person ||--o| NewsletterSubscriber : "lié par email"

  MembershipCategory ||--o{ MembershipType : "catégorie"
  Rate ||--o{ MembershipType : "tarif"
  Rate ||--o{ ContributionFormula : "tarif"
  MembershipType ||--o{ Membership : "type"
  ContributionFormula ||--o{ Contribution : "formule"
  User ||--o{ EventInterest : "s'intéresse"
  Event ||--o{ EventInterest : "likes"
  AttendanceList ||--o{ Attendance : "regroupe"

  Payment ||--o{ PaymentLine : "contient"
  PaymentLine }o..|| Membership : "polymorphic item"
  PaymentLine }o..|| ContributionFormula : "polymorphic item"
  PaymentLine }o..|| MembershipType : "polymorphic item"
  PaymentLine }o..|| Donation : "polymorphic item (cible)"

  Person ||--o{ MemberNumberHistory : "audit numéro"
  Payment ||--o{ PaymentAuditLog : "audit transactionnel"
```

> **Légende** :
> - `Contribution` et `ContributionFormula` sont les noms canoniques.
> - `Donation` : pas encore un modèle ActiveRecord dédié ; lignes `PaymentLine` en `"Donation"` à la création ; lignes historiques `item_type: "Payment"` encore possibles (voir [payments.md](payments.md)).

---

## 2. Responsabilités par agrégat

### 2.1 Personnes et comptes

#### `Person` — Aggregate Root CRM
- **Compte web** : `has_one :user, dependent: :restrict_with_error` — au plus un `User` ; pas de suppression « dure » de la fiche tant qu'un compte web existe (flux RGPD / archive à utiliser).
- **Identité** : `full_name`, `phone`, `email`, `address`, `birth_date`.
- **Tarif réduit** : `reduced_rate_eligible`, `reduced_rate_reason`, `reduced_rate_proof`.
- **Soft delete** : `deleted_at` (concern `SoftDeletable`).
- **Méthodes métier** :
  - `People::MembershipCreator` — adhésion + paiement + numéro d'adhérent.
  - `People::MembershipUpgrader` — plein tarif du nouveau type.
  - `MemberNumbers.reissue!` — nouveau numéro annuel à la reprise (appelé par `People::MembershipCreator`).
  - `People::ContributionCreator` — création cotisation + paiement.
  - `People::ContributionUpgrader` — upgrade cotisation + paiement.
  - `Person#archive!` / `Person#restore!`.
- **Garde-fou** : `has_financial_data?` empêche la suppression dure si l'historique financier est non vide.

#### `User` — Compte web
- **Invariant** : `belongs_to :person` **obligatoire** en base (`users.person_id` NOT NULL). À la création sans `person` explicite, le modèle attache une `Person` minimale (prénom/nom stub + email aligné sur le compte).
- **Authentification** : email, password, sessions, password_reset_token.
- **Rôle** : fonction staff, `system_role` enum `:super_admin | :admin | :volunteer | :no_role`. « Aucun rôle » (`no_role`, ex-`web_visitor`) pour tous les comptes sans fonction.
- **Délégation** : `delegate :full_name, :phone, ... to: :person`.
- **Liaison / fusion** : compte créé par le lien d'activation (`People::AccountActivator`) ; fusion de fiches `People::AccountMerger`.
- **Soft delete** : `User#archive!` (admin uniquement).

---

### 2.2 Adhésion

#### `Membership` — Contrat annuel
- **Lien** : `belongs_to :person`, `belongs_to :membership_type`.
- **Dates** : `started_at`, `ended_at` (1 an par défaut).
- **Statuts** : `:pending → :active → :inactive → :expired`.
- **Validations** : `ended_at > started_at`, pas d'overlap actif (sauf `skip_overlap_validation`).
- **Méthodes** : `#can_upgrade_to?(type)`, `#upgrade_to!(type, started_at)`, `#basic?`, `#circus?`.

#### `MembershipType` — Catalogue versionné
- **Champs** : `name`, `category` (`:basic | :circus | :event`), `price_cents`, `version`, `effective_from`, `effective_until`, `created_by_user_id`, `change_reason`.
- **Concern** : `Versionable`.

---

### 2.3 Cotisation (accès cirque)

#### `Contribution` — Instance achetée
- **Lien** : `belongs_to :person`, `belongs_to :contribution_formula`.
- **Champs** : `sessions_remaining` (formules à séances uniquement), `purchased_at`, `expires_at`, `status`.
- **Statuts** : `:inactive | :active | :expired | :consumed | :suspended`.
- **Méthodes** :
  - `#can_use?` — vérifie adhésion Cirque active + sessions restantes.
  - `#use_session!` — décrémente `sessions_remaining` (formules à séances).
  - `#refund_session!` — recrédite (annulation présence).
  - `#suspend!(reason:)` / `#reactivate!`.
- **Note** : `day` est une cotisation à usage unique valable jusqu'à la fin du jour d'achat ; `trimester` et `annual` restent des cotisations à durée avec expiration.

#### `GroupOffer` — Forfait de groupe versionné
- **Liens** : `belongs_to :membership_category`, `has_many :payments`.
- **Champs** : `name`, `people_count`, `price_cents` (total), `version`, `effective_from`, `effective_until`.

#### `ContributionFormula` — Catalogue versionné
- **Champs** : `name`, `duration_value` + `duration_unit` (`day | month | year`), `sessions_count`, `lendable`, `price_cents`, `version`, `effective_from`, `effective_until`.
- **Adhésion requise** : Cirque, tous tarifs et toutes versions confondus (`.for_circus_members`). `membership_type_id` est rempli tout seul et ne doit pas servir de filtre ; `duration` (ancienne liste de quatre) est rempli tout seul et `validity_days` n'est lu par aucune règle : à supprimer plus tard.
- **Vente** : `Person#contribution_purchase_kind(formula)` — voir `domain/business_logic.md` §4.

---

### 2.4 Paiements et dons

#### `Payment` — Transaction
- **Lien** : `belongs_to :person`, `belongs_to :recorded_by, class_name: "User"`.
- **Champs** : `total_cents`, `status` (`:pending | :success | :cancel`), `payment_method` (`:cash | :card | :cheque | :transfer | :offered`), `uuid`, `notes`.
- `offer_reason` est persisté dans `payments` et requis pour un paiement `:offered`.
- **RGPD** : `Payment#anonymize!` garde `payments.person_id`, stocke un hash de traçabilité dans `original_person_identifier` et marque `anonymized_at`.
- **Audit** : `PaymentAuditLog`.

#### `PaymentLine` — Ligne polymorphique
- **Champs** : `payment_id`, `item_type`, `item_id`, `amount_cents`, `description`.
- **Items canoniques** : `Membership`, `MembershipType`, `ContributionFormula`, `Contribution`, `Donation`.
- **Invariant** : `payment.payment_lines.sum(:amount_cents) == payment.total_cents`.

#### `Donation`
- Pas de table dédiée. Représenté par une `PaymentLine` avec `item_type: "Donation"` à la création (`People::PaymentRecorder`). Vérifier les données historiques `item_type: "Payment"` avant suppression de compatibilité — voir [payments.md](payments.md).

---

### 2.5 Présences et événements

#### `Attendance`
- **Lien** : `belongs_to :person`, `belongs_to :attendance_list` (optionnel), `belongs_to :contribution`.
- **Règles d'unicité** : un seul entraînement par personne et par jour (`person_id + date` quand `list_type` vaut `training`) ; pour un événement ou une réunion, une présence par liste et par jour (`person_id + date + attendance_list_id`). Pas de lien direct vers `Event` : il passe par `AttendanceList`.
- **Effet de bord** : décrémente la cotisation utilisée si applicable.

#### `AttendanceList`
- **Statuts** : `:open | :close | :archived`.
- **Génération quotidienne** : `AttendanceLists::DailyGenerator`, tous les jours y compris le lundi.

#### `Event` & `EventInterest`
- **Event** : `name`, `summary` (≤ 160), `description` (ActionText), `image` (Active Storage, variantes WebP), `date` (début) / `ends_at`, `location`, `category` (`show`, `workshop`, `volunteering`, `other`), `price_cents` / `reduced_price_cents` (nil = gratuit), `capacity`, `ticketing_url` (https), `status` (`draft` / `published`).
- **EventInterest** : like `User × Event` (bouton « Je suis intéressé »), unicité `user_id + event_id` (index DB). Indépendant de toute autre logique métier.

#### `GalleryAlbum` & `GalleryPhoto`
- **GalleryAlbum** : `title`, `slug` (URL stable `/galerie/<slug>`, fixé à la création), `description` (≤ 500), `taken_on`, `status` (`draft` / `published`), `position`, `event_id` optionnel. Couverture = première photo. Supprimer un album remet ses photos hors album (`dependent: :nullify`). Public : `/galerie` (albums publiés + photos `publicly_visible`) et `/galerie/<slug>` ; un événement publié renvoie vers son album publié.
- **GalleryPhoto** : `image` (Active Storage, master web WebP ≤ 2048 px sans EXIF, variantes `thumb` / `full`), `original` (fichier HD envoyé, service `archive` : bucket privé, purgé avec la photo), `caption` (≤ 200, texte alternatif), `gallery_album_id` optionnel, `position`. Envoi groupé : `GalleryPhoto.upload_many`.

#### `ContactMessage`
- Message du formulaire de contact : `name`, `email` (normalisé), `category` (`general`, `technical`, `creative_hosting`, `partnership` ; `residence` legacy → `creative_hosting`), `body` (≤ 5000), `status` (`pending` / `handled`), `handled_by_user`, `handled_at`, `person` rattachée par email. Enregistré avant la notification email : rien n'est perdu si l'envoi échoue ou si aucune adresse n'est configurée. Boîte : `Admin::ContactMessagesController` (`contact_messages.manage`). Un registre, pas une messagerie : les réponses partent de Gmail et n'y figurent pas. `to_handle` (liste « À traiter » et compteur) laisse de côté les messages suivis par une `RoomBooking`, tant que l'interrupteur `room_booking` est allumé.

#### `RoomBooking`
- Demande de réservation de la salle (temps d'accueil en création) : `contact_name`, `contact_email`, `project_name`, `description`, `participants_count`, `technical_needs`, `starts_on` / `ends_on` (plage de jours), `daily_start_time` / `daily_end_time` (heures habituelles), `internal_notes` (admins seulement), `contact_message` optionnel (une demande par message), `updated_by_user`.
- **Statuts** : `received`, `in_discussion`, `option`, `confirmed`, `declined`, `cancelled`. `option` et `confirmed` exigent les heures. Dès qu'une demande quitte `received`, ou si l'équipe la crée depuis un message, son message de contact passe `handled`.
- **Création** : formulaire de contact (sujet `creative_hosting`) ou saisie admin (`Admin::RoomBookingsController`). Derrière l'interrupteur `room_booking` (`/admin/feature_flags`), désactivé par défaut.
- **Emails au demandeur** (`RoomBookingMailer`, un gabarit) : accusé de réception à la demande publique ; « Confirmée », « Refusée », « Annulée » au changement de statut si la case « Prévenir le demandeur » reste cochée (par défaut), ou depuis le bouton de la fiche (envoyer / renvoyer l'email du statut actuel). Un mot facultatif de l'équipe (1000 caractères) s'ajoute à l'email. Dernier envoi noté dans `requester_notified_status` / `requester_notified_at` / `requester_notified_note`. `in_discussion` et `option` n'envoient rien. « Répondre » écrit à l'adresse qui reçoit les demandes de salle (`RoomBooking#team_email`).
- **Jours particuliers** : `RoomBookingDay` (`date`, `start_time` / `end_time`, ou `unused`) remplace les heures habituelles d'un jour. Un jour par date, dans la période, au moins un jour utilisé. Période de 366 jours au plus.
- **Prix convenu** (`agreed_price_cents`) : repère saisi par un admin, vide = pas convenu, 0 = gratuit. Ce n'est pas un paiement : jamais dans les recettes, les exports de paiements, les emails, le planning des bénévoles ni le site public. L'argent reçu s'enregistre ailleurs.
- **Conflits** (`RoomBookingConflicts`) : une réservation `option` ou `confirmed` qui chevauche une autre est refusée, sauf case « Garder ce créneau » (`allow_overlap`, redemandée si le créneau change). Les événements (brouillons compris) et les horaires d'ouverture actuels avertissent sans bloquer. Sans heures, une demande compte pour la journée entière.
- **Accès** : demandes réservées à `room_bookings.manage` (admin, super admin). Le bénévole ne voit que le planning de la semaine (`RoomPlanning`), avec les seules réservations confirmées et sans lien vers la demande.
- **Pas encore fait** : Google Agenda.

---

### 2.6 Audit et CRM

#### `MemberNumberHistory`
- Une ligne par numéro d'adhérent donné : `member_number` (unique), `membership_type`, `year`, `assigned_at`, `replaced_at` (vide pour le numéro actuel), `notes` (motif en texte libre).

#### `PaymentAuditLog`
- Trace toute opération sur `Payment` (création, annulation, restauration, anonymisation).

#### `NewsletterSubscriber`
- Table indépendante de `Person`. Lien automatique si l'email correspond.

---

## 3. Diagramme des cycles de vie

### 3.1 Adhésion

```mermaid
stateDiagram-v2
  [*] --> pending : create_membership
  pending --> active : paiement réussi
  active --> inactive : upgrade vers nouveau type
  inactive --> [*] : remplacée
  active --> expired : ended_at < today
  expired --> [*] : MembershipCreator crée nouvelle
```

### 3.2 Cotisation (`Contribution`)

```mermaid
stateDiagram-v2
  [*] --> active : create_contribution
  active --> consumed : sessions_remaining == 0
  active --> expired : expires_at < today
  active --> suspended : passage à une formule plus longue
  suspended --> active : nouvelle formule terminée (carnet) ou son paiement annulé
```

### 3.3 Paiement

```mermaid
stateDiagram-v2
  [*] --> pending : create_payment
  pending --> success : success!
  pending --> cancel : cancel!
  success --> [*]
  cancel --> [*]
```

---

## 4. Flux de création (orchestration `People::Register`)

```mermaid
sequenceDiagram
  participant UI as Admin UI
  participant Reg as People::Register
  participant PC as People::PersonCreator
  participant UAC as People::UserAccountCreator
  participant MC as People::MembershipCreator
  participant PayR as People::PaymentRecorder

  UI->>Reg: call(person_attrs, user_attrs?, membership_type_id?)
  Reg->>PC: create Person
  PC-->>Reg: Person
  alt user_attrs présents
    Reg->>UAC: create User pour Person
    UAC-->>Reg: User
  end
  alt membership_type_id présent
    Reg->>MC: create Membership + Payment
    MC->>PayR: create Payment + PaymentLine
    PayR-->>MC: Payment
    MC-->>Reg: Membership
  end
  Reg-->>UI: success(person, user?, membership?)
```

> **Inscription web** : les flux qui ne passent pas par `People::Register` créent tout de même un couple `User` + `Person` via le callback `User` (personne minimale), puis enrichissement CRM au fil du temps.

---

## 5. Documents liés

- [glossary.md](glossary.md) — vocabulaire canonique.
- [payments.md](payments.md) — détail Payment / PaymentLine / Donation.
- [domain/business_logic.md](domain/business_logic.md) — règles métier complètes.
- [architecture/services.md](architecture/services.md) — services `People::*` et orchestrateurs (`Register`, `AccountActivator`, paiements).
