# Backup & restauration — production et staging

> **Statut** : internal — équipe dev/infra
> **Scope** : production, et staging tant qu'il porte les vraies données de l'asso (depuis le
> 2026-12-15 : CSV 2025 + 2026, corrections à la main). Staging a sa propre réplication
> Litestream (bucket `circographe-litestream-staging`) et le snapshot nocturne (3 h 30, dossier `staging-test`). Ne plus lancer `reset_db` sur staging.

## Architecture

Pas de container base de données séparé : SQLite est un fichier, il vit dans le même
container Kamal que Rails, sur le volume Docker `circographe_production_storage`
(`/rails/storage`). Ce volume contient à la fois les fichiers SQLite et les fichiers
Active Storage (galerie, logos CA/partenaires, avatars).

### Qui est sauvegardé, où, en combien de copies (production)

| Donnée | Copie 1 | Copie 2 | Copie 3 | Copie 4 |
|---|---|---|---|---|
| Base principale (`production.sqlite3`) | disque du VPS | Scaleway, en continu (Litestream) | pCloud, chaque nuit | Drive de l'asso, chaque nuit |
| Images du site (WebP, logos, avatars : Active Storage sur le volume) | disque du VPS | pCloud, chaque nuit | Drive de l'asso, chaque nuit | — |
| Originaux HD de la galerie | Scaleway (bucket `archive`, hors VPS) | pCloud, chaque nuit | Drive de l'asso, chaque nuit | — |
| Statistiques Umami (Postgres) | disque du VPS | dump toutes les 6 h sur le VPS (`/srv/www/umami-backups`) | pCloud, chaque nuit | Drive de l'asso, chaque nuit |
| Cache, file de jobs, cable | disque du VPS | aucune (régénérable) | — | — |

Snapshots nocturnes : gardés 14 jours sur chaque destination, chiffrés côté client (remotes
`crypt`). Litestream : restauration à la seconde près sur sa période de rétention.

### Mécanismes

| | Couvre | Fréquence | Destination |
|---|---|---|---|
| **Litestream** (gem `litestream`, plugin Puma) | base principale de l'environnement (`storage/production.sqlite3`, `storage/staging.sqlite3`) | Continu (quasi temps réel) | Scaleway Object Storage (S3-compatible, région `fr-par`) |
| **`Backups::NightlySnapshotJob`** (SolidQueue recurring) | `production.sqlite3` (copie sûre, vérifiée par `PRAGMA integrity_check`) + tous les fichiers Active Storage + dernier dump Umami | Nocturne (3 h ; staging 3 h 30) | `pcloud-crypt` **et** `gdrive-crypt` (via `rclone`) |
| **Bucket `archive`** (service Active Storage) | Originaux HD de la galerie (`GalleryPhoto#original`), hors volume | À l'upload | Bucket S3 privé dédié |
| **`Backups::NightlySnapshotJob`** (étape `sync_originals`) | Copie du bucket `archive` (sync incrémentale, suppressions gardées 14 j) | Nocturne | `<remote>:production/originals` sur chaque destination |
| **Service `umami-backup`** (`docker/analytics/docker-compose.yml`) | `pg_dump` de la base Umami | Toutes les 6 h | `/srv/www/umami-backups/umami.sql.gz` sur le VPS, monté en lecture seule dans les conteneurs Rails |

Les deux destinations sont indépendantes : si l'une est en panne, l'autre reçoit quand même
sa copie. **Tout échec**, même partiel (une destination, dump Umami absent ou de plus de 24 h,
copie de base qui échoue au contrôle d'intégrité), fait échouer le job : il apparaît dans
l'écran admin « Rapports de bug » (`config/initializers/automatic_bug_reporting.rb`), et les
super admins actifs reçoivent un email « Sauvegarde de la nuit en échec » (`BackupMailer`)
avec la liste des erreurs. En production, ce mail ne part qu'une fois
`MAILER_DELIVERIES_ENABLED: true` (ouverture) ; avant, seul le rapport de bug signale l'échec.

Galerie : à l'upload, `GalleryPhotos::ArchiveOriginalJob` déplace le fichier envoyé vers le
bucket `archive` et le remplace sur le volume par un master web (WebP 2048 px, EXIF/GPS
supprimés). Le volume et le snapshot nocturne ne contiennent donc que des images légères.

`production_cache.sqlite3`, `production_queue.sqlite3` et `production_cable.sqlite3` ne
sont **pas** sauvegardés : cache régénérable, queue de jobs éphémère, pub/sub Action
Cable sans donnée persistante — aucune perte réelle, ça évite de répliquer du bruit.

## Setup initial (une fois)

### 1. Scaleway Object Storage

Choisi le 2026-09-23 à la place d'IONOS Object Storage (le VPS, lui, reste chez IONOS).

1. Console Scaleway → **Object Storage** → créer un bucket dans la région **Paris
   (`fr-par`)**, un par environnement : `circographe-litestream-prod` (projet `lecircographe-prod`) et
   `circographe-litestream-staging` (projet du staging), visibilité
   **privée**, versioning désactivé (Litestream gère ses propres générations).
   Garder la classe de stockage par défaut **Standard** : pas de **Glacier**, sinon la
   restauration n'est pas immédiate.
2. **IAM → Applications** → une application par environnement (`circographe-prod-storage`,
   `circographe-staging-storage`), qui sert aussi pour le bucket des originaux du même projet,
   avec une politique limitée au projet du bucket et au jeu de permissions
   `ObjectStorageFullAccess`. Ne pas utiliser la clé d'un compte humain.
3. Sur cette application → **API keys** → générer une clé, en choisissant le projet du bucket
   comme *Preferred Project for Object Storage*. Noter l'**access key** (`SCW…`) et la
   **secret key**, affichée une seule fois.
4. Remplir `litestream.<env>` dans `credentials.yml.enc` (fichier unique staging + production,
   décision S5–S7 ; chaque environnement ne lit que sa section). Le plus sûr : l'outil de saisie
   guidée, qui teste le bucket avant d'écrire ; sinon `bin/rails credentials:edit` :

   ```yaml
   litestream:
     staging:
       replica_bucket: circographe-litestream-staging
       replica_region: fr-par
       replica_endpoint: https://s3.fr-par.scw.cloud
       replica_key_id: SCWXXXXXXXXXXXXXXXXX
       replica_access_key: 00000000-0000-0000-0000-000000000000
       dashboard_username: admin
       dashboard_password: mot-de-passe-du-dashboard
     production:
       replica_bucket: circographe-litestream-prod
       # … mêmes clés, avec celles du projet de production
   ```

   `config/litestream.yml` réplique `storage/${RAILS_ENV}.sqlite3` (Litestream remplace la variable).
   `LITESTREAM_REPLICATE_IN_PUMA: true` dans `deploy.staging.yml` et `deploy.production.yml`. **Si
   Litestream s'arrête (clé refusée, bucket introuvable), le plugin arrête Puma, donc le site** : ne
   déployer qu'après avoir rangé des clés valides.

   `config/litestream.yml` force le *path-style* (`force-path-style: true`), accepté par
   Scaleway : pas d'autre réglage à faire.

### 2. pCloud (rclone)

Le flow OAuth est interactif (navigateur) — à faire **en local**, pas sur le serveur.

```
rclone config
# n) New remote → name: pcloud → Storage: Pcloud → suivre le flow OAuth
#   (choisir la région EU dans le compte pCloud avant de générer le token
#   si vous voulez garder les données en Europe)
```

Une fois configuré, le fichier `~/.config/rclone/rclone.conf` contient un remote nommé
`pcloud` avec un refresh token OAuth.

Créer l'arborescence sur pCloud avant le premier run :
```
rclone mkdir "pcloud:DevOps/circographe-backups/production"
rclone mkdir "pcloud:DevOps/circographe-backups/staging-test"
```
`staging-test` reçoit les répétitions manuelles sur staging (`NightlySnapshotJob` n'y est
pas planifié, seulement lancé à la main, cf. §3) — à ne pas confondre avec `production`,
géré automatiquement (upload + purge des fichiers > 14 jours).

#### Google Drive de l'asso (`gdrive` + `gdrive-crypt`)

Même principe que pCloud, avec le compte Google de l'asso (pas un compte perso : la sauvegarde
doit survivre au départ d'un bénévole).

**Client OAuth propre à l'asso (obligatoire)** : l'identifiant partagé de rclone est saturé
(`Erreur 403 : rate_limit_exceeded`). Dans Google Cloud, compte de l'asso, projet dédié
`circographe-backups` (séparé de `circographe-dev` / `circographe-prod`) : activer *Google
Drive API* ; *Google Auth Platform* → Branding (nom, email, page d'accueil
`https://lecircographe.fr`, confidentialité `https://lecircographe.fr/confidentialite`, pas de
logo) → Audience *Externe* → Clients → *Application de bureau* ; garder l'ID et le secret (le
secret ne s'affiche qu'une fois) ; puis Audience → **Publier l'application**. En mode *Test*,
Google révoque l'accès au bout de 7 jours et les sauvegardes échouent dès la 2e semaine. Le
scope `drive.file` n'étant pas sensible, la publication ne demande aucune validation Google.
Supprimer le projet révoque tout.

En local (WSL), en collant l'ID et le secret aux questions `client_id` / `client_secret` :

```
rclone config
# n) New remote → name: gdrive → Storage: drive → scope: drive.file
#    (rclone ne voit que les fichiers qu'il a créés, pas le reste du Drive de l'asso)
#    → se connecter avec le compte Google de l'asso
# n) New remote → name: gdrive-crypt → Storage: crypt → remote: gdrive:circographe-backups
#    → mots de passe générés par rclone, différents de ceux de pcloud-crypt
rclone mkdir gdrive-crypt:production
rclone mkdir gdrive-crypt:staging-test
```

Les deux mots de passe de `gdrive-crypt` vont dans le gestionnaire de mots de passe, à côté
de ceux de `pcloud-crypt`. Le `rclone.conf` déployé sur le serveur contient alors les quatre
sections (`pcloud`, `pcloud-crypt`, `gdrive`, `gdrive-crypt`).

#### Chiffrement au repos (`crypt`)

L'OAuth pCloud donne accès à tout le compte, sans scope par dossier (contrairement à
Dropbox App Folder). Pour ne pas exposer les données membres/paiements en clair en cas de
fuite des credentials, on chiffre côté client avant l'upload avec un remote `crypt`
empilé sur `pcloud` :

```
rclone config
# n) New remote → name: pcloud-crypt → Storage: crypt
# remote> pcloud:DevOps/circographe-backups
# filename encryption> standard
# directory name encryption> true
# password / password2 (salt)> laisser rclone générer les deux
```

Les deux mots de passe générés sont affichés **une seule fois** — à stocker immédiatement
dans un gestionnaire de mots de passe. Sans eux, le contenu chiffré sur pCloud est
définitivement irrécupérable (c'est le but). Le service `Backups::NightlySnapshotService`
pousse vers `pcloud-crypt:production` (voir `RCLONE_REMOTES`) ; les noms de fichiers et
dossiers réels sur pCloud sont illisibles sans passer par le remote `pcloud-crypt`.

Le `rclone.conf` final contient donc deux sections (`[pcloud]` avec le token OAuth et
`[pcloud-crypt]` avec les mots de passe chiffrés) — c'est ce fichier complet qui doit être
déployé sur le serveur à `/home/rails/.config/rclone/rclone.conf` côté container — c'est
le `$HOME` réel de l'utilisateur `rails` dans le container (pas `/rails`, qui est
`Rails.root` mais pas le home de l'OS) — hors dépôt git, à transmettre via un secret
Kamal ou un montage de fichier, pas committé en clair.

### 3. Bucket d'archive des originaux HD

Un bucket **privé** par environnement, jamais partagé (le `reset_db` de staging ne doit
pas toucher aux originaux de la prod). Ex. Scaleway `fr-par`, classe **Standard**,
`circographe-originals-staging` et `circographe-originals-prod`, chacun avec son application
IAM et sa clé (même procédure que §1). Tout endpoint S3-compatible fonctionne (path-style
forcé). Le remote rclone `archive` de la sync nocturne est construit depuis ces mêmes
credentials : rien à ajouter dans `rclone.conf`.

Staging et production partagent `credentials.yml.enc` (décision S5–S7) : une sous-section par
environnement, chacun ne lit que la sienne (`bin/rails credentials:edit`). Coller les clés telles
quelles, sans `< >` : avec, Scaleway répond seulement `Forbidden`.

```yaml
archive:
  staging:
    endpoint: https://s3.fr-par.scw.cloud
    region: fr-par
    bucket: circographe-originals-staging
    access_key_id: SCWXXXXXXXXXXXXXXXXX
    secret_access_key: 00000000-0000-0000-0000-000000000000
  production:
    endpoint: https://s3.fr-par.scw.cloud
    region: fr-par
    bucket: circographe-originals-prod
    access_key_id: SCWXXXXXXXXXXXXXXXXX
    secret_access_key: 00000000-0000-0000-0000-000000000000
```

**Staging d'abord (répétition)** — sous-section `archive.staging` et `ARCHIVE_BUCKET_ENABLED: true` (`config/deploy.staging.yml`). Sans les deux, staging garde
les originaux sur son volume (`storage/archive`).

1. Déployer, puis rattraper les photos déjà présentes (`kamal console -c config/deploy.staging.yml`) :

   ```ruby
   GalleryPhoto.find_each { GalleryPhotos::ArchiveOriginalJob.perform_later(it) }
   ```

2. Vérifier : objets dans le bucket, lien **HD** de l'admin galerie, photo publique en WebP.
3. Lancer la sauvegarde à la main (planifiée chaque nuit à 3 h 30, utile pour vérifier tout de suite) vers `staging-test` sur chaque destination :

   ```
   bundle exec kamal app exec -c config/deploy.staging.yml --reuse \
     "bin/rails runner 'puts Backups::NightlySnapshotJob.perform_now.inspect'"
   ```

   puis `rclone size pcloud-crypt:staging-test/originals` et `rclone size gdrive-crypt:staging-test/originals` en local.

Un `reset_db` staging ne vide pas le bucket : les originaux deviennent orphelins. Vider
le bucket staging en même temps (console Scaleway) si besoin.

**Production (cold start)** — sous-section `archive.production`, **avant** le premier
déploiement portant ce code : en production le service est construit au boot et l'app ne
démarre pas sans elle (voir [checklist de production](production_checklist.md) §2).
Pas de rattrapage en prod : les photos retenues depuis staging se téléchargent en **HD**
dans l'admin staging et se renvoient dans l'admin prod, qui les archive à l'upload.

Téléchargement d'un original : lien **HD** sur chaque vignette de l'admin galerie
(`GET /admin/gallery_photos/:id/original`, permission `gallery.manage`). L'original garde
son EXIF (GPS) : jamais d'URL Active Storage publique pour lui (elles n'expirent pas), et
le bucket n'est jamais exposé.

## Vérification (à faire avant de considérer le backup opérationnel)

- **Litestream réplique** : après déploiement, `bin/kamal app logs -c config/deploy.production.yml`
  et chercher les lignes de Litestream (pas d'erreur de credentials/endpoint). Le bucket
  Scaleway doit voir apparaître des objets peu après le premier boot.
- **Restauration testée réellement** (todo historique : *« prod jamais testé = cassé »* —
  ne pas cocher tant que ce test n'a pas été fait pour de vrai) :

  ```
  bin/kamal app exec -c config/deploy.production.yml --reuse \
    "bin/rails litestream:restore -- -database=/tmp/test_restore.sqlite3"
  ```

  Vérifier que `/tmp/test_restore.sqlite3` est un fichier SQLite valide et cohérent
  (`sqlite3 /tmp/test_restore.sqlite3 "SELECT COUNT(*) FROM people;"` ou équivalent).
- **Snapshot nocturne testé manuellement** :

  ```
  bin/kamal app exec -c config/deploy.production.yml --reuse \
    "bin/rails runner 'puts Backups::NightlySnapshotJob.perform_now.inspect'"
  ```

  Puis vérifier l'apparition du fichier daté sur les deux destinations
  (`rclone lsf pcloud-crypt:production` et `rclone lsf gdrive-crypt:production`).
  Vérifier aussi que `pcloud-crypt:production/originals` contient les objets du bucket
  `archive` (`rclone size pcloud-crypt:production/originals`).

### Tests de relecture faits

- **2026-12-17, staging** : snapshot `pcloud-crypt:staging-test/2026-12-17.tar.gz` (9,4 Mo) téléchargé
  en local avec le `rclone.conf` du serveur, déchiffré, extrait ; `PRAGMA integrity_check` → `ok`,
  665 personnes, 714 adhésions, 707 paiements, dernière migration `20261216100000`. Originaux HD
  présents dans `staging-test/originals`. Copie locale supprimée après le test.
- **2026-12-17, Drive de l'asso** : remotes `gdrive` (client OAuth propre au projet Google Cloud
  `circographe-backups`, publié « En production », scope `drive.file`) et `gdrive-crypt` créés ;
  aller-retour chiffré d'un fichier de test OK (noms illisibles côté Google). `rclone.conf` à
  4 remotes déployé dans les dossiers `rclone/` de staging et de production ; depuis le
  conteneur staging, `rclone lsf` répond sur `gdrive-crypt:` et `pcloud-crypt:staging-test`.
  Reste à faire : relecture d'un vrai snapshot depuis `gdrive-crypt`, puis restauration
  Litestream en production.

## Restauration réelle (disaster recovery)

Le cas volume perdu/VPS recréé est géré automatiquement par `bin/docker-entrypoint` :
si `storage/production.sqlite3` est absent au boot en production, une restauration
Litestream est lancée avant `db:prepare`. Pas d'action manuelle nécessaire dans ce cas —
juste redéployer normalement sur un nouveau volume/serveur.

Pour une restauration ciblée (erreur humaine, pas perte du volume) : utiliser
`litestream:restore` vers un fichier temporaire, vérifier son contenu, puis remplacer
manuellement `storage/production.sqlite3` (jamais en écrasant à l'aveugle sans avoir
vérifié la copie restaurée d'abord).

Restaurer les statistiques Umami (sur le VPS, depuis `~/circographe-tools/docker/analytics`),
à partir d'un snapshot ramené en local puis copié sur le serveur :

```bash
rclone copy pcloud-crypt:production/AAAA-MM-JJ.tar.gz .   # ou gdrive-crypt:
tar -xzf AAAA-MM-JJ.tar.gz snapshot/umami.sql.gz
docker compose stop umami
gunzip -c snapshot/umami.sql.gz | docker compose exec -T umami-db psql -U umami umami
docker compose start umami
```

Sur une base Umami neuve (volume perdu) : `docker compose up -d umami-db` seul, restaurer, puis
`docker compose up -d`.

## Hors scope de ce mécanisme

- Pas de bascule d'Active Storage vers un stockage S3-natif pour les images servies (masters
  web, logos, avatars) : elles restent sur le volume. Seuls les originaux HD de la galerie
  vont sur le bucket `archive`.
- Pas de sauvegarde staging (volatile par design).
