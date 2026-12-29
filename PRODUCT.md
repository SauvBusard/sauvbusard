# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Users

Trois surfaces, trois situations ; aucune ne prime sur l'autre, chaque surface s'optimise pour son propre public.

- **Bénévole de terrain** (app Flutter, Android et iOS) : membre de la LPO Meurthe-et-Moselle, Meuse, Vosges, dans un champ de céréales, souvent sans réseau, d'une main, en plein soleil, parfois avec des gants, l'oiseau en vue. Il note une observation, suit un nid (visites, poussins, protections), rejoint une observation d'un autre membre.
- **Bénévole de retour chez lui, coordinateur de secteur, administrateur, membre analyste** (application de bureau Svelte, navigateur) : clavier, souris, grand écran, carnet papier à côté. Relire et corriger la saison, faire le bilan d'un secteur, valider les comptes et modérer, analyser le jeu de données (tableau de bord, phénologie, succès de reproduction, SQL, aide IA, serveur MCP).
- **Visiteur du site public** (`site/`, statique) : découvre le projet, installe l'app, lit la politique de confidentialité, les règles et l'assistance.

Accès : tout compte est validé par un administrateur sur présentation de la carte d'adhérent LPO. Grades : observateur (app seulement), observateur confirmé (app et site de base), manageur de données (site complet, corrections avec 2FA), administrateur ; responsable de secteur possible dès observateur confirmé.

## Product Purpose

Recenser les busards, suivre leurs nids, protéger les nichées. Les busards nichent au sol dans les cultures et leurs poussins ne volent pas encore à la moisson : il faut repérer les couples, localiser les nids, prévenir les agriculteurs et poser des protections à temps. SauvBusard est le carnet de terrain hors ligne de l'équipe, l'API qui partage les données, et le poste de travail qui les analyse.

Succès :
- les bénévoles des trois départements adoptent l'app et continuent de s'en servir ;
- plus de nids trouvés et protégés avant la moisson ;
- un jeu de données fiable, que les membres utilisent pour leurs bilans et analyses.

## Positioning

Outil propre à une association locale, construit avec elle autour du protocole national « fiche de nid » des busards : saisie hors ligne pensée pour le champ, cycle de vie du nid de « suspecté » à « envolé », et données réservées aux membres vérifiés parce qu'une position de nid publique peut servir à le détruire. Ce n'est ni un atlas public (Faune-France, iNaturalist) ni un outil générique de saisie naturaliste.

## Operating Context

- Saison de terrain au printemps et en été, soirées de juin à surveiller un champ d'orge ; bilan de fin de saison au bureau.
- Hors ligne est l'état normal sur le terrain ; synchronisation à la demande (aucune synchro périodique en arrière-plan).
- Fonds de carte Plan IGN et orthophoto ; ouverture dans l'app de navigation du téléphone pour rejoindre une observation.
- Contacts avec les agriculteurs (visibles du seul auteur, des responsables du secteur, des manageurs et administrateurs en 2FA, jamais exportés).
- Référentiel métier : `docs/domain/reference.md` (espèces, indice de reproduction 0 à 9, statuts de nid, marquage), libellés bénévoles dans `docs/domain/glossaire.md`.

## Capabilities and Constraints

- **App terrain** (Flutter, Material, Android et iOS, pas de version web de l'app) : observation hors ligne (position ajustable, espèce, sexe/âge, indice de reproduction, marquage, effectif, photos et vidéo), fiches de nid, carte communautaire avec filtres et légende, votes et recommandations, signalement et masquage, corbeille de 90 jours, statistiques exportables, journal des nouveautés, tutoriel.
- **Application de bureau** (Svelte 5, DuckDB-WASM, MapLibre) : espace de travail carte + tableau + fiche synchronisés, saisie, médias, analyse réservée aux membres validés, éditeur SQL, aide IA, administration et modération. Tout état d'écran est dans l'URL ; le clavier suffit pour tout parcours.
- **Site public** statique (`site/`).
- Espèces : busard cendré, Saint-Martin, des roseaux, pâle, de Maillard, indéterminé.
- Contrat prioritaire : `docs/domain/reference.md` > `docs/api/openapi.yaml` > `docs/architecture.md`. Champs, codes, routes et clés QA ne changent pas pour des raisons de forme.
- Textes en français ; widgets interactifs de l'app sous `QaId`, chaînes via slang ; tout changement visible met à jour `docs/qa/parcours.md`, le journal des nouveautés, le tutoriel et les fiches des stores.
- RGPD : aucun traceur ni publicité, compte minimal, données personnelles jamais en dur, contact RGPD uniquement par configuration.

## Brand Commitments

- Nom : **SauvBusard**. Slogan : « Recenser les busards, suivre leurs nids, protéger les nichées. »
- Emblème original : busard cendré mâle en vol plané au-dessus d'une couronne de deux épis (`brand/logo.svg`, `brand/logo-wordmark.svg`, icônes dans `brand/icon/`).
- Logo partenaire LPO Meurthe-et-Moselle, Meuse, Vosges (`brand/partners/lpo-54-55-88.png`) : reproduit avec accord, intouchable (ni téléchargé, recoloré, recadré ni imité).
- Voix : français clair et concret, vocabulaire des bénévoles avant les codes nationaux, hors ligne présenté comme un état calme et jamais comme une alerte.
- Système visuel existant documenté dans `brand/palette.md`, `brand/tokens.json`, `docs/design/app.md` et `docs/design/web.md`.

## Evidence on Hand

- Jeu de données fictif du parcours QA (pseudonymes, `@example.test`) ; captures QA dans `qa/artifacts/` après un passage de `qa/run.sh`.
- Capture du tableau de bord : `docs/assets/web-dashboard.png` (site actuel, jeu de données fictif du parcours QA).
- Captures et textes des stores : `store/`.
- Études : applications existantes (`docs/research/existing-apps.md`), audit de l'app (`docs/design/app.md` §0).
- Aucun témoignage, chiffre d'usage ni bilan de nids protégés n'est disponible : ne pas en inventer. Aucune donnée réelle d'observation ne doit apparaître dans une maquette.

## Product Principles

1. **L'oiseau n'attend pas** : sur le terrain, l'action fréquente est immédiate, d'une main, sans défiler.
2. **La protection passe avant tout** : la position d'un nid ne sort jamais du cercle des membres vérifiés ; le cycle de vie du nid et la prochaine action se voient.
3. **Chaque surface sert sa situation** : le téléphone est un carnet de terrain, le bureau un poste de travail dense, le site public une porte d'entrée ; aucune n'est la copie agrandie ou réduite d'une autre.
4. **Rien n'est perdu** : hors ligne, suppression et modification sont toujours récupérables (attente d'envoi visible, corbeille, annulation).
5. **Une donnée juste** : les codes du protocole national sont respectés, les erreurs de recopie (bagues, marques alaires, espèces) sont prévenues à la saisie.

## Accessibility & Inclusion

- App : lisible en plein soleil et avec des gants (mode « Plein soleil » à fort contraste), texte agrandi jusqu'à 200 %, lecteurs d'écran, cibles de 48 px au moins, contraste 4,5:1 minimum, jamais d'information portée par la seule couleur (couleurs d'espèces vérifiées pour les daltonismes).
- Bureau : WCAG 2.1 AA, parcours entièrement au clavier.
