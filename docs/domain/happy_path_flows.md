# Flux nominaux (Happy-path flows)

> **Statut** : stable
> **Public cible** : contributeur
> **Dernière vérification** : 2026-12-23
> **Sources de vérité** : `app/services/people/`, `app/services/front_desk/`, `app/controllers/admin/`, `app/services/web/`, `app/controllers/account_activations_controller.rb`, `app/controllers/omniauth_callbacks_controller.rb`, `app/controllers/google_accounts_controller.rb`.

Ce document décrit le flux nominal de chaque opération métier principale — les acteurs, les services impliqués et le résultat attendu en cas de succès. Pour la logique d'erreur et les règles d'intégrité, voir [`data_integrity_rules.md`](data_integrity_rules.md).

---

## 1. Enregistrement d'une personne (Register)

**Acteur :** admin  
**Service :** `People::Register`  
**Contrôleur :** `Admin::MembersController#create` (via `Admin::MemberCreationForm`)

### Étapes nominales

1. L'admin remplit le formulaire new user (nom, prénom, email, rôle, adhésion optionnelle).
2. `Admin::MemberCreationForm#call` délègue à `People::Register`.
3. `People::PersonCreator` crée ou met à jour la `Person` (email normalisé).
4. Si `create_web_account: true` → `People::UserAccountCreator` crée le `User` lié à la `Person`.
5. Si `create_membership: true` → `People::MembershipCreator` crée l'adhésion + paiement associé.
6. Redirection vers `admin_member_path(person)` avec notice de succès.

### Invariants

- La `Person` est toujours créée ou retrouvée en premier.
- Aucun `User` ne peut être créé sans `Person` (NOT NULL DB).
- Si une `Person` avec le même email existe déjà, `PersonCreator` la met à jour (pas de doublon).

---

## 2. Inscription web (Web signup)

**Acteur :** visiteur public  
**Service :** `Web::Signup`  
**Contrôleur :** `RegistrationsController#create`

### Étapes nominales

1. Le visiteur saisit prénom, nom, email et, s'il le souhaite, la newsletter.
2. Aucune fiche active avec cet email → `People::PersonCreator` crée la `Person` (email normalisé). Personne n'est inscrit à la newsletter ici : l'email n'est pas encore vérifié.
3. `People::AccountInviter` envoie le lien d'activation, qui retient la case newsletter ; mot de passe, consentement et newsletter (case pré-cochée si elle l'était ici) se donnent ensuite au §9 (l'email est ainsi vérifié). Un seul email part.
4. Redirection vers la page de connexion avec « vérifiez votre boîte mail » (reste affiché jusqu'à ce qu'on le ferme).

### Invariants

- Réponse identique que l'email soit nouveau, déjà sur une fiche ou déjà doté d'un compte (pas d'énumération).
- Une fiche existante n'est **jamais** modifiée depuis ce formulaire anonyme : elle reçoit seulement le lien (si elle n'a pas de compte).
- Aucun `User` n'est créé ici.

---

## 3. Liaison User ↔ Person (Account linking)

Une fiche reçoit son compte par le lien d'activation (§9). Deux fiches de la même personne se fusionnent avec `People::AccountMerger` (admin, écran des doublons). Après une fusion : une seule adhésion en cours aujourd'hui (Cirque avant Basique, puis celle qui finit le plus tard), une seule présence par entraînement (la séance en trop est rendue), et les champs vides de la fiche gardée sont complétés. La fiche qui a un compte en ligne est celle à garder. Une `Person` a au plus un `User`.

---

## 4. Achat d'adhésion, achat et changement de cotisation

Une seule façon de vendre : le **passage à l'accueil** (§8). La fiche d'un membre ouvre l'accueil avec cette personne dans le panier ; les anciennes adresses de vente (`/admin/members/:id/membership/new`, `/admin/contributions/new`) y mènent aussi.

| Vente | Règle | Service |
|---|---|---|
| Adhésion | `Person#membership_purchase_kind` | `People::MembershipSale` → `MembershipCreator` ou `MembershipUpgrader` |
| Cotisation | `Person#contribution_purchase_kind` | `People::ContributionSale` → `ContributionCreator` ou `ContributionUpgrader` |

### Invariants

- Une vente crée toujours un `Payment`, même offerte (0 €).
- Adhésion : Basique → Cirque au plein tarif du nouveau type ; Cirque → Basique interdit ; un numéro d'adhérent est attribué ou réémis (`MemberNumbers`), et affiché à la fin du passage.
- Cotisation : adhésion Cirque en cours obligatoire ; une formule à séances démarre avec `sessions_count` séances.
- Changement de formule : vers une formule illimitée plus longue, jamais depuis une séance unique (`ContributionFormula#upgradable_to?`) ; plein tarif, sans prorata ni crédit (décision 2026-08-19). L'ancienne cotisation est suspendue ; un carnet garde ses séances et redevient actif à la fin de la nouvelle.

---

## 7. Don (Donation)

**Acteur :** bénévole ou admin (`sales.record`)
**Service :** `FrontDesk::Checkout` (voir §8)

### Étapes nominales

1. « Enregistrer un don » sur la fiche ouvre l'accueil avec la personne dans le panier (`/admin/front_desk?person_id=…&donation=1`) ; sa présence n'est pas cochée d'avance.
2. Le bénévole saisit le montant et le mode de paiement.
3. Un `Payment` + une `PaymentLine` avec `item_type: "Donation"` sont créés ; le résumé renvoie au paiement, d'où un admin émet le reçu.

### Invariants

- Le don n'affecte pas le statut d'adhésion.
- `item_type: "Payment"` est obsolète pour les dons — utiliser `"Donation"`.
- `recorded_by_id` toujours requis (audit trail).

---

## 8. Passage au comptoir (Front desk checkout)

**Acteur :** bénévole ou admin (`sales.record`)
**Service :** `FrontDesk::Checkout`
**Écran :** `/admin/front_desk` (`Admin::FrontDesksController`, `Admin::FrontDesk::PeopleController` pour la recherche et les lignes de panier, `Admin::FrontDesk::CheckoutsController` pour l'encaissement) ; lien « Accueil » dans la barre latérale et sur le tableau de bord

Un passage = **un `Payment`** au nom du payeur, **une `PaymentLine` par article** portant son bénéficiaire (`person_id`), puis le pointage du jour. Comportement validé le 2026-12-01 (décisions D1–D10).

### Étapes nominales

1. Le bénévole recherche la ou les personnes (prénom et nom dans n'importe quel ordre, sans accents, numéro d'adhérent, morceau d'email à partir de 3 lettres, ou téléphone à partir de 4 chiffres : `Person.search_by_contact`, appelée par `PersonNameSearch` ; la même recherche sert aux listes adhérents, paiements, présences et rôles), ou crée leur fiche (`Admin::FrontDesk::QuickPersonForm` : prénom, nom ; date de naissance, email et téléphone facultatifs, la date étant exigée à la vente d'une adhésion Cirque ; contact d'urgence prérempli avec le payeur, exigé seulement à la vente d'une adhésion Cirque à un mineur). La fiche créée rejoint directement le panier.
2. Il compose le panier : par personne, une adhésion, une cotisation, la case « présent aujourd'hui » (cochée par défaut) ; un don optionnel pour le payeur. Rien à régler (adhésion et cotisation en cours) : le bouton devient « Enregistrer la présence », et le passage se résume au pointage, **sans `Payment`**.
3. `FrontDesk::Checkout.new(recorded_by:, payer_id:, items:, payment_method:, donation_cents:, donation_payment_method:, offer_reason:).call`, dans une transaction :
   - adhésion selon `Person#membership_purchase_kind` : `:new` (aucune en cours, démarre aujourd'hui), `:upgrade` (Basique → Cirque, immédiat, plein tarif), `:renewal` (expire dans les 30 jours : nouvelle adhésion au lendemain de la fin, nouveau numéro) ; adhésion déjà couverte → refus ;
   - cotisation selon `Person#contribution_purchase_kind` : `:new` (aucune utilisable), `:upgrade` (formule plus longue, remplace celle en cours), sinon refus ; adhésion Cirque en cours requise ;
   - un seul `People::PaymentRecorder` avec toutes les lignes (don compris) ;
   - exception : vente offerte avec un don. Le don est un second paiement, réglé selon `donation_payment_method` (jamais « offert »), pour compter dans l'argent reçu (`Payment.received`).
4. Après validation de la vente : pointage via `Attendances::CheckIn` sur la cotisation utilisable de chaque personne cochée.

### Invariants

- Tout ou rien : un article refusé annule tout le panier (aucun paiement, adhésion ni cotisation créés).
- Un seul mode de paiement par passage (pas de partage espèces + carte). « Offert » avec motif, appliqué à tout le panier : un bénévole offre des adhésions (`memberships.offer`), seul un admin une cotisation (`items.offer`).
- Le payeur est une fiche (adhérente ou non) ; une même personne n'apparaît qu'une fois dans le panier.
- Un passage sans vente où personne n'a pu être pointé est refusé, avec la raison.
- Le pointage n'annule jamais la vente : déjà pointé, sans cotisation utilisable ou en échec → avertissement.
- Un enfant ne reprend ni l'email ni le téléphone du parent (unicité par fiche) : le parent est son contact d'urgence.
- **Tarif réduit** : les deux tarifs sont proposés ; le réduit demande un motif si la fiche n'en a pas (`Person#declare_reduced_rate!`), enregistré avec la vente. Un motif existant n'est jamais remplacé.
- **« Marquer présent » de la fiche** (`Admin::Members::AttendancesController`) : même règle (`FrontDesk::TrainingVisit`), un seul appui, proposé quand il n'y a rien à vendre ni à choisir (`#ready_to_check_in?`). Confirmation demandée seulement si une séance est décomptée.
- **Visite en Basique** : un adhérent Basique (parent, curieux) est pointé à l'entraînement sans cotisation, et rien n'est décompté (`Person#basic_visitor?`, catégorie `visits_training`). Pour s'entraîner, il passe en Cirque et prend une cotisation.
- **Carnet prêté** : une personne sans cotisation utilisable, avec une adhésion Cirque, peut être pointée sur le carnet prêtable de quelqu'un d'autre (`lent_contribution_id`). Carnet inutilisable : avertissement, la vente reste.
- Hors parcours : changement de tarif Cirque en cours d'année.
- **Événement** (`/admin/events/:id/front_desk`, lien sur l'accueil le jour même et dans la liste des événements) : mêmes étapes avec `visit: FrontDesk::EventVisit`. Adhésion Basique présélectionnée pour un non-adhérent, adhérent seulement pointé, motif de gratuité prérempli avec le nom de l'événement, présences dans la liste de l'événement. Ouvert du jour de l'événement à 30 jours après sa fin : une feuille papier saisie plus tard garde la date de l'événement (présence et début d'adhésion).
- Annuler le paiement d'un passage arrête aussi les adhésions et cotisations qu'il avait payées et qui sont encore actives, pour toutes les personnes du panier, et rend ce qu'elles remplaçaient (règle : [`business_logic.md`](business_logic.md) §5). Les présences restent : elles se corrigent à part.

---

## 9. Activation du compte (première connexion)

**Acteur :** personne ayant une fiche (adhérent·e, payeur, inscrit·e au comptoir) sans compte web
**Service :** `People::AccountActivator`
**Contrôleur :** `AccountActivationsController` (`/account_activations/new`, lien « Activer mon espace » de la page de connexion)

Le compte web n'est créé **qu'au clic sur le lien**, envoyé à l'email de la fiche. Décisions L1–L9 du 2026-12-01.

### Étapes nominales

1. Le lien part par `People::AccountInviter` (envoi horodaté dans `account_invitation_sent_at`), depuis :
   - la fiche membre : « Inviter à activer l'espace » / « Renvoyer l'invitation » (`accounts.invite`, bénévoles compris) ;
   - le comptoir : case cochée par défaut dans la fiche rapide (adultes avec email ; un mineur s'invite depuis sa fiche) ;
   - l'inscription publique (§2) ;
   - la page « Activer mon espace » où la personne saisit son email (réponse identique dans tous les cas).
2. Le lien (`Person#generate_token_for(:account_activation)`, 7 jours) ouvre une page qui affiche le prénom et l'email masqué (`l***@exemple.fr`) avec « Ce n'est pas vous ? ».
3. Elle choisit un mot de passe et accepte CGU et politique de confidentialité.
4. `People::AccountActivator` crée, sous verrou de la fiche, un `User` `no_role` avec **l'email de la fiche**, `terms_accepted_at` et `privacy_accepted_at`, puis instrumente `account.activated`.
5. Session ouverte, redirection vers l'espace membre.

### Invariants

- Le lien est lié à **cette** fiche et n'arrive qu'à **son** email : il devient invalide dès qu'un compte existe (usage unique) ou que l'email de la fiche change.
- Fiche archivée, sans email ou déjà dotée d'un compte → lien refusé.
- Le compte reprend l'email de la fiche (unique par fiche) : impossible de rattacher un compte à la fiche de quelqu'un d'autre.
- Consentement horodaté sur le `User`. Un compte sans horodatage (antérieur à l'activation par lien, ou créé par le staff) passe par `/consent` à sa page suivante (GET HTML, staff compris) ; connexion, mot de passe, activation et pages légales restent accessibles. Refus : déconnexion + demande de fermeture par email.
- Espace membre : bannière « Bienvenue » listant les premiers pas manquants (coordonnées, adhésion, `User#welcome_steps`) jusqu'à ce qu'ils soient faits ou que son lien « Adhérer » ait été suivi, ou qu'elle soit masquée (`welcome_dismissed_at`).
- Après connexion (tous parcours, équipe comprise) : retour à la page d'où l'on vient (même site, hors accueil et pages de compte : `SessionsController#remember_page_before_sign_in`) ou à la page demandée avant la connexion ; sinon sa carte de membre (`user_path`). L'équipe n'arrive plus d'office sur le tableau de bord (décision du 2026-12-22).
- Mot de passe oublié : lien valable 1 h, usage unique, mort si l'email de connexion change ; email normalisé, comptes fermés ignorés. Compte créé par l'équipe : lien de l'email de bienvenue valable 7 jours, usage unique.
- Mot de passe : 10 caractères au moins, et hors de la liste des plus fuités (`CommonPassword`, ~9 000 entrées sans casse). Seul un nouveau mot de passe est vérifié.
- Sessions : déconnexion après inactivité, 15 min (admin, super_admin), 30 min (bénévole), 7 jours (adhérent). Nouveau mot de passe : déconnecté partout. Email de connexion changé : l'ancienne adresse est prévenue ; changé par le membre, ses autres appareils sont déconnectés ; changé par l'équipe, le compte est déconnecté partout.

---

## 10. Connexion avec Google

**Acteur :** toute personne qui a, ou veut, un espace en ligne (adhérent·e, staff compris : leurs adresses sont personnelles, parfois Gmail)
**Services :** `Web::GoogleSignIn` (retour de Google), `Web::GoogleAccountCreation` (page de confirmation)
**Contrôleurs :** `OmniauthCallbacksController` (`/auth/google_oauth2/callback`), `GoogleAccountsController` (`/auth/google/confirmation`)
**Interrupteur :** `google_sign_in` (super admin, `/admin/feature_flags`), éteint par défaut ; il faut aussi `GOOGLE_CLIENT_ID` et `GOOGLE_CLIENT_SECRET` sur le serveur.

Google a vérifié la boîte mail (`email_verified`) : l'adresse prouve autant qu'un clic sur le lien d'activation (§9). Le compte garde l'identité Google (`provider` + `uid`, stable), jamais l'email Google, qui peut changer côté Google. Décisions du 2026-12-18.

### Étapes nominales

1. « Continuer avec Google » sur la page de connexion : un POST avec le jeton CSRF part vers Google (`omniauth-rails_csrf_protection`), jamais un lien GET.
2. Retour de Google, dans cet ordre :
   - un compte porte déjà cette identité Google → connexion ;
   - un compte se connecte avec cet email → Google lui est associé, un email le prévient (`UserMailer#google_linked`), connexion ;
   - une fiche porte cet email et n'a pas de compte → page de confirmation ;
   - l'email est inconnu et les inscriptions publiques sont ouvertes → page de confirmation.
3. Page de confirmation : « ton espace sera lié à ta fiche » ou « ton espace sera créé avec l'adresse … », cases CGU et politique de confidentialité. Pour un email inconnu, la page propose aussi « Tu as déjà un espace avec une autre adresse ? Me connecter avec mon mot de passe », qui oublie la réponse de Google.
4. Après acceptation : un `User` `no_role` avec l'email de la fiche (créée si besoin), l'identité Google, `terms_accepted_at` et `privacy_accepted_at`, puis `account.activated` (`via: "google"`). Session ouverte, redirection vers l'espace membre.

### Invariants

- Aucun compte ni aucune fiche n'est créé avant la page de confirmation. La réponse de Google attend dans la session (cookie chiffré) 15 minutes au plus.
- Refusé, avec un message : email non vérifié par Google, compte fermé, fiche archivée, fiche dont le compte se connecte avec une autre adresse, compte déjà associé à une autre identité Google, email inconnu quand les inscriptions publiques sont fermées.
- Une fiche existante reçoit son compte même quand les inscriptions publiques sont fermées, comme avec le lien d'activation.
- Le mot de passe du compte créé par Google est aléatoire et jamais montré : « Mot de passe oublié » en donne un.
- Le staff garde ses déconnexions après inactivité (15 / 30 min), quelle que soit la façon de se connecter.
- Un Google dont l'adresse diffère de celle de l'espace ne crée pas de doublon tant qu'on passe par « me connecter avec mon mot de passe ». Deux fiches qui ont chacune un compte ne se fusionnent pas (`AccountMerger`).

### Points d'entrée (revue du 2026-12-18)

- Pages de connexion et d'inscription : le même bouton (`shared/_google_sign_in_button`), le même retour de Google et la même page de confirmation.
- Paramètres (`GoogleLinksController`, `Web::GoogleLink`) : « Associer mon compte Google » passe par Google puis lie l'identité au compte connecté, même si l'adresse Google diffère ; l'email `google_linked` part. Refusé si le compte a déjà un autre Google, ou si ce Google est sur un autre compte. « Retirer Google » reste possible interrupteur éteint ; le mot de passe reste valable.
- Après « J'ai déjà un espace avec une autre adresse » puis la connexion par mot de passe : une page propose d'associer ce Google (« Associer » ou « Non merci »), 15 minutes au plus. L'adresse de connexion ne change pas.
- Pas de bouton sur « Activer mon espace » : le lien par email reste le chemin de la première connexion depuis le comptoir.

---

## 11. Message de contact et demande de salle

**Acteurs :** visiteur ou compagnie, puis admin (un bénévole ne traite ni l'un ni l'autre)  
**Contrôleurs :** `ContactsController#create`, `Admin::ContactMessagesController`, `Admin::RoomBookingsController`

Règle (2026-12-19) : **on discute dans le Gmail de l'association, on suit et on décide dans l'admin.** Le site n'a pas de messagerie interne : une réponse écrite dans Gmail n'apparaît pas dans l'admin.

### Message de contact

1. Le message est enregistré, puis l'équipe reçoit `[Contact · Sujet] Nom` dans Gmail.
2. L'admin répond depuis Gmail (ou le bouton « Répondre par email », qui l'ouvre avec le même objet).
3. Il marque le message « traité » dans « Messages reçus ».

### Demande de salle (sujet « Temps d'accueil en création », interrupteur `room_booking` allumé)

1. Le message et la `RoomBooking` (`received`) sont enregistrés ensemble. L'équipe reçoit `[Contact · Temps d'accueil en création] Nom`, la compagnie un accusé de réception `[Le Circographe · Salle] …`.
2. La demande compte dans « Réservations de salle » seulement. Son message reste visible dans « Messages reçus », filtre « Tous ».
3. L'équipe discute dans Gmail et ajuste la demande. « En discussion » et « Option » n'envoient aucun email.
4. L'admin passe la demande à « Confirmée », « Refusée » ou « Annulée » : le site prévient la compagnie, avec un mot facultatif. Ne pas annoncer la décision à la main en plus.

### Invariants

- Un mot écrit alors qu'aucun email ne part est signalé à l'admin.
- Interrupteur éteint, les messages liés à une réservation reviennent dans « À traiter » : aucun n'est caché.
