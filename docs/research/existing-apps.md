# Applications existantes pour le suivi des busards et la science participative

Date de la recherche : 2026-12-21. Recherche web uniquement. Toute information non confirmée par une source consultée est marquée "non vérifié".

## 1. BUZ'obs et l'écosystème busards.com

### Ce qui est vérifié

- Aucune page publique, aucune fiche de store (Google Play interrogé) et aucun guide PDF ne mentionne "BUZ'obs", "Buzobs" ou "BUZobs" (plusieurs recherches web). Le nom, l'éditeur, les plateformes, les écrans, les captures et les specs sont donc **non vérifiés**. L'hypothèse de travail est que BUZ'obs est l'"Appli terrain" de busards.com, ce qui est **non vérifié**.
- Le site https://busards.com/ existe : "Le site pour les protecteurs des busards". C'est une application web monopage (contenu chargé en JavaScript, "Chargement…"), avec connexion réservée aux utilisateurs enregistrés (connexion par mot de passe ou "Recevoir un lien par courriel"). L'éditeur n'est indiqué ni sur la page d'accueil, ni sur la page Coordination (aucun lien "mentions légales" ni "à propos"). Source : https://busards.com/ , https://busards.com/ressources/coordination
- Plan du site (menu visible publiquement) :
  - Général : tableau de bord, signaler une observation (/signaler-observation, public), dernières observations, outils, ressources, aide.
  - Saison : saison en cours, **Appli terrain (/terrain)**, bordereaux d'équipe, vérifier un bordereau.
  - Base de données : personnes, équipes, nids, taquets, baguages, stock de bagues, "Evalides", recherche d'individu, exports.
  - Administration : comptes et droits (rôles/permissions), demandes d'accès, journal d'activité (audit log), éditeur de pages et d'aide, documents, partages par lien, coordination, courriels automatiques, tables de référence, règles de validation, colonnes et filtres, réglages du site et de l'appli terrain, classes d'interface, mode maintenance.
  - Ressources : coordination (contacts par région et département), synthèses (nids et baguage par année et département), documents, personnes (ID numérique pour les bordereaux).
  - Sources : https://busards.com/ , https://busards.com/ressources
- Formulaire public "Signaler une observation" (oiseau marqué) : espèce (obligatoire), type de marquage (couleurs seules, ou couleurs et symboles "ancien marquage"), identité du déclarant (nom, prénom, courriel, mémorisables sur l'appareil), date, codes aile gauche et aile droite, couleurs 1 et 2 par aile, schéma "oiseau vu de dessus", lieu sur carte (clic, bouton "Me localiser", option "enregistrer la zone de carte sur l'appareil"), sexe, âge, statut, circonstances, conditions (tous par défaut "Ne sais pas"), remarques, jusqu'à 3 photos. Si le marquage est ambigu, sélectionner "non_lu" et décrire dans les remarques. Source : https://busards.com/signaler-observation
- Les pages /terrain, /aide, /ressources/documents n'ont pas pu être lues (rendu JavaScript). La légende de statuts de nid (nid supposé, localisé au drone, jalonné, protégé par enclos, jeunes à l'envol, échec) et les couches "secteurs" et "parcelle agricole" mentionnées par le demandeur ne sont donc **pas confirmées** par une source publique ; elles ne peuvent être confirmées que via une capture d'écran fournie par le demandeur.

### Contexte institutionnel (vérifié)

- Le réseau busards agricoles est coordonné au niveau national par la LPO (Mission Rapaces) ; le GEPB (Groupe d'Études et de Protection des Busards) apparaît comme partenaire (avis CSRPN Grand Est listant "LPO / GEPB"). Contact réseau cité dans une brochure LPO : rapaces@lpo.fr, http://busards.lpo.fr/. Sources : https://www.grand-est.developpement-durable.gouv.fr/IMG/pdf/aviscsrpn-dep-2024-31_ge_busards_lpo_gepb.pdf , https://www-old.lpo.fr/images/rapaces/cahiers_techniques/CT_busards.pdf
- Chaîne de données classique documentée : fiche de nid papier remplie sur le terrain, puis saisie dans un "bordereau busards" (tableur) agrégé au niveau national. Source : https://gon.fr/la-protection-des-busards/ (via recherche ; le texte intégral n'a pas été relu). Cela suggère une saisie en deux temps, source de retard et d'erreurs (inférence, non vérifié).
- Méthodes de protection recensées dans les bilans locaux : balisage/jalonnement, enclos (grillage), déplacement de nid, nid artificiel de paille, mise à l'abri des jeunes, récupération en centre de soins. Source : https://obs28.org/index.php?module=actu&action=article&idactu=58 et cahier technique LPO ci-dessus.
- L'Observatoire des rapaces LPO utilise NaturaList/Faune-France (projet "FR_Rapaces 26-27") pour les observations générales et une interface en ligne nommée RAPTERR pour certaines saisies post-terrain. Source : https://cdnfiles1.biolovision.net/www.faune-france.org/userfiles/FauneFrance/FFAltasEnqutes/Protocole2026-2027EnquteRapacesdiurnesv1.1.pdf

### Points de douleur connus

Aucun retour utilisateur public sur BUZ'obs n'a été trouvé : **non vérifié**. À recueillir par entretien avec des bénévoles. Hypothèses plausibles à tester : connexion obligatoire, interface d'administration lourde, mode hors ligne à confirmer, absence d'export grand public, double saisie papier/numérique.

## 2. Applications comparables

| Outil | Points forts UX | Hors ligne | Carte | Qualité / validation | Export | Licence |
|---|---|---|---|---|---|---|
| NaturaList / Faune-France (Biolovision) | Saisie ponctuelle, par liste chronométrée et par formulaire (lieu-dit) ; position GPS sur carte | Oui : observations stockées localement, cartes hors ligne téléchargeables (Préférences > Cartes hors-ligne), OSM avec courbes de niveau | Fonds satellite, relief, OSM | Validation par comités régionaux, données sensibles masquées (voir section 3) | Via comptes/portails régionaux | Propriétaire (Biolovision) ; données selon charte Faune-France |
| iNaturalist | Photo d'abord, identification communautaire, suggestions IA | Saisie hors ligne limitée (non vérifié) | Carte avec géoconfidentialité | Niveaux "Needs ID" / "Research Grade" / "Casual" : > 2/3 d'accord au niveau espèce + preuve photo/son + date et coordonnées exactes | CSV, API | Code ouvert (non vérifié), licences par observation au choix de l'utilisateur |
| eBird | Listes complètes (effort), codes de nidification, très fluide | Oui (app mobile) | Hotspots, cartes d'espèces | Filtres automatiques par région/date + relecteurs régionaux ; espèces sensibles masquées | Données EBD sur demande, licence Cornell | Propriétaire, accès conditionné |
| ObsMapp / Observation.org | Saisie rapide, validation par experts | Oui (non vérifié en détail) | Oui | Validation par experts bénévoles | Export personnel (non vérifié) | Non vérifié |
| BirdTrack (BTO) | Listes, migration | Non vérifié | Non vérifié | Relecteurs | Non vérifié | Non vérifié |
| GeoNature / gn_mobile_occtax | Standard SINP natif, import/export, modules (Occtax, Occhab) | Oui : saisie sans réseau, synchronisation | Oui | Validation intégrée côté GeoNature | Formats SINP | Open source : gn_mobile_occtax en GPL-3.0 (Kotlin, Android) ; iOS non vérifié |
| Epicollect5 | Formulaires sans code, gratuit (projet académique) | Oui, envoi manuel ensuite | Champs localisation | Peu (collecte) | CSV, JSON | Non vérifié |
| ODK / KoboToolbox | Formulaires XLSForm, très répandu | Oui (offline-first) | Oui | Contraintes de formulaire | CSV et autres | Libre (licence exacte non vérifiée) |
| CyberTracker | Interface à icônes pour terrain sans lecture | Oui | Oui | Peu | Non vérifié | Non vérifié |

Sources : https://help.inaturalist.org/support/solutions/articles/151000169936-what-is-research-grade- ; https://www.allaboutbirds.org/sensitive-species-in-ebird/ ; https://ebird.org/news/sensitive_species ; https://cdnfiles2.biolovision.net/www.faune-loire.org/userfiles/tutoNaturaList.pdf ; https://data.code.gouv.fr/hosts/GitHub/repositories/PnX-SI%2Fgn_mobile_occtax ; https://geonature.parc-naturel-normandie-maine.fr/documents/Procedure_GeonatureMobile_V1.pdf ; https://docs.epicollect.net/ ; https://apps.apple.com/fr/app/naturalist/id1175280268

Enseignements : (a) la valeur de NaturaList tient au hors ligne et à l'écosystème de validation régionale ; (b) iNaturalist montre un modèle de qualité communautaire (mais l'identification par photo est peu pertinente pour un suivi de nid par un bénévole formé) ; (c) GeoNature est le seul acteur open source français aligné SINP, donc une cible d'interopérabilité.

## 3. Sensibilité des localisations

- **iNaturalist** : géoconfidentialité "open / obscured / private" choisie par l'observateur, plus géoconfidentialité automatique par taxon. En "obscured", le point public est tiré au hasard dans une cellule de 0,2 x 0,2 degré (environ 500 km2 à l'équateur), date et lieu-dit généralisés. Coordonnées exactes visibles par l'observateur, ses contacts de confiance, les projets de confiance et les nœuds du réseau. Limite reconnue : le lieu peut être déduit des photos ou d'observations ouvertes voisines. Source : https://help.inaturalist.org/support/solutions/articles/151000169938-what-is-geoprivacy-what-does-it-mean-for-an-observation-to-be-obscured-
- **eBird** : 325 taxons sensibles (9 catégories de risque), liste globale/régionale/saisonnière ; données masquées sauf pour l'observateur et les relecteurs régionaux, affichées en mailles sur les cartes d'espèces. Sources : https://www.audubon.org/magazine/ebird-now-censoring-sightings-325-risk-species , https://ebird.org/news/sensitive_species
- **SINP France** : guide "Sensibilité des données à la diffusion" (v2.0 de 2022, https://inpn.mnhn.fr/docs-web/docs/download/404525). Principe : liste socle nationale, listes régionales décidées par les CSRPN, niveaux de diffusion (commune, maille 10 x 10 km, département, non diffusé), avec durée de période sensible (ex. nidification). Mailles de 2, 5 ou 10 km selon espèce et région (exemples en Nouvelle-Aquitaine).
- **Faune-France / Biolovision** : les données brutes des espèces sensibles ne sont pas publiques, seules des restitutions par commune ou maille sont diffusées, parfois uniquement pour les données de nidification (exemple Faune-Île-de-France, https://cdnfiles2.biolovision.net/www.faune-iledefrance.org/userfiles/CGUFauneIDF180913.pdf). Liste exacte pour les busards : **non vérifié**.
- Point factuel important : en Nouvelle-Aquitaine, un avis CSRPN 2025-2026 conclut qu'il n'y a pas de donnée sensible pour l'Épervier d'Europe, les busards et le Faucon hobereau (source : https://www.nouvelle-aquitaine.developpement-durable.gouv.fr/IMG/pdf/2025_26_sensibiliteoiseaux_vf.pdf, via résumé de recherche, texte non relu). La sensibilité des nids de busards dépend donc de la région. Cependant, les nids de busards agricoles sont protégés par des bénévoles chez des exploitants : exposer la parcelle exacte pose un problème de relation avec les propriétaires et de dérangement, indépendamment du statut SINP.
- Conséquence de conception : prévoir un champ de sensibilité par observation, par défaut "nid = précision restreinte", avec trois niveaux de visibilité (privé / équipe de protection / public généralisé à la maille 10 km ou à la commune), et un rôle "coordinateur" voyant les coordonnées exactes.

## 4. Standards de données

- **Darwin Core** (TDWG) : modèle d'échange biodiversité mondial ; à utiliser pour l'export vers GBIF (occurrenceID, scientificName, eventDate, decimalLatitude/Longitude, coordinateUncertaintyInMeters, informationWithheld, dataGeneralizations). Non relu en détail ici : non vérifié champ par champ.
- **SINP "Occurrences de taxon"** : version 2.0 (mars 2018) pour les échanges ; une version 3.0 (mai 2023) l'a remplacée pour les observations et suivis de taxons selon l'INPN. Sources : https://inpn.mnhn.fr/telechargement/standard-occurrence-taxon?lg=en , https://inpn.mnhn.fr/programme/donnees-observations-especes/references/standard-echange?lg=en . Définitions exactes des attributs (statut biologique, preuve existante, dénombrement) : non vérifié, à lire dans le PDF du standard.
- **TAXREF cd_nom** (tous vérifiés via l'API https://taxref.mnhn.fr/api/taxa/{id}, version courante au 2026-12-21) :

| Espèce | Nom vernaculaire | cd_nom |
|---|---|---|
| Circus aeruginosus | Busard des roseaux | 2878 |
| Circus macrourus | Busard pâle | 2884 |
| Circus cyaneus | Busard Saint-Martin | 2881 |
| Circus pygargus | Busard cendré | 2887 |

  Note : 2886 correspond à "Accipiter macrourus" (synonyme de Circus macrourus, même nom vernaculaire) ; utiliser 2884. Les pages INPN HTML 2883 et 2889 affichaient des titres divergents lors de la recherche (rendu peu fiable) : se fier à l'API.
- **Codes de nidification EBCC / EBBA2** : trois catégories (possible, probable, certain). Liste complète des codes non confirmée par une source ; de mémoire, non vérifié : NB (construction du nid) = probable ; ON (nid occupé), FY (nourrissage de jeunes), NY (nid avec jeunes) = certain. À récupérer sur ebcc.info / documentation EBBA2 avant implémentation. Proposition : mapper les statuts de nid de l'app vers ces codes pour l'export.

## 5. Idées d'amélioration par rapport à BUZ'obs, priorisées

Hypothèse : BUZ'obs est proche de l'appli terrain de busards.com ; certaines idées peuvent déjà exister (non vérifié).

### Priorité 1 (cœur, MVP)

1. Hors ligne d'abord : saisie complète, photos, tuiles de carte téléchargeables par secteur, file de synchronisation avec reprise et résolution de conflits.
2. Saisie en moins de 30 secondes : point GPS pré-rempli, derniers choix mémorisés, espèce par défaut selon la saison/région.
3. Cycle de vie du nid sous forme de machine à états : supposé, localisé (drone ou à pied), jalonné, protégé par enclos, jeunes à l'envol, échec (avec cause), historique daté de chaque visite.
4. Visibilité à trois niveaux par observation (privé / équipe / public généralisé), coordonnées exactes réservées aux rôles autorisés, généralisation à la maille ou à la commune dans les exports publics.
5. Rôles et équipes : bénévole, coordinateur départemental/régional, administrateur ; journal d'audit.
6. Export standard : CSV, GeoJSON, Darwin Core, et profil SINP ; cd_nom TAXREF dans toutes les données.
7. Application installable multi-plateformes avec PWA pour le web, et licence libre (AGPL ou GPL) du code, données réservées aux membres validés (décision du propriétaire du 2026-12-22 : aucune licence de réutilisation, voir `docs/analytics.md`).

### Priorité 2

8. Champ "busard marqué" obligatoire (non / non lu / lu / non défini) avec codes ailes et schéma, réutilisant le modèle du formulaire de signalement de busards.com.
9. Couches cartographiques : secteurs, parcelles agricoles (RPG), orthophotos, réserves/Natura 2000, limites communales ; tuiles vectorielles légères.
10. Gestion des exploitants et parcelles : contact agriculteur, accord, date de moisson prévue, rappel d'alerte avant la moisson (cœur de la protection des nids).
11. Validation par les pairs : notes de fiabilité et statut "à vérifier / validé / douteux" à la manière d'eBird (relecteurs) plutôt que du vote communautaire iNaturalist, plus adapté à un petit réseau d'experts.
12. Contrôles de cohérence à la saisie (règles de validation) : dates de ponte, effectifs, espèce hors période de présence, distance anormale.
13. Photos avec recadrage/floutage automatique des visages et des plaques ; suppression des métadonnées EXIF de géolocalisation à l'export public.
14. Import des données historiques (bordereaux tableur, fiches papier numérisées).

### Priorité 3

15. Tableaux de bord par région/département (nids, succès de reproduction, jeunes à l'envol, taux de perte à la moisson) avec exports PNG et requêtes personnalisées en lecture seule.
16. Itinéraires GPS vers un nid et traces enregistrées pour les prospections (zones couvertes, effort), utile pour normaliser l'effort comme les listes complètes d'eBird.
17. Mode "prospection" avec effort (durée, distance) pour distinguer absence et non-prospecté.
18. Notifications et synchronisation avec l'équipe (nouveau nid dans mon secteur, nid en danger).
19. Aide intégrée : fiches d'identification (mâle/femelle/immature par espèce), comportements illustrés.
20. API publique documentée et passerelle GeoNature / Faune-France (échange SINP).
21. Accessibilité (contrastes, mode soleil, gros boutons avec gants) et sobriété énergétique (GPS à la demande).
22. Pistes d'IA embarquée optionnelle (identification de silhouette/plumage) : non prioritaire, usage limité par la qualité des photos de busards en vol (non vérifié).

## 6. Limites de cette recherche

- Aucune donnée directe sur BUZ'obs (nom, fonctionnalités, plaintes) : à compléter avec les captures et un entretien utilisateurs.
- Plusieurs pages de busards.com sont rendues côté client et illisibles pour l'outil.
- Plusieurs caractéristiques des concurrents (licence Observation.org, BirdTrack, ODK, CyberTracker, Epicollect5) restent non vérifiées.
