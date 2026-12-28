# Critique des écrans de nids : décisions demandées au propriétaire

Issues de la critique de `app/lib/features/nests/**`. Chaque point contredit le contrat ou deux documents entre eux ; rien n'a été tranché dans le code.

## 1. Bouton « Nouveau nid » : où le placer ? (needs owner decision)

Trois sources, trois emplacements.

- `docs/design/app.md` § 4.11 : bouton étendu en bas à droite, au-dessus de la barre du bas.
- `docs/qa/parcours.md` P12.1 : à côté des filtres.
- Code (`nests_list_screen.dart`) : en haut à droite.

Options :

1. Bas à droite, comme § 4.11 (recommandé : zone d'atteinte à une main, cohérent avec la zone facile du tiers inférieur ; un seul bouton plein par écran, le bouton d'observation de la barre du bas restant la signature, donc bouton `secondary` ou outlined pour éviter un second bouton vert).
2. À côté des filtres (P12.1) : plus proche du libellé, mais zone difficile et ligne de filtres déjà chargée à 200 %.
3. En haut à droite (code actuel) : aucune des deux sources.

Après décision : aligner les deux autres sources, et le test `list_new_button_light_x2` (`nests_golden_test.dart`) qui vérifie aujourd'hui `rect.top < 80`.

## 2. Âge d'un poussin sur un nid d'espèce indéterminée (needs owner decision)

- `docs/design/app.md` ~ l. 864 : « Espèce indéterminée : Âge estimé avec la table du busard cendré ».
- `docs/domain/reference.md` § « Âge des poussins d'après l'aile pliée » : la table CEBC Chizé n'existe que pour cendré, Saint-Martin et roseaux ; rien pour l'espèce indéterminée ni pour la pygargue.
- Code (après correction F38) : pas d'âge, mais l'espèce du nid est affichée et « Indiquer l'espèce du nid » ouvre la fiche du nid ; `docs/api/openapi.yaml` (âge nul hors table) va dans le même sens que `reference.md`.

Options :

1. Suivre la spec : table du cendré, avec mention explicite « estimé avec la table du busard cendré » (risque : âge faux pour un roseaux, stocké comme s'il était mesuré).
2. Garder l'impasse mais ajouter une sortie : un sélecteur d'espèce propre à l'âge (sans changer l'espèce du nid) à côté du message.
3. Les deux : sélecteur d'espèce pour l'âge, pré-rempli sur le cendré avec la mention d'estimation (recommandé : pas d'impasse, pas de fausse certitude).

Option 1 ou 3 demande de préciser dans `reference.md` que l'âge d'un nid indéterminé est une estimation.

## 3. Barre de sauts collante du formulaire de nid (needs owner decision)

- `docs/design/app.md` § formulaire de nid : « barre de sauts collante en haut » (puces Essentiel, Dates, Ponte, …).
- `DESIGN.md` (Don't, ~ l. 293) : « ne pas ajouter une seconde barre fixe en haut » en plus de la barre d'app. La barre collante du bas (« Enregistrer ») est elle autorisée.

Options :

1. Garder la barre de sauts collante et amender `DESIGN.md` (exception documentée : écran long de plus de 50 champs ; coût : une seconde barre fixe, qui à 200 % mange une grande part de l'écran).
2. Barre de sauts non collante : elle défile avec la page, et un bouton « Sections » dans la barre du bas ou la barre d'app ouvre une feuille de sauts (recommandé : respecte `DESIGN.md`, libère la hauteur à 200 %).
3. Supprimer la barre de sauts et raccourcir le formulaire (sections repliables, contre § « toujours dépliées »).

Après décision : aligner `docs/design/app.md` et `DESIGN.md`.

## Autres décisions

### 4. Toucher la mini-carte de la fiche (F4)

« Itinéraire » et la copie des coordonnées sont faits. Ouvrir la carte principale centrée sur le nid demande un paramètre de route (`/map?focus=<id>`) et sa prise en charge dans `features/map`, deux zones gelées ou hors périmètre. Options : ajouter ce paramètre (routeur + carte), ou garder la mini-carte inerte.

### 5. Aide des champs : en ligne et derrière « ? » (F16)

La critique demande de n'en garder qu'une. `docs/qa/parcours.md` P12 étape 1d et le scénario web exigent l'aide en clair sous le champ, et les boutons `glossary.help.*` sont des clés QA. Rien n'a été retiré. Options : garder les deux (état actuel) ; garder l'aide en ligne et retirer « ? » (amender les scénarios) ; garder « ? » et ne laisser en ligne qu'une phrase courte.

### 6. Bague et marque alaire sur le même adulte (F21)

`male_identity` / `female_identity` sont un choix unique dans `reference.md` ; un oiseau bagué et marqué ne peut être noté qu'à moitié. Fait : chaque code n'apparaît que si l'identité l'exige. Options : garder le choix unique, ou passer à deux indicateurs (bague, marque) dans le contrat, le serveur et l'export national.

### 7. Tuiles sur une colonne (F11)

La critique demande une colonne dès qu'un libellé dépasse 2 lignes ; le test existant « deux colonnes à ×2 tant que les mots tiennent » (capture) exige que « Busard des roseaux » (3 lignes) reste sur deux colonnes. Seuil retenu : 3 lignes. Options : garder 3, ou passer à 2 et amender le test de capture.

### 8. Boutons de statut de l'auteur (F40)

Les responsables de secteur ont l'étape naturelle, l'échec et « Autre statut… ». L'auteur garde toutes ses transitions permises (au plus 4) en boutons. Option : regrouper aussi chez l'auteur au-delà de 2 boutons.

### 9. Type de fiche par défaut (F7)

Nouveau nid : `CPL` tant que ni œufs ni poussins ne sont comptés et que le statut reste « supposé » ; sinon `NID`, sauf choix explicite. Un nid « localisé » sans comptage devient donc `NID` (cohérent avec les statistiques qui lisent `NID` hors « supposé »). À confirmer.
