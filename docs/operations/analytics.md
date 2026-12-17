# Analytics — Umami

> **Statut** : validé en staging de bout en bout (03/10/2026) — tracking actif, reste la prod
> **Branche** : `feature/umami-analytics`

## Contexte

Besoin de mesurer le trafic du site public (pages vues, referrers, sources)
sans dépendre de Google Analytics (RGPD : cookies tiers, bandeau de
consentement, transfert de données hors UE — incohérent avec une asso qui
héberge tout elle-même en self-hosted).

Umami a été choisi plutôt que GoatCounter (SQLite natif, mais UI plus
austère) et plutôt que Plausible (nécessite Postgres + ClickHouse, plus
lourd). Umami reste raisonnable en ressources (~300-400 Mo RAM avec sa DB)
pour un VPS Ionos qui fait déjà tourner l'app Rails.

Umami est **totalement indépendant** de l'app : sa Postgres n'a aucun lien
avec le SQLite de Rails, pas de gem ajoutée, pas de code Ruby de tracking.
Le seul point de contact est un tag `<script>` dans le layout public.

Le backoffice (authentifié) n'est pas couvert par Umami — si besoin de
tracer l'usage des membres connectés, voir la piste Ahoy (gem Rails,
DB SQLite séparée) discutée en parallèle.

## Stack

Fichiers : `docker/analytics/docker-compose.yml` + `docker/analytics/.env.example`

- `umami-db` : Postgres 16, dédiée à Umami, volume `umami_db_data` dans le compose (`analytics_umami_db_data` côté Docker, préfixe du projet compose)
- `umami` : image officielle épinglée (`3.4.0`), migrations auto au démarrage : monter de version volontairement, voir « Monter de version Umami » ci-dessous
- Port `127.0.0.1:3001` : accès admin local uniquement (debug/setup), pas
  exposé publiquement par ce biais

Ce stack tourne **à côté** du déploiement Kamal de l'app, pas dedans :
Kamal ne gère que `circographe` et `circographe-staging` (voir
`config/deploy.yml` / `deploy.staging.yml`). Sur le VPS, il est piloté
avec le plugin `docker compose` (v2, paquet Ubuntu `docker-compose-v2`),
depuis `~/circographe-tools/docker/analytics` (clone du dépôt sur `dev`) ;
conteneurs `analytics-umami-1` et `analytics-umami-db-1`. Ne plus utiliser
l'ancien binaire `docker-compose` (v1.29.2) : sur ce Docker il plante en
recréant un conteneur (`KeyError: 'ContainerConfig'`) et laisse Umami
arrêté (incident du 26/11/2026, stack basculée sur v2 le même jour).

**Prod et staging tournent sur le même VPS Ionos (adresse : voir les alias SSH locaux `circographe-deploy`, `circographe-root`, `circographe-logs` dans `~/.ssh/config`, gérés par le dépôt dotfiles privé) → une
seule instance Umami pour les deux**, pas de duplication d'infra. Umami
gère plusieurs sites depuis une seule instance : un site "staging" pour
tester, un site "prod" créé seulement une fois validé.

### Monter de version Umami

Umami applique ses migrations au démarrage et ne sait pas revenir en
arrière : on ne change le tag qu'avec une sauvegarde cohérente (un
`pg_dump`, pas une copie du volume pendant que Postgres écrit). Sur le
VPS, depuis le dossier du compose :

```bash
docker compose exec -T umami-db pg_dump -U umami umami | gzip > ~/backups/umami/umami-$(date +%F-%H%M).sql.gz
# changer le tag `image:` du service umami (PR sur dev, puis git pull sur le VPS)
docker compose pull umami
docker compose up -d umami
docker compose logs --tail=50 umami   # migrations OK, puis curl -I https://analytics.lecircographe.fr
```

Dependabot (écosystème `docker-compose`) ouvre une PR sur `dev` quand une
nouvelle version d'Umami ou de Postgres 16 sort (pas les montées majeures de
Postgres, qui demandent un dump/restore). Merger cette PR ne déploie rien :
la mise à jour se fait ensuite à la main sur le VPS avec les commandes
ci-dessus. La CI (`ci-dev`, job `compose`) vérifie le fichier compose avec
`docker compose config` à chaque PR qui touche `docker/`.

## Réseau : Umami branché sur kamal-proxy

Kamal occupe déjà les ports 80/443 du VPS via `kamal-proxy` (SSL auto
Let's Encrypt pour `lecircographe.fr` et `staging.lecircographe.fr`).
Umami rejoint le réseau Docker partagé de Kamal (réseau `kamal`, confirmé
présent sur le VPS) plutôt que d'ouvrir un port ou un vhost à part — c'est
pour ça que le compose déclare `networks: kamal: external: true`.

Route enregistrée dans `kamal-proxy` :

```bash
docker exec kamal-proxy kamal-proxy deploy analytics \
  --host analytics.lecircographe.fr \
  --target umami:3000 \
  --health-check-path / \
  --tls
```

Le `--health-check-path /` est nécessaire : le défaut de `kamal-proxy`
(`/up`, convention Rails) n'existe pas côté Umami (Next.js) et fait
échouer le déploiement de la route avec `target failed to become healthy`.

Vérifié en prod sur le VPS (03/10/2026) :
```
Service    Host                         Path  Target       State    TLS
analytics  analytics.lecircographe.fr   /     umami:3000   running  yes
```
`curl -I https://analytics.lecircographe.fr` → `200 OK`, certificat Let's
Encrypt délivré automatiquement.

## Déploiement effectué

```bash
cd docker/analytics
cp .env.example .env
# générer les secrets et les coller dans .env (attention aux lignes vides
# du template qui dupliquent les clés — repartir d'un .env propre si besoin) :
openssl rand -hex 32   # -> UMAMI_APP_SECRET
openssl rand -hex 24   # -> UMAMI_DB_PASSWORD
docker compose up -d
docker compose ps            # umami-db healthy, umami up
```

Login initial Umami : `admin` / `umami` — **à changer immédiatement**
(Settings → Profile) après la première connexion.

## Intégration front (faite)

Les réglages sont dans le module `Umami` (`app/services/umami.rb`). `Umami.tracked_website_id` est
nil hors staging/production, ou si le credential n'est pas encore défini : le tag ne s'affiche
simplement pas, pas besoin de feature flag séparé. Le script est présent :

- sur les pages publiques de la liste `ApplicationController::AUDIENCE_CONTROLLERS`, et elles seules ;
- sur la page de maintenance (`MaintenanceModeMiddleware`), avec `data-tag="maintenance"` pour
  compter ces visites à part, sous l'adresse `/maintenance`. Elles restent comprises dans le total du site.

Le suivi automatique d'Umami est coupé (`data-auto-track="false"`) : `app/javascript/audience.js` compte
chaque page marquée publique par le serveur. Ne pas le réactiver : il s'accroche à l'historique du
navigateur, et Turbo lui faisait suivre aussi `/admin`, recherches de noms comprises (corrigé le
17/12/2026). Ne sont jamais envoyés : les paramètres d'adresse, la page précédente du site, les
espaces membre et admin, les liens à code secret (mot de passe, activation, newsletter).

CSP (`config/initializers/content_security_policy.rb`) mise à jour :
`analytics.lecircographe.fr` ajouté à `script-src` (chargement du script)
et `connect-src` (beacon d'envoi des events) — sans ça le navigateur
bloque silencieusement le tracking.

### Pas d'enregistrement de sessions

`recorder.js` (heatmap, session replay) a tourné sur staging, puis a été retiré le 2026-12-15 : staging
contient de vraies fiches d'adhérents, et ce script filme ce qui s'affiche à l'écran.

### Credentials

Site staging créé (03/10/2026) : `website_id = 6a944fd7-3168-4fdc-b1a9-735479b90af5`.

```bash
bin/rails credentials:edit
```
```yaml
umami:
  staging:
    website_id: 6a944fd7-3168-4fdc-b1a9-735479b90af5
  production:
    website_id: <uuid du site prod>   # site "production" / lecircographe.fr dans l'admin Umami
```

Le `website_id` n'est pas un secret (il figure en clair dans le HTML de chaque page) :
le garder dans `credentials.yml.enc` ne pose pas de problème d'exposition au conteneur
staging. Le même fichier part en production (décision S5–S7) : rien à recopier.

### Une instance, deux sites, domaines verrouillés

Une seule instance Umami sert la production et le staging, avec **un site par environnement**
(`staging` → `staging.lecircographe.fr`, `production` → `lecircographe.fr`). Le tag du layout
passe `data-domains` (helper `umami_domain`, qui reprend l'hôte public de l'environnement
défini dans `action_mailer.default_url_options`) : le script ne compte une visite que sur
cet hôte. Une image staging ou prod lancée ailleurs (Docker en local, conteneur de test) avec
les mêmes credentials n'envoie donc rien dans les vraies statistiques.

À lancer en local (si tu as `config/master.key`) ou sur le VPS via
`bin/kamal app exec --interactive --reuse "bin/rails credentials:edit" -c config/deploy.staging.yml`
une fois la branche déployée — l'édition écrit dans `config/credentials.yml.enc`,
à committer et déployer ensuite.

## Page « Fréquentation » du backoffice

`/admin/audience` (menu Technique, super admin seulement, permission `audience.read`) affiche les
chiffres d'Umami sans y aller : visiteurs, pages vues, visites de la page de maintenance, courbe par
jour, pages les plus vues, provenance, sur 7, 30 ou 90 jours.

- **Chemin des données** : navigateur du visiteur → Umami ; puis Rails → API Umami
  (`Umami::Client`, `Admin::AudienceReport`) → page admin. La clé ne quitte jamais le serveur.
- **Cache** : 5 minutes. Une panne d'Umami affiche un message et n'est pas mise en cache.
- **Deux sites** : le choix Production / Staging apparaît dès que les deux `website_id` existent.
  Pendant la maintenance, `/admin` répond 503 en production : lire les chiffres de la production
  depuis le staging.

- **Clics importants** : `data-audience-event="nom"` sur un lien ou un bouton d'une page publique. Le nom doit
  être dans `Umami::EVENTS` et avoir son texte (`admin.audiences.show.events`). On ne suit que les clics
  absents de notre base : messages reçus et inscriptions à la newsletter s'y comptent déjà.

### Créer la clé API (une seule fois, pour les deux sites)

La clé hérite des droits de son compte : ne pas la créer avec `admin`, qui peut tout modifier.
Dans Umami, un compte ne voit que ses sites et ceux de ses équipes, d'où l'équipe ci-dessous.
Dans https://analytics.lecircographe.fr, connecté en `admin` :

1. Créer le site `production` (domaine `lecircographe.fr`) et noter son `website_id`.
2. Créer un utilisateur `monitor`, rôle « View only ».
3. Créer une équipe « Le Circographe » et y ajouter cet utilisateur, rôle « View only ».
4. Transférer les sites `staging` et `production` à cette équipe (réglages du site). Les `website_id` et
   l'historique ne changent pas.
5. Se connecter avec `monitor`, créer une clé API dans ses réglages : elle commence par
   `umami_` et n'est affichée qu'une fois.
6. La ranger dans les credentials (`bin/rails credentials:edit`), jamais dans une conversation ou un fichier en clair :

```yaml
umami:
  api_key: umami_…
  staging:
    website_id: 6a944fd7-3168-4fdc-b1a9-735479b90af5
  production:
    website_id: 706acfce-02ca-4d5d-9217-86d9b6ef0901
```

`bin/rails ops:preflight` signale une clé ou un site manquant. Messages de la page : « pas encore
configurées » = étape 6 ; « refuse l'accès » = clé révoquée, ou étapes 3-4 ; « ne répond pas » = Umami arrêté.

## Bug infra découvert en route : `.kamal/secrets`

En validant le déploiement staging, `RAILS_MASTER_KEY` arrivait vide dans
le conteneur malgré un secret GitHub Actions correctement configuré.
Cause : `.kamal/secrets` contenait un bloc `if/fi` et une expansion
`${VAR:-default}` — syntaxe que le résolveur de Kamal pour ce fichier
(gem Dotenv + extension maison, pas un vrai shell) ne gère pas. Silencieux,
sans erreur : le bloc `if` était ignoré, l'expansion laissait un `:-}`
littéral collé à la valeur. Invisible jusqu'ici car la prod n'a toujours
été déployée qu'à la main, dans un shell où la variable était déjà
exportée — jamais testée via la CI. Fixé dans `.kamal/secrets` (affectations
simples `KEY=$KEY` uniquement) ; **le fix doit encore être propagé vers
`main` avant le prochain déploiement prod via CI**, sinon le même bug
y referait surface.

## Reste à faire

- [ ] Effacer les visites de staging antérieures au 17/12/2026 (elles contiennent des pages d'admin et des noms cherchés), une fois le correctif déployé
- [x] Déployer le stack sur le VPS (prod + staging partagés)
- [x] Brancher la route `kamal-proxy` avec SSL
- [x] Code front (helper + tag layout + CSP)
- [x] Créer le site **staging** dans l'admin Umami, récupérer le `website_id`
- [x] Ajouter `umami.staging.website_id` aux credentials, déployer sur staging
- [x] Fixer `.kamal/secrets` (bug RAILS_MASTER_KEY vide en CI) — sur `dev`/`staging`
- [ ] Propager le fix `.kamal/secrets` vers `main` avant le prochain déploiement prod CI
- [x] Changer le mot de passe admin Umami par défaut (2026-12-17)
- [ ] Valider quelques jours de trafic staging dans le dashboard Umami
- [x] Verrouiller le comptage au domaine de chaque environnement (`data-domains`)
- [x] Créer le site **prod** (`lecircographe.fr`) dans l'admin Umami, ajouter `umami.production.website_id` à `credentials.yml.enc`
- [x] Créer la clé API en lecture seule et l'ajouter aux credentials (page « Fréquentation »)
- [x] Backup : service `umami-backup` (`pg_dump` toutes les 6 h), embarqué par le snapshot nocturne vers pCloud et le Drive de l'asso (voir `docs/operations/backup_restore.md`) — à démarrer sur le VPS
- [ ] Définir une politique de rétention des pageviews dans l'admin Umami
