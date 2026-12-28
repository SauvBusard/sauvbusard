# Critique du site d'analyse (2026-12-28) : points en attente

## F4 : seuil « nidification probable » contre groupes du glossaire (décision du propriétaire, commune à l'app)

Le message « Nidification probable : un nid est peut-être proche. » s'affiche dès le code 3 (`isSensitive`, `web/src/features/entry/observation.ts`, même seuil dans l'app). La liste groupée des comportements (`web/src/lib/glossary/glossary.ts`, `breeding_index`) range le code 2 sous « probable » et les codes 5 à 9 sous « certaine ». Le message dit donc « probable » pour un comportement que la liste classe « certaine », et se tait sur le code 2 que la liste classe « probable ».

Seuil non modifié. Options :

1. Garder le seuil ≥ 3 et reformuler le message pour qu'il ne nomme pas le groupe (« Un nid est peut-être proche. ») ;
2. Dériver le message du groupe du glossaire : « probable » pour 2 à 4, « certaine » pour 5 à 9 (« Nidification certaine : un nid est proche. ») ; le code 2 déclencherait alors aussi la proposition de fiche de nid ;
3. Garder seuil et texte, et regrouper autrement la liste (code 2 sous « possible »), ce qui touche le contrat (`docs/domain/reference.md`).

À trancher pour l'app et le site ensemble.

## F29 : confirmation avant mise à la corbeille en lot (décision du propriétaire)

`docs/design/web-product.md` (raccourci `Suppr`) prescrit une confirmation avant la mise à la corbeille ; la critique propose de s'en passer pour les petits lots puisque l'annulation existe. Confirmation conservée. Options :

1. Garder confirmation et annulation (état actuel) ;
2. Sans confirmation jusqu'à 10 éléments, annulation par le toast, confirmation au-delà (amender `web-product.md`, raccourci `Suppr` et §7.3).

## F52 : message « La date ne peut pas être dans le futur »

Ce message reste à la forme affirmative : il reprend le texte de l'app et du serveur (`problem.ts`). Tous les autres messages du résumé d'erreurs de l'observation sont à l'impératif.

## Administration, modération, barre latérale (F8 à F20, F40 à F44, F50, F51, F54, F55)

Besoins sur des fichiers d'autres propriétaires, contournés localement :

- `lib/table/DataTable` : pas de colonne épinglée à droite ni de pied de colonne interactif. L'accès à « Valider » à 1440 px vient de la réduction des colonnes (E-mail et « Inscrit le » masqués par défaut, repris dans la fiche) ; la légende des grades est une bulle « ? » à droite des filtres et non dans l'en-tête de la colonne Grade ;
- `lib/ui/Button` : pas de variante « contour danger » ; les décisions de modération reçoivent leur contour par style local de `ReportDetail` ;
- `lib/ui/TextField` : pas de compteur dans l'en-tête comme `TextArea` ; le titre des messages utilise un `TextArea` d'une ligne pour aligner les deux compteurs ;
- `lib/ui/Tooltip` : coupé par les cellules du tableau ; la raison d'un « Valider » inactif est portée par un conteneur focalisable (`aria-describedby`) et `title`.

Décisions prises : confirmation saisie « ENVOYER » pour l'envoi d'un message général (`web.md` : « confirmation tapée pour l'irréversible ») ; touche `b` pour « Corbeille et suspendre » ; « Analyse de l'effort » pour l'entrée d'analyse (`analysis/routes.ts`, libellé seul).

## Analyse, SQL, données (F6, F30-F33, F45-F47, F49, F57)

- Glossaire : ajouter une entrée « Marge d'incertitude » (intervalle de confiance à 95 %, méthode de Wilson). Le glossaire du site doit rester identique à `qa/fixtures/glossaire.json`, partagé avec l'app : l'ajout se fait dans la fixture, l'app et le site ensemble. En attendant, la tuile du taux de succès l'explique en infobulle.
