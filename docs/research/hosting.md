# Hébergement du serveur BusardApp (recherche, 2026-12-21)

Architecture visée : client Flutter (iOS/Android/web) + API Rust (axum) en binaire/image Docker unique + SQLite (fichier) + photos sur stockage objet S3 + site d'analyse statique (DuckDB-WASM sur Parquet/CSV nocturnes).
Charge : quelques centaines d'utilisateurs, quelques milliers d'observations/an, saisonnalité avril-août.

Légende : « non vérifié » = information issue d'un agrégateur tiers, d'un forum, ou non retrouvée sur la source officielle. Les chiffres cloud changent vite : revérifier avant de s'engager.

## 1. Ce que GitHub héberge gratuitement (dépôt public d'organisation)

| Brique | Verdict | Détails / sources |
|---|---|---|
| Actions, runners standard | Gratuit, illimité sur dépôt public | « Standard GitHub-hosted runners in public repositories » restent gratuits (docs.github.com/en/billing/concepts/product-billing/github-actions) |
| macOS | Runner standard macOS arm64 (M1, 7 Go RAM) listé comme gratuit en public (étiquettes macos-14/15/26, xcode-27 en preview) ; tarif payant 0,062 $/min seulement pour dépôts privés/larges | https://docs.github.com/en/actions/reference/runners/github-hosted-runners ; limite de concurrence macOS en plan gratuit : non vérifié |
| Runners arm64 Linux | Les runners arm64 *standard* sont ouverts en public (et depuis 2026-01-29 en privé) ; les « larger runners » sont facturés même en public (0,005 $/min Linux arm 2 coeurs) | https://github.blog/changelog/2026-01-29-arm64-standard-runners-are-now-available-in-private-repositories ; billing page ci-dessus |
| Pages | Gratuit : site <= 1 Go, soft 100 Go/mois de bande passante, soft 10 builds/h (non applicable avec workflow Actions). Usage commercial/SaaS interdit : OK pour projet associatif open source | https://docs.github.com/en/pages/getting-started-with-github-pages/github-pages-limits |
| Releases | APK, snapshots de données (fichiers par release) : gratuit ; limite par fichier 2 Go (connu, non revérifié) | non vérifié ici |
| GHCR | Images Docker publiques gratuites (stockage/transfert des paquets publics gratuits, connu ; non revérifié ici) | non vérifié ici |
| Workflows planifiés (cron) | Marchent pour publier des snapshots (Parquet) ; désactivés automatiquement après 60 jours sans activité du dépôt public, retards possibles | https://docs.github.com/en/actions/how-tos/manage-workflow-runs/disable-and-enable-workflows ; contournement : commit/keepalive |

Ce que GitHub ne fait pas : aucun backend persistant (pas de processus long, pas de disque). L'API Rust doit être hébergée ailleurs. Pages suffit pour : Flutter web, site d'analyse DuckDB-WASM, fichiers Parquet (dans la limite 1 Go), éventuellement un PMTiles de fond de carte (support des range requests par Pages : non vérifié).

## 2. Backend gratuit avec disque persistant (1 conteneur + SQLite)

| Offre | Vraiment gratuit ? | Veille ? | Volume persistant | Région UE | Pièges |
|---|---|---|---|---|---|
| Fly.io | Plan « Free » annoncé 2026-11-23 : 5 $ d'usage/mois (machines, volumes, bande passante), carte bancaire exigée d'après la page pricing ; au-delà, passage en pay-as-you-go sans coupure | Non si machine toujours allumée (scale-to-zero possible) | Oui (volumes, comptés dans les 5 $) | Oui (Paris cdg : non vérifié) | Dépassement facturé automatiquement ; plan très récent, sources tierces contradictoires. https://fly.io/changelog/introducing-the-free-plan.md |
| Render | Free web service gratuit mais éphémère | Oui, veille après 15 min, ~1 min de réveil | Non : filesystem perdu à chaque veille/redeploy (disque = plan payant) | Oui (Frankfurt, non vérifié) | Inadapté à SQLite. https://render.com/docs/free |
| Koyeb | Instance gratuite 512 Mo / 0,1 vCPU | Oui, scale-to-zero après 1 h | Non : volumes exclus de l'instance gratuite | Oui (non vérifié) | https://www.koyeb.com/docs/reference/volumes |
| Railway | Plan Free 5 $/mois d'usage (changelog 2026-12-04), sources tierces encore à 1 $ | Services mis en veille d'après la doc | Volumes : non vérifié sur le plan Free | non vérifié | https://railway.com/changelog/2026-12-04-free-plan-5-dollars.md |
| Oracle Cloud Always Free | Gratuit mais carte requise ; A1 Arm : 2 OCPU + 12 Go (1 500 OCPU-h, 9 000 Go-h), 200 Go disque, 10 To/mois sortant | Non, mais récupération des instances « inactives » (CPU/réseau/mémoire <20% sur 7 j) | Oui (200 Go) | Région d'origine choisie à l'inscription (Paris/Marseille possibles : non vérifié) | Ruptures « out of host capacity », réductions de quotas rapportées en 2026 par la communauté, risque de suspension de compte ; rien d'un SLA. https://docs.oracle.com/en-us/iaas/Content/FreeTier/resourceref.htm |
| Google Cloud | e2-micro gratuit mais uniquement régions US (us-west1/central1/east1), 30 Go disque ; Cloud Run 2 M requêtes/mois mais pas de disque persistant | Cloud Run oui | e2-micro oui | Non (US) | Latence/RGPD défavorables. https://docs.cloud.google.com/free/docs/free-cloud-features |
| Cloudflare Workers/D1/R2 | Workers 100 000 req/jour ; D1 5 Go total, 500 Mo/base, limites de lectures/écritures quotidiennes appliquées (échec des requêtes) depuis 2026-09-01 | Non | D1 (pas SQLite fichier) | Placement non vérifié | Exige une réécriture (Rust Workers/WASM + D1) : hors architecture décidée. https://developers.cloudflare.com/changelog/post/2026-09-01-d1-free-tier-limit-enforcement/ |
| Northflank | « Sandbox » gratuit annoncé (2 services, 2 jobs, 1 addon), carte exigée ou non : sources contradictoires | non vérifié | non vérifié | non vérifié | https://www.northflank.com/pricing |
| Deno Deploy, Zeabur | Non vérifié (non recherché en profondeur) ; Deno Deploy n'est pas fait pour un binaire Rust/SQLite fichier | | | | |

Conclusion : seuls Fly.io (plan Free récent) et Oracle Always Free offrent réellement un disque persistant avec un conteneur Rust. Aucun n'est une base sûre sur 5 ans pour un projet de science participative ; Oracle est le plus généreux et le plus risqué (capacité, reprise d'instances).

## 3. Options souveraines FR/UE

| Acteur | Gratuit ? | Prix repère | Notes / sources |
|---|---|---|---|
| Scaleway (FR, Paris) | Serverless Containers : franchise mensuelle 400 000 Go-s mémoire + 200 000 vCPU-s ; stockage objet : « 75 Go gratuits » vu seulement sur une page programme startups, non vérifié pour comptes standard | Instance Stardust1-S ~0,53 EUR/mois (un article next.ink d'octobre 2026, non officiel : non vérifié) ; max 2 Stardust/compte | Serverless Containers sans disque persistant : à coupler avec Litestream/S3. Révision tarifaire au 2026-06-01. https://www.scaleway.com/en/pricing/serverless/ ; https://next.ink/261864/ |
| Hetzner (DE) | Non | CAX11 (ARM, 2 vCPU/4 Go) entre ~4,99 et 6,49 EUR/mois selon sources ; hausses de prix au 2026-06-15 ; CX22 déprécié/remplacé par CX23 | Prix : non vérifié, consulter la console. https://docs.hetzner.com/general/infrastructure-and-availability/price-adjustment/ ; pas de datacenter en France |
| Clever Cloud (FR) | Non | Plus petite instance ~4-6 EUR/mois (agrégateurs : non vérifié) ; Cellar S3 à 10 EUR HT/To (stockage et sortie) dès 2026-12-01 | Docker possible, facturation à la seconde. https://www.clever.cloud/pricing |
| OVHcloud (FR) | Crédit d'essai 200 EUR annoncé sur Public Cloud | VPS d'entrée ~quelques EUR/mois (non vérifié) | https://www.ovhcloud.com/en-ie/public-cloud/prices/ |
| Alwaysdata (FR) | Offre gratuite sans carte, usage non lucratif ; stockage passé de 100 Mo à 1 Go (changelog 2025) ; SSH, tâches planifiées, « services » personnalisés mentionnés par tiers | payant dès quelques EUR/mois (non vérifié) | Processus long-running en offre gratuite : non vérifié. https://changelog.alwaysdata.com/?year=2025 |
| Infomaniak (CH) | Non vérifié | non vérifié | Suisse (hors UE, adéquation RGPD) |
| CHATONS / Framasoft | Hébergeurs associatifs éthiques (collectif fondé 2016, association loi 1901) ; services libres standards (pas de PaaS générique) ; une demande d'hébergement par un membre local est envisageable, pas garantie | don/adhésion | https://www.chatons.org |
| Huma-Num, PatriNat/MNHN, GBIF France, PNDB | Non vérifié (aucune source trouvée ; Huma-Num cible les SHS). Pistes de partenariat plutôt que d'hébergement libre-service : GBIF France / PatriNat pour la publication des données (DwC-A) | | à contacter |

Repli payant souverain le moins cher : un petit VPS Scaleway/OVH/Clever Cloud ou Hetzner, environ 4-7 EUR/mois (chiffres non vérifiés ou agrégés), plus un bucket objet : de l'ordre de 5-10 EUR/mois au total.

## 4. Stockage photos et fonds de carte

Stockage objet compatible S3 :
- Cloudflare R2 : 10 Go-mois gratuits, 1 M opérations de classe A, 10 M de classe B, sortie gratuite sans plafond (https://www.cloudflare.com/developer-platform/products/r2/). Carte bancaire exigée à l'activation (non vérifié). Hébergeur américain, hors souveraineté.
- Backblaze B2 : 10 Go gratuits sans carte, sortie gratuite jusqu'à 3x le stock puis 0,01 $/Go (https://www.backblaze.com/cloud-storage/pricing, via recherche tierce).
- Scaleway Object Storage : ~0,012 EUR/Go/mois, sortie ~0,01 EUR/Go (tiers : non vérifié). Option souveraine.
- Capacité : photos compressées côté client (~300 Ko) x quelques milliers/an = ~1 Go/an : les 10 Go gratuits tiennent plusieurs années.

Fonds de carte :
- OpenFreeMap : gratuit, sans clé, sans limite de vues/requêtes sur l'instance publique, usage commercial permis, attribution obligatoire, pas de SLA, auto-hébergeable (MIT) ; téléchargement hors-ligne limité à 3 000 tuiles / 50 Mo par téléchargement (https://openfreemap.org). Meilleur choix par défaut avec MapLibre.
- Protomaps PMTiles : extrait France avec `pmtiles extract` (bbox) hébergé en statique ; range requests sur GitHub Pages : non vérifié (certains hébergeurs statiques ne les supportent pas) ; sinon R2/Release ou le même serveur. Bon plan de repli et pour le hors-ligne.
- OSM tile.openstreetmap.org : l'usage par une application distribuée à gros volume est interdit sans accord préalable, aucune garantie de service (https://operations.osmfoundation.org/policies/tiles/). A ne pas utiliser en production.
- IGN Géoplateforme (orthophotos, RPG) : plus de clé personnelle, accès libre par défaut sur data.geopf.fr/wmts, HTTPS TLS 1.2 obligatoire (recherche web). Limites d'usage par service (ex. 50 req/s par IP pour WMS-Vecteur ; chiffre WMTS non vérifié). Depuis le 2026-06-15, pas plus de 2 couches par URL (à confirmer). Nom exact et conditions des couches ORTHOIMAGERY.ORTHOPHOTOS et parcellaire agricole : non vérifié, la page geoservices.ign.fr/usages redirige vers cartes.gouv.fr et les limites n'ont pas pu être lues. Licence ouverte attendue : à confirmer.

## 5. Sauvegarde SQLite

- Litestream (v0.5.x, activement maintenu) réplique le WAL en continu vers du stockage objet (R2, B2, Scaleway S3 via backends S3 : la page d'accueil ne les nomme pas, mais c'est la pratique documentée ; non vérifié ici), processus séparé, aucun changement de code. https://litestream.io/
- Restauration : `litestream restore` vers le dernier état répliqué ; à tester en CI régulièrement.
- Coût : bucket de quelques centaines de Mo à quelques Go, soit gratuit sur R2/B2.
- Complément : snapshot quotidien Parquet/CSV publié sur GitHub Releases (aussi un backup logique des données publiques) ; photos déjà sur S3 avec versioning.
- Conséquence : si l'hébergeur perd le disque (Oracle reprend l'instance, Fly perd un volume), on reconstruit n'importe où en ~minutes.

## 6. Recommandation

(a) Setup 0 EUR :
- GitHub org publique : code, Actions (CI/CD, builds macOS/arm standard), Pages (Flutter web + site d'analyse), Releases (APK + snapshots Parquet), GHCR (image).
- API : Fly.io plan Free (5 $/mois d'usage couvre 1 machine 256 Mo + 1 volume de quelques Go) ou Oracle Always Free A1 (plus de marge, plus de risque).
- Photos : Cloudflare R2 (10 Go) ou B2. Sauvegarde : Litestream vers le même bucket.
- Fond de carte : OpenFreeMap ; IGN pour ortho/RPG.
- Risque : politiques gratuites qui changent (vu en 2026 pour Fly, Railway, D1, Oracle) ; carte bancaire requise partout.

(b) Setup souverain (environ 5-10 EUR/mois) :
- VPS Scaleway (Paris) ou Clever Cloud / OVHcloud, Docker Compose ou systemd, Caddy en TLS.
- Photos et Litestream sur Scaleway Object Storage (ou Cellar Clever Cloud).
- Pages restent sur GitHub (contenu statique public) ou Scaleway Edge/Object Storage en site statique. Fond de carte : OpenFreeMap ou PMTiles auto-hébergé.
- Sinon demander l'appui d'une structure naturaliste/GBIF France pour l'hébergement et la pérennité des données.

(c) Migration entre les deux : image Docker identique, 12-factor (variables d'environnement), SQLite + Litestream => `litestream restore` depuis le bucket sur le nouveau serveur, bascule DNS (TTL court), photos copiées avec `rclone` (S3 vers S3), URL de l'API derrière un domaine propre (jamais *.fly.dev) pour que les apps mobiles ne soient pas à republier. Durée estimée : < 1 h.

| Critère | GitHub seul | 0 EUR (GitHub + Fly/Oracle + R2) | Souverain (Scaleway VPS + S3) |
|---|---|---|---|
| Coût | 0 | 0 (carte bancaire) | ~5-10 EUR/mois |
| Backend SQLite | Non | Oui | Oui |
| Souveraineté UE | Non (US) | Non (US, option Paris) | Oui |
| Stabilité des conditions | Bonne | Moyenne (changements fréquents) | Bonne |
| Effort d'ops | Nul | Faible | Faible à moyen |
| Réversibilité | n/a | Totale (Litestream + rclone) | Totale |

Recommandation : démarrer en (a) avec Fly.io (ou Oracle si besoin de marge) + R2 + Litestream, domaine propre dès le début, et prévoir le passage en (b) dès que le projet a du public ou un financement (dons, subvention associative) ; le coût de (b) est de l'ordre de 60-120 EUR/an.
