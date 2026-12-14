# TODO — Le Circographe

> **Statut** : internal
> **Public cible** : équipe dev
> **Dernière vérification** : 2026-12-14 (flux de connexion revus : liens, sessions, mots de passe courants ; import : rapport persistant et arbitrage des doublons faits depuis le 2026-12-02, voir `admin/import_runs`)
> **Sources de vérité** : `app/`, historique git, `docs/`.

*Liste des éléments **ouverts** uniquement. Un élément fait est retiré (le commit/PR le trace), pas coché. Dépôt public : jamais de nom, d'email ou d'adresse de membre ici.*

## Now
- [ ] **Scaleway, photos HD (staging)** : clé corrigée par la PR #717 (fusionnée le 2026-12-13) ; reste à vérifier sur staging l'envoi et la suppression d'une photo. Pas de vraies photos avant.
- [ ] **Avant la production** : accès Scaleway (photos, Litestream). Depuis #700, Litestream et le snapshot de nuit démarrent vraiment ; si Litestream s'arrête, Puma s'arrête aussi.
- [ ] **Variables GitHub de staging** : `STAGING_MAILER_FROM` et `STAGING_MAIL_REDIRECT_TO` sont des *variables*, donc affichées dans les logs publics des déploiements ; les passer en *secrets*. Changer aussi `STAGING_PASSWORD`, apparu en clair le 2026-11-26.
- [ ] **Laissé de côté volontairement** : corriger le type d'une adhésion ne change pas le numéro d'adhérent (`People::MembershipUpdater`) ; rattrapage des numéros déjà désynchronisés (~184/314 en dev le 19/08, à revérifier, dry-run avant toute correction de masse).

## Parcours utilisateurs (mobile, 2026-12-11)
À dérouler de bout en bout sur un vrai téléphone, un parcours par PR.
- [ ] **Jamais testés sur staging** : changement de formule, packs, 3ᵉ reçu, deux comptes (seule la formule journée existe là-bas).
- [ ] Menu mobile ouvert/fermé et hiérarchie des états actifs, sur vrai appareil.
- [ ] Ratio des sliders `about` / `news` / galeries : lesquels méritent un ratio dédié.

## Feuille de route (ordre décidé le 2026-12-01)
3. **Événements** : reste l'API HelloAsso (voir Later) ; supprimer la colonne `events.picture_url` (ignorée depuis le 2026-12-14) une fois ce code déployé sur staging et en production, branche `chore/drop-event-picture-url-later`.
6. **Staging avec vraies données → prod** (S1–S8) : import réel des CSV 2025/2026 sur staging ; historique multi-années (H1, H3, H5 + parcours admin, en cours) ; archive HD de la galerie (#670, répétition staging à faire). Suite et ouverture : [`production_checklist.md`](../operations/production_checklist.md).
7. **Réservation de la salle** : étape 1 faite (`RoomBooking`, derrière l'interrupteur `room_booking`, conflits et jours particuliers). Vue planning faite (semaine). Emails au demandeur faits (accusé de réception, confirmée, refusée, annulée). Reste : envoi vers Google Agenda (accès du compte technique à tester) ; disponibilités publiques si utile. Durée de conservation des demandes à fixer avec le RGPD.

**Audit du site public (2026-12-01), reste** : `gsap-bootstrap.js` non minifié (491 Ko, réglé sur la branche `gsap-explore`, en attente de décision) ; la gem `jbuilder` ne sert plus (vues JSON de l'admin des articles supprimées le 2026-12-14), à retirer du `Gemfile`.

**RGPD** (en pause ; décisions proposées R1–R10 le 2026-12-01, non validées) : anonymisation définitive (pas de suppression physique), paiements gardés et `Payment#anonymize!` déclenché, reçus de don conservés 6 ans, compte web supprimé, permission `members.anonymize` (super_admin), motif + auteur dans une table `audit_logs`, à la demande + liste des fiches inactives > 3 ans, export JSON des données d'une personne, politique de confidentialité avec durées concrètes. Ouvert : garder ville/code postal ? qui peut exporter ? conservation des messages de contact (proposé : 2 ans) ? État du code : voir « Flux RGPD » dans Later.

## Retours utilisateurs (2026-08-19)
- [ ] **Colonnes sensibles visibles sur `/admin/payments` et `/admin/members`** : accès bénévole voulu (`docs/domain/role_permissions.md`), mais sur-affichage possible sur un écran d'accueil partagé. À traiter avec une repasse UI/UX du dashboard admin, pas isolément.

## Sécurité
- [ ] **Suites de l'audit sécurité du 2026-12-14** (envoi direct réservé au personnel, bloc-notes échappé, Permissions-Policy, suppression de liste réservée aux admins : faits) :
  - `config.hosts.clear` en prod et staging : kamal-proxy ne laisse passer que le bon domaine, donc risque faible. Le remplacer par le domaine (avec `host_authorization` qui exclut `/up`) au prochain déploiement surveillé.
  - CSP : `script-src` garde `'unsafe-inline'` (ignoré quand un nonce est présent, mais à retirer une fois les scripts en ligne passés au nonce).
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
- [ ] Umami : revue vie privée avant d'activer le recorder en prod ; sauvegarde `pg_dump` séparée ; rétention des pageviews ([`analytics.md`](../operations/analytics.md)).

Accès, comptes, sauvegardes et ouverture de la prod : **[`production_checklist.md`](../operations/production_checklist.md)**, document unique, à ne pas dupliquer ici.

## Import membres & historique
- [ ] Import des séances antérieures et des présences (`AttendanceList` / `Attendance` en écriture directe, pas via `CheckInService`). À trancher : décrémentent-elles un Pack 10 rétroactivement, ou tracent-elles seulement le fait ?
- [ ] Import rétroactif des cotisations (le fichier actuel ne couvre que l'adhésion Cirque).

## UI / DRY
- [ ] **Repasse UI/UX du dashboard admin** à cadrer (voir « Colonnes sensibles »). Les listes de référence sont unifiées (`admin/shared/list_row`, voir `development/frontend.md`).
- [ ] Shells / layouts : une seule autorité de scroll par shell, pas de logique hauteur / overflow dupliquée dans les sous-vues ; ajouter ici les patterns repérés à chaque passe.

## To verify
- [ ] En production : plus aucune `PaymentLine` de don en `item_type: "Payment"` ; plus de `payments.user_id`, présence de `payments.recorded_by_id` ; aucune donnée ou export ne dépend encore de `people.newsletter_subscribed`.
- [ ] Derniers termes legacy du renommage DDD-light (hors « newsletter subscription ») : correspondance dans [`glossary.md`](../glossary.md) §1.7.
- [ ] **Renommage des services** (règles : [`services.md`](../architecture/services.md) « Nommage », une PR par dossier) : `AttendanceListManagement` → `AttendanceLists`, `AttendanceManagement` → `Attendances`, `UserManagement` → `Accounts`, `MemberNumberManagement` → `MemberNumbers`, `NewsletterManagement::NewsletterUpdater` → `People::`. Les deux classes de statistiques du dashboard (`Admin::DashboardStatisticsService`, `Admin::DashboardStatsBuilder`) se règlent avec la repasse du dashboard admin.

## Later
- [ ] Ancien backlog : dire « adhérent » plutôt qu'« utilisateur » dans les textes ; regrouper « Le lieu » et « À propos » (à décider) ; protéger le mot de passe Docker sur le VPS (`docker-credential-pass`).
- [ ] **Galerie, phase 2/3** : modération des photos de profil membres (pas la galerie admin).
- [ ] **Billetterie HelloAsso** : l'API publique ne crée pas de formulaire (double saisie obligatoire : `Event` chez nous + formulaire HelloAsso, liés à la main). Paiement via `POST /v5/organizations/{slug}/checkout-intents` (`metadata` : `event_id`, `person_id`) puis webhook signé HMAC-SHA256, avec idempotence (jusqu'à ~16 essais). Table de réservations propre (`event_id`, `person_id`, `payment_id`, référence HelloAsso) ; en attendant, `Event#ticketing_url`. À lever avant : places restantes non exposées par l'endpoint public ; paiement invité ou compte HelloAsso obligatoire (tester en sandbox). Client HTTP maison (Faraday), pas de gem communautaire.
- [ ] **Flux RGPD d'anonymisation `Person` / `User`** (audité 2026-08-26, rien codé) : la fermeture de compte est un archivage réversible (`User#archive!`) ; `Person#archive!` ne pose que `deleted_at`, aucune donnée personnelle n'est effacée. `UserManagement::UserDeleter` exige `reason` / `deleted_by_id` mais ne les écrit nulle part, et `Admin::MembersController#destroy` passe une raison générique. La politique de confidentialité promet un droit à l'effacement non implémenté. `has_financial_data?` bloque l'archivage (sauf super_admin) sans jamais anonymiser ; `Payment#anonymize!` existe mais n'est jamais appelé. Pas de journal d'audit dédié (généraliser `PaymentAuditLog`). Décisions préalables : voir « RGPD » plus haut.
- [ ] **Connexion Google (OAuth)** : PR #539 en brouillon ; cadrer le flux de rattachement `User` / `Person` et les points d'entrée avant l'UI.
- [ ] **Hub d'événements admin en temps réel** : nouveaux adhérents, paiements, événements en direct sur le dashboard (Turbo Streams + `ActiveSupport::Notifications` ou SolidCable). À cadrer : quels événements, où, rétention.
- [ ] **Journal des actions sensibles pour super admin** : généraliser `PaymentAuditLog` (`Membership`, `Contribution`, changements de rôle) + écran filtrable réservé super_admin.
- [ ] **Turbo Streams** : sur les formulaires d'édition (ex. `users/_coordinates_form.html.erb`), le rendu renvoyé n'a pas la même structure que le rendu initial. Auditer cibles et réponses (partielles vs complètes) avant toute refonte du rendu.
- [ ] **PWA avancée** : notifications Web Push, hors-ligne (Background Sync), manifest enrichi, Web Share. `service_worker.js` reste minimal. À cadrer : priorités, navigateurs, coût (VAPID maison vs FCM), impact du Service Worker.
