# Lexique Métier — Le Circographe

> **Statut** : stable (canonique)
> **Public cible** : contributeur, métier
> **Dernière vérification** : 2026-12-22
> **Sources de vérité** : `app/models/*.rb`, `db/schema.rb`.

> **Source de vérité unique** pour le vocabulaire du domaine. Toute nouvelle PR (code, doc, UI, tests) doit utiliser ce vocabulaire. Les termes listés en section « Termes interdits » sont rejetés en revue.

---

## 1. Lexique canonique

### 1.1 Personnes et comptes

#### Personne — `Person`
- **Définition** : entité CRM unique. Source de vérité pour l'identité (nom, email, téléphone, adresse) et pour tout l'historique financier (adhésions, cotisations, paiements, dons). Soft-delete via `Person#archive!` (concern `SoftDeletable`) avec garde-fou `has_financial_data?`.
- **Cycle de vie** : créée à la première interaction (inscription web, papier, paiement IRL). Persiste même quand le compte web est supprimé.
- **Usage correct** :
  - « Créer une personne via `People::PersonCreator` ».
  - « La personne `Person#full_name` a payé son adhésion en cash ».
- **À éviter** :
  - « Créer un utilisateur sans compte web » → utiliser « créer une personne ».
  - Confondre `Person` avec `User`.

#### Compte web — `User`
- **Définition** : compte d'authentification web (email, mot de passe, rôle système). **Chaque `User` est obligatoirement relié à une `Person`** (`belongs_to :person`, `person_id` NOT NULL) ; une `Person` peut exister **sans** `User` (adhésion papier, mineurs, etc.). Tous les attributs de profil (`full_name`, `phone`…) sont délégués vers `Person`.
- **Cycle de vie** : créé via `People::UserAccountCreator` ou callback sur `User` (personne minimale) puis enrichissement CRM ; compte d'une fiche existante via `People::AccountActivator`. La suppression du compte (`User#destroy`) coupe l'accès web mais laisse intact le `Person` et son historique (tant que les flux RGPD ne désactivent pas autrement).
- **Usage correct** :
  - « Cette personne n'a pas encore de compte web ».
  - « Le compte web a été archivé, la fiche personne reste active ».
- **À éviter** :
  - « Utilisateur » employé pour désigner la fiche métier (utiliser « personne »).
  - Considérer `User` comme la source de vérité.

#### Membre, adhérent, non adhérent
- **Membre** : toute personne qui a une fiche au Circo (`Person`), adhérente ou non. C'est le sens de la page « Membres » de l'administration et du bouton « Nouveau membre ».
- **Adhérent** : membre dont l'adhésion est **en cours** : statut `active` **et** aujourd'hui entre `started_at` et `ended_at` (`Membership.ongoing`, `Person.with_active_membership`, `Person#has_active_membership?`). C'est le sens juridique (loi 1901) : base des stats d'adhérents et de l'AG.
- **Non adhérent** : tout autre membre (`Person.without_active_membership`).
- **Statut d'adhésion** (`Person#membership_status`, badge) :

  | Statut | Code | Condition |
  | --- | --- | --- |
  | Adhérent | `:ongoing` | adhésion en cours |
  | Expire bientôt | `:expiring_soon` | en cours, se termine dans `Membership::EXPIRING_WINDOW` (30 jours) |
  | Expirée | `:expired` | non adhérent dont la dernière adhésion est arrivée à son terme |
  | Annulée | `:cancelled` | non adhérent dont la dernière adhésion a été arrêtée par l'équipe avant sa date de fin (statut `inactive`, `ended_at` à venir) |
  | Jamais adhéré | `:none` | aucune adhésion (`Person.without_membership`) |

  Le filtre de la liste « Expirée » (`Person.with_expired_membership`) regroupe « Expirée » et « Annulée » : tout non adhérent ayant déjà eu une adhésion.

- **Badge de la fiche** (`MembershipTypeBadgeComponent`) : « Adhérent », suivi du nom de la catégorie quand ce n'est pas l'adhésion de base (« Adhérent Cirque »). Lu sur la catégorie, jamais sur le nom libre du type.

- **À éviter** :
  - Déduire « adhérent » du seul statut `active` en base : aucun job ne le repasse à `expired` à la date de fin. Toujours passer par `Membership.ongoing`.
  - « Adhérent » pour parler de n'importe quelle fiche (« Nouvel adhérent » pour une création de fiche).

---

### 1.2 Adhésion

#### Adhésion — `Membership`
- **Définition** : contrat annuel donnant à une `Person` le statut de membre de l'association, lié à un `MembershipType` (Basic / Cirque Plein / Cirque Réduit). Statuts : `pending → active → inactive → expired`. Dans le code actuel, `pending` n'est jamais posé : une adhésion naît `active` à la vente. Une seule adhésion active par personne (validation d'overlap).
- **Cycle de vie** : créée via `People::MembershipCreator`, upgrade via `People::MembershipUpgrader` (plein tarif du nouveau type, pas de prorata), renouvellement via `People::MembershipCreator` + `MemberNumbers.reissue!` (nouveau numéro d'adhérent annuel).
- **Usage correct** :
  - « Adhésion Cirque Tarif Réduit active jusqu'au 31/12/2026 ».
  - « Upgrade Basic → Circus : 7 € (plein tarif Cirque Réduit) ».
- **À éviter** :
  - « Abonnement » pour parler d'une adhésion.
  - Confondre adhésion (statut associatif annuel) et cotisation (accès cirque).

#### Type d'adhésion — `MembershipType`
- **Définition** : catalogue versionné des tarifs d'adhésion (`category: :basic | :circus | :event`). Versionnage via `version`, `effective_from`, `effective_until`.
- **Usage correct** :
  - « Le `MembershipType` Cirque Tarif Réduit est à 7 € depuis le 01/01/2026 ».
- **À éviter** :
  - « Article d'adhésion » (concept introduit dans certains seeds, non canonique).

---

### 1.3 Cotisation (accès cirque)

#### Catégorie d'adhésion — `MembershipCategory`
- **Définition** : une adhésion du catalogue (Basique, Cirque…) et ce qu'elle permet : ouvrir les entraînements, y venir en visite sans cotisation, être vendue aux événements. Son rang dit vers quelle adhésion on peut passer. Chaque prix est un `MembershipType` : catégorie × tarif × version.

#### Tarif — `Rate`
- **Définition** : plein, réduit… commun aux adhésions et aux cotisations. Un tarif peut demander un motif, enregistré sur la fiche.

#### Forfait de groupe — `GroupOffer`
- **Définition** : prix total pour plusieurs adhésions prises ensemble (« Famille de 4 : 30 € »). Versionné comme les autres prix. Ce n'est pas une adhésion collective : chacun a la sienne.
- **À ne pas confondre** avec un tarif « Famille » (`Rate`), qui est un prix par personne.

#### Formule de cotisation — `ContributionFormula`
- **Définition** : catalogue versionné des formules d'accès cirque, créées librement par un admin : une **durée** (`duration_value` + `duration_unit` : jours, mois, années ; vide = sans expiration), un **nombre de séances** (`sessions_count` ; vide = illimité), **prêtable** ou non (`lendable`). Un **carnet** est une formule d'au moins 2 séances (`pack?`). Les quatre formules d'origine (Journée, Trimestriel, Annuel, Pack 10) sont `ContributionTerms::PRESETS`. Versionnage identique à `MembershipType`.
- **Disponibilité** : `Person#contribution_purchase_kind(formula)` dit si elle peut être vendue ; une adhésion Cirque en cours est exigée à la vente.
- **Usage correct** :
  - « La formule Pack 10 coûte 30 € et donne 10 séances ».
  - « Trois formules sont actives : Journée (4 €), Trimestre (60 €), Annuel (120 €) ».
- **À éviter** :
  - « Plan d'abonnement » → utiliser « formule de cotisation ».
  - `SubscriptionPlan` dans la nouvelle documentation, sauf historique de migration.
  - « Article de cotisation » (concept seed non canonique).

#### Cotisation — `Contribution`
- **Définition** : instance achetée par une `Person`, dérivée d'une `ContributionFormula`. Matérialise le droit d'accès cirque effectivement payé.
  - À séances : `sessions_remaining` démarre à `sessions_count`. Illimitée : `sessions_remaining = nil`.
  - Avec durée : expire le soir du dernier jour, de date à date. Sans durée : `expires_at = nil` (Pack 10) — décision du 2026-12-22 : un Pack 10 n'expire jamais ; une date saisie ou importée sur une formule sans durée est retirée à l'enregistrement.
  - Day : usage unique, `sessions_remaining` vaut `1` puis `0`, expiration à la fin du jour d'achat.
- **Cycle de vie** : créée via `People::ContributionCreator`. Suspension automatique si l'adhésion Cirque expire ; réactivation à la souscription d'une nouvelle adhésion active.
- **Règles d'upgrade** :
  - Carnet → formule illimitée : carnet suspendu (séances conservées), nouvelle cotisation au plein tarif, **pas de prorata**.
  - Illimitée → illimitée plus longue : nouvelle cotisation au plein tarif, **pas de prorata** (décision 2026-08-19).
  - Séance unique (Journée) : non upgradable.
- **Usage correct** :
  - « La cotisation Pack 10 d'Alice a 7 séances restantes ».
  - « Bob a une cotisation Annuelle qui expire le 15/06/2027 ».
- **À éviter** :
  - `BookOfEntry` dans la nouvelle documentation, sauf historique de migration.
  - « Carnet » pour une cotisation illimitée : le mot désigne une formule à plusieurs séances.
  - « Subscription » (anglicisme commercial — cf. § 1.7).
  - « Abonnement » (terme commercial inadapté à une asso loi 1901).

---

### 1.4 Paiements et dons

#### Paiement — `Payment`
- **Définition** : transaction financière unique regroupant **une ou plusieurs** `PaymentLine`. Méthodes : `:cash`, `:card`, `:cheque`, `:transfer`, `:offered`. Statuts : `:pending → :success | :cancel`. Anonymisation RGPD via `Payment#anonymize!`.
- **Usage correct** :
  - « Paiement de 17 € : 7 € adhésion + 10 € cotisation ».
  - « Paiement offert (`:offered`) avec `offer_reason` obligatoire ».

#### Ligne de paiement — `PaymentLine`
- **Définition** : ligne polymorphique d'un paiement. Référence un item via `item_type` + `item_id`.
- **Valeurs canoniques de `item_type`** :
  - `"Membership"` → adhésion créée par ce paiement.
  - `"MembershipType"` → renouvellement / achat sur le catalogue.
  - `"ContributionFormula"` → achat d'une cotisation.
  - `"Contribution"` → cotisation existante.
  - `"Donation"` → don. Les nouvelles lignes utilisent `"Donation"` ; vérifier les données historiques `item_type: "Payment"` avant suppression de compatibilité.
- **Invariant** : la somme des lignes = `payment.total_cents`.
- **À éviter** :
  - `item_type: "Payment"` pour un don dans toute nouvelle documentation ou code (utiliser `"Donation"`).

#### Don — `Donation`
- **Définition** : paiement volontaire sans contrepartie, conservé pour reçu fiscal éventuel.
- **Représentation actuelle** : `PaymentLine` avec `item_type: "Donation"` (création via `People::PaymentRecorder`).
- **À vérifier** : présence éventuelle de lignes historiques `item_type: "Payment"` en production — voir [payments.md](payments.md).

#### Reçu de don — `DonationReceipt`
- **Définition** : métadonnées du reçu fiscal (numéro, date d'émission, émetteur) associées à une `PaymentLine` de don. Émis via `People::DonationReceiptIssuer` — voir [payments.md §4.4](payments.md#44-reçu-fiscal--métadonnées-donationreceipt).
- **À éviter** : confondre avec le futur document PDF/CERFA (non implémenté) ou l'action admin de génération/réenvoi (non implémentée).
- **Usage correct** :
  - « Don de 5 € lors d'une adhésion ».
  - « Le paiement contient deux lignes : adhésion + don ».
- **À éviter** :
  - Confondre un don avec une cotisation ou une adhésion.
  - Représenter un nouveau don avec `item_type: "Payment"`.

---

### 1.5 Présences et événements

#### Présence — `Attendance`
- **Définition** : trace de présence d'une `Person` (entraînement libre quotidien, listes de présence). Ne pas confondre avec l'**intérêt pour un événement** (`EventInterest`), qui n'est pas une présence.
- **Règles** :
  - Unicité `person_id + date`. Décrémente la cotisation utilisée (`Contribution#use_session!`) si applicable.
  - Auteur du pointage : `Attendance#recorded_by` (colonne `user_id`), rempli depuis le 2026-12-22 ; vide pour les présences antérieures et importées.
  - Lien vers `Event` par sa liste (`AttendanceList#event`).

#### Liste de présence — `AttendanceList`
- **Statut** (décision du 2026-12-22) : seule une liste `open` accepte un pointage ; `close` ou `archived` le refuse jusqu'à sa réouverture (`Attendances::Creator`).
- **Définition** : conteneur d'`Attendance` pour un jour ou un événement. Statuts : `:open`, `:close`, `:archived`. La liste « training » quotidienne est créée par `AttendanceLists::DailyGenerator`, tous les jours y compris le lundi ; celle d'un événement par `Event#attendance_list!` (une par événement).

#### Événement — `Event`
- **Définition** : événement organisé (spectacle, atelier, bénévolat, autre) : accroche, description riche, image, début/fin, lieu, tarifs (plein, réduit ; vide = gratuit), jauge indicative.
- **Réservation** : externe, via `ticketing_url` (HelloAsso ou autre) ; aucune inscription stockée chez nous.

#### Intérêt pour un événement — `EventInterest`
- **Définition** : « like » posé par un compte web (`User`) via le bouton « Je suis intéressé ». Simple compteur affiché sur l'événement, unique par `user_id + event_id`.
- **Indépendant** de toute autre logique métier : ni présence, ni inscription, ni cotisation.

#### Temps d’accueil en création
- **Définition** : accueil d’un projet créatif au sein du lieu (cirque, arts graphiques, etc.), à distinguer de l’adhésion ou de la cotisation cirque.
- **Usage correct** : tout libellé public (pages Contact, FAQ, Adhérer, partenaires) utilise cette formulation.
- **Code / formulaire de contact** : valeur de catégorie **`creative_hosting`** ; le slug legacy **`residence`** est encore accepté et normalisé vers `creative_hosting`. Boîte mail : `CONTACT_EMAIL_CREATIVE_HOSTING`, avec repli sur **`CONTACT_EMAIL_RESIDENCE`** si la nouvelle variable n’est pas définie.
- **À éviter** : « résidence » pour désigner ce dispositif (terme legacy en communication).

---

### 1.6 Newsletter

#### Abonné newsletter — `NewsletterSubscriber`
- **Définition** : table dédiée, **indépendante** de `Person`. Une entrée newsletter peut exister sans `Person`. Liaison automatique si l'email correspond à une `Person`.
- **Usage correct** :
  - « S'inscrire à la newsletter via `People::NewsletterSignup` ».
- **Note importante** : dans le contexte newsletter, le terme anglais **« subscription / unsubscription » est légitime** (sens mailing). Ne pas le remplacer par « cotisation » dans ce contexte.

---

### 1.7 Termes explicitement interdits

| Terme à proscrire | Terme cible | Raison |
| --- | --- | --- |
| `subscription` (sens cotisation cirque) | `contribution` | Ambiguïté avec abonnement Stripe / abonnement mailing. Inadapté à une asso 1901. |
| `SubscriptionPlan` (en doc) | `ContributionFormula` | Nom legacy ; en doc on préfère le nom canonique avec alias entre parenthèses si nécessaire. |
| `book_of_entry`, `BookOfEntry` (en doc) | `contribution`, `Contribution` | Legacy : ne désigne plus que les Pack 10, mais conceptuellement c'est l'instance d'une cotisation. |
| `abonnement` | `cotisation` | Terme commercial inadapté. |
| `web_visitor` (rôle) | `no_role` (« Aucun rôle ») | Le rôle est une fonction staff : `web_visitor` désignait l'absence de rôle. Valeur entière `3` inchangée en base. |
| `inferior_rights` | `subordinate_roles` | Logique inversée trompeuse (ne lit pas comme « rôles subordonnés »). |
| `item_type: "Payment"` (pour un don) | `item_type: "Donation"` | Hack polymorphique masquant la nature du don. |
| « article d'adhésion » / « article de cotisation » | « type d'adhésion » / « formule de cotisation » | Concept non canonique introduit dans les seeds. |
| `UserMembership` | `Membership` (lié à `Person`) | Modèle déprécié — adhésion appartient à `Person`, pas `User`. |
| « carnet d'entrées » (sauf Pack 10) | « cotisation » | Le carnet est un sous-type, pas le concept général. |

> Le terme **`subscription`** dans le contexte **newsletter** (mailing) est **conservé** : il s'agit du vocabulaire technique standard du domaine emailing.

---

## 2. Glossaire récapitulatif (FR ↔ EN code)

| Terme français | Terme anglais (code) | Statut | Note |
| --- | --- | --- | --- |
| Personne | `Person` | canonique | source de vérité CRM |
| Compte web | `User` | canonique | optionnel **pour une Person** (pas toujours de compte) ; **obligatoire pour un User** (toujours une Person liée) |
| Membre | `Person` | canonique | toute fiche, adhérente ou non |
| Adhérent / non adhérent | `Person.with_active_membership` / `.without_active_membership` | canonique | d'après `Membership.ongoing` (statut **et** dates) |
| Adhésion | `Membership` | canonique | annuel |
| Type d'adhésion | `MembershipType` | canonique | catalogue versionné |
| Catégorie d'adhésion | `MembershipCategory` | canonique | ce que l'adhésion permet |
| Tarif | `Rate` | canonique | plein, réduit… |
| Cotisation | `Contribution` | canonique | instance achetée |
| Formule de cotisation | `ContributionFormula` | canonique | catalogue versionné |
| Paiement | `Payment` | canonique | transaction multi-lignes |
| Ligne de paiement | `PaymentLine` | canonique | polymorphique |
| Don | `Donation` | **cible** (legacy : `item_type: "Payment"`) | reçu fiscal |
| Présence | `Attendance` | canonique | entraînement / événement |
| Liste de présence | `AttendanceList` | canonique | quotidienne ou événement |
| Événement | `Event` | canonique | likes via `EventInterest` |
| Temps d’accueil en création | formulaire contact : `creative_hosting` (`residence` legacy) | canonique (UI FR) | env : `CONTACT_EMAIL_CREATIVE_HOSTING` (+ fallback `CONTACT_EMAIL_RESIDENCE`) |
| Réservation de la salle | `RoomBooking` | canonique | demande suivie en backoffice, derrière l'interrupteur `room_booking` ; passée sa date de fin, elle est rangée dans « Passées » (`RoomBooking.over`), sans état à poser |
| Intérêt pour un événement | `EventInterest` | canonique | like d'un compte web, `User × Event` unique |
| Réservation événement | `Event#ticketing_url` | canonique | lien externe (HelloAsso), pas de table d'inscription |
| Numéro d'adhérent | `member_number` | canonique | format `25U001` / `25C001` |
| Newsletter | `NewsletterSubscriber` | canonique | table indépendante |

---

## 3. Règles d'usage rapides

1. **Adhésion ≠ cotisation.** L'adhésion est annuelle, donne un statut. La cotisation est un droit d'accès cirque payé séparément (Pack 10, Trimestre, Annuel, Journée).
2. **Une cotisation ne peut exister sans adhésion Cirque active.**
3. **Un don n'est ni une adhésion, ni une cotisation.** C'est une `PaymentLine` à part entière.
4. **`Person` et `User` ne fusionnent jamais implicitement.** Le compte d'une fiche naît du lien d'activation ; toute fusion passe par `People::AccountMerger`.
5. **Newsletter ≠ cotisation.** Le mot anglais « subscription » dans ce contexte est autorisé.
6. **Les anciens noms (`SubscriptionPlan`, `BookOfEntry`, `web_visitor`) ne servent qu'à lire l'historique git.** Le renommage DDD-light est terminé (2026-12) ; la correspondance est dans le tableau 1.7.

---

## 4. Documents liés

- [domain_model.md](domain_model.md) — diagramme du modèle de domaine cible.
- [payments.md](payments.md) — détail Payment / PaymentLine / Donation et dette technique.
- [domain/business_logic.md](domain/business_logic.md) — règles métier détaillées par domaine.
- [architecture/services.md](architecture/services.md) — services et orchestrateurs (`People::*`).
