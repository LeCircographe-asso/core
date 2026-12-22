# Mailjet & envoi d'emails

> **Statut (2026-10-03)** : dev = Letter Opener Web · staging = Mailjet (compte perso, `sandbox`) · production = branchée sur Mailjet (compte Circographe) mais **éteinte**.

## Principe

| Env | Livraison | Clés | Mails réellement envoyés ? |
| --- | --- | --- | --- |
| development | `:letter_opener_web` ([development.rb](../../config/environments/development.rb)) | aucune | **Non** — consultation sur `http://localhost:3000/letter_opener` |
| test | `:test` | aucune | Non |
| staging | SMTP `in-v3.mailjet.com:587` ([staging.rb](../../config/environments/staging.rb)) | `credentials.yml.enc` → `mailjet.sandbox` (compte **perso**) | **Seulement à l'équipe** : filtre `StagingMailGuard` (voir ci-dessous) |
| production | SMTP `in-v3.mailjet.com:587` ([production.rb](../../config/environments/production.rb)) | `credentials.yml.enc` → `mailjet.production` (compte **Circographe**) | **Non tant que `MAILER_DELIVERIES_ENABLED` ≠ `true`** |

Staging et production partagent `credentials.yml.enc` et sa clé (décision S5–S7, voir [checklist de production §0](../operations/production_checklist.md#0-accès-comptes-et-clés)) : chaque environnement ne lit que sa section, mais le conteneur staging peut déchiffrer `mailjet.production`. Risque assumé jusqu'à une éventuelle séparation dans `production.yml.enc`.

## Staging : testable, sans jamais écrire à un adhérent

Le staging contient des données de test et contiendra bientôt de vrais adhérents (import CSV). Le filtre [`StagingMailGuard`](../../app/mailers/staging_mail_guard.rb), branché uniquement dans `staging.rb`, passe sur **chaque** mail, rappels d'expiration compris :

| Destinataire | Ce qui se passe |
| --- | --- |
| dans `MAIL_ALLOWLIST` (adresses ou `@domaine`, séparés par des virgules) | reçu normalement |
| tout autre (To, Cc, Bcc) | retiré ; si `MAIL_REDIRECT_TO` est défini, le mail y part, sujet préfixé `[staging → destinataire d'origine]` et en-tête `X-Staging-Original-Recipients` ; sinon il n'est pas envoyé |
| rien de configuré | **aucun mail ne part** |

Réglage : variables GitHub (*Settings → Secrets and variables → Actions → Variables*) `STAGING_MAIL_ALLOWLIST` et `STAGING_MAIL_REDIRECT_TO`, prises en compte au prochain déploiement staging. Ce sont des adresses, pas des secrets ; elles ne sont jamais écrites dans le dépôt.

Vérifier un flux : chaque mail laisse une ligne `[StagingMailGuard] delivered|redirected|suppressed` (adresses masquées) dans les logs, `pro-applogs staging grep StagingMailGuard 1d`. Déclencher les rappels tout de suite, sans attendre leur heure : `bin/kamal app exec --reuse "bin/rails runner 'MembershipExpirationReminderJob.perform_now(immediately: true)'" -c config/deploy.staging.yml` (adhésions actives qui expirent dans exactement 30 jours).

## Production : « branché mais éteint »

`production.rb` fixe `perform_deliveries` à `ENV["MAILER_DELIVERIES_ENABLED"] == "true"` (défaut : faux). Le flag est posé à `false` dans `config/deploy.production.yml`. Éteint, les mails sont construits et journalisés mais jamais transmis à Mailjet : aucune erreur, aucun envoi. `spec/config/mailer_delivery_spec.rb` verrouille ce comportement.

**Allumer** (uniquement après validation du parcours en staging) :
1. Clés `mailjet.production.api_key` / `secret_key` présentes dans `credentials.yml.enc`.
2. `MAILER_DELIVERIES_ENABLED: true` dans `config/deploy.production.yml`, PR, promotion, redeploy.
3. Envoyer **un seul** mail de test (mot de passe oublié) à une adresse de l'équipe, vérifier SPF/DKIM dans les en-têtes.

## Domaine et adresses

- Domaine `lecircographe.fr` validé chez Mailjet via le lien IONOS : SPF unique (`include:spf.mailjet.com` + `include:_spf-eu.ionos…`), DKIM `mailjet._domainkey`, DKIM IONOS, DMARC géré par IONOS (CNAME). Un seul SPF dans la zone, à ne jamais dupliquer.
- Les mails du site partent de `contact@lecircographe.fr` (`sender_email` de `config/association.yml`, décision du 2026-12-22) : une réponse arrive à l'équipe, et l'adresse peut porter une photo de profil. L'envoi est autorisé par la validation du domaine.
- `contact@lecircographe.fr` : boîte IONOS Email Basic avec redirection vers le Gmail de l'association ; Gmail « Envoyer en tant que » via `smtp.ionos.fr:587` pour répondre depuis cette adresse.
- Staging (compte perso) ne peut pas envoyer depuis `@lecircographe.fr` (domaine non validé sur ce compte) : l'expéditeur doit y être une adresse validée sur le compte perso, via `MAILER_FROM` (variable GitHub `STAGING_MAILER_FROM`, à créer avant le déploiement ; absente, staging utilise `contact@lecircographe.fr`).

## Mailers

`UserMailer` (bienvenue, bienvenue par admin, rappel d'expiration, changement d'email), `PasswordsMailer` (reset, changed), `AccountActivationMailer` (lien « Activer mon espace »), `DonationMailer` (reçu), `ContactMailer` (notification interne d'un message du formulaire de contact).

### Design

Un seul gabarit, `layouts/mailer.html.erb` : bandeau vert, titre (l'objet du mail, ou `@email_title`), texte, puis en bas le logo, l'adresse et les liens. Les boutons, liens et encarts viennent de [`MailerHelper`](../../app/helpers/mailer_helper.rb) : pas de classe CSS ni de `<style>` dans un mail, les messageries les ignorent. Les logos sont des PNG de `public/` (`email-logo.png`, `email-icon.png`) : Outlook n'affiche pas le WebP, et leur adresse ne doit pas changer, sinon les mails déjà reçus perdent leur logo.

Voir tous les mails sans en envoyer : `http://localhost:3000/rails/mailers` en développement (exemples dans `spec/mailers/previews`). Un nouveau mail doit y avoir son exemple et une version texte : `spec/mailers/previews_spec.rb` le vérifie.

### Heure d'envoi

Les rappels d'expiration sont le seul envoi groupé. `MembershipExpirationReminderJob` tourne à 8 h et donne à chaque mail une heure au hasard entre 9 h et 18 h, du lundi au vendredi ; ceux du week-end partent le lundi. Au moment de partir, le rappel est abandonné si l'adhésion a été remplacée, prolongée ou supprimée entre-temps. Les autres mails répondent à une action (mot de passe, contact, réservation…) et partent tout de suite.

## Expéditeur, Reply-To et objets (lot 2, C5–C7)

- **From** : `Le Circographe <contact@lecircographe.fr>` (`config.action_mailer.default_options` : `config/application.rb`, `production.rb`) ; staging : `MAILER_FROM` sinon cette valeur.
- **Reply-To** : une seule règle, posée dans `ApplicationMailer#mail` : `contact@lecircographe.fr` sur tous les mails, y compris ceux de sécurité (décision du 2026-12-22 ; sur staging, où l'expéditeur est une adresse perso, c'est ce qui fait arriver les réponses à l'équipe). Deux exceptions : les emails de réservation de salle répondent à l'adresse qui reçoit les demandes de salle (`RoomBooking#team_email`), la notification du formulaire de contact répond au visiteur.
- **Phrase de fin** : le gabarit termine chaque mail écrit à une personne par « Une question ? Réponds simplement à cet email, l'équipe te lira. » (`mailers.layout.reply_invite`). Un mailer la coupe avec `self.invites_reply = false` : notification de contact et alerte de sauvegarde (internes), réservation de salle (sa propre phrase, au vouvoiement). Les mails de sécurité ajoutent « Ce n'est pas toi ? Réponds vite à cet email, ou écris-nous depuis la page contact du site ».
- **Objets** : pas de préfixe sur les mails aux membres depuis le 2026-12-22 (le nom de l'expéditeur dit déjà qui écrit ; `ApplicationMailer.subject_prefix` vaut `nil`). Ceux de la réservation de salle gardent `[Le Circographe · Salle]` (`RoomBookingMailer.subject_prefix`), dont dépend le filtre `Salle`. La notification de contact porte `[Contact · <Sujet>] <Nom>` (étiquette stable : la changer casse les filtres) ; la réponse écrite depuis l'admin reprend le même objet.
- **Répondre depuis l'admin** : les liens ouvrent un nouveau message dans le Gmail commun si `gmail_account` est rempli dans `config/association.yml`, sinon la messagerie par défaut de l'appareil (`Admin::TeamMailHelper`). Qui répond où : [parcours §11](../domain/happy_path_flows.md#11-message-de-contact-et-demande-de-salle).
- **Routage du contact** : `CONTACT_EMAIL_GENERAL` (défini dans `config/deploy.production.yml` et `config/deploy.staging.yml`), et optionnellement `CONTACT_EMAIL_TECHNICAL`, `CONTACT_EMAIL_PARTNERSHIP`, `CONTACT_EMAIL_CREATIVE_HOSTING`. Chaque message est d'abord enregistré (admin « Messages reçus ») : une adresse manquante ne perd rien.

### Filtres Gmail conseillés (boîte de l'association)

| Critère (« Contient les mots ») | Libellé |
|---|---|
| `subject:"Contact Question générale"` | `Contact/Général` |
| `subject:"Contact Partenariat"` | `Contact/Partenariat` |
| `subject:"Contact Technique"` | `Contact/Technique` |
| `{subject:"Contact Temps" subject:"Circographe Salle"}` | `Salle` |

Gmail ignore les crochets et le point médian : les critères n'en contiennent pas. Cocher aussi « Ne jamais envoyer dans le spam ». Il n'y a plus de filtre `Membres` : sans préfixe dans l'objet, les réponses des membres n'ont plus de marque commune et arrivent dans la boîte de réception, sans libellé. `Salle` réunit la demande du formulaire et les réponses des compagnies aux emails de réservation. Les textes exacts sont verrouillés par `spec/mailers/contact_mailer_spec.rb` et `spec/mailers/room_booking_mailer_spec.rb`.

Les alias `contact+partenariat@…` ne sont à utiliser dans `CONTACT_EMAIL_*` qu'après avoir vérifié qu'IONOS les accepte (sinon rebond) : le filtre par objet suffit.

## Checklist avant d'allumer la production

- [ ] Parcours validé en staging : mot de passe, bienvenue, rattachement de compte, reçu de don, contact, rappels
- [ ] Liens des mails corrects par environnement (pas d'URL de prod en dur)
- [ ] Liens de désinscription newsletter fonctionnels (RGPD)
- [ ] `mailjet.production` renseigné, `RAILS_MASTER_KEY` de production isolée de staging
- [ ] Mail de test reçu hors spam, SPF/DKIM `pass`
- [ ] Gestion des rebonds (bounces) décidée
