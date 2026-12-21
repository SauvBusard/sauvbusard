# Configuration GitHub

Procédure pour un agent navigateur (« Claude dans Chrome ») connecté à GitHub avec le compte `basilelt`, administrateur de l'organisation `SauvBusard` (`https://github.com/SauvBusard`). Règles pour l'agent : ne jamais deviner une valeur de secret, ne jamais la copier dans un message ou une capture ; si une valeur est nécessaire, la demander au propriétaire (voir `docs/release/android-keystore.md` pour les commandes qu'il lance sur sa machine). Après chaque étape, vérifier le résultat indiqué sous « Vérifier ».

L'organisation `SauvBusard` existe déjà : ne pas la recréer.

## 1. Créer le dépôt

1. Ouvrir `https://github.com/organizations/SauvBusard/repositories/new`.
2. Nom du dépôt : `sauvbusard`. Description : `Recensement des busards et suivi de leurs nids, projet libre mené avec la LPO Meurthe-et-Moselle, Meuse, Vosges`.
3. Visibilité : Public.
4. Ne cocher aucune des cases « Add a README file », « Add .gitignore », « Add license » (le dépôt local contient déjà ces fichiers).
5. Cliquer « Create repository ».
6. Le premier envoi du code est fait par le propriétaire sur sa machine (l'agent ne pousse rien) :
   `git remote add origin git@github.com:SauvBusard/sauvbusard.git && git push -u origin main`.

Vérifier : `https://github.com/SauvBusard/sauvbusard` affiche le code après le push, la licence MIT et la branche par défaut `main`.

## 2. Réglages généraux

Page `https://github.com/SauvBusard/sauvbusard/settings` :

1. Section « Features » : laisser « Issues » coché ; décocher « Wikis », « Projects » si présents (la documentation est dans `docs/`).
2. Section « Pull Requests » :
   - décocher « Allow merge commits » et « Allow rebase merging » ;
   - cocher « Allow squash merging » (message par défaut : « Pull request title and description » ou « Pull request title ») ;
   - cocher « Always suggest updating pull request branches » ;
   - cocher « Allow auto-merge » ;
   - cocher « Automatically delete head branches ».
3. Cliquer « Save » à côté de chaque section modifiée si un bouton apparaît.

Page `https://github.com/SauvBusard/sauvbusard/settings/actions` :

1. « Actions permissions » : « Allow all actions and reusable workflows » (toutes les actions tierces sont épinglées par SHA). Si l'option « Require actions to be pinned to a full-length commit SHA » est proposée, la cocher.
2. « Workflow permissions » : « Read repository contents and packages permissions ».
3. Cocher « Allow GitHub Actions to create and approve pull requests » (nécessaire à « Release — apps » pour ouvrir la PR de la source SideStore, et à l'auto-merge Dependabot).
4. « Save ».

Vérifier : rechargement de la page, les cases restent dans l'état voulu.

## 3. Sécurité

Page `https://github.com/SauvBusard/sauvbusard/settings/security_analysis` :

1. « Private vulnerability reporting » : Enable (référencé par `SECURITY.md`).
2. « Dependency graph » : Enable.
3. « Dependabot alerts » : Enable.
4. « Dependabot security updates » : Enable.
5. « Grouped security updates » : Enable si proposé.
6. « Secret Protection » / « Secret scanning » : Enable ; « Push protection » : Enable.
7. « Code scanning » : CodeQL est exécuté par `.github/workflows/security.yml`. Si ce fichier existe sur `main`, ne pas activer « Default setup » (conflit). Sinon, « Set up » > « Default » > « Enable CodeQL ».

Vérifier : chaque interrupteur affiche « Enabled ».

## 4. Protection de `main`

À faire après le premier push et après une première exécution de la CI sur une pull request (le contrôle `ci-ok` n'est proposé qu'une fois qu'il a existé).

1. Ouvrir `https://github.com/SauvBusard/sauvbusard/settings/rules/new?target=branch`.
2. « Ruleset name » : `main`. « Enforcement status » : Active.
3. « Bypass list » : laisser vide.
4. « Target branches » > « Add target » > « Include default branch ».
5. Cocher dans « Branch rules » :
   - « Restrict deletions » ;
   - « Require linear history » ;
   - « Require a pull request before merging » : « Required approvals » = 0 (projet à un administrateur ; passer à 1 dès qu'il y a un second relecteur), « Allowed merge methods » = Squash uniquement ;
   - « Require status checks to pass » : cliquer « Add checks », saisir `ci-ok`, le sélectionner ; cocher « Require branches to be up to date before merging » ;
   - « Block force pushes ».
6. « Create ».

Vérifier : `https://github.com/SauvBusard/sauvbusard/rules` liste le ruleset `main` « Active ». Un push direct sur `main` est refusé.

## 5. GitHub Pages

1. Ouvrir `https://github.com/SauvBusard/sauvbusard/settings/pages`.
2. « Build and deployment » > « Source » : « GitHub Actions ».

Vérifier : le menu affiche « GitHub Actions ». Le site est publié par « Release — web » à l'adresse `https://sauvbusard.github.io/sauvbusard/`.

## 6. Environnement `release` (avec approbation)

1. Ouvrir `https://github.com/SauvBusard/sauvbusard/settings/environments/new`.
2. Nom : `release`. « Configure environment ».
3. Cocher « Required reviewers », saisir `basilelt`, « Save protection rules ». Décocher « Prevent self-review » (le propriétaire est le seul relecteur).
4. « Deployment branches and tags » : « Selected branches and tags » > « Add deployment branch or tag rule » > `main`.
5. Ajouter les secrets et variables d'environnement (étape 7).

Chaque lancement d'un workflow de release attendra l'approbation : onglet Actions > l'exécution > « Review deployments » > cocher `release` > « Approve and deploy ».

## 7. Secrets et variables

Les valeurs viennent du propriétaire (fichiers locaux) ; l'agent ne les connaît pas. Deux façons :

- Interface : `https://github.com/SauvBusard/sauvbusard/settings/environments` > `release` > « Environment secrets » > « Add environment secret » (Name, Secret, « Add secret »). Valeur des secrets fichiers : le propriétaire colle la sortie base64 (commandes ci-dessous).
- Terminal du propriétaire (recommandé pour les fichiers, `gh` connecté en `basilelt`) : les commandes de la colonne « Commande ».

### Secrets d'environnement (`release`)

| Nom | Contenu | Commande (terminal du propriétaire) |
|---|---|---|
| `ANDROID_KEYSTORE_BASE64` | `upload-keystore.jks` en base64 | `base64 -w0 upload-keystore.jks \| gh secret set ANDROID_KEYSTORE_BASE64 --env release -R SauvBusard/sauvbusard` (macOS : `base64 -i upload-keystore.jks \| tr -d '\n' \| gh secret set …`) |
| `ANDROID_KEYSTORE_PASSWORD` | mot de passe du keystore | `gh secret set ANDROID_KEYSTORE_PASSWORD --env release -R SauvBusard/sauvbusard` (saisie masquée) |
| `ANDROID_KEY_ALIAS` | `upload` | `gh secret set ANDROID_KEY_ALIAS --env release -R SauvBusard/sauvbusard --body upload` |
| `ANDROID_KEY_PASSWORD` | mot de passe de la clé (identique à celui du keystore pour un PKCS12) | `gh secret set ANDROID_KEY_PASSWORD --env release -R SauvBusard/sauvbusard` |
| `PLAY_SERVICE_ACCOUNT_JSON` | contenu du fichier JSON du compte de service (`docs/release/play-console.md`) | `gh secret set PLAY_SERVICE_ACCOUNT_JSON --env release -R SauvBusard/sauvbusard < play-service-account.json` |
| `IOS_DIST_CERT_P12_BASE64` | certificat Apple Distribution exporté en .p12, base64 | `base64 -i distribution.p12 \| tr -d '\n' \| gh secret set IOS_DIST_CERT_P12_BASE64 --env release -R SauvBusard/sauvbusard` |
| `IOS_DIST_CERT_PASSWORD` | mot de passe choisi à l'export du .p12 | `gh secret set IOS_DIST_CERT_PASSWORD --env release -R SauvBusard/sauvbusard` |
| `IOS_PROVISIONING_PROFILE_BASE64` | profil App Store `.mobileprovision` en base64 | `base64 -i SauvBusard_AppStore.mobileprovision \| tr -d '\n' \| gh secret set IOS_PROVISIONING_PROFILE_BASE64 --env release -R SauvBusard/sauvbusard` |
| `APPLE_TEAM_ID` | identifiant d'équipe Apple (10 caractères, `https://developer.apple.com/account` > Membership details) | `gh secret set APPLE_TEAM_ID --env release -R SauvBusard/sauvbusard` |
| `APP_STORE_CONNECT_API_KEY_ID` | identifiant de la clé API (10 caractères) | `gh secret set APP_STORE_CONNECT_API_KEY_ID --env release -R SauvBusard/sauvbusard` |
| `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID (UUID) de la page des clés API | `gh secret set APP_STORE_CONNECT_ISSUER_ID --env release -R SauvBusard/sauvbusard` |
| `APP_STORE_CONNECT_API_KEY_P8_BASE64` | fichier `AuthKey_<ID>.p8` en base64 | `base64 -i AuthKey_XXXXXXXXXX.p8 \| tr -d '\n' \| gh secret set APP_STORE_CONNECT_API_KEY_P8_BASE64 --env release -R SauvBusard/sauvbusard` |

### Variables

| Nom | Portée | Valeur |
|---|---|---|
| `API_BASE_URL` | environnement `release` (Environment variables) | URL publique de l'API de production, `https://…` sans `/` final |
| `PLAY_RELEASE_STATUS` | environnement `release`, facultative | `draft` tant que l'app Play n'a jamais été publiée (Play refuse `completed` sur une app en brouillon), puis supprimer la variable (défaut `completed`) |
| `SNAPSHOT_URL` | dépôt (`https://github.com/SauvBusard/sauvbusard/settings/variables/actions` > « New repository variable ») | URL publique du dossier du snapshot de données ouvertes |
| `PRIVACY_CONTACT_EMAIL` | dépôt | email de contact RGPD, même valeur que la configuration du serveur (fournie par le propriétaire) |

`GITHUB_TOKEN` suffit pour GHCR, Pages, les releases et la PR de la source SideStore : aucun jeton personnel.

Vérifier : la page de l'environnement `release` liste les 12 secrets et `API_BASE_URL` ; la page des variables du dépôt liste `SNAPSHOT_URL` et `PRIVACY_CONTACT_EMAIL`. Les valeurs ne sont jamais affichées : c'est normal.

## 8. Épingler les trois workflows de release

Possible après le premier push (les workflows doivent exister sur `main`). Limite GitHub : 5 workflows épinglés par dépôt.

1. Ouvrir `https://github.com/SauvBusard/sauvbusard/actions`.
2. Dans la colonne de gauche, repérer « Release — apps ». Passer la souris dessus : un menu « … » apparaît à droite du nom. Cliquer « … » puis « Pin workflow » (libellé à confirmer à l'écran ; sinon chercher l'entrée contenant « Pin »).
3. Répéter pour « Release — server » puis « Release — web ».

Vérifier : les trois workflows apparaissent dans le bloc « Pinned » en haut de la colonne de gauche, avec leur nom exact.

## 9. Paquet GHCR public

Après la première exécution réussie de « Release — server » :

1. Ouvrir `https://github.com/orgs/SauvBusard/packages`. Si le paquet `sauvbusard-server` n'apparaît pas, vérifier que l'organisation autorise les paquets publics : `https://github.com/organizations/SauvBusard/settings/packages` > « Package creation » > cocher « Public ».
2. Ouvrir `sauvbusard-server` > « Package settings » (colonne de droite).
3. « Connect repository » : choisir `SauvBusard/sauvbusard` si ce n'est pas déjà lié.
4. Section « Danger Zone » > « Change package visibility » > « Public » > saisir le nom du paquet pour confirmer.

Vérifier : `docker pull ghcr.io/sauvbusard/sauvbusard-server:latest` fonctionne sans être connecté.

## 10. Après chaque release « apps »

« Release — apps » ouvre une pull request `chore(store): SideStore source for X.Y.Z`. Les contrôles requis ne se lancent pas sur une PR créée avec `GITHUB_TOKEN` : ouvrir la PR, cliquer « Close pull request » puis « Reopen pull request » pour déclencher la CI, attendre `ci-ok` vert, puis « Squash and merge ».
