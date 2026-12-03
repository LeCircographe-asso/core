# Guide de tests — Le Circographe

> **Statut** : stable
> **Public cible** : contributeur
> **Dernière vérification** : 2026-12-01 (condensé : exemples corrigés selon l'API réelle, inventaire 2025 retiré)
> **Sources de vérité** : `spec/`, `spec/spec_helper.rb`, `spec/rails_helper.rb`, `bin/rspec`, `bin/test*`, `.github/workflows/ci-dev.yml`.

Vocabulaire : [`../glossary.md`](../glossary.md). Priorisation par zones : [`../architecture/models.md`](../architecture/models.md#3-classification-par-zones). Règles à tester : [`../domain/business_logic.md`](../domain/business_logic.md).

## 1. Principes

- **Red → Green → Refactor.** Un bug se reproduit d'abord dans un test.
- **Tester le comportement métier, pas l'implémentation** : on vérifie ce qu'un membre, un paiement ou une présence devient, pas quelle méthode a été appelée.
- **Où tester quoi** :
  - modèle : validations, scopes, règles portées par le modèle (`Person#membership_purchase_kind`, `Contribution#can_use?`) ;
  - service : orchestration et transaction, contrat `Result`, retour arrière en cas d'échec (`FrontDesk::Checkout`, `People::*`) ;
  - request spec : accès par rôle/permission, workflow nominal, échec de validation, code HTTP, réponse Turbo Stream. Pas de controller specs ;
  - composant : rendu selon l'état (`render_inline`).
- **Une règle qui change** : test rouge → décider bug ou évolution → si évolution, mettre à jour `business_logic.md` **et** le test, dans la même PR.

## 2. Outillage

- `rspec-rails`, `factory_bot_rails`, `shoulda-matchers`, `simplecov`, ViewComponent test helpers.
- `spec/spec_helper.rb` : SimpleCov, **seuil minimum 58 %** (`minimum_coverage`), bloquant sur la suite complète uniquement.
- `spec/rails_helper.rb` : Rails, Shoulda Matchers. `spec/support/` : `authentication_helpers.rb` (`login_as(user)`), `sqlite_test_setup.rb`, `truncation_helper.rb`, `matchers/`.
- Locale par défaut `:fr` : dans les assertions, utiliser `I18n.t("…")` plutôt que du texte en dur ; comparer le **texte visible** (`render_inline(...).text`, `Nokogiri`) ou `CGI.escapeHTML` quand une apostrophe est échappée dans le HTML.

## 3. Patterns du projet

### Contrat `Result` des services

```ruby
result = People::MembershipCreator.new(person:, membership_type_id: type.id, recorded_by_id: admin.id).call
expect(result.success?).to be(true)
expect(result.membership).to be_present
expect(result.payment.total_cents).to eq(type.price_cents)
```

Un échec renvoie `success?` faux et un `message` ; tester aussi que **rien n'a été écrit** :

```ruby
expect { checkout(items: [ { person_id: child.id, contribution_formula_id: pack10.id } ]) }
  .not_to change { [ Payment.count, Membership.count, Contribution.count ] }
```

### Request specs (accès, Turbo)

```ruby
before { login_as(create(:user, :volunteer, person: create(:person))) }

it "records the visit" do
  post admin_front_desk_checkout_path, headers: { "Accept" => "text/vnd.turbo-stream.html" },
       params: { checkout: { payer_id: person.id, payment_method: "card",
                             items: { person.id.to_s => { person_id: person.id, membership_type_id: circus.id } } } }
  expect(response.body).to include('action="replace"')
end
```

Accès refusé : vérifier la redirection **et** l'absence d'effet (`not_to change(Model, :count)`). Le catalogue de permissions a sa spec par rôle (`spec/requests/admin/volunteer_permissions_spec.rb`).

### Instrumentation

```ruby
expect { creator.call }.to instrument("contribution.created")
```

### Temps

`include ActiveSupport::Testing::TimeHelpers` puis `travel_to` pour les bornes de période (fin de semaine, fin de mois, expiration à 30 jours). Attention aux `let` paresseux : une donnée cherchée par une requête doit exister **avant** la requête (`let!` ou référence explicite).

### Factories

Traits disponibles (`spec/factories/`) : `:admin`, `:volunteer`, `:super_admin` (users) ; `:basic`, `:circus`, `:circus_reduced` (types) ; `:day`, `:trimester`, `:annual`, `:pack10` (formules) ; `:active`, `:current`, `:expiring`, `:expired`, `:past` (adhésions — `:expired` seul a une date de fin avant le début : le combiner avec `:past`).

### Garde-fou des traductions

`spec/requests/admin/translations_spec.rb` rend toutes les pages admin GET et échoue sur une clé manquante ; `bundle exec rake i18n:check_keys` vérifie la parité `fr.yml` / `en.yml`.

## 4. Commandes

SQLite n'accepte qu'un écrivain : ne pas lancer deux suites en parallèle. `bin/rspec` sérialise les runs (`flock`).

```bash
bin/rspec spec/services/front_desk/checkout_spec.rb   # ciblé
bin/test                                            # suite complète + couverture
bin/test_fast                                       # models + services
bundle exec rspec --only-failures
bundle exec rubocop --force-exclusion               # même règles que la CI
```

Rapport de couverture : `coverage/index.html` (un run ciblé ne vérifie pas le seuil global).

## 5. CI

`.github/workflows/ci-dev.yml` sur chaque PR :

- `lint` : `bin/rubocop --format github --force-exclusion` (baseline `rubocop-rails-omakase`, cops activés par petits lots) ;
- `security` : Brakeman + bundler-audit ;
- `test` : suite RSpec complète en quatre groupes simultanés, chacun dans sa copie de l'app (`bin/ci_test`) + seuil SimpleCov ;
- `docker-cache-warm` : build de l'image, sur `dev` et sur les PR qui touchent Docker, les gems ou `config/` (attrape un démarrage Rails cassé, ex. option de gem renommée).

Autres workflows : `ci-auto-lint.yml` (autocorrect), `ci-docker-cache.yml`, `deploy-promote-staging.yml` / `deploy-staging.yml` (dev → staging), `deploy-promote-main.yml` / `deploy-production.yml` (staging → main, déclenché à la main). Détail : [`../operations/deployment.md`](../operations/deployment.md).

Une PR n'est fusionnée qu'avec la CI verte ; un test n'est jamais désactivé pour passer.

## 6. Dépannage

- **`SQLite3::BusyException`** : une autre suite tourne ; attendre ou passer par `bin/rspec`.
- **Seuil de couverture** : seule la suite complète l'applique ; ajouter les tests manquants plutôt que baisser `minimum_coverage`.
- **Échec qui ne passe qu'en CI** : relancer avec la même graine (`--seed`, affichée en fin de run).
- **Tests lents** : `bin/test_fast` pendant l'itération ; `build` / `build_stubbed` quand la persistance est inutile.

## 7. Migrations (règle S8, 2026-12-02)

Une migration qui supprime une table ou une colonne (ou réécrit des données) part **dans la version suivante** de celle qui arrête de s'en servir : l'image précédente doit pouvoir tourner sur la base migrée (détail : [`../operations/deployment.md`](../operations/deployment.md#migrations-et-donnees)). Exceptions passées à connaître : `account_claims`, `event_attendees` et les anciennes colonnes d'`events` ont été supprimées dans la même version (lots 4 et 5) : faire un snapshot de la base avant de les déployer.

## 8. Contournements de validations (`Rails/SkipsModelValidations`)

- `intentional_batch` (sous transaction, commenté) : `People::AccountMerger` (transfert des relations), `Versionable` (clôture des versions), `Payment#handle_user_deletion`, `Imports::MemberImportService` (date de paiement historique), `People::AccountInviter` (horodatage de l'invitation).
- Toute fusion de fiches passe par `People::AccountMerger`.

## Documentation liée

[`../domain/business_logic.md`](../domain/business_logic.md) · [`../domain/happy_path_flows.md`](../domain/happy_path_flows.md) · [`../architecture/services.md`](../architecture/services.md) · [`../architecture/controllers.md`](../architecture/controllers.md) · [`../architecture/models.md`](../architecture/models.md)
