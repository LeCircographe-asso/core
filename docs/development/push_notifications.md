# Notifications push (PWA)

> **Statut** : draft (branche exploratoire, interrupteur éteint)
> **Public cible** : contributeur
> **Dernière vérification** : 2026-12-19
> **Sources de vérité** :
> - `app/javascript/controllers/push_controller.js`, `app/views/settings/_push_card.html.erb`
> - `app/controllers/push_subscriptions_controller.rb`, `app/controllers/concerns/push_device.rb`
> - `app/models/push_subscription.rb`, `app/jobs/push_notification_job.rb`
> - `app/views/pwa/service-worker.js`, `config/initializers/web_push.rb`

## L'idée en une minute

Notre serveur ne parle **jamais** directement au téléphone. Il dépose un message chiffré chez le **service push** du navigateur (Apple, Google ou Mozilla), qui garde le contact avec l'appareil et le lui livre, même si le site est fermé.

```mermaid
sequenceDiagram
    participant T as Téléphone
    participant R as Notre Rails
    participant P as Service push (Apple / Google)
    Note over T,R: 1. S'abonner (une fois par appareil)
    T->>T: Touche « Activer », accepte la question
    T->>P: Demande une adresse, avec notre clé publique
    P-->>T: Adresse (endpoint) + clés de chiffrement
    T->>R: Formulaire : on enregistre une PushSubscription
    Note over R,T: 2. Envoyer (à chaque notification)
    R->>R: PushNotificationJob chiffre et signe
    R->>P: POST vers l'adresse
    P->>T: Livre le message
    T->>T: Le service worker affiche la notification
```

| Mot | Ce que c'est |
| --- | --- |
| **Service worker** | Petit script que le navigateur garde installé et réveille à l'arrivée d'un message, page fermée. |
| **Endpoint** | L'adresse de *cet appareil* chez Apple ou Google. Un compte avec un téléphone et un PC en a deux. |
| **Clés VAPID** | La signature de notre serveur : seul celui qui a la clé privée peut écrire à nos abonnés. Gratuit, sans compte Apple ni Firebase. |
| **`p256dh`, `auth`** | Clés de l'appareil : Apple et Google transportent le message sans pouvoir le lire. |

## Qui fait quoi dans le code

1. **`push_controller.js`** montre l'état de l'appareil, demande la permission, obtient l'adresse et la met dans un formulaire Rails normal.
2. **`PushSubscriptionsController`** enregistre l'appareil et pose un cookie signé, qui dit ensuite « cet appareil, c'est cet abonnement ».
3. **`PushNotificationJob`** envoie à **un** appareil. Un job par appareil : un nouvel essai ne notifie pas les autres deux fois.
4. **`service-worker.js`** affiche la notification, puis ouvre la bonne page quand on la touche.

Envoyer à quelqu'un, depuis n'importe quel code Rails :

```ruby
user.push_subscriptions.each do |device|
  PushNotificationJob.perform_later(device, title: "Stage d'acrobatie", body: "Demain à 19 h", path: "/actualites")
end
```

## iPhone et Android

| | iPhone, iPad | Android |
| --- | --- | --- |
| Version | iOS 16.4 ou plus | Chrome, Firefox, Edge récents |
| Installer l'app d'abord | **Obligatoire** : Safari, Partager, « Sur l'écran d'accueil », puis ouvrir depuis l'icône | Non, mais conseillé |
| Permission refusée | La question ne revient pas : il faut passer par les réglages | Idem |
| Message reçu sans rien afficher | Safari **coupe l'abonnement** | À éviter aussi |
| Trop d'envois | — | Chrome limite les sites bavards et retire la permission des sites plus visités |

Sur iPhone, l'app installée a ses propres cookies : il faut s'y connecter, même si on est déjà connecté dans Safari.

## Choix faits, et pourquoi

- **Gem `web-push`** (chiffrement et signature) plutôt que `action_push_web` de Basecamp : celle-ci en est restée à la version 0.0.1 d'août 2025. `action_push_native` sert aux applications des stores, pas à une PWA.
- **Format « Declarative Web Push »** (`web_push: 8030`) : Safari 18.4 et plus l'affiche seul, les autres navigateurs le passent au service worker. Un seul format pour tous.
- **Adresses limitées aux services push connus** : l'adresse vient du navigateur et le serveur y envoie une requête. Sans ce filtre, on pourrait lui faire appeler une adresse interne (faille SSRF).
- **Se déconnecter coupe les notifications de l'appareil** (ordinateur partagé à l'accueil). La fin de session par inactivité ne les coupe pas, sinon l'équipe les perdrait au bout de 15 minutes.
- **404 ou 410** : l'appareil n'existe plus, on l'oublie. Sauf s'il a moins d'une minute : Google répond parfois 410 juste après l'abonnement (constaté en test), on réessaie donc 10 secondes plus tard.

## Essayer en local

1. `bin/rails push:keys`, puis copier les deux lignes dans `.env.local`.
2. `bin/rails db:migrate`, puis relancer `bin/dev`.
3. En super admin, allumer « Notifications sur le téléphone » dans `/admin/feature_flags`.
4. Ouvrir `/settings` sur `http://localhost:3000`, activer, envoyer le test.

`localhost` est la seule adresse acceptée sans HTTPS : **un vrai téléphone demande staging** (ou un tunnel HTTPS).

Pour voir ce qui se passe : outils de développement de Chrome, onglet *Application* → *Service workers* (bouton *Push*) et *Manifest*.

## Essayer sur staging

1. Générer une paire **différente** de celle de développement. La clé privée ne va ni dans git ni dans une issue.
2. L'ajouter aux credentials avec `bin/rails credentials:edit`, rangée par environnement (staging et production partagent ce fichier). Rien à changer dans Kamal : le serveur reçoit déjà `RAILS_MASTER_KEY`.

   ```yaml
   vapid:
     staging:
       public_key: …
       private_key: …
   ```

   Les variables `VAPID_PUBLIC_KEY` et `VAPID_PRIVATE_KEY`, si elles existent, passent avant.
3. Déployer, allumer l'interrupteur, installer l'app sur un iPhone et sur un Android.

**Ne pas changer les clés ensuite** : tous les appareils abonnés seraient perdus et chacun devrait réactiver.

## Avant d'ouvrir aux membres

- [ ] Essai sur un vrai iPhone et un vrai Android (pas encore fait ; testé seulement avec Chrome sur PC). Sur staging, vérifier que le mot de passe du site ne gêne pas l'app installée.
- [ ] Décider **quelles** notifications, pour **qui** (événement annulé, fin d'adhésion, fermeture exceptionnelle…) et si chacun peut choisir par type.
- [ ] Politique de confidentialité : adresse push et navigateur enregistrés par appareil, passage par Apple, Google ou Mozilla.
- [ ] Rien de personnel dans le texte : il s'affiche sur l'écran verrouillé.

## Sources

- [Apple, Sending web push notifications](https://developer.apple.com/documentation/usernotifications/sending-web-push-notifications-in-web-apps-and-browsers)
- [WebKit, Web Push for Web Apps on iOS](https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/) et [Declarative Web Push](https://webkit.org/blog/16535/meet-declarative-web-push/)
- [Chrome, limites d'envoi](https://developer.chrome.com/blog/web-push-rate-limits) et [question de permission sur Android](https://developer.chrome.com/blog/notification-prompts-android)
- [Gem web-push](https://github.com/pushpad/web-push)
