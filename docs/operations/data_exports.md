# Exports CSV — CRM

> **Statut** : en place (code + specs), non déployé
> **Code** : `app/services/exports/`, `Admin::ExportsController#show`
> **Accès** : admin et super_admin (permission `exports.run`)

## Exports disponibles

| Clé | Grain | Filtre période sur |
|---|---|---|
| `payments` | un paiement (montant, part de don, détail, payeur) ; aussi filtrable comme la liste des paiements | `payments.created_at` |
| `payment_lines` | une ligne par élément payé (payeur + bénéficiaire) | `payments.created_at` |
| `memberships` | une adhésion | `started_at` |
| `contributions` | une cotisation | `purchased_at` |
| `attendances` | une présence | `date` |
| `donations` | un don (donateur + n° de reçu de don, non fiscal) | `payments.created_at` |
| `member_sheet` | une adhésion Cirque, au format du tableur importé | `started_at` |

URL : `/admin/exports/<clé>.csv?from=AAAA-MM-JJ&to=AAAA-MM-JJ` (bornes optionnelles, incluses).
Fichier : `<clé>_v<version>[_<from>_<to>]_<date du jour>.csv`, UTF-8 avec BOM (Excel), séparateur virgule.
Filtres en plus de la période : liste blanche par export (`filter_on`). `payments` accepte ceux de la liste
des paiements (`status`, `payment_method`, `search`, `donations_only`, `person_id`) ; le bouton « Exporter la
liste » de `/admin/payments` les transmet avec la période affichée. Les filtres utilisés sont notés au journal.

## Tableur des adhérents (`member_sheet`)

Mêmes colonnes, même ordre et mêmes formats que le fichier lu par l'import (`Imports::MemberRow::COLUMNS`) :
dates `JJ/MM/AAAA`, `oui`/`non`, montant `10` ou `19,99`, méthode en français. Les en-têtes sont ceux du
tableur (l'import lit par position). Numéro : le numéro Cirque de l'année où l'adhésion commence.
Adhésions en attente et autres catégories exclues ; seuls les paiements réussis sont repris. Une adhésion
offerte sort avec le prix de son tarif et la méthode « Offert » : l'import retrouve le tarif et enregistre
une adhésion offerte (paiement offert à 0, motif « Import CSV »).

Trois colonnes en plus, à la fin : `Contact d'urgence`, `Téléphone d'urgence` et `Motif tarif réduit`. L'import les reconnaît à leur
en-tête, pas à leur place (le Google Sheet a déjà une colonne « Remarques » après la date de paiement).

Avant l'envoi : `/admin/imports` liste les « Fiches à compléter » (naissance impossible, mineur sans contact
d'urgence, adhésion sans paiement, mode de paiement deviné par un ancien import). À l'import, une naissance, un
montant ou un mode de paiement illisible met la ligne en erreur : rien n'est deviné.

Non repris par le tableur : adhésions basiques, cotisations, présences, notes et comptes.

Usage : remplir une base vide (staging → production) ou démarrer le tableur de l'année suivante.
Au réimport, **rien n'est corrigé** : un numéro déjà connu est classé « déjà importé » (décision du
2026-12-14). Une correction se fait sur la fiche. L'apostrophe anti-formule (`'+33…`) est retirée à la relecture.

## Faire évoluer un export (les données vont changer)

Les en-têtes sont des clés techniques stables (snake_case anglais), pas des libellés : un outil
(tableur compta, réimport) peut s'y fier.

- **Ajouter une colonne** : la déclarer **à la fin** de la classe, sans changer la version.
- **Renommer, supprimer, réordonner, changer le sens d'une colonne** : incrémenter `export_version`.
  La version apparaît dans le nom du fichier, les consommateurs voient le changement.
- **Nouveau domaine** (ex. événements, dons) : nouvelle sous-classe de `Exports::Base`, ajoutée à
  `Exports::Catalog::ALL` et aux traductions `admin.exports.index.crm_exports.<clé>`.

Le spec `spec/services/exports/catalog_spec.rb` fige la liste exacte des en-têtes par version :
toute modification échoue tant que le spec (et la version si nécessaire) n'est pas mis à jour
consciemment.

## Sécurité / RGPD

- Chaque export est tracé : log `[export.audit] user_id=… export=… version=… from=… to=… rows=…`
  et notification `export.admin` (`ActiveSupport::Notifications`), écrite au journal (`JournalEntry`).
  Les deux exports plus anciens, « Tous les utilisateurs » (`Exports::People`) et « Newsletter »
  (`Exports::NewsletterSubscribers`), passent par le même chemin depuis le 2026-12-22 : mêmes colonnes
  et mêmes noms de fichiers qu'avant, hors catalogue.
- Les valeurs commençant par `= + - @` sont préfixées d'une apostrophe (injection de formules tableur).
- Les fichiers contiennent des données personnelles : ne pas les stocker hors des outils de l'asso.
