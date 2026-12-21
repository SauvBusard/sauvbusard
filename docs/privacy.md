# Note de conception RGPD

Document de conception, pas la politique de confidentialité publiée. SauvBusard est un projet open source mené avec LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO), co-titulaire du copyright (`LICENSE`). Son logo officiel (`brand/partners/lpo-54-55-88.png`) apparaît comme partenaire avec son accord ; les fiches des stores peuvent nommer le groupe LPO.

## 1. Responsable de traitement

- Responsable : **LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO)** ; adresse postale à compléter dans la politique.
- Contact RGPD (exercice des droits) : didier.le-thiec@lpo.fr.
- Ces deux valeurs sont la configuration serveur `DATA_CONTROLLER` et `PRIVACY_CONTACT_EMAIL`, exposées par `GET /reference` ; l'écran de confidentialité de l'app, le site d'analyse et les champs « confidentialité » des stores les reprennent. Elles ne sont écrites en dur nulle part ailleurs dans le code, et jamais dans les fixtures, seeds ou tests (qui utilisent `privacy@example.test`).

## 2. Finalités et bases légales

| Finalité | Données | Base légale (proposée, à valider par le responsable) |
|---|---|---|
| Compte et authentification | email, pseudonyme, nom affiché facultatif, hash du mot de passe | Exécution des conditions d'utilisation (art. 6.1.b) |
| Recensement et protection des busards | observations, nids, photos, positions, dates | Intérêt légitime / mission d'intérêt général de conservation (6.1.f) ; acceptation explicite et versionnée de la politique à l'inscription |
| Coordination avec les agriculteurs | contact agriculteur (texte libre) saisi sur un nid | Intérêt légitime (6.1.f) ; information de l'agriculteur par le bénévole qui le contacte |
| Communauté (votes, recommandations, réputation) | votes, recommandations | Exécution des conditions d'utilisation |
| Données ouvertes | données pseudonymisées et floutées (`docs/analytics.md`) | Intérêt légitime ; les données publiées ne sont plus des données personnelles directes |
| Sécurité | journal d'audit des accès aux positions exactes, journaux techniques | Intérêt légitime et obligation de sécurité (art. 32) |

Le consentement enregistré (`consents`, version de politique) prouve l'information et l'acceptation ; un changement de version bloque l'app jusqu'à nouvelle acceptation (`Me.consent_required`).

## 3. Inventaire des données

| Donnée | Où | Qui y accède | Export public |
|---|---|---|---|
| Email | `users.email` | l'utilisateur, admins | jamais |
| Pseudonyme, nom affiché | `users` | tous les connectés | jamais (remplacé par `observer_pid`) |
| Hash argon2id | `users.password_hash` | personne | jamais |
| Position et date des observations | `observations` | voir architecture.md §5 | arrondie ou floutée, date sans heure |
| Nids | `nests` | floutés sauf auteur, coordinateur du secteur, admin | floutés, sans commune ni lieu-dit |
| Contact agriculteur | `nest_farmer_contacts` | auteur du nid, coordinateurs du secteur, admins | jamais |
| Photos | stockage objet, sans EXIF | connectés | jamais dans le snapshot |
| Votes, recommandations | `votes`, `endorsements` | agrégats publics, détail jamais exposé | agrégats |
| Jetons de rafraîchissement | `refresh_tokens` (hachés) | personne | jamais |
| Audit | `access_audit` | admins | jamais |
| Adresse IP | mémoire uniquement (limitation de débit) ; journaux de l'hébergeur | admins système | jamais |

Minimisation : pas de date de naissance, pas de téléphone, pas de géolocalisation en arrière-plan, pas de suivi de trace GPS en v1, `member_since` publié au mois près. Les photos sont réencodées côté client et côté serveur, EXIF (dont GPS) retirés.

## 4. Conservation

| Donnée | Durée |
|---|---|
| Compte inactif (`last_seen_at`) | 3 ans, puis suppression avec anonymisation des observations (tâche `purge`) |
| Lignes supprimées (soft delete) | 90 jours, puis effacement définitif |
| Jetons de rafraîchissement | 30 jours après expiration ou révocation |
| Audit d'accès | 1 an |
| Contact agriculteur | jusqu'à suppression par l'auteur ou suppression du nid ; recommandation : effacer en fin de saison (rappel dans l'app, plus tard) |
| Sauvegardes Litestream | rétention 30 jours |
| Données observées anonymisées | illimitée (intérêt scientifique) |

## 5. Droits des personnes

| Droit | Mise en œuvre |
|---|---|
| Accès, portabilité (art. 15, 20) | `GET /me/export` (JSON complet), bouton dans Réglages |
| Rectification (art. 16) | `PATCH /me`, édition de ses observations et nids |
| Effacement (art. 17) | `DELETE /me` avec choix anonymiser ou supprimer les observations |
| Retrait de l'acceptation | suppression du compte (les données d'observation peuvent être conservées anonymisées si l'utilisateur le choisit) |
| Opposition, limitation | par contact du responsable (adresse à fournir dans la politique) |
| Agriculteurs (personnes non utilisatrices) | demande au responsable ; un coordinateur ou admin efface le contact du nid |

## 6. Sous-traitants et transferts

- Hébergement de l'API et des photos : dans l'UE (voir `docs/research/hosting.md` ; option souveraine Scaleway/OVH/Clever Cloud recommandée pour la production). Un contrat de sous-traitance (art. 28) avec l'hébergeur est requis.
- Tuiles de carte : OpenFreeMap et IGN Géoplateforme reçoivent l'adresse IP et la zone affichée (pas de compte, pas de cookie). À mentionner dans la politique.
- Navigation externe (« rejoindre ») : ouverte dans l'app de navigation choisie par l'utilisateur, hors du traitement.
- Aucun traceur, aucune mesure d'audience, aucun SDK publicitaire ou de crash tiers. Pas de bannière cookies nécessaire (seul stockage local technique).
- GitHub (code, site statique, releases) : contient uniquement des données publiques pseudonymisées.

## 7. Sécurité

TLS obligatoire, argon2id, jetons courts et rotation, limitation de débit, floutage côté serveur, contact agriculteur isolé, audit des accès exacts, sauvegardes chiffrées chez l'hébergeur objet, dépendances surveillées (Dependabot, OSV, cargo-deny, CodeQL, Trivy). Les jeux de données de test sont entièrement fictifs.

## 8. Analyse d'impact (AIPD)

Critères CNIL potentiellement réunis : données de localisation, croisement avec des personnes vulnérables (non), large échelle (non au démarrage : quelques centaines d'utilisateurs). Les positions révèlent les déplacements des bénévoles et la localisation d'espèces protégées. Recommandation : AIPD allégée documentée avant la mise en production, à réviser si l'app dépasse le périmètre des trois départements.

## 9. À faire par le responsable de traitement

1. Compléter l'adresse postale du responsable dans la politique ; renseigner `DATA_CONTROLLER` et `PRIVACY_CONTACT_EMAIL` en production.
2. Rédiger la politique de confidentialité (finalités, bases, durées, droits, sous-traitants, contact, droit de réclamation CNIL) et les conditions d'utilisation ; publier chaque version avec sa date (`PRIVACY_POLICY_VERSION`).
3. Valider les bases légales proposées au §2.
4. Signer le contrat de sous-traitance avec l'hébergeur ; choisir la région UE.
5. Inscrire le traitement au registre (art. 30).
6. Mener l'AIPD allégée (§8).
7. Définir la procédure de violation de données (notification CNIL sous 72 h).
8. Remplir les questionnaires des stores (Play « Sécurité des données », App Store « Confidentialité de l'app ») à partir du §3 : voir `store/`.
