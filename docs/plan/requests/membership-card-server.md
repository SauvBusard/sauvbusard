# Carte d'adhérent : notes de l'agent serveur

Aucune contradiction avec le contrat ; précisions et choix.

- Le harnais de test (`server/tests/common/mod.rs`) passe `--registration-requires-membership-card false` par défaut : les tests existants inscrivent puis valident sans carte. Les tests de la fonctionnalité (`server/tests/membership_card.rs`) activent l'option explicitement ; le défaut `true` est vérifié par analyse de la configuration sans argument.
- `PRIVACY_POLICY_VERSION` passe à `2026-12-22` : les tests qui citaient `2026-12-01` comme version courante suivent. `admin_system.rs` attend désormais `membership_card` dans le détail de `user_approved` (contrat OpenAPI `AdminEvent.detail`).
- `apply_decision` reçoit un paramètre `card_required` (la modération par signalement passe `false` : elle ne fait que suspendre).
- Seed : la carte est appliquée dans une seconde passe, après tous les utilisateurs, pour que `verified_by` puisse désigner un utilisateur déclaré plus loin ; un utilisateur déjà présent (carte déjà posée) est ignoré.
- `AdminSummary.media_bytes` ne compte pas les cartes (le contrat ne le demande pas) ; le plafond `MEDIA_STORAGE_MAX_BYTES` les compte bien (`check_storage`).
- Remplacement : le plafond global compte l'ancienne carte et la nouvelle pendant l'envoi (pessimiste, jamais optimiste).
- Option désactivée à la validation, état `missing`/`requested` avec fichier : état inchangé (contrat), l'événement d'administration note l'état résultant.
