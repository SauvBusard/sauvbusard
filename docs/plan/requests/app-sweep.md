# Passe de correction de l'app : demandes au harnais QA et ambiguïtés du contrat

## Clés QaId ajoutées (aucune clé existante renommée ni retirée)

- Médias, fiche d'observation : `obs_detail.photo.<i>.waiting` (photo pas encore envoyée), `obs_detail.video.<i>.sync` (ligne d'état : en attente, progression, refus), `obs_detail.sync_error.edit`.
- Médias, saisie en modification : `capture.photo.waiting.<i>`, `capture.video.sync`, `capture.video.sync.remove` (retire une vidéo refusée).
- Fiche de nid : `nest_detail.video.add` (déjà réservée, désormais posée), `nest_detail.video.source.camera|gallery`, `nest_detail.video.<i>.delete`, `nest_detail.video.confirm`, `nest_detail.video.preparing`, `nest_detail.video.<i>.sync`, `nest_detail.video.<i>.sync.remove`, `nest_detail.transition.date`, `nest_detail.photo.viewer.close`.
- Corbeille : `trash.item.<id>.thumb`. Annuler après suppression d'une observation ou d'une vidéo d'observation : `trash.undo` ; la fiche de nid garde `nest_detail.undo` (le harnais P12 l'utilise).
- Formulaire de nid : `<clé du champ>.warning` sous chacun des champs d'effectif concernés (`nest_form.eggs_count`, `nest_form.chicks_max`, `nest_form.chicks_ringed`, `nest_form.fledged_before_harvest`, `nest_form.drone_flights`).
- Moi : `settings.my_reports`, `reports.screen`, `reports.item.<id>`, `reports.item.<id>.status`, `reports.empty_state`, `reports.error`, `reports.offline`, `reports.more` ; `about.licenses`.
- Feuille « Envois » : `sync.queue` (feuille), `sync.queue.item.<id>`, `sync.queue.empty`, `sync.queue.retry`.
- Statistiques : `stats.chart.<graphe>.small_sample` (mention unique par graphique).

## Textes ou comportements visibles modifiés

- Visite de nid : « œufs vus » et « poussins vus » démarrent vides (inconnu) et non plus à 0 ; l'enregistrement d'un champ vide envoie `null` (contrat : `eggs_seen`, `chicks_seen` nullables). Les compteurs de la fiche de nid affichent vide tant qu'aucune valeur n'est saisie ; `+` donne 1, `−` donne 0, effacer le texte revient à vide. P12 étape visites : saisir explicitement les valeurs.
- Champs numériques de nid (saison, déplacements, poids du poussin) : seuls les chiffres sont acceptés.
- Les lignes de graphique n'affichent plus « petit échantillon » ; elles gardent la fraction (« 3 nids sur 4 »). Une phrase unique sous le graphique : « Moins de 10 nids terminés : à lire avec prudence. » (`stats.chart.<graphe>.small_sample`). La tuile héros garde sa mention.
- Bandeau « Hors ligne – vos saisies seront envoyées plus tard » (`shell.offline_banner`) visible aussi sur les écrans poussés, les formulaires de nid et la saisie (une seule instance à la fois : sur les onglets, c'est celui de la coque).
- Appui sur la puce de synchro (`shell.sync_now`) : lance toujours la synchro et ouvre en plus la feuille « Envois » (`sync.queue`) quand la synchro a échoué ou que des éléments attendent. Le harnais qui appuie sur `shell.sync_now` avec des éléments en attente doit fermer la feuille (retour) ou appuyer sur `sync.queue.retry`.
- Réglages : lignes « Mes signalements » et, dans À propos, « Licences open source ».
- Fiche d'observation : pilule « Photo en attente d'envoi » sur les photos locales pas encore envoyées ; ligne d'état sous chaque vidéo (« Vidéo en attente d'envoi », « Envoi de la vidéo : 40 % », « Vidéo refusée : <raison> ») ; le bouton « Supprimer » de la vidéo retire aussi une vidéo refusée ; le toast de suppression porte « Annuler » (`trash.undo`).
- Saisie en modification : les photos du serveur affichent leur vignette, les photos locales non envoyées portent un nuage barré, la vidéo montre sa progression, son refus et « Retirer ».
- Fiche de nid : ajout de vidéo (filmer ou galerie, découpe `video-trim` au-delà de 30 s, même pipeline que la saisie), 2 vidéos au maximum ; vignettes de vidéo ; suppression de vidéo avec « Annuler ».
- Corbeille : vraies vignettes (en-tête d'autorisation) quand `url_thumb` est présent.

## Harnais

- Aucune modification de `app/integration_test/**` ni de `qa/**` ; les points ci-dessus sont à reporter dans P12, P13, P14, P24 à P27, P31, P33, P35 et dans la matrice de couverture de `docs/qa/parcours.md` (écrans « Mes signalements », « Envois », licences, bandeau hors ligne sur écran poussé, vidéo de nid).

## Ambiguïtés du contrat (une ligne, avec recommandation)

1. `Me` n'expose pas `registration_note` (présent seulement dans `AdminUser`, effacé à la décision) : l'écran « en attente de validation » ne peut pas rappeler la note saisie. Recommandation : garder tel quel, la note vit côté admin ; ajouter le champ à `Me` seulement si le propriétaire veut ce rappel.
2. Architecture §9.2 point 5 et T53 disent que `markPhotoUploaded` efface `data`, alors que le moteur garde `data` après l'envoi pour la lecture hors ligne et le test « kept locally ». Recommandation : garder `data` (lecture hors ligne de la fiche) et corriger le texte de l'architecture ; la vignette `thumb` est bien effacée.
3. Pas de code d'erreur dédié pour le refus « règles non acceptées » : c'est `403 forbidden` avec `detail = terms_required`. Recommandation : ajouter `terms_required` à l'énumération de `Problem.code`, le client traite déjà `detail`.
4. `Upload-Offset` : décrit dans OpenAPI (409 `upload_offset_mismatch`) et lu par `Problem.uploadOffset` ; pas d'ambiguïté restante, la reprise part de la valeur de l'en-tête.
5. Annuler la suppression d'une photo jamais envoyée n'est pas possible : la ligne locale est effacée (pas de corbeille serveur). Recommandation : accepter, le toast d'annulation de photo ne s'applique qu'aux photos déjà envoyées.
6. Les signalements et masquages hors ligne restent dans `prefs` (`pending_moderation`, clé liée à l'utilisateur, 50 signalements et 200 identifiants au plus) plutôt que dans l'outbox. Raison : l'outbox est une file par entité sans charge utile (`entity`, `entity_id`) et la synchro des entités s'arrête au premier échec ; les signalements portent leur corps et leur identifiant client, et l'envoi est déjà idempotent (même `id` v7 réutilisé à chaque reprise, vérifié par test). Passer à une table `pending_actions` demanderait une migration drift, une étape de synchro et le nettoyage à la déconnexion pour un gain nul tant que la borne de 50 n'est pas atteinte. Recommandation : garder, et migrer si la borne est jamais atteinte en terrain.
7. `GET /me/reports` ne détaille pas la mesure prise ; l'écran affiche seulement l'état (`open`, `dismissed`, `actioned`).

## Non fait ou à vérifier sur appareil

- Lecture vidéo `video_player` (URL signée, vidéo sans audio, libération) et compilation iOS du plugin : un `iOS check` groupé avant la release.
- Rendu réel du clavier sur les champs numériques, du bandeau hors ligne sous l'encoche, et de la pulsation du marqueur.
- `StatsCard` reste distinct de `SbChartCard` : le message de synthèse, la mention d'échantillon, la légende de saison, la capture PNG (`RepaintBoundary`) et la hauteur libre des barres horizontales ne se rangent pas dans les emplacements actuels sans dupliquer ou étendre le composant. `SbChartCard` reste utilisé par la galerie.
