# web-sweep : passe de finition du site

## Pour l'agent QA (ids et textes)

Ids ajoutés
- `grid.hidden_cue` (bouton « n colonnes masquées » du tableau, ou « Masquer selon la largeur »), `grid.columns.show_all` (menu Colonnes).
- `sql.saved.manage`, `sql.saved.manage.dialog`, `sql.saved.delete.<i>`, `sql.saved.delete.confirm` (suppression d'une requête enregistrée, annulation par le toast).
- `session.reauth`, `session.reauth.password`, `session.reauth.remember`, `session.reauth.code`, `session.reauth.submit`, `session.reauth.abandon`, `session.reauth.error` (reconnexion en place).

Textes changés
- Colonnes d'un tableau : les colonnes à priorité sont masquées sous une largeur donnée ; l'ordre des colonnes est inchangé. Les e2e qui lisent une colonne de priorité basse (auteur, département, mise à jour, indice, etc.) à 1024 px doivent d'abord cliquer `grid.hidden_cue`.
- Fichiers exportés : `sauvbusard_<objet>_<filtres>_<aaaa-mm-jj>.<csv|png|parquet>` (avant : `sauvbusard-nids-<date>.csv`, `sauvbusard-requete.csv`, `sauvbusard-carte.png`, etc.).
- Boutons d'export désactivés : infobulle « Rien à exporter : aucune donnée ne correspond aux filtres. » (ou « … pas encore chargées »).
- Graphes de secteur vides : « Aucun secteur défini : … » ou « Pas assez de nids : … ».
- Messages d'erreur : plus de texte anglais du serveur (`Problem.title` ou `detail`) ; messages par code puis par statut (`lib/session/problem.ts`).
- Page d'erreur d'une fiche de nid ou d'une observation : le titre est maintenant un `h1`.
- Retour arrière du navigateur avec une saisie non enregistrée : `window.confirm` « Des modifications ne sont pas enregistrées… ».
- Écrans d'attente et 2FA requise : mêmes testids, carte centrée (`GatePanel`).

## Pour l'autre agent (chemins non touchés)

- Coloration SQL sombre : c'est toujours un filtre CSS dans `features/sql/editor.ts` ; un `HighlightStyle` demande `@lezer/highlight` en dépendance directe.
- `web/e2e/**` : les clés des tableaux ne changent pas, mais le masquage selon la largeur (ci-dessus) peut casser les scénarios à 1024 px.
- `docs/qa/parcours.md:560` dit encore « aucune coupure après 2 h » : décision du propriétaire = 24 h, 30 jours glissants avec « Rester connecté », pas de coupure d'inactivité. Ajouter un scénario : expiration pendant une saisie → `session.reauth` → la requête est rejouée une fois.
- `docs/privacy.md` ligne « session web à cookie… 12 h au plus, 2 h d'inactivité » (§ sécurité) est périmée.

## Écarts et questions

- Fiche de nid, bordereau exact : `GET /exports/nests.csv?exact=true` exporte tout le secteur de la saison (pas de `nest_id`), voir `T63.md`.
- Dialogue de conflit : le contrat (`server_record`, `Problem`) ne porte ni l'auteur ni l'heure de la dernière modification (`updated_at` seulement) : écart serveur, rien à afficher côté site.
- Jeu de données « âge des poussins contre date de ponte » (idée 11) : les champs existent (`chicks.age_days`, `chicks.birth_on`, `nests.laying_estimated_on`) mais la durée d'incubation par espèce n'est pas dans le contrat ; non construit.
- Comparaison : la base est la moyenne des saisons N-1 à N-3 présentes, conforme à `docs/analytics.md` (écart interannuel). Sex-ratio : par espèce et année, comme l'idée 14 de `docs/analytics.md` ; aucun filtre de saison. Aucun changement de code.
- « Formater » la requête SQL : non fait, aucun formateur sans nouvelle dépendance.
- Plafond de taille des photos (repli canvas, `media_too_large`) : à faire quand la branche `fix/qa-web-followup` sera fusionnée (propriétaire de `web/src/lib/media/**`).
- Connexion avec `?suite=` : vérifié avec la doublure, `/connexion?suite=%2Fnids` aboutit bien à `/nids` ; le défaut de T70 n'est pas reproduit.
- Contrastes : toutes les paires (texte, pastilles, espèces sur 4 surfaces, anneau de focus, séries des graphes) tiennent AA dans les deux thèmes ; aucune valeur de `web/src/styles/**` ni de `brand.json` n'a été changée.
