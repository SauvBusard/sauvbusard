# Essai de la pile compose complète (stack-smoke)

Pile démarrée en local depuis `docker-compose.yml` (projet `sbsmoke`, proxy Caddy en TLS interne devant deux noms `bird.sb.localhost` et `api-bird.sb.localhost`, qui partagent un domaine enregistrable comme `bird.bb-bbb.com` et `api-bird.bb-bbb.com`).

## Limite d'authentification par IP : probablement un seul compteur pour tous les visiteurs en production

Fichier : `server/src/auth/extract.rs` (`ClientIp`), utilisé par `throttle` (`auth/mod.rs`) et `throttle_session_calls` (`auth/session.rs`).

Constat : avec `TRUST_FORWARDED_FOR=true`, l'IP retenue est la **dernière** entrée de `X-Forwarded-For` (`split(',').next_back()`). C'est correct avec un seul proxy de confiance devant le serveur. Chez le propriétaire la chaîne est Cloudflare, tunnel `cloudflared` (éventuellement HAProxy en local), Traefik de Coolify, puis le serveur. Traefik ajoute à la fin l'adresse de son voisin direct (le conteneur `cloudflared` ou HAProxy) : la dernière entrée est alors la même pour tous les visiteurs, et la vraie IP du client est l'avant-dernière ou la première.

Effet attendu : le plafond `AUTH_RATE_LIMIT_PER_MIN` (10 par minute et par route, `login`, `register`, `recover`) devient global : une dizaine de connexions en une minute (début de journée de terrain, atelier) renvoie 429 « Trop de tentatives » à tout le monde. Reproduction locale du symptôme : un seul client enchaînant inscription, connexions et connexion 2FA depuis le proxy obtient le 429 à la 10e connexion de la minute (`POST /api/v1/auth/login` 429, page « Trop de tentatives : patientez une minute avant de réessayer »).

Corrigé : `TRUSTED_PROXIES` et `CLIENT_IP_HEADER` remplacent `TRUST_FORWARDED_FOR` (`docs/deploy/coolify.md` section 4 bis). Analyse initiale : la bonne valeur dépend du nombre de proxys réellement traversés, vérifiable seulement sur Coolify. Pistes : ajouter une variable `TRUSTED_PROXY_HOPS` (nombre d'entrées de droite à ignorer, défaut 1), ou lire `CF-Connecting-IP` quand la requête vient de Cloudflare. À vérifier d'abord en production : journaliser temporairement l'en-tête `X-Forwarded-For` reçu par le serveur sur `POST /auth/login`.

## Route `/snapshot/*` sans en-têtes de cache ni ETag

`curl -I https://api-bird.sb.localhost/snapshot/observations.csv` : aucun `Cache-Control`, `ETag` ni `Last-Modified`, alors que le reste de l'API envoie `no-store` ou des en-têtes immuables. Sans validateur, chaque ouverture de l'analyse retélécharge tout le snapshot. Corrigé : `ETag` fort, `Cache-Control: public, max-age=300, must-revalidate`, 304 et `Range`. Constat initial : pas un blocage : les fichiers sont petits tant que la base l'est. Piste : `Cache-Control: public, max-age=300` avec `ETag` (le `manifest.json` porte déjà des `sha256`).

## Détails sans effet

- L'en-tête `Content-Security-Policy` du site répète l'URL de l'API dans `connect-src` quand `PUBLIC_SNAPSHOT_URL` est vide (le compose la remplace par `PUBLIC_API_URL`). Doublon inoffensif.
- La création de `MEDIA_UPLOAD_DIR` (`/data/uploads`) est paresseuse : le dossier n'existe qu'après le premier envoi de vidéo ; le serveur non root le crée sans problème dans le volume `data` (propriétaire 65532).
