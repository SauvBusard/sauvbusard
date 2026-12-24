# Installer SauvBusard sur Android avec Obtainium

[Obtainium](https://github.com/ImranR98/Obtainium) installe et met à jour l'app directement depuis les GitHub Releases du projet, sans passer par Google Play. Prérequis : Android avec l'autorisation « Installer des apps inconnues » accordée à Obtainium (Android la demande au premier lancement de l'installation).

## 1. Installer Obtainium

Télécharger Obtainium depuis la page de ses releases (`https://github.com/ImranR98/Obtainium/releases`) ou depuis F-Droid. Vérifier l'empreinte de son certificat (SHA-256, publiée par son auteur sur la page du projet) : `B3:53:60:1F:6A:1D:5F:D6:60:3A:E2:F5:0B:E8:0C:F3:01:36:7B:86:B6:AB:8B:1F:66:24:3D:A9:6C:D5:73:62`.

## 2. Ajouter SauvBusard

### Option A : lien direct (le plus simple)

Ouvrir sur le téléphone, avec Obtainium installé, le lien de l'option C : il ajoute l'app avec les bons réglages. Le lien court `obtainium://add/https://github.com/SauvBusard/sauvbusard` préremplit seulement l'URL : il faut alors régler à la main les deux paramètres de l'étape 3 de l'option B, sinon Obtainium ne trouve plus l'app quand la release la plus récente du dépôt est celle du serveur MCP (sans APK).

### Option B : à la main

1. Obtainium > « Ajouter une app ».
2. URL de la source : `https://github.com/SauvBusard/sauvbusard`.
3. Ouvrir « Paramètres supplémentaires » : « Filtrer les APK par expression régulière » : `SauvBusard-.*-(arm64-v8a|universal)\.apk$` ; « Filtrer les titres des releases par expression régulière » : `^SauvBusard [0-9]` ; activer « Revenir aux releases plus anciennes ». Le dépôt publie aussi les releases du serveur MCP (`SauvBusard MCP …`, sans APK) : sans ces deux réglages, Obtainium s'arrête sur la plus récente et ne trouve pas d'APK.
4. Laisser « Inclure les préversions » désactivé, sauf pour tester une préversion.
5. « Ajouter », puis « Installer ».

### Option C : import d'une configuration

Enregistrer le JSON suivant dans un fichier `sauvbusard-obtainium.json`, puis Obtainium > « Importer / Exporter » > « Importer depuis un fichier » :

```json
{
  "apps": [
    {
      "id": "org.sauvbusard.app",
      "url": "https://github.com/SauvBusard/sauvbusard",
      "author": "SauvBusard",
      "name": "SauvBusard",
      "preferredApkIndex": 0,
      "additionalSettings": "{\"includePrereleases\":false,\"fallbackToOlderReleases\":true,\"filterReleaseTitlesByRegEx\":\"^SauvBusard [0-9]\",\"apkFilterRegEx\":\"SauvBusard-.*-(arm64-v8a|universal)\\\\.apk$\"}"
    }
  ]
}
```

Lien équivalent qui ajoute directement cette configuration (après confirmation dans une boîte de dialogue) :

```
obtainium://app/%7B%22id%22%3A%22org.sauvbusard.app%22%2C%22url%22%3A%22https%3A%2F%2Fgithub.com%2FSauvBusard%2Fsauvbusard%22%2C%22author%22%3A%22SauvBusard%22%2C%22name%22%3A%22SauvBusard%22%2C%22preferredApkIndex%22%3A0%2C%22additionalSettings%22%3A%22%7B%5C%22includePrereleases%5C%22%3Afalse%2C%5C%22fallbackToOlderReleases%5C%22%3Atrue%2C%5C%22filterReleaseTitlesByRegEx%5C%22%3A%5C%22%5ESauvBusard%20%5B0-9%5D%5C%22%2C%5C%22apkFilterRegEx%5C%22%3A%5C%22SauvBusard-.%2A-%28arm64-v8a%7Cuniversal%29%5C%5C%5C%5C.apk%24%5C%22%7D%22%7D
```

Le format du lien `obtainium://app/<json encodé>` et du fichier d'import est tiré du code source d'Obtainium (non testé sur un téléphone depuis ce dépôt). Si Obtainium refuse la configuration, utiliser l'option A ou B.

## Filtre

Chaque release publie un APK par architecture et un APK universel :

- `SauvBusard-<version>-arm64-v8a.apk` : téléphones 64 bits récents (cas courant).
- `SauvBusard-<version>-armeabi-v7a.apk` : téléphones 32 bits anciens.
- `SauvBusard-<version>-x86_64.apk` : émulateurs.
- `SauvBusard-<version>-universal.apk` : fonctionne partout, plus volumineux.

Le filtre garde `arm64-v8a` et `universal`. Si Obtainium propose les deux, choisir `arm64-v8a` (ou `universal` en cas de doute). Pour ne garder que l'APK universel : `SauvBusard-.*-universal\.apk$`.

## Vérifier l'authenticité

1. Les sommes SHA-256 de tous les fichiers sont dans `SHA256SUMS.txt`, attaché à chaque release. Sur ordinateur : `sha256sum -c SHA256SUMS.txt --ignore-missing` dans le dossier des fichiers téléchargés.
2. Empreinte du certificat de signature (SHA-256) à comparer avec celle de l'APK installé, par exemple avec `apksigner verify --print-certs SauvBusard-<version>-universal.apk` ou dans Obtainium (page de l'app > « Empreinte du certificat ») :

```
96:EB:CC:62:11:7B:63:2D:57:C1:0A:5A:03:76:88:86:51:59:7B:B8:FB:37:04:3E:DA:92:8B:A1:C9:F1:32:2E
```

## Google Play et Obtainium ne se mélangent pas

L'APK des GitHub Releases est signé avec la clé d'envoi du projet. Si l'app est aussi publiée sur Google Play avec Play App Signing, la version du store est signée par une clé gérée par Google : Android refusera de mettre à jour l'une par-dessus l'autre. Choisir une seule source par appareil, ou désinstaller avant de changer (les données locales non synchronisées sont alors perdues : synchroniser d'abord).

## Mises à jour

Obtainium vérifie périodiquement les nouvelles releases et propose la mise à jour. Les préversions (release marquée « pre-release ») sont ignorées tant que « Inclure les préversions » est désactivé.

Les mises à jour intégrées à l'app (API In-App Updates de Google Play) ne concernent que l'installation depuis Google Play : avec Obtainium, elles sont ignorées sans message.
