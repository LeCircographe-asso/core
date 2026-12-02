# Checklist d'ouverture de la production

> **Statut** : stable | **Dernière vérification** : 2026-12-02 (lot 1, décisions S5–S7)
> **Sources de vérité** : `app/services/ops/preflight.rb`, `lib/tasks/ops.rake`, `config/deploy.production.yml`, `config/recurring.yml`, [`../backup-restore.md`](../backup-restore.md).

Ordre à suivre. Une case = une action vérifiable ; ne pas passer à l'étape suivante tant qu'une case reste ouverte.

## 1. Staging avec les vraies données

- [ ] Snapshot de la base staging, puis promotion `dev` → `staging` (GitHub → Actions → `deploy-promote-staging` → `PROMOTE`). Les migrations des lots 4 et 5 suppriment des tables et colonnes : sans snapshot, pas de retour arrière (voir [`../development/testing.md`](../development/testing.md#7-migrations-règle-s8-2026-12-02)).
- [ ] Passage à l'heure de Paris (`20261202230000_convert_wall_clock_times_to_paris`) : déployer quand personne ne saisit (une ligne écrite par l'ancienne image après la migration serait décalée de 1 ou 2 h). Retour à l'image précédente : annuler aussi cette migration **avant** (`bin/rails db:migrate:down VERSION=20261202230000`), sinon les heures affichées sont fausses.
- [ ] Import du CSV de l'année complète, puis lecture du rapport (`/admin/imports`).
- [ ] Erreurs corrigées dans le Google Sheet (export « lignes à reprendre »), conflits arbitrés, ré-import sans nouveau doublon.
- [ ] Parcours réels testés sur staging : comptoir, activation de compte, contact, galerie, événement.

## 2. Credentials et clé de production

- [ ] `RAILS_MASTER_KEY` de production déchiffre le `config/credentials.yml.enc` de `staging` (c'est ce fichier qui partira en production) :
  ```bash
  git checkout staging && RAILS_MASTER_KEY=<clé de prod> bin/rails runner 'puts Rails.application.credentials.config.keys.sort'
  ```
  Une erreur `InvalidMessage` = la clé ne correspond pas : recréer les credentials avant la promotion.
- [ ] Renseignés : `mailjet.production` (`api_key`, `secret_key`), `litestream` (bucket, clés, endpoint), `umami.production.website_id`, `secret_key_base`.
- [ ] `rclone.conf` déployé sur le serveur avec le remote `pcloud-crypt` (voir [`../backup-restore.md`](../backup-restore.md)).

## 3. Sauvegardes

- [ ] Réplication Litestream active (`LITESTREAM_REPLICATE_IN_PUMA: true`, dashboard Litestream accessible).
- [ ] Snapshot nocturne présent dans `config/recurring.yml` et premier fichier visible sur pCloud le lendemain.
- [ ] **Restauration testée** : section « Restauration testée réellement » de [`../backup-restore.md`](../backup-restore.md), résultat noté ici avec la date.

## 4. Code en production

- [ ] `main` réconciliée avec `staging` (PR `merge -s ours`, décision S6 ; remplace #560).
- [ ] Promotion `staging` → `main` (Actions → `deploy-promote-main` → `PROMOTE`), déploiement `deploy-production` vert.
- [ ] Pré-vol sur le serveur :
  ```bash
  bin/kamal app exec -c config/deploy.production.yml "bin/rails ops:preflight"
  ```
  Attendu à ce stade : aucun `FAIL` sauf `Envoi des emails activé` ; `WARN` sur le mode maintenance.

## 5. Ouverture

- [ ] `config/deploy.production.yml` : `MAILER_DELIVERIES_ENABLED: true`, `MAINTENANCE_MODE: false` (`SEO_INDEXABLE` est déjà à `true`), puis redéploiement.
- [ ] Pré-vol : « Ready. » sans `WARN` restant non assumé.
- [ ] Email de test reçu hors spam (SPF/DKIM `pass`), filtres Gmail créés ([`../mailers/mailjet.md`](../mailers/mailjet.md)).
- [ ] Message de test via `/contact` reçu et visible dans « Messages reçus ».
- [ ] `curl -I https://lecircographe.fr/up` → 200.
