# Logique métier — Le Circographe

> **Statut** : stable
> **Public cible** : contributeur, métier
> **Dernière vérification** : 2026-12-01 (réécrit d'après le code ; plan d'activation 2025, changelog et correspondance des anciens services retirés — historique git)
> **Sources de vérité** : `app/models/`, `app/services/people/`, `app/services/front_desk/`, `db/seeds/membership_types.rb`, `db/seeds/contribution_formulas.rb`.

Règles métier **en vigueur**, par domaine. Les flux pas à pas sont dans [`happy_path_flows.md`](happy_path_flows.md), les droits dans [`role_permissions.md`](role_permissions.md), le vocabulaire dans [`../glossary.md`](../glossary.md). Une règle non listée ici n'est pas une règle : elle se décide d'abord, puis s'écrit ici.

Classification des zones (Zone 1 stable et testée, Zone 2 en cours, Zone 3 future) : [`../architecture/models.md`](../architecture/models.md#3-classification-par-zones).

---

## 1. Person / User

- **Person** = fiche CRM (identité, historique financier, soft delete `SoftDeletable`). **User** = compte web, toujours lié à une Person (`belongs_to :person`, NOT NULL). Une Person peut exister sans User, jamais l'inverse.
- Création : `People::Register` orchestre Person + User + adhésion optionnelle ; `People::PersonCreator` seul pour une fiche (admin, comptoir, inscription publique `Web::Signup`, qui ne modifie jamais une fiche existante). Fusion : `People::AccountMerger`.
- **Créer une fiche depuis l'admin** (liste ou accueil, `Admin::NewPersonRules`) : nom et prénom obligatoires ; date de naissance, email et téléphone facultatifs. Refusé si une fiche a déjà le même nom (sans accents ni casse) et la même date de naissance ; si le nom est déjà pris et qu'une des deux dates manque, le formulaire nomme la fiche existante et demande de confirmer que c'est une autre personne (`confirm_namesake`). À l'accueil, le lien d'activation ne part pas sans date de naissance : la personne est peut-être mineure.
- **Email et téléphone uniques par fiche** : un enfant ne reprend pas ceux du parent (le parent est son contact d'urgence).
- **Mineur** : `Person.minor_birth_date?` (moins de 18 ans) ; sans date de naissance, case « Mineur » cochée par l'équipe (`is_minor`). Un mineur est éligible d'office au tarif réduit (motif « Mineur »).
- **Tarif réduit** : `reduced_rate_eligible` + motif parmi `Person::REDUCED_RATE_REASONS` (RSA, Mineur, handicap, étudiant, Autre — justificatif requis pour « Autre »). Il ouvre l'accès aux types et formules dont le tarif demande un motif (`requires_reason?`).
- **Fermeture de compte** : `User#archive!` (réversible : `deleted`/`deleted_at`, sessions détruites ; restauration super_admin). Interdite au staff. Archivage d'une Person : `Accounts::Deleter`, bloqué s'il existe des données financières (sauf super_admin). Aucune anonymisation des PII aujourd'hui (voir `internal/todo.md`).
- Rôles : `super_admin`, `admin`, `volunteer`, `no_role` ; ce qu'ils peuvent faire vient du catalogue `Permissions` (`User#can?`).
- Email de bienvenue : `User#welcome_send` à la création de compte (pas pour `no_role`) ; les seeds passent `send_welcome_email: false`.
- **Activation du compte** : une fiche sans compte reçoit un lien signé (7 jours, usage unique, invalidé si l'email change) ; le `User` est créé au clic avec l'email de la fiche et le consentement horodaté (`terms_accepted_at`, `privacy_accepted_at`). Flux : [`happy_path_flows.md`](happy_path_flows.md) §9. Lien « mot de passe oublié » : 1 h ; lien de l'email de bienvenue d'un compte créé par l'équipe : 7 jours. Règles de mot de passe et de session : même section.

## 2. Adhésion (Membership)

- **Catalogue** : adhésions, tarifs et prix se créent sur la page « Tarifs » (`/admin/hubs/memberships`). Une adhésion n'a qu'un prix en vigueur par tarif. Ce qu'elle permet (entraînements) et la règle d'un tarif (motif) ne changent plus dès qu'un prix existe. Les lignes fournies avec le site se renomment, mais ne se suppriment pas.
- **Types** (versionnés, seeds) : Basique 1 €, Cirque tarif plein 10 €, Cirque tarif réduit 7 €. Chaque type est un prix : une `MembershipCategory` (ce que l'adhésion permet) × un `Rate` (tarif) × une version. Le code demande `opens_training?`, `visits_training?` (venir en visite, sans cotisation), `sold_at_events?` ou `requires_reason?`, jamais un nom. Les anciennes colonnes `category` et `rate_kind` ne sont plus lues ; elles partent dans la version suivante.
- **Durée** : 1 an (`started_at` → `ended_at`). Statuts `pending` / `active` / `inactive` / `expired`. « En cours » = `active` **et** dates couvrant aujourd'hui (aucun job ne passe le statut à `expired`).
- **Pas de chevauchement** de deux adhésions actives (validation).
- **Achat** : une seule règle pour tous les écrans, `Person#membership_purchase_kind`, appliquée par `People::MembershipSale` (à l'accueil, seul endroit où l'on vend) :
  - `:new` — aucune adhésion en cours, démarre aujourd'hui ;
  - `:upgrade` — vers une catégorie de rang supérieur (Basique → Cirque), immédiat, **plein tarif** du nouveau type (pas de prorata) ;
  - `:renewal` — l'adhésion en cours expire dans les 30 jours : nouvelle adhésion au lendemain de sa fin, une seule fois (`Person#membership_renewal_date`) ;
  - `nil` — déjà couverte, rien à vendre. Cirque → Basique et même type : interdits.
- **Conditions** (`People::MembershipRequirements`, vérifiées à la vente sur tous les écrans) : nom et prénom suffisent pour une Basique ; une adhésion qui ouvre la pratique (Cirque) demande la date de naissance (`needs_birth_date?`) et, pour un mineur, un contact d'urgence (nom et téléphone). Une fiche incomplète se complète pendant la vente ; une information existante n'est jamais remplacée.
- **Paiement** : toute adhésion vendue produit une `PaymentLine` (`People::MembershipCreator`, `People::MembershipUpgrader`).

## 3. Numéro d'adhérent

- Format `YYTNNN` : année où l'adhésion commence sur 2 chiffres (pas celle de la vente : un renouvellement payé en décembre pour janvier porte la nouvelle année), `U` (Basique) ou `C` (Cirque), séquence sur 3 chiffres (4 ou 5 au-delà de 999). Unique, vérifié contre les fiches **et** l'historique.
- `MemberNumbers` : `.assign` (première adhésion), `.reissue!` (chaque reprise d'adhésion : nouveau numéro), `.generate`, `.parse`, `.valid_format?` ; règles de format dans `MemberNumbers::Policy`.
- Un passage Basique ↔ Cirque change la lettre, donc le numéro. Tout changement est tracé dans `MemberNumberHistory` (l'ancien numéro est clos, reconstitué s'il n'avait pas d'entrée).

- **Forfait de groupe** (`GroupOffer`, page « Tarifs ») : un prix total pour un nombre exact d'adhésions d'une même catégorie, prises dans le même passage. Chacun garde sa propre adhésion, au tarif choisi ; `FrontDesk::Checkout` partage le prix entre les lignes au centime près. 1 € minimum par personne. L'accueil le propose quand le panier a le bon nombre et qu'il fait payer moins. Sans effet sur une vente offerte. Le paiement garde le forfait (`payments.group_offer_id`).

## 4. Formule de cotisation (ContributionFormula) et cotisation (Contribution)

- **Formules** (versionnées, rattachées à un type Cirque) : Journée 4 €, Trimestriel 60 €, Annuel 120 €, Carnet de 10 (Pack 10) 30 €. Prix en centimes ; un changement de prix passe par `create_price_change!` (jamais de mutation d'une version déjà vendue), archivage par `archive!`.
- **Disponibilité** : `Person#contribution_purchase_kind` dit ce qu'on peut vendre ; l'adhésion Cirque en cours est vérifiée à la vente (elle peut être achetée dans le même passage). Formules aux deux tarifs : le réduit se déclare en vendant.
- **Ce que donne une formule** (`ContributionTerms`) : durée, séances et prêt, choisis librement à la création, jamais modifiés ensuite. 1 jour = le jour même ; sinon de date à date (un mois pris le 12 va jusqu'au 12). Formules d'origine : Journée (le jour même, 1 séance), Trimestriel (90 jours), Annuel (1 an), Carnet de 10 (sans expiration, prêtable). Une formule a toujours une durée, un nombre de séances, ou les deux.
- **Une seule cotisation active et utilisable** par personne : en acheter une autre passe par l'upgrade.
- **Utilisation** (`Contribution#can_use?`) : statut actif, séances restantes si limitées, non expirée, **adhésion Cirque en cours**. Le pointage décompte une séance si elles sont comptées.
- **Prêt de carnet** : un carnet prêtable, en cours, avec des séances, peut couvrir la présence d'une autre personne, si celle-ci a une adhésion Cirque en cours (`#lendable_to?`).
- **Upgrade** (`People::ContributionUpgrader`) : vers une formule illimitée, plus longue si l'actuelle est déjà illimitée (`ContributionFormula#upgradable_to?`) ; jamais depuis une séance unique. Donc Pack 10 → Trimestre/Annuel, Trimestre → Annuel. La nouvelle formule se paie **plein tarif, sans prorata** (décision 2026-08-19). Le carnet est suspendu (séances conservées) et réactivé à l'expiration de la nouvelle cotisation, s'il est encore valable (`SuspendedPacksReturnJob`, chaque nuit).

## 5. Paiement (Payment)

- **Moyens** : espèces, carte, chèque, virement, offert. **Statuts** : `success`, `pending`, `cancel`. Aucun prestataire en ligne intégré aujourd'hui (HelloAsso à cadrer, voir `internal/todo.md`).
- **Offert** : motif obligatoire (`People::OfferPolicy`). Une adhésion (ou le passage en Cirque) : toute personne qui vend (`memberships.offer`, bénévoles compris) ; une cotisation, un don ou un paiement direct : `items.offer` (admin).
- **Lignes** : un paiement a une ou plusieurs `PaymentLine` (`Membership`, `MembershipUpgrade`, `Contribution`, `ContributionFormula`, `MembershipType`, `Donation`). Le paiement porte le **payeur**, chaque ligne son **bénéficiaire** (`person_id`). Somme des lignes = total.
- **Enregistrement** : toujours par `People::PaymentRecorder` (directement ou via les services d'achat), avec `recorded_by` et un `PaymentAuditLog`.
- **Annulation** : `People::PaymentCanceller` passe le paiement à `cancel` et arrête ce qu'il avait payé et qui est encore actif, adhésion ou cotisation (`People::PaymentCoverage`, statut `inactive`) ; un Pack 10 déjà épuisé reste `consumed`. Si elles en remplaçaient une autre (passage en Cirque, formule plus longue), l'ancienne est rendue, sauf conflit. Les présences restent. Restaurer le paiement (`People::PaymentRestorer`) refait le chemin inverse, refusé en cas de conflit. Conflit : une autre adhésion active sur les mêmes dates, ou une autre cotisation utilisable. Pas de suppression (`hard_delete!` réservé aux usages techniques).
- **Don** : ligne `Donation` (seule ou dans un passage) ; reçu de don (non fiscal) via `People::DonationReceiptIssuer`.
- **RGPD** : `Payment#anonymize!` garde montants et dates, efface l'identité (`original_person_identifier` haché, `anonymized_at`).

## 6. Passage au comptoir

Un passage = **un paiement** (payeur) avec une ligne par article (bénéficiaire), puis le pointage : `FrontDesk::Checkout`. Tout ou rien ; le pointage n'annule jamais la vente. Sans rien à régler, le passage se résume au pointage, sans paiement. Règles détaillées (D1–D10) : [`happy_path_flows.md`](happy_path_flows.md) §8.

**Accueil d'un événement** (`/admin/events/:id/front_desk`) : même passage, autre contexte (`FrontDesk::EventVisit` au lieu de `TrainingVisit`). Un adhérent en cours, Cirque compris, est seulement pointé, sans séance décomptée ; les autres prennent l'adhésion Basique d'un an. Ni Cirque ni cotisation.

## 7. Présence (Attendance)

- **Un entraînement par personne et par jour**, et une présence par liste et par jour pour un événement ou une réunion (index uniques).
- Un événement a une seule liste (`Event#attendance_list!`, créée au premier pointage) ; supprimer l'événement garde la liste.
- Entraînement libre : liste d'émargement « training » du jour créée à la demande au premier pointage (`AttendanceLists::DailyGenerator`), **tous les jours, lundi compris** (décision 2026-12-01).
- `Attendances::CheckIn` choisit la cotisation utilisable (ou celle passée, y compris un carnet prêté) et délègue à `Attendances::Creator` ; `Attendances::Remover` supprime la présence et recrédite la séance.

## 8. Événements, CMS, newsletter

- **Événements** : catégorie, statut `draft` / `published` (seul critère de visibilité publique), début/fin, accroche + description riche, image WebP, tarifs (vide = gratuit), jauge indicative, lien de réservation externe en https (HelloAsso). Intérêt par compte web (unicité compte + événement). Gestion : `Admin::EventsController`, permission `events.manage` (bénévoles compris).
- **Blog** : articles et tags (`Blog`, `Tag`, `TagBlog`), gérés par `blog.manage`. Brouillon tant que `published_at` est vide ; l'interrupteur `blog` masque tout le blog.
- **Newsletter** : table `newsletter_subscribers` indépendante de Person (inscription sans compte), rattachée à la Person de même email ; source tracée (web, admin, import, seed) ; `People::NewsletterSignup`, désinscription par lien.

## 9. Activation du compte

Une Person sans compte web reçoit le lien « Activer mon espace » (`People::AccountInviter`) : depuis sa fiche (bouton « Inviter », permission `accounts.invite`, bénévoles compris), au comptoir (case cochée par défaut, adultes avec email), après l'inscription publique ou en le demandant depuis la page de connexion. Le dernier envoi est horodaté (`account_invitation_sent_at`). Le `User` n'est créé qu'au clic (`People::AccountActivator`). Un compte sans consentement horodaté, ou qui a accepté avant la dernière version d'un texte, l'accepte à sa page suivante (`/consent`, `User#consent_required?`). Les dates des textes sont dans `LegalTexts` : `updated_on` (affichée sur la page, à avancer à chaque modification) et `consent_since` (à avancer seulement pour un changement qu'il faut faire accepter de nouveau ; décision du 2026-12-14, pas d'email). Les réclamations de compte (`AccountClaim`) sont retirées. Flux : [`happy_path_flows.md`](happy_path_flows.md) §9.

---

## Pistes non tranchées

Gardées une seule fois ici, détaillées dans [`../internal/todo.md`](../internal/todo.md) : anonymisation RGPD des fiches, billetterie HelloAsso, paiement en plusieurs fois / partage d'un passage entre deux moyens, adhésions familiales, connexion OAuth.
