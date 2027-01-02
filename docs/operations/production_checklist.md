# Checklist d'ouverture de la production

> **Statut** : stable | **Dernière vérification** : 2026-12-23 (§4 fait le 2026-12-22 ; §5 reste à faire)
> **Sources de vérité** : `app/services/ops/preflight.rb`, `lib/tasks/ops.rake`, `config/deploy.production.yml`, `config/recurring.yml`, `config/storage.yml`, [`backup_restore.md`](backup_restore.md).
> **Remplace** : [`../legacy/main_reconciliation_plan.md`](../legacy/main_reconciliation_plan.md) (archivé le 2026-12-03 : historique de la réconciliation, détails de procédure).

Document unique pour aller jusqu'à l'ouverture : les accès à préparer (§0), puis les étapes dans l'ordre. Une case = une action vérifiable ; ne pas passer à l'étape suivante tant qu'une case reste ouverte.

## 0. Accès, comptes et clés

**Règle des credentials (S5–S7)** : un seul `config/credentials.yml.enc`, déchiffré par la même `RAILS_MASTER_KEY` en staging et en production ; chaque secret propre à un environnement vit sous une clé par environnement (`mailjet.sandbox` / `mailjet.production`, `umami.<env>`, `archive.<env>`). Conséquence assumée : le conteneur staging peut lire les secrets de prod. Séparer plus tard dans `config/credentials/production.yml.enc` reste possible (il faudra alors y recopier **toutes** les sections de prod).

Secrets : jamais dans le chat, un ticket ou le dépôt en clair. Un secret exposé = révoqué et régénéré.

| Service | Staging | Production | Où vit le secret |
| --- | --- | --- | --- |
| **GitHub** (org `LeCircographe-asso`) | en place | en place ; à faire : protéger `staging` (push réservé au promote) et `main` (checks `lint`/`test`/`security` requis), supprimer les branches mortes d'oct. 2025 | secrets `RAILS_MASTER_KEY`, `KAMAL_REGISTRY_PASSWORD`, `SSH_PRIVATE_KEY`, `SECRET_KEY_BASE`, `STAGING_PASSWORD` ; variables `STAGING_SERVER_IP`, `PRODUCTION_SERVER_IP`, `STAGING_MAIL_*` |
| **VPS IONOS** (prod et staging sur le même serveur) | SSH `deploy` | idem | clé SSH (GitHub + postes de l'équipe) |
| **Tailscale** | — | **à cadrer** : rien n'est en place ni documenté (accès SSH au VPS par le tailnet, fermeture du port 22 public ?) | — |
| **Rails** | `credentials.yml.enc` | même fichier ; vérifier que la clé de prod le déchiffre (§2) | `config/master.key` (gestionnaire de mots de passe) |
| **Scaleway** — originaux HD | bucket `circographe-originals-staging`, projet `lecircographe-staging`, application IAM dédiée : fait. Clé régénérée après son exposition : à confirmer | bucket `circographe-originals-prod` dans le projet de prod, application IAM dédiée, condition IP du VPS : **à faire** | `archive.staging` / `archive.production` |
| **Scaleway** — Litestream | bucket `circographe-litestream-staging` (projet du staging, staging porte les vraies données) : **à faire** | bucket `circographe-litestream-prod`, projet `lecircographe-prod`, application `circographe-prod-storage` : **en cours** | `litestream.staging` / `litestream.production` |
| **pCloud + Drive de l'asso** (snapshot nocturne, `rclone`, remotes `pcloud-crypt` et `gdrive-crypt`) | `rclone.conf` monté (`/srv/www/lecircographe_staging/rclone`), dossier `staging-test`, chaque nuit à 3 h 30 ; `rclone.conf` à 4 remotes déployé le 2026-12-17 | `rclone.conf` à 4 remotes déployé (`/srv/www/lecircographe_production/rclone`) le 2026-12-17 | `rclone.conf` sur le serveur (hors dépôt) ; mots de passe `crypt` des deux remotes dans le gestionnaire (sans eux, sauvegardes illisibles) |
| **Mailjet** | compte perso, `mailjet.sandbox`, `StagingMailGuard` | compte Circographe, `mailjet.production` : **à faire** ; envoi éteint tant que `MAILER_DELIVERIES_ENABLED` ≠ `true` | `mailjet.<compte>` |
| **DNS** `lecircographe.fr` | sous-domaine `staging` | SPF / DKIM Mailjet : **à vérifier** (en-têtes `pass`) | registrar |
| **Umami** | site staging ; service `umami-backup` (dump toutes les 6 h dans `/srv/www/umami-backups`) : **à démarrer** (`docker compose up -d`) | site `lecircographe.fr` + `umami.production.website_id` + clé API en lecture seule : faits (#804) ; mot de passe admin par défaut changé (2026-12-17) | `umami.<env>` (pas un secret) |
| **Google** | — | Gmail : filtres de la boîte contact ([`../mailers/mailjet.md`](../mailers/mailjet.md)) ; Search Console : soumettre le sitemap (§5) ; Agenda : compte technique pour la réservation de salle, accès **à tester** (étape 3 de la feuille de route) | compte Google de l'asso |
| **HelloAsso** | — | plus tard (billetterie API, voir [`../internal/todo.md`](../internal/todo.md) *Later*) : compte sandbox à créer pour tester | — |

## 1. Staging avec les vraies données

- [ ] Snapshot de la base staging, puis promotion `dev` → `staging` (GitHub → Actions → `deploy-promote-staging` → `PROMOTE`). Les migrations des lots 4 et 5 suppriment des tables et colonnes : sans snapshot, pas de retour arrière (voir [`../development/testing.md`](../development/testing.md#7-migrations-règle-s8-2026-12-02)).
- [ ] Passage à l'heure de Paris (`20261202230000_convert_wall_clock_times_to_paris`) : déployer quand personne ne saisit (une ligne écrite par l'ancienne image après la migration serait décalée de 1 ou 2 h). Retour à l'image précédente : annuler aussi cette migration **avant** (`bin/rails db:migrate:down VERSION=20261202230000`), sinon les heures affichées sont fausses.
- [ ] Import du CSV de l'année complète, puis lecture du rapport (`/admin/imports`).
- [ ] Erreurs corrigées dans le Google Sheet (export « lignes à reprendre »), conflits arbitrés, ré-import sans nouveau doublon.
- [ ] Originaux HD de la galerie : répétition de [`backup_restore.md`](backup_restore.md) §3 (bucket, rattrapage, lien HD, sauvegarde manuelle vers `staging-test`).
- [ ] Parcours réels testés sur staging : comptoir, activation de compte, contact, galerie, événement.

## 2. Credentials et clé de production

- [ ] `RAILS_MASTER_KEY` de production déchiffre le `config/credentials.yml.enc` de `staging` (c'est ce fichier qui partira en production) :
  ```bash
  git checkout staging && RAILS_MASTER_KEY=<clé de prod> bin/rails runner 'puts Rails.application.credentials.config.keys.sort'
  ```
  Une erreur `InvalidMessage` = la clé ne correspond pas : recréer les credentials avant la promotion.
- [ ] Renseignés : `mailjet.production` (`api_key`, `secret_key`), `litestream.production` (bucket, clés, endpoint, région), `archive.production` (bucket des originaux HD : **sans elle la production ne démarre pas**), `umami.production.website_id`, `secret_key_base`.
- [x] `rclone.conf` déployé sur le serveur avec les remotes `pcloud-crypt` et `gdrive-crypt` (2026-12-17) (voir [`backup_restore.md`](backup_restore.md)).
- [ ] Service `umami-backup` démarré : `/srv/www/umami-backups/umami.sql.gz` présent et de moins de 24 h (le pré-vol le vérifie).

## 3. Sauvegardes

- [ ] Réplication Litestream active (`LITESTREAM_REPLICATE_IN_PUMA: true`, dashboard Litestream accessible).
- [ ] Snapshot nocturne présent dans `config/recurring.yml` et premier fichier visible le lendemain sur les deux destinations (`pcloud-crypt:production` et `gdrive-crypt:production`, originaux HD dans `production/originals`), sans entrée `Backups::NightlySnapshotJob` dans « Rapports de bug ».
- [ ] **Restauration testée** : section « Restauration testée réellement » de [`backup_restore.md`](backup_restore.md), résultat noté ici avec la date.

## 4. Code en production

**Fait le 2026-12-22** (tag `v0.7.0`) : la production fait tourner cette application, avec la base et les fichiers copiés depuis staging, en maintenance (`/up` 200, accueil 503), emails coupés, inscription publique fermée. L'ancienne base (octobre 2025) n'a pas été gardée. Les cases ci-dessous restent comme procédure de référence pour un déploiement suivant.

Depuis, avant l'ouverture (§5) :
- L'équipe connectée traverse la page de maintenance (« Accès équipe ») ; le public reçoit toujours 503. Le catalogue et les rôles se saisissent donc dans l'admin de production (« Donner ce rôle » sur la fiche crée le compte).
- [ ] Dernière copie staging → production juste avant que l'équipe travaille en production ; à partir de là, la production est la seule base qui reçoit des saisies, et staging se rafraîchit depuis elle.
- [ ] Les admins nommés depuis la production.
- [ ] Snapshot de la base de production avant chaque déploiement (Litestream réplique aussi les erreurs).

- [ ] État du volume de prod (image d'octobre 2025) avant le premier déploiement, sur le VPS (`docker volume inspect` ne fait que confirmer que le volume existe) :
  ```bash
  V=/var/lib/docker/volumes/circographe_production_storage/_data
  ls -la $V
  sqlite3 $V/production.sqlite3 "SELECT version FROM schema_migrations ORDER BY version DESC LIMIT 3;"
  sqlite3 $V/production.sqlite3 "SELECT count(*) FROM users;"
  ```
  Fichier absent ou 0 utilisateur = cas nominal. Versions de l'ancienne lignée `main` (antérieures aux migrations de `dev`) = sauvegarder le fichier puis repartir d'une base fraîche (cold start, aucune donnée à conserver) ; ne jamais laisser `db:prepare` migrer cette base. Supprimer les `production_{cache,queue,cable}.sqlite3` d'oct. 2025 (schéma incompatible avec solid_cache 1.0).
- Réconciliation faite : PR #671 (`merge -s ours`, décision S6) mergée dans `staging` le 2026-12-02 ; `main` est désormais ancêtre de `staging`, sans conflit à la promotion.
- [ ] Promotion `staging` → `main` (Actions → `deploy-promote-main` → `PROMOTE`), déploiement `deploy-production` vert. La restriction de push sur `main` a été retirée le 2026-12-22 (elle bloquait le workflow) ; force-push et suppression restent interdits.
- [ ] Après déploiement : `curl -fsS https://lecircographe.fr/up` → 200 ; `curl -I https://lecircographe.fr/sitemap.xml` → 503 (maintenance ; l'accueil répond 200 si `MAINTENANCE_LANDING_PAGE` est à `true`) ; logs sans erreur `secret_key_base`, `Blocked hosts`, `Propshaft::MissingAssetError` ; 4 fichiers `production*.sqlite3` ; `bundle exec kamal create_super_admin -c config/deploy.production.yml`.
- [x] Umami : site `production` et clé API en lecture seule dans les credentials **avant** le déploiement, pour compter les visites dès la page de maintenance ([`analytics.md`](analytics.md), « Créer la clé API »).
- [ ] Pré-vol sur le serveur :
  ```bash
  bin/kamal app exec -c config/deploy.production.yml "bin/rails ops:preflight"
  ```
  Attendu à ce stade : aucun `FAIL` sauf `Envoi des emails activé` ; `WARN` sur le mode maintenance.

Échec : rien n'est automatique. Revenir en arrière à la main : `bundle exec kamal rollback <version_précédente> -c config/deploy.production.yml` (le numéro de version est obligatoire). Le rollback ne défait pas le schéma : si une migration est passée, restaurer aussi la base ([`deployment.md`](deployment.md), §5bis).

## 5. Ouverture

- [ ] `/sitemap.xml` (accueil, pages de contenu, événements / albums / articles publiés ; règle dans `config.x.seo_indexable_actions` et `seo_indexable_pages`) référencé dans `robots.txt` : fait ; à soumettre à Search Console le jour de l'ouverture.
- [ ] Titre et description (`content_for :title` / `:description`) relus pour chaque page indexée : c'est ce que Google affiche.
- [ ] Emails par paliers (décision du 2026-12-22, `MailAudienceGuard`) : à l'ouverture, seuls les comptes actifs de l'équipe (bénévoles, admins, super admins) et les boîtes de l'association (`CONTACT_EMAIL_*`, adresse de contact) reçoivent des emails, même avec `MAILER_DELIVERIES_ENABLED: true`. Vérifier sur `/admin/feature_flags` que « Emails : rappels d'adhésion aux membres » et « Emails : tout le monde » sont désactivés ; un super admin les active ensuite, dans cet ordre, quand c'est décidé. Staging répète le même filtre, avant `StagingMailGuard`. À l'ouverture des rappels, toutes les adhésions qui finissent dans les 30 jours et jamais rappelées reçoivent le rappel (rattrapage). Inscriptions publiques : désactivées à l'ouverture (`PUBLIC_REGISTRATION_ENABLED: false` ou l'interrupteur).
- [ ] `config/deploy.production.yml` : `MAILER_DELIVERIES_ENABLED: true`, `MAINTENANCE_MODE: false` (`SEO_INDEXABLE` est déjà à `true`), puis redéploiement complet (le drapeau `tmp/maintenance.flag` ne peut qu'ajouter de la maintenance).
- [ ] Pré-vol : « Ready. » sans `WARN` restant non assumé.
- [ ] Email de test reçu hors spam (SPF/DKIM `pass`), filtres Gmail créés ([`../mailers/mailjet.md`](../mailers/mailjet.md)).
- [ ] Message de test via `/contact` reçu et visible dans « Messages reçus ».
- [ ] `curl -I https://lecircographe.fr` → 200, sans `x-robots-tag` ; parcours adhésion + paiement + présence de bout en bout.

Ne pas laisser la maintenance durer des semaines une fois le site connu des moteurs (un 503 prolongé fait perdre des URL).
