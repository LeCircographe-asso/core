# TODO — Le Circographe

> **Statut** : internal
> **Public cible** : équipe dev
> **Dernière vérification** : 2026-12-23 (production basculée le 2026-12-22, en maintenance ; passe sur l'admin : boutons, recherche, fiche adhérent, coordonnées sur demande)
> **Sources de vérité** : `app/`, historique git, `docs/`.

*Liste des éléments **ouverts** uniquement. Un élément fait est retiré (le commit/PR le trace), pas coché. Dépôt public : jamais de nom, d'email ou d'adresse de membre ici.*

## Now
- [ ] **Scaleway, photos HD (staging)** : clé corrigée par la PR #717 (fusionnée le 2026-12-13) ; reste à vérifier sur staging l'envoi et la suppression d'une photo. Pas de vraies photos avant.
- [ ] **Avant l'ouverture au public** : la production tourne depuis le 2026-12-22 (tag `v0.7.0`), en maintenance, emails coupés. Reste, dans l'ordre : dernière copie staging → production, admins nommés depuis la production, quelques jours d'usage par l'équipe, puis maintenance levée (PR #906, brouillon à ne pas fusionner avant le jour J). Détail : [`production_checklist.md`](../operations/production_checklist.md) §4–§5.
- [ ] **Charge (mesure locale du 2026-12-23, mode développement)** : 50 visiteurs et 30 comptes d'équipe en lecture simultanée, 0 erreur, 0 verrou SQLite, 13 à 20 pages par seconde ; aucune liste en N+1. Non mesuré : écritures simultanées (plusieurs ventes à la même seconde), et la production elle-même (un processus Puma, 3 fils). Avant de monter `WEB_CONCURRENCY` : vérifier Litestream et Solid Queue dans Puma.
- [ ] **Variables GitHub de staging** : `STAGING_MAILER_FROM` et `STAGING_MAIL_REDIRECT_TO` sont des *variables*, donc affichées dans les logs publics des déploiements ; les passer en *secrets*. Changer aussi `STAGING_PASSWORD`, apparu en clair le 2026-11-26.
- [ ] **Numéros d'adhérent** : rattrapage des numéros déjà désynchronisés de leur type (~184/314 en dev le 19/08, à revérifier, dry-run avant toute correction de masse). La correction du type émet désormais un nouveau numéro (#814).

## Parcours utilisateurs (mobile, 2026-12-11)
À dérouler de bout en bout sur un vrai téléphone, un parcours par PR.
- [ ] **Jamais testés sur staging** : changement de formule, packs, 3ᵉ reçu, deux comptes (seule la formule journée existe là-bas).
- [ ] **Rejoués en local le 2026-12-22, pas tous à l'écran** : vus dans un navigateur, vente à la journée avec pointage, carnet prêté, retrait d'une présence, registre fermé puis rouvert par un admin ; couverts par les specs seulement, plusieurs personnes dans un panier, changement de formule, vente offerte avec don, registres d'événement et de réunion. Les tarifs de groupe sont du code préparé, pas une offre en service.
- [ ] Menu mobile ouvert/fermé et hiérarchie des états actifs, sur vrai appareil.
- [ ] Ratio des sliders `about` / `news` / galeries : lesquels méritent un ratio dédié.

## Feuille de route (ordre décidé le 2026-12-01)
3. **Événements** : reste l'API HelloAsso (voir Later) ; supprimer la colonne `events.picture_url` (ignorée depuis le 2026-12-14) une fois ce code déployé sur staging et en production, branche `chore/drop-event-picture-url-later`.
6. **Staging avec vraies données → prod** (S1–S8 ; copie faite le 2026-12-22, à refaire une dernière fois avant que l'équipe travaille en production) : import réel des CSV 2025/2026 sur staging ; historique multi-années (H1, H3, H5 + parcours admin, en cours) ; archive HD de la galerie (#670, répétition staging à faire). Suite et ouverture : [`production_checklist.md`](../operations/production_checklist.md).
7. **Réservation de la salle** : étape 1 faite (`RoomBooking`, derrière l'interrupteur `room_booking`, conflits et jours particuliers). Vue planning faite (semaine). Emails au demandeur faits (accusé de réception, confirmée, refusée, annulée). Reste : envoi vers Google Agenda (accès du compte technique à tester) ; disponibilités publiques si utile. Durée de conservation des demandes à fixer avec le RGPD.

**Audit du site public (2026-12-01), reste** : `gsap-bootstrap.js` non minifié (491 Ko, réglé sur la branche `gsap-explore`, en attente de décision).

**RGPD** (en pause ; décisions proposées R1–R10 le 2026-12-01, non validées) : anonymisation définitive (pas de suppression physique), paiements gardés et `Payment#anonymize!` déclenché, reçus de don conservés 6 ans, compte web supprimé, permission `members.anonymize` (super_admin), motif + auteur dans une table `audit_logs`, à la demande + liste des fiches inactives > 3 ans, export JSON des données d'une personne, politique de confidentialité avec durées concrètes. Ouvert : garder ville/code postal ? qui peut exporter ? conservation des messages de contact (proposé : 2 ans) ? État du code : voir « Flux RGPD » dans Later.

## Sécurité
- [ ] **Suites de l'audit sécurité du 2026-12-14** (envoi direct réservé au personnel, bloc-notes échappé, Permissions-Policy, suppression de liste réservée aux admins, `config.hosts` limité au domaine, `script-src` sans `'unsafe-inline'` : faits) :
  - Prod : secrets à renouveler lors de la réconciliation (voir `production_checklist.md`).
- [ ] **Veille chiffrement 2026 (rapport du 2026-12-14)** : dev et staging sont à jour (bundle-audit et importmap propres, Ruby 4.0.10, bcrypt 3.1.22). La prod (ancien main) : versions et secrets à mettre à jour lors de la réconciliation main ← dev. À faire plus tard :
  - sur le VPS : `uname -r` et mises à jour du noyau (Copy Fail, CVE-2026-31431, exploitée) ; version de kamal-proxy (`docker exec kamal-proxy kamal-proxy --version`, Go ≥ 1.26.10 pour GO-2026-6809) ;
  - image Docker : ajouter `apt-get upgrade` et forcer une image de base récente au build, pour prendre les correctifs OpenSSL (dernier avis : 1er décembre 2026, 3.5.10).
  - post-quantique (avis NSA du 1er décembre 2026) : l'échange de clés hybride X25519MLKEM768 est déjà négocié en TLS 1.3 sur les trois sites (défaut de kamal-proxy, testé le 2026-12-14). Les certificats Let's Encrypt restent classiques (clé publique ECDSA P-256, signés en ECDSA SHA-384 par l'intermédiaire YE2) : rien à faire tant que Let's Encrypt ne propose pas de certificats post-quantiques. Reste à vérifier SSH vers les serveurs avec le noyau (`ssh -v … 2>&1 | grep "kex: algorithm"`, attendu : `mlkem768x25519-sha256` ou `sntrup761x25519-sha512`).
- [ ] **Certificats HTTPS : suivi des durées qui raccourcissent.** Plafond des certificats publics : 200 jours depuis le 15 mars 2026, 100 jours en 2027, 47 jours en 2029. Let's Encrypt passe de 90 à 64 jours le 10 février 2027, puis à 45 jours le 16 février 2028. État au 2026-12-14 : `lecircographe.fr`, `staging.` et `analytics.` ont des certificats Let's Encrypt de 90 jours, renouvelés les 2 au 6 décembre, et le port 80 répond (redirection 301). À vérifier :
  - le renouvellement automatique par kamal-proxy (version installée sur chaque serveur, renouvellement avant l'échéance du 5-6 mars 2027) ;
  - le port 80 ouvert sur les serveurs (pare-feu, validation Let's Encrypt HTTP-01) ;
  - une alerte avant l'expiration d'un certificat (par exemple Uptime Kuma ou un contrôle planifié qui prévient à 14 jours) ;
  - le certificat de `analytics.lecircographe.fr` : même kamal-proxy, mais route ajoutée à la main (`kamal-proxy deploy analytics … --tls`, voir [`analytics.md`](../operations/analytics.md)). Vérifier qu'elle survit à un `kamal proxy reboot` ou une mise à jour de kamal-proxy.
- [ ] Umami : sauvegarde `pg_dump` séparée ; rétention des pageviews ([`analytics.md`](../operations/analytics.md)).

Accès, comptes, sauvegardes et ouverture de la prod : **[`production_checklist.md`](../operations/production_checklist.md)**, document unique, à ne pas dupliquer ici.

## Import membres & historique
- [ ] Import des séances antérieures et des présences (`AttendanceList` / `Attendance` en écriture directe, pas via `Attendances::CheckIn`). Décidé le 2026-12-22 : elles tracent seulement le fait, sans décompter un Pack 10.
- [ ] Import rétroactif des cotisations (le fichier actuel ne couvre que l'adhésion Cirque).

## UI / DRY
- [ ] Routes hors des sept actions REST (une quarantaine sur 338 : `archive`, `change_price`, `restore`, `reorder`, `merge`, `invite_account`…) : les nouvelles sont déjà des ressources ; convertir les anciennes après l'ouverture, sans effet visible.
- [ ] Revue de pertinence du tableau de bord et des autres pages de l'admin (demandée le 2026-12-22, pas commencée) ; trois points admin non tranchés : groupes du menu repliés, tableau de bord sans bloc « à traiter », menu « Technique » presque vide pour un admin.
- [ ] Shells / layouts : une seule autorité de scroll par shell, pas de logique hauteur / overflow dupliquée dans les sous-vues ; ajouter ici les patterns repérés à chaque passe.

## To verify
- [ ] En production : plus aucune `PaymentLine` de don en `item_type: "Payment"` ; plus de `payments.user_id`, présence de `payments.recorded_by_id` ; aucune donnée ou export ne dépend encore de `people.newsletter_subscribed`.
- [ ] Derniers termes legacy du renommage DDD-light (hors « newsletter subscription ») : correspondance dans [`glossary.md`](../glossary.md) §1.7.

## Later
- [ ] Ancien backlog : dire « adhérent » plutôt qu'« utilisateur » dans les textes ; regrouper « Le lieu » et « À propos » (à décider) ; protéger le mot de passe Docker sur le VPS (`docker-credential-pass`).
- [ ] **Galerie, phase 2/3** : modération des photos de profil membres (pas la galerie admin).
- [ ] **Billetterie HelloAsso** : l'API publique ne crée pas de formulaire (double saisie obligatoire : `Event` chez nous + formulaire HelloAsso, liés à la main). Paiement via `POST /v5/organizations/{slug}/checkout-intents` (`metadata` : `event_id`, `person_id`) puis webhook signé HMAC-SHA256, avec idempotence (jusqu'à ~16 essais). Table de réservations propre (`event_id`, `person_id`, `payment_id`, référence HelloAsso) ; en attendant, `Event#ticketing_url`. À lever avant : places restantes non exposées par l'endpoint public ; paiement invité ou compte HelloAsso obligatoire (tester en sandbox). Client HTTP maison (Faraday), pas de gem communautaire.
- [ ] **Flux RGPD d'anonymisation `Person` / `User`** (audité 2026-08-26, rien codé) : la fermeture de compte est un archivage réversible (`User#archive!`) ; `Person#archive!` ne pose que `deleted_at`, aucune donnée personnelle n'est effacée. `Accounts::Deleter` exige `reason` / `deleted_by_id` mais ne les écrit nulle part, et `Admin::MembersController#destroy` passe une raison générique. La politique de confidentialité promet un droit à l'effacement non implémenté. `has_financial_data?` bloque l'archivage (sauf super_admin) sans jamais anonymiser ; `Payment#anonymize!` existe mais n'est jamais appelé. Archivage tracé dans le journal (`person.archived`). Décisions préalables : voir « RGPD » plus haut.
- [ ] **Connexion Google (OAuth)** : flux de rattachement cadré et codé derrière l'interrupteur `google_sign_in` (`happy_path_flows.md` §10, remplace la PR #539). Reste : revoir les parcours ensemble et choisir les points d'entrée (inscription, « Activer mon espace », Paramètres) ; clés `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` sur le compte Google de l'asso (URL de retour dev, staging, prod).
- [ ] **Hub d'événements admin en temps réel** : nouveaux adhérents, paiements, événements en direct sur le dashboard (Turbo Streams + `ActiveSupport::Notifications` ou SolidCable). À cadrer : quels événements, où, rétention.
- [ ] **Turbo Streams** : sur les formulaires d'édition (ex. `users/_coordinates_form.html.erb`), le rendu renvoyé n'a pas la même structure que le rendu initial. Auditer cibles et réponses (partielles vs complètes) avant toute refonte du rendu.
- [ ] **PWA avancée** : notifications Web Push, hors-ligne (Background Sync), manifest enrichi, Web Share. `service_worker.js` reste minimal. À cadrer : priorités, navigateurs, coût (VAPID maison vs FCM), impact du Service Worker.
