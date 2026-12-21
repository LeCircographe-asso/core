# Import des fiches d'adhésion papier

> **Statut** : internal (reprise unique)
> **Code** : `app/services/intake/`, `lib/tasks/intake.rake`

Les fiches scannées sont lues par une IA installée sur l'ordinateur (Ollama), puis préparées au format du tableur
des adhérents Cirque. L'import lui-même est celui de l'admin (`/admin/imports`). Ces commandes n'écrivent rien en
base, et les fichiers restent hors du dépôt, dans `~/intake-data` (ou `INTAKE_DIR`).

| Étape | Commande | Résultat |
|---|---|---|
| 1. Préparer | exporter le tableur en CSV | `~/intake-data/adherents.csv`, et les scans (PDF, PNG ou JPEG) dans `scans/` |
| 2. Lire | `LIMIT=10 bin/rails "intake:extract[~/intake-data/scans]"`, puis sans `LIMIT` | `intake.csv`, une ligne par image ou par page de PDF (une fiche par page) ; relancer reprend là où ça s'est arrêté |
| 3. Relire | `bin/rails intake:review` | page `http://localhost:4747` : le scan à côté des champs, les fiches douteuses d'abord |
| 4. Produire | bouton « Créer le fichier à importer », ou `bin/rails intake:export` | `a_importer.csv` : les fiches prêtes qui manquent au tableur |
| 5. Importer | `/admin/imports` | rapport ligne à ligne, conflits à arbitrer |

La page de relecture ne tourne que sur l'ordinateur, le temps de la commande ; elle ne fait pas partie du site. Chaque
enregistrement refait le contrôle de toutes les fiches. « Mettre de côté » écarte une page vide, un doublon ou une
adhésion Basique (`reviewed` = `non`). Quand une feuille porte plusieurs membres, « Une autre personne sur cette page »
garde ce qui est tapé, sans valider la fiche, et ouvre une fiche vide à côté du même scan (nommée `… p.012 #2`) ; l'IA
ne la lit pas, elle se remplit à la main. Sans la page : `bin/rails intake:check`, corriger `intake.csv` dans un tableur,
mettre `1` dans `reviewed`, puis `intake:export`. Une ligne `error` n'est jamais exportée, même relue.

Réglages : `INTAKE_DIR`, `INTAKE_YEAR` (2026), `INTAKE_MODEL` (`qwen3-vl:8b-instruct`), `INTAKE_SECOND_MODEL` (`qwen2.5vl:7b`).

Chaque fiche est lue trois fois : la page entière par les deux modèles, et la partie manuscrite agrandie par le premier.
Ce que deux lectures sur trois disent est gardé. Un désaccord est signalé en jaune ; pour le numéro, la naissance,
l'e-mail, le téléphone et le code postal, une seule lecture différente suffit. Une erreur commune passe inaperçue.

## Mesurer la lecture

`bin/rails "intake:measure[~/intake-data/scans]"` relit les fiches déjà corrigées et compte les écarts par champ. Elle
n'affiche que des nombres et ne change rien.

`bin/rails "intake:ink[~/intake-data/scans]"` fait la même chose en quelques secondes, sans IA, pour ce qui est entouré
ou coché : elle liste les pages où l'encre mesurée dit autre chose que la fiche validée, avec la mesure, et la quantité
d'encre dans les cases. Elle n'affiche ni nom ni écriture (une profession écrite à la main est masquée).

## Adhérents déjà connus

Les fichiers `adherents*.csv` du dossier (par exemple `adherents_2025.csv`) servent à reconnaître quelqu'un : nom proche et
même naissance, e-mail ou téléphone. Ce qui diffère de peu est proposé, à cocher ; une nouvelle adresse e-mail ou un
nouveau numéro ne l'est pas.

## Motif du tarif réduit

Lu dans les cases en bas de la fiche, et écrit dans la colonne `Motif tarif réduit`, que l'import de l'admin reconnaît à
son en-tête. Les quatre motifs sont exportés (décision du 2026-12-20).
`bin/rails "intake:reasons[~/intake-data/scans]"` remplit ce champ sur les fiches déjà lues, sans toucher au reste.

## Adresses, e-mails, téléphones

- **Adresses** : `intake:check` et la page de relecture les comparent à la Base Adresse Nationale, comme le site. Seuls
  l'adresse, le code postal et la ville sont envoyés, jamais un nom ni un contact ; `INTAKE_ADDRESSES=off` l'évite. La
  même adresse écrite autrement est mise au propre. Une adresse seulement proche est proposée, à cocher.
- **E-mails** : espaces, accents et virgules sont retirés ; un fournisseur mal écrit (`gmial.com`) est proposé.
- **Téléphones** : écrits `06 12 34 56 78`. Un numéro étranger ou incomplet n'est pas touché.

## Nom des PDF

Un PDF nommé d'après ses numéros (`scan 325 à 374.pdf`) sert au contrôle : un numéro lu hors de cette plage, illisible
ou en double est signalé, avec celui attendu d'après la place de la page. Ne mettre dans `scans` que des fiches
d'adhésion, pas la comptabilité.

## Ce qui est entouré

Les modèles ne savent pas dire que rien n'est entouré : ils choisissent une réponse. Sur le modèle imprimé 2026,
`Intake::PrintedForm` cale donc la page sur ses lignes imprimées (`printed_lines/`), puis mesure l'encre autour de chaque
choix : profession, droit à l'image, 7 € / 10 €, mode de paiement, cases à cocher. Rien d'entouré reste vide, deux
réponses entourées sont laissées à une personne. Si la mise en page du bulletin change, refaire les images et les
positions en haut de cette classe. Une feuille non reconnue est marquée « à relire en entier ».

`AGAIN=1` devant `intake:extract` relit les fiches que personne n'a encore corrigées. Une copie de `intake.csv` est gardée
dans `backups/` avant, et à chaque ouverture de la page.

## Fichier produit

`a_importer.csv` reprend l'onglet `2026_Export_CSV` : mêmes 19 colonnes (ou les en-têtes de `adherents.csv` s'il est
là), puis `Motif tarif réduit`, noms, villes et e-mails en majuscules, dates `AAAA-MM-JJ`, `Oui` / `Non`, virgules, sans BOM. La cotisation et le
contact d'urgence, sans colonne, vont dans « Remarques ».

## Règles

- `status` : `ok`, `warn` (à vérifier), `error` (l'import refuserait la ligne), `known` (déjà dans le tableur, jamais
  reprise). `325` devient `26C325`.
- Une fiche écrite entièrement à la main est toujours en `warn` : sans intitulés, le modèle peut inverser le nom et le
  prénom ou se tromper de date. Une personne la relit en entier.
- Rien n'est deviné : sans mode de paiement, écrire `Inconnu` si personne ne le sait.
- `payment_amount` doit être la part de l'adhésion : l'import enregistre ce montant comme paiement de l'adhésion.
- Les adhésions Basiques (`26U…`) ne sont pas exportées, l'import en ferait des adhésions Cirque. `pass_product` et
  `tickets_used` ne créent pas de cotisation : ils sont seulement recopiés dans « Remarques ».
