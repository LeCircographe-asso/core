# Cold start & seeds — dev / staging / production

> **Statut** : stable | **Dernière vérification** : 2026-09-19
> **Sources de vérité** : `bin/docker-entrypoint`, `db/seeds.rb`, `app/services/seeds/profile.rb`, `config/database.yml`, `lib/tasks/create_super_admin.rake`.

Principe : **la production n'est jamais reseedée.** Une base de production ne reçoit que des données saisies par des humains (admin, membres) ou restaurées depuis Litestream. Un déploiement depuis staging n'apporte que du code et des migrations.

## 1. Trois profils de seeds

| Environnement | `db/seeds.rb` exécute | Comptes |
| --- | --- | --- |
| `development`, `test` | démo complète : remise à zéro de toutes les tables, comptes système, catalogue, événements, FAQ/CA/partenaires, population aléatoire | `super-admin@rails.com` / `123456`… |
| `staging` (défaut) | **contenu seul** : FAQ, conseil d'administration, partenaires — uniquement si leur table est vide | aucun |
| `staging` + `SEED_DEMO=true` (alias `reset_db_demo`) | démo complète, pour tester l'UX | idem dev |
| `production` | **contenu seul**, comme staging | aucun ; `SEED_DEMO=true` **lève une erreur** |

Le profil est choisi par `Seeds::Profile.demo?`. Le contenu seul ne supprime jamais rien : une table déjà remplie est ignorée (`= faq.rb ignoré : N Faq déjà présent(s)`), donc un `db:seed` manuel en production reste inoffensif.

Types d'adhésion (`MembershipType`) et formules de cotisation (`ContributionFormula`) ne sont **pas** seedés en staging/production : le super-admin ou un admin les saisit depuis l'interface pour initialiser l'application.

`db:prepare` (lancé par `bin/docker-entrypoint` à chaque boot) ne seed que lorsqu'il **crée** la base principale. Sur une base existante il applique seulement les migrations en attente.

## 2. Premier boot de production

1. `bin/docker-entrypoint` : si `storage/production.sqlite3` est absent, `litestream:restore -if-replica-exists`.
   - bucket joignable mais vide (tout premier déploiement) → INFO, on continue ;
   - bucket non configuré / injoignable / clés invalides → le conteneur **s'arrête** (la tâche Ruby sort en code 0 même en erreur, l'entrypoint lit donc sa sortie) ;
   - réplique trouvée → base restaurée, aucun seed.
2. `db:prepare` crée `primary` + `cache` + `queue` + `cable` depuis `db/*schema.rb` puis lance le seed de contenu.
3. `bundle exec kamal create_super_admin -c config/deploy.production.yml` (voir §3).

**Pré-requis** : les buckets Scaleway et les sections `litestream:` et `archive.production` dans `credentials.yml.enc` (`bin/rails credentials:edit`) avant le premier déploiement : voir [`production_checklist.md`](production_checklist.md) §0 et §2.

## 3. Créer le premier super-admin (SSH)

```bash
bundle exec kamal create_super_admin -c config/deploy.production.yml   # ou deploy.staging.yml
```

La tâche `circographe:create_super_admin` demande email, prénom, nom, puis le mot de passe **sans écho** (12 caractères minimum, confirmation). Elle passe par `People::Register` (Person + User liés), refuse de tourner si un super-admin existe déjà, et n'écrit le mot de passe ni dans l'environnement, ni dans l'historique du shell, ni dans le dépôt. Les admins suivants se créent depuis l'interface d'administration.

`circographe:seed_system_accounts` (comptes `123456`) est interdite en production.

## 4. Structure des bases

`production` **et `staging`** utilisent la structure **imbriquée** (`primary`, `cache`, `queue`, `cable`) exigée par Solid Cache / Solid Queue / Solid Cable, avec `config.cache_store = :solid_cache_store` et `config.active_job.queue_adapter = :solid_queue` dans les deux environnements. Staging répète donc le vrai boot de la production, jobs récurrents compris. Seule `storage/production.sqlite3` est répliquée par Litestream ; les trois autres bases se régénèrent depuis `db/cache_schema.rb`, `db/queue_schema.rb`, `db/cable_schema.rb` (les dossiers `db/*_migrate/` restent vides).

En structure plate (`production_cache:` au premier niveau), Rails prend ces clés pour des environnements distincts et l'app ne démarre pas : `spec/config/database_layout_spec.rb` protège ce point pour les deux environnements.

**Volume existant** : la base principale garde son chemin (`storage/staging.sqlite3`, `storage/production.sqlite3`), donc ses données sont conservées ; `db:prepare` crée les trois autres au boot suivant, sans reseed. Si un volume contient déjà des `*_cache/queue/cable.sqlite3` d'une ancienne image (ex. octobre 2025), les supprimer : ils sont régénérables et leur schéma est incompatible avec solid_cache 1.0.

Différences volontaires staging / production : Basic Auth (`StagingAuth`), mails (staging : Mailjet, clés `mailjet.sandbox` du compte perso ; production : Mailjet branché mais **éteint** tant que `MAILER_DELIVERIES_ENABLED` n'est pas `true`, voir [../mailers/mailjet.md](../mailers/mailjet.md)), pas de Litestream ; snapshot nocturne planifié en production seulement (lancé à la main sur staging pour répéter, vers `pcloud-crypt:staging-test`).

## 5. Répétition sur staging

```bash
bundle exec kamal reset_db -c config/deploy.staging.yml           # db:reset : schema:load + seeds de contenu
bundle exec kamal create_super_admin -c config/deploy.staging.yml
```

Se connecter, créer un admin depuis l'interface, saisir un type d'adhésion et une formule. C'est la procédure exacte à rejouer en production.
