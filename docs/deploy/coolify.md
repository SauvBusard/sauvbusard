# Déploiement sur Coolify

Pile complète (API, photos, sauvegarde, sites) déployée depuis `docker-compose.yml` à la racine, avec le build pack « Docker Compose » de Coolify et le déploiement automatique à chaque push sur `main`.

| Service | Rôle | Public | Port interne |
|---|---|---|---|
| `server` | API Rust (SQLite dans le volume `data`) | `https://api-bird.bb-bbb.com` | 8787 |
| `web` | Application de bureau Svelte (`/`, build Node/pnpm de `web/`), Caddy sans TLS ; `/app` et `/app/*` redirigent vers `PUBLIC_APP_URL` | `https://bird.bb-bbb.com` | 8080 |
| `app` | App terrain Flutter web installable (build Flutter de `app/` par `app/tool/build_web.sh`, pour les téléphones Android trop anciens pour le store), Caddy sans TLS, `deploy/app/Dockerfile` | `https://app-bird.bb-bbb.com` | 8080 |
| `s3` | Garage, stockage objet S3 des photos (volume `s3-data`) | non | 3900 |
| `s3-init` | Initialisation idempotente de Garage (layout, clé, buckets), tâche unique | non | |
| `db-restore` | Restaure la base depuis la réplique si le volume `data` est vide, tâche unique | non | |
| `backup` | Litestream : réplique continue de la base SQLite | non | |

L'app terrain est compilée avec `PUBLIC_API_URL` (argument de build du service `app`, `--dart-define=BUSARD_API_URL`) : la changer impose de reconstruire l'image. Elle est servie sur sa propre origine (`PUBLIC_APP_URL`), pour que ses jetons de session en `localStorage` restent isolés de ceux du site ; l'API doit donc autoriser cette origine par CORS (`CORS_ORIGINS` = `PUBLIC_SITE_URL` et `PUBLIC_APP_URL`, déjà câblé dans le compose). Le service worker `/sw.js` met l'app en cache pour l'usage hors ligne ; une nouvelle version s'applique au lancement suivant. Le premier build du service `app` télécharge le SDK Flutter et dure plusieurs minutes de plus.

Le fichier compose ne publie aucun port hôte et ne gère pas le TLS : le proxy Traefik de Coolify termine HTTPS et route par domaine. Le serveur et le conteneur `web` envoient tous deux `Strict-Transport-Security: max-age=31536000` (sans `includeSubDomains`, pour ne pas toucher aux autres sous-domaines de `bb-bbb.com`).

Les envois de vidéos en cours (`MEDIA_UPLOAD_DIR=/data/uploads`) sont écrits sur disque local, dans le volume `data` : ils survivent à un redémarrage du serveur et l'app reprend là où elle s'était arrêtée. Ils ne sont jamais envoyés vers S3 avant validation complète.

Ordre de démarrage garanti par `depends_on` : `s3` (sain) puis `s3-init` (terminé) puis `db-restore` (terminé) puis `server` (sain) puis `backup`. `web` et `app` démarrent indépendamment (`web` sert `/legal.json` en relayant `server`, sans bloquer s'il est absent).

## 1. DNS

Coolify tourne derrière le tunnel Cloudflare `home-tunnel` (LXC 104), dont la règle « catch-all » envoie tout sous-domaine non mappé vers le Traefik de Coolify. Aucun port n'est ouvert sur Internet et Cloudflare termine HTTPS.

| Nom | Type | Valeur |
|---|---|---|
| `bird.bb-bbb.com` | CNAME (proxifié) | `<id du tunnel>.cfargotunnel.com` |
| `api-bird.bb-bbb.com` | CNAME (proxifié) | `<id du tunnel>.cfargotunnel.com` |
| `app-bird.bb-bbb.com` | CNAME (proxifié) | `<id du tunnel>.cfargotunnel.com` |

`cloudflared tunnel route dns home-tunnel <nom>` crée chaque entrée (`sync-domains.py` le fait aussi après un déploiement Coolify). L'API et l'app sont sur `api-bird` et `app-bird`, non `api.bird` et `app.bird` : le certificat Cloudflare gratuit ne couvre qu'un niveau de sous-domaine (`*.bb-bbb.com`).

Sur le réseau local, Technitium résout ces trois noms vers HAProxy (`192.168.1.13`, certificat `*.bb-bbb.com`), qui relaie vers le port 80 de Coolify.

## 2. Créer la ressource

1. Coolify : **Projects** puis le projet voulu, **+ New** puis **Private Repository (with GitHub App)** (ou **Public Repository** si le dépôt est public). Pour la GitHub App : **Sources** puis **+ Add** puis **GitHub**, installer l'app sur le dépôt `busardapp`. Pour un dépôt public sans app, voir l'étape webhook plus bas.
2. Choisir le serveur, la destination Docker, le dépôt et la branche `main`.
3. **Build Pack** : `Docker Compose`. **Base Directory** : `/`. **Docker Compose Location** : `/docker-compose.yml`. Valider.
4. Coolify analyse le fichier et affiche les variables d'environnement détectées.

## 3. Domaines

Dans la ressource, section **Domains** (un champ par service ayant un port exposé) :

- service `server` : `http://api-bird.bb-bbb.com:8787`
- service `web` : `http://bird.bb-bbb.com:8080`
- service `app` : `http://app-bird.bb-bbb.com:8080`

En `http://` : le tunnel et HAProxy parlent HTTP à Traefik ; un domaine en `https://` ferait rediriger Traefik vers HTTPS en boucle.

Le suffixe `:8787` / `:8080` est le port interne du conteneur, pas un port public. Le fichier compose déclare `SERVICE_FQDN_SERVER_8787`, `SERVICE_FQDN_WEB_8080` et `SERVICE_FQDN_APP_8080` : Coolify pré-remplit un domaine temporaire (sslip.io) pour ces trois services, à remplacer par les domaines ci-dessus. Aucun autre service n'a de domaine.

## 4. Variables d'environnement

Onglet **Environment Variables**. Coolify génère et conserve entre les déploiements les variables « magiques » (valeurs apparaissant automatiquement dès la première analyse). Ne pas les régénérer : voir l'avertissement sous le tableau.

| Variable | Source | Remarque |
|---|---|---|
| `PRIVACY_CONTACT_EMAIL` | **à saisir** (obligatoire) | Adresse de contact RGPD exposée par `GET /api/v1/reference`. Le déploiement est bloqué tant qu'elle est vide. Ne jamais la mettre dans le dépôt. |
| `SERVICE_PASSWORD_64_JWT` | générée (64 caractères) | `JWT_SECRET` du serveur (32 octets minimum). |
| `SERVICE_REALBASE64_32_ACCOUNTSECRETS` | générée (32 octets en base64) | `ACCOUNT_SECRETS_KEY` : chiffre les secrets 2FA et les codes de secours. À sauvegarder hors du serveur : si elle est perdue ou change, toutes les doubles authentifications et tous les codes de secours deviennent invalides. |
| `SERVICE_PASSWORD_64_SNAPSHOTSALT` | générée (64 caractères) | `SNAPSHOT_SALT` : sel des pseudonymes d'observateurs du snapshot (réservé aux membres). |
| `SERVICE_HEX_64_GARAGERPC` | générée (64 caractères hexadécimaux) | Secret RPC de Garage (format imposé : 32 octets en hex). |
| `SERVICE_PASSWORD_S3KEY` | générée (32 caractères) | Identifiant de clé S3 ; Garage accepte tout identifiant alphanumérique de 8 caractères ou plus et `s3-init` l'importe. |
| `SERVICE_PASSWORD_64_S3SECRET` | générée (64 caractères) | Secret de la clé S3. |
| `DATA_CONTROLLER` | optionnelle | Défaut : « LPO Meurthe-et-Moselle, Meuse, Vosges (association locale LPO) ». |
| `PUBLIC_SITE_URL` | optionnelle | Défaut `https://bird.bb-bbb.com` ; premier élément de `CORS_ORIGINS`. |
| `PUBLIC_APP_URL` | optionnelle | Défaut `https://app-bird.bb-bbb.com` ; second élément de `CORS_ORIGINS` et cible de la redirection `/app` du site. |
| `PUBLIC_API_URL` | optionnelle, **build** et exécution | Défaut `https://api-bird.bb-bbb.com` ; compilée dans le site et reprise par l'en-tête `Content-Security-Policy` des conteneurs web et app (`connect-src`, `media-src`). Un changement impose un nouveau build des deux. |
| `PUBLIC_SNAPSHOT_URL` | optionnelle, **build** et exécution | Défaut `<PUBLIC_API_URL>/snapshot/` ; ajoutée au `connect-src` de la CSP. |
| `APPLE_TEAM_ID` | optionnelle, **à saisir** (exécution, service `web`) | Identifiant d'équipe Apple à 10 caractères (même valeur que le secret GitHub `APPLE_TEAM_ID`, « Membership details » de `https://developer.apple.com/account`). Au démarrage, le conteneur web écrit `/.well-known/apple-app-site-association` (`{"webcredentials":{"apps":["<APPLE_TEAM_ID>.org.sauvbusard.app"]}}`) : l'app iOS et le site partagent alors les mots de passe enregistrés (`docs/autofill.md`). Vide : fichier absent (404). |
| `ANDROID_PLAY_SIGNING_SHA256` | optionnelle, **à saisir** (exécution, service `web`) | Empreinte SHA-256 du certificat de signature d'application de Google Play (Play Console > SauvBusard > Test et publication > Intégrité de l'appli > Signature d'application > « Empreinte du certificat SHA-256 », format `AA:BB:…`, plusieurs séparées par des virgules). Ajoutée à `/.well-known/assetlinks.json`, qui contient toujours l'empreinte de la clé d'importation (`96:EB:CC:62:…:32:2E`). Sans elle, l'association site-app ne vaut que pour les APK signés avec la clé d'importation, pas pour les installations depuis Google Play. |
| `TRUSTED_PROXIES`, `CLIENT_IP_HEADER` | optionnelles, **à renseigner** | Adresse cliente des limites de débit. Vides par défaut : voir section 4 bis. |
| `SNAPSHOT_INTERVAL_H`, `AUTH_RATE_LIMIT_PER_MIN`, `RUST_LOG` | optionnelles | Défauts : 24, 10, `info`. |
| `WEB_SESSION_TTL_H`, `WEB_SESSION_REMEMBER_DAYS` | optionnelles | Durée absolue d'une session web sans « Rester connecté » (24 h) et durée glissante avec (30 jours). |
| `MEDIA_UPLOAD_TTL_H`, `MEDIA_URL_TTL_S` | optionnelles | Délai avant abandon d'un envoi de vidéo en cours (24 h) ; validité des URL signées de lecture (3600 s). |
| `VIDEO_QUOTA_BYTES_PER_USER`, `PHOTO_QUOTA_BYTES_PER_USER`, `MEDIA_STORAGE_MAX_BYTES` | optionnelles | Quota vidéo par compte (512 Mio), quota photo par compte (2 Gio, 409 `photo_quota_exceeded`) ; plafond du stockage des médias (20 Gio, 0 = sans plafond). |
| `REGISTRATION_OPEN`, `ACCOUNT_DELETION_GRACE_DAYS` | optionnelles | Inscriptions ouvertes (`true`) ; délai de grâce avant suppression d'un compte (28 jours, 1 à 28). |
| `SUPPORT_CONTACT` | optionnelle | Contact d'assistance et de modération ; vide : reprend `PRIVACY_CONTACT_EMAIL`. Ne jamais le mettre dans le dépôt. |
| `SOURCE_COMMIT` | fournie par Coolify | Commit déployé, passé en argument de build `SAUVBUSARD_GIT_SHA` du serveur (version affichée par l'administration : `<version>+<commit>`). `unknown` hors Coolify. |
| `APNS_KEY_P8` | **à saisir** pour les notifications iOS | Clé d'authentification APNs (`AuthKey_<id>.p8`) créée dans le compte Apple Developer (Certificates, Identifiers & Profiles, **Keys**, service « Apple Push Notifications service (APNs) »). Saisir le contenu PEM, ou de préférence sa version base64 sur une ligne (`base64 -w0 AuthKey_XXXXXXXXXX.p8`), en variable secrète. Vide : APNs désactivé, l'inscription fonctionne. Ne jamais la mettre dans le dépôt. |
| `APNS_KEY_ID`, `APNS_TEAM_ID` | **à saisir** avec la clé | Identifiant de la clé (10 caractères, affiché avec la clé) et Team ID du compte Apple Developer. |
| `APNS_TOPIC`, `APNS_ENV` | optionnelles | Défauts `org.sauvbusard.app` (identifiant de bundle) et `production` (TestFlight et App Store utilisent l'environnement de production ; `sandbox` seulement pour une app installée depuis Xcode). |
| `FCM_SERVICE_ACCOUNT_JSON` | **à saisir** pour les notifications Android | Clé JSON d'un compte de service Firebase Admin du projet Firebase « SauvBusard » (console Firebase, **Paramètres du projet**, **Comptes de service**, « Générer une nouvelle clé privée »). Saisir le JSON, ou de préférence sa version base64 sur une ligne (`base64 -w0 cle.json`), en variable secrète ; `project_id` est lu dans le JSON. Vide : FCM désactivé, l'inscription fonctionne. Ne jamais la mettre dans le dépôt. |
| `PHOTO_BUCKET`, `BACKUP_LOCAL_BUCKET` | optionnelles | Défauts `sauvbusard-photos`, `sauvbusard-backup`. |
| `BACKUP_S3_*` | optionnelles | Voir section 7 (sauvegarde hors site). |

### 4 bis. Adresse du visiteur (limites de débit)

Le serveur ne garde jamais l'adresse d'un visiteur (mémoire seulement, pour les limites de débit). Elle est résolue ainsi : point de départ, l'adresse du pair TCP ; si ce pair est dans `TRUSTED_PROXIES`, `X-Forwarded-For` est remonté de droite à gauche tant que le saut courant est de confiance, et le premier saut hors liste est le client. `CLIENT_IP_HEADER` (ex. `CF-Connecting-IP`) n'est lu que si toute la chaîne (pair et chaque entrée de `X-Forwarded-For`) est dans `TRUSTED_PROXIES`, c'est-à-dire si la requête est vraiment passée par le tunnel ; une requête arrivée directement en IPv6 sur Traefik porte un `X-Forwarded-For` avec l'adresse du visiteur, hors liste, donc l'en-tête forgé est ignoré. Les adresses IPv6 sont regroupées par /64 (un visiteur en contrôle un bloc entier), les IPv4 restent exactes, `::ffff:a.b.c.d` est ramené à `a.b.c.d`.

Comportement par défaut (les deux variables vides) : aucune confiance, l'adresse retenue est celle du pair TCP, donc la vue de Traefik (son adresse sur le réseau Docker). Aucun en-tête ne peut être falsifié, mais tous les visiteurs partagent alors un seul compteur (10 connexions par minute pour tout le site). Le conteneur ne fait pas confiance par défaut à la plage Docker de Traefik : elle varie d'une installation à l'autre, et une plage trop large étendrait la confiance à d'autres conteneurs ; c'est donc au propriétaire de la déclarer.

Valeurs à saisir pour la chaîne Cloudflare, `cloudflared`, Traefik :

1. Plage du réseau Docker de Coolify (adresse de Traefik vue par le serveur) : sur l'hôte Coolify, `docker network inspect coolify --format '{{range .IPAM.Config}}{{.Subnet}} {{end}}'` (ou le réseau de la ressource, `docker inspect <conteneur server> --format '{{json .NetworkSettings.Networks}}'`).
2. Adresse LAN de l'hôte `cloudflared` (LXC 104), celle que Traefik voit comme pair : `ip -4 addr` dans le conteneur du tunnel, ou la ligne de `docker logs coolify-proxy` du premier accès.
3. `TRUSTED_PROXIES=<plage Docker>,<adresse LAN de cloudflared>` (par exemple `172.18.0.0/16,192.168.1.20`) et `CLIENT_IP_HEADER=CF-Connecting-IP`. Ajouter l'adresse de HAProxy seulement pour que les accès depuis le réseau local passent aussi par ce chemin (ils n'ont pas `CF-Connecting-IP` : l'adresse retenue est alors celle de HAProxy).

Vérifier après le déploiement : au démarrage, le journal du serveur contient `client address policy` avec `trusted_proxies=[...] client_ip_header=...` (configuration seulement, jamais d'adresse de visiteur). Pour confirmer la résolution : `RUST_LOG=info,sauvbusard_server=debug` temporairement, une requête `POST /api/v1/auth/login` avec un mauvais mot de passe depuis deux réseaux différents, et lire les lignes `client address resolved` (niveau debug uniquement) ; elles doivent donner deux adresses différentes, la vôtre et non celle de `cloudflared` ou de Traefik. Remettre `RUST_LOG` ensuite. Test sans journal : 11 connexions ratées de suite depuis un réseau donnent 429, et une connexion depuis un autre réseau (téléphone en 4G) passe encore.

Attention : `SERVICE_PASSWORD_64_SNAPSHOTSALT` doit rester stable (changer le sel change tous les pseudonymes `observer_pid` publiés) ; `SERVICE_PASSWORD_64_JWT` invalide les sessions s'il change (les utilisateurs se reconnectent). `SERVICE_PASSWORD_S3KEY` / `SERVICE_PASSWORD_64_S3SECRET` : si l'un change, changer les deux (Garage ne permet pas de recréer une clé supprimée avec le même identifiant, et `s3-init` échoue volontairement si le secret diffère pour un identifiant existant). Les anciennes clés restent valables dans Garage, sans conséquence.

### 4 ter. Notifications push

Le serveur prévient les administrateurs de chaque nouvelle inscription et achemine les messages des administrateurs aux membres qui les acceptent (`docs/architecture.md` §8.9), directement et sans service intermédiaire dans la pile : iOS par Apple APNs, Android par Firebase Cloud Messaging (API HTTP v1). Aucun domaine ni conteneur supplémentaire.

- **Apple** : créer la clé APNs (voir `APNS_KEY_P8` ci-dessus ; une clé sert à toutes les apps de l'équipe, Apple ne la laisse télécharger qu'une fois).
- **Firebase** : créer le projet « SauvBusard » dans la console Firebase, y ajouter l'app Android `org.sauvbusard.app` et télécharger `google-services.json` (pour le build de l'app), puis générer la clé du compte de service Firebase Admin (voir `FCM_SERVICE_ACCOUNT_JSON`). Le serveur l'échange contre un jeton d'accès OAuth 2.0 (portée `https://www.googleapis.com/auth/firebase.messaging`, gardé jusqu'à 5 minutes avant son expiration).
- **Sauvegarde** : le fichier `.p8` (en base64), `APNS_KEY_ID`, `APNS_TEAM_ID` et la clé JSON Firebase (en base64) vont dans Infisical, dossier `/sauvbusard`, puis sont saisis dans Coolify ; redéployer. Clé compromise : la révoquer (Apple : **Keys** ; Google Cloud : **IAM**, **Comptes de service**, **Clés**), en créer une autre, mettre à jour Infisical et Coolify.

Vérification : au démarrage, le journal du serveur contient `push enabled for APNs and FCM`, ou une ligne `push disabled` par service non configuré avec la raison. En fonctionnement : Administration › État › « Notifications push » (site, administrateur avec 2FA) montre pour APNs et FCM la configuration (environnement et sujet, projet), le nombre d'appareils, le dernier envoi et le dernier échec avec son statut HTTP et sa raison (`SENDER_ID_MISMATCH` : `google-services.json` et `FCM_SERVICE_ACCOUNT_JSON` viennent de projets Firebase différents ; `DeviceTokenNotForTopic` : build iOS signé pour un autre identifiant d'application). Les derniers résultats sont gardés en mémoire depuis le démarrage. Puis, sur un téléphone : Réglages › Notifications › « Envoyer une notification de test ».

Générer à la main une valeur équivalente (si on préfère saisir soi-même) :

```bash
openssl rand -hex 32   # JWT, sel, secret RPC, secret S3
openssl rand -hex 16   # identifiant de clé S3
```

### 4 ter. Retours d'utilisation

Rien à configurer : l'app et le site ouvrent la page « nouveau ticket » de GitHub avec le compte de la personne (`docs/domain/reference.md` « Retours d'utilisation »). Le serveur ne détient aucun jeton GitHub. Après la mise à jour qui retire l'ancienne fonction, révoquer le jeton à grain fin `sauvbusard-feedback` (GitHub > Settings > Developer settings > Fine-grained tokens), supprimer `FEEDBACK_GITHUB_TOKEN` et `FEEDBACK_GITHUB_REPO` de Coolify et de Infisical (`/sauvbusard`), et supprimer au besoin la branche `feedback-media` du dépôt.

## 5. Déploiement automatique

- **GitHub App** : ressource, **Advanced** puis **Deployment**, **Auto deploy** : « Deploy on push (webhooks) ». Chaque push sur `main` reconstruit et redéploie.
- **Dépôt public sans app / clé de déploiement** : onglet **Webhooks**, copier l'URL « GitHub » des webhooks Git manuels, saisir un secret long aléatoire (`openssl rand -hex 32`) dans « GitHub Webhook Secret », puis dans GitHub : dépôt, **Settings**, **Webhooks**, **Add webhook** (URL copiée, même secret, type `application/json`, événement « Push » uniquement). Puis activer « Deploy on push ».
- Protéger `main` (PR obligatoires et CI verte) : un push sur `main` met en production.

Le premier build compile le serveur Rust, le module jpegli WebAssembly (image `emscripten/emsdk` épinglée) et le site Vite : prévoir plusieurs minutes. Les builds suivants réutilisent le cache Docker par couche (module jpegli tant que `web/wasm/jpegli/` ne change pas, dépendances pnpm séparées du code source). Comme `SOURCE_COMMIT` change à chaque commit, l'étape `cargo build` du serveur est refaite à chaque déploiement (environ une minute avec le cache de compilation BuildKit si Coolify le conserve, trois minutes à froid).

La CI (`ci.yml`, jobs `docker-compose` et `docker-build`) valide `docker-compose.yml` et construit les deux images quand `deploy/**`, un Dockerfile, le compose ou un fichier de verrouillage change, avant la fusion sur `main`.

### 5 bis. Pendant un déploiement : coupure et mesure

Coolify 4.7 ne sait pas faire de mise à jour progressive (rolling update) pour une ressource « Docker Compose » : `ApplicationDeploymentJob::rolling_update()` ne sert qu'aux ressources Dockerfile, image et Nixpacks. Pour un compose, la séquence est fixe : construction de toutes les images (l'ancienne pile continue de servir), puis arrêt de **tous** les anciens conteneurs (`docker stop --time=<délai Coolify>` puis `docker rm`, un par un), puis `docker compose up -d`. Chaque déploiement donne de nouveaux noms de conteneur (suffixe horodaté) : les six services sont recréés, même pour un changement qui ne touche qu'un service. Il n'existe pas de réglage pour garder un service en place ni pour démarrer le nouveau avant d'arrêter l'ancien ; la « Custom Start Command » remplace seulement `docker compose up -d`, après l'arrêt. Une vraie absence de coupure est donc impossible ici sans changer de mode de déploiement (par exemple un compose géré hors Coolify). Deux réplicas du serveur sont de toute façon exclus : SQLite n'a qu'un écrivain, et Litestream une seule source.

Traefik n'envoie du trafic qu'aux conteneurs dont la sonde est `healthy` (un conteneur `starting` est ignoré, d'où la page « 503 This site is not available at the moment » de Coolify). La coupure va donc de l'arrêt de l'ancien conteneur à la première sonde réussie du nouveau. Ce qui la réduit, dans le dépôt :

- **Arrêt immédiat** : le serveur traite `SIGTERM` (il n'écoutait que `SIGINT`, donc, comme PID 1, il ignorait `docker stop` et Docker le tuait au bout du délai de Coolify, 30 s par défaut). Il termine les requêtes en cours, attend au plus 10 s (`SHUTDOWN_DRAIN`) les connexions restantes, ferme le pool SQLite et sort. Les envois de vidéo interrompus reprennent côté app.
- **Sonde rapide** : `start_interval: 1s` pendant `start_period` (Docker Engine 25 ou plus) sur `s3`, `server`, `backup` et `web`. Sans lui, la première sonde n'a lieu qu'après un `interval` entier (30 s pour `server`, 15 s pour `web`, 10 s pour `s3`), et la chaîne `s3` puis `s3-init` puis `db-restore` puis `server` cumulait ces attentes (environ une minute). `start_period` a été élargi pour que le démarrage lent d'une base à migrer ne compte pas comme échec.
- **`s3-init`** réessaie chaque seconde au lieu de deux.

Coupure attendue : `web` quelques secondes (création du conteneur puis première sonde à 1 s), `server` de l'ordre de 10 à 15 secondes (démarrage de Garage, `s3-init`, `db-restore`, migrations, première sonde). Le site et l'API ne sont pas coupés pour la même durée. Le site statique, une fois chargé dans le navigateur, continue de fonctionner : les requêtes de données qui échouent (réseau, 502, 503, 504) sont rejouées automatiquement (2, 4, 8, 16 puis 30 s, six fois au plus, uniquement en ligne et seulement pour les listes affichées), l'ancienne donnée reste affichée, et un 502, 503 ou 504 au renouvellement de session ne déconnecte plus. L'app mobile travaille hors ligne et synchronise ensuite.

Réglage Coolify facultatif : **Advanced**, **Stop grace period** à 15 secondes. Il ne change rien tant que le serveur sort immédiatement sur `SIGTERM` ; il borne seulement l'attente d'un service qui ne répondrait plus.

Mesurer : lancer `deploy/measure-downtime.sh 240` depuis un poste avant de déclencher le déploiement (une requête par seconde sur `https://bird.bb-bbb.com/healthz` et `https://api-bird.bb-bbb.com/api/v1/health`, `SITE_URL` et `API_URL` pour changer les cibles). Il affiche l'heure et le code HTTP de chaque sonde puis, à la fin, la durée approximative de coupure de chaque hôte. Comparer avec les journaux du déploiement dans Coolify (lignes « Removing old containers » puis « New container started »).

## 6. Premier démarrage

1. **Deploy**. Suivre les logs : `s3-init` affiche `layout applied`, `key imported`, `bucket … ready` puis se termine ; `db-restore` affiche `no matching backups found` (base neuve) ; `server` devient sain.
2. Créer le premier compte administrateur. Le conteneur du serveur est « distroless » (aucun shell) : le terminal web de Coolify ne fonctionne pas pour lui. Se connecter en SSH à l'hôte Coolify. La commande n'a ni email ni nom d'utilisateur de connexion : l'identifiant est le pseudonyme. Passer le mot de passe par l'entrée standard (`-i` et `--password-stdin`) pour qu'il n'apparaisse ni dans la liste des processus ni dans l'historique du shell :

   ```bash
   read -rs -p 'Mot de passe (10 caractères minimum) : ' PW; echo
   printf '%s\n' "$PW" | docker exec -i "$(docker ps --format '{{.Names}}' | grep '^server-')" \
     /usr/local/bin/sauvbusard-server create-admin --pseudonym <pseudonyme> --password-stdin
   unset PW
   ```

   La commande affiche l'identifiant du compte puis 10 codes de secours, montrés une seule fois : les noter dans le gestionnaire de mots de passe. Le serveur lit `ACCOUNT_SECRETS_KEY` dans l'environnement du conteneur ; aucune option supplémentaire n'est nécessaire.
3. Activer la double authentification de l'administrateur (obligatoire pour toute route d'administration) : ouvrir `https://bird.bb-bbb.com/`, se connecter avec le pseudonyme, aller dans **Compte** puis **Sécurité** (`/compte/securite`), saisir le mot de passe, scanner le QR code (ou saisir la clé) dans une application TOTP, puis saisir le premier code. La session passe en 2FA et la section **Administration** devient utilisable ; les inscriptions en attente s'y valident. Mot de passe oublié ou 2FA perdue : `reset-password --pseudonym <p>` et `reset-2fa --pseudonym <p>` se lancent de la même façon (`docker exec`).
4. Santé des services : chaque service durable (`s3`, `server`, `backup`, `web`) déclare un `healthcheck` dans `docker-compose.yml`, que Coolify affiche (« Running (healthy) »). Les services à exécution unique `s3-init` et `db-restore` portent `exclude_from_hc: true` : leur arrêt normal ne dégrade pas l'état de la pile. Cette clé est propre à Coolify ; pour valider le fichier avec Docker seul : `grep -v '^    exclude_from_hc:' docker-compose.yml | docker compose -f - config -q`.
5. Vérifications :

   ```bash
   curl -fsS https://api-bird.bb-bbb.com/api/v1/health            # {"db":"ok","status":"ok",...}
   curl -sS -o /dev/null -w '%{http_code}\n' https://api-bird.bb-bbb.com/snapshot/manifest.json   # 401 : snapshot réservé aux membres
   curl -sS -o /dev/null -w '%{http_code}\n' https://api-bird.bb-bbb.com/api/v1/stats/summary      # 401
   curl -fsS -H "Authorization: Bearer $SAUVBUSARD_TOKEN" https://api-bird.bb-bbb.com/snapshot/manifest.json   # 200 avec un jeton personnel d'un compte actif
   curl -fsSI https://bird.bb-bbb.com/                            # 200 text/html
   curl -fsSI https://bird.bb-bbb.com/app/                        # 308 vers https://app-bird.bb-bbb.com/
   curl -fsSI https://app-bird.bb-bbb.com/                        # 200 text/html (app terrain)
   curl -fsS https://bird.bb-bbb.com/legal.json                   # contact RGPD relayé depuis l'API
   ```

   Ouvrir `https://bird.bb-bbb.com/` : sans connexion, aucune donnée ne s'affiche ; une fois connecté avec un compte actif, le site charge le snapshot depuis l'API avec le jeton de la session (CORS limité à `PUBLIC_SITE_URL`, `Cache-Control: private`). Se connecter avec le compte créé. Le cookie de session (`sb_refresh`) est posé par `api-bird.bb-bbb.com` (`Secure`, `HttpOnly`, `SameSite=Strict`, chemin `/api/v1/auth`) : les deux noms partageant le domaine enregistrable `bb-bbb.com`, le navigateur le renvoie depuis le site. Si le site et l'API étaient sur deux domaines différents, la connexion cesserait de fonctionner.
6. Pointer les builds mobiles sur l'API : `API_BASE_URL=https://api-bird.bb-bbb.com` dans le workflow de release des apps.

## 7. Sauvegarde et restauration

**Base SQLite** : Litestream réplique en continu (toutes les 10 s) `/data/busard.db` vers le bucket `sauvbusard-backup` de Garage (chemin `busard.db`). Pour une copie hors site, renseigner dans Coolify :

`BACKUP_S3_ENDPOINT`, `BACKUP_S3_BUCKET`, `BACKUP_S3_REGION`, `BACKUP_S3_ACCESS_KEY`, `BACKUP_S3_SECRET_KEY` (et éventuellement `BACKUP_S3_PATH`). Tout champ laissé vide reprend la valeur interne par défaut. Redéployer ensuite : la restauration automatique relit alors la réplique hors site.

Litestream expose ses métriques sur `backup:9090` dans le réseau du compose seulement (port non publié) ; le serveur les lit (`LITESTREAM_METRICS_URL`, déjà branchée) pour afficher la dernière réplication réussie dans l'état de l'administration.

**Photos** : elles ne sont stockées que dans le volume `s3-data` (Garage, une seule copie). À sauvegarder séparément : sauvegarde de volume Coolify vers S3, ou instantané du disque de l'hôte.

**Vérifier une réplique** (sans toucher à la base en service) :

```bash
B="$(docker ps --format '{{.Names}}' | grep '^backup-')"
docker exec "$B" /usr/local/bin/entrypoint.sh restore -o /tmp/check.db /data/busard.db
docker exec "$B" sqlite3 /tmp/check.db 'pragma integrity_check; select count(*) from users;'
docker exec "$B" rm /tmp/check.db
```

`restore` accepte aussi `-timestamp 2026-12-20T08:00:00Z` ou `-txid <hex>` pour un retour à un instant donné, à la seconde près sur les **30 derniers jours** (un instantané complet par jour, gardé 30 jours, plus le journal continu toutes les 10 s ; `snapshot` dans `deploy/backup/litestream.yml`).

**Reprise après sinistre** (volume `data` perdu ou base corrompue) :

1. Dans Coolify, **Stop** la ressource.
2. Vider la base : `docker run --rm -v <volume data>:/data busybox rm -f /data/busard.db /data/busard.db-wal /data/busard.db-shm` (le nom exact : `docker volume ls | grep data`).
3. **Deploy** : `db-restore` reconstruit la base depuis la réplique avant le démarrage du serveur (`db-restore` ne doit pas afficher `no matching backups found` ; une restauration réussie est silencieuse, vérifier ensuite que les comptes et observations sont revenus).

Perte maximale : la dernière dizaine de secondes de commits.

## 8. Mise à jour et retour arrière

- **Mise à jour** : merger sur `main` ; Coolify construit puis remplace les conteneurs. Les migrations de la base s'appliquent au démarrage du serveur : elles doivent rester rétrocompatibles (la version précédente doit pouvoir tourner sur le schéma migré).
- **Retour arrière** : dans Coolify, **Deployments**, relancer le déploiement du commit précédent (**Redeploy** sur l'entrée voulue, ou `git revert` puis push sur `main`, voie préférée car elle laisse une trace). Les données (volumes `data`, `s3-data`) ne sont pas touchées. Si une migration non rétrocompatible a été appliquée, restaurer la base d'avant migration (`-timestamp` de la section 7) avant de redéployer l'ancienne version.
- **Garage** : la version est figée par `GARAGE_VERSION` dans `deploy/garage/Dockerfile` (il n'existe pas de tag flottant). Lire les notes de version avant de changer de version majeure.
- **Node** : l'image de build suit `node:lts-alpine` et pnpm la version de `packageManager`. Pour forcer une mise à jour, relancer un déploiement sans cache (**Force rebuild**).

- **Vulnérabilités des images** : le job `trivy` de `security.yml` construit les quatre images (`server`, `web`, `backup`, `garage`) et échoue sur toute faille HIGH ou CRITICAL corrigeable, à chaque changement concerné, à chaque push sur `main` et chaque lundi (build sans cache). Les images `web`, `backup` et `garage` appliquent `apk upgrade` / `apt-get upgrade` dans leur dernière étape, et les binaires Caddy et Litestream sont recompilés sur un Go à jour avec les modules corrigés (voir les commentaires des Dockerfile). Coolify ne reconstruit qu'à chaque push et le cache de couches figerait ces mises à jour : quand le scan hebdomadaire passe au rouge (ou que le rapport de vulnérabilités de Coolify en signale), lancer **Redeploy** sur la ressource avec **Force rebuild without cache** (cases à cocher dans la fenêtre de redéploiement), puis relire le rapport.

## 9. Limites connues de cette procédure

Les points suivants dépendent de Coolify et n'ont pas pu être exécutés en local : création de la ressource, attribution des domaines par `SERVICE_FQDN_*`, génération des variables magiques, branchement du webhook GitHub, prise en compte de `service_completed_successfully` par Coolify. Tout le reste (ordre de démarrage, initialisation Garage, réplication et restauration Litestream, redéploiement idempotent) a été exécuté avec `docker compose` en local (`deploy/local.sh`).

## Annexe : essai local

```bash
./deploy/local.sh up -d --build --wait server backup web app   # génère deploy/.env.local (ignoré par git)
# API http://localhost:18787, site http://localhost:18080, app terrain http://localhost:18081 (service `app`), S3 http://localhost:13900
./deploy/local.sh down -v
```
