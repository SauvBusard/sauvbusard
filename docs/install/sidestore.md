# Installer SauvBusard sur iPhone avec SideStore

SideStore installe des IPA non signés en les signant avec votre propre identifiant Apple (gratuit ou payant), sans passer par l'App Store. SauvBusard publie un IPA non signé à chaque release et une source au format AltStore/SideStore.

## 1. Installer SideStore

Suivre la documentation officielle à jour : `https://docs.sidestore.io/`. Elle décrit l'installation (ordinateur ou autre méthode prise en charge), la création du fichier de couplage et le VPN local nécessaire à SideStore. Ces étapes dépendent de la version d'iOS et évoluent : ne pas les reproduire ici de mémoire.

## 2. Ajouter la source SauvBusard

Dans SideStore : onglet « Sources » > « + » > saisir :

```
https://raw.githubusercontent.com/SauvBusard/sauvbusard/main/store/sidestore/apps.json
```

Valider. La source « SauvBusard » apparaît avec l'app SauvBusard.

## 3. Installer

Onglet « Sources » > SauvBusard > « Gratuit » (ou « Installer »). SideStore télécharge l'IPA non signé de la dernière release (`SauvBusard-<version>-unsigned.ipa`), le signe avec votre identifiant Apple et l'installe.

## 4. Renouvellement tous les 7 jours

Avec un identifiant Apple gratuit, l'app signée expire au bout de 7 jours. SideStore la renouvelle automatiquement en arrière-plan quand l'appareil est connecté au réseau et que le VPN local de SideStore est actif ; ouvrir SideStore et « Rafraîchir tout » en cas de doute. Une app expirée ne se lance plus tant qu'elle n'est pas renouvelée (les données locales sont conservées). Avec un compte développeur payant, la durée est d'un an.

## Limites

- Un identifiant Apple gratuit limite le nombre d'apps actives et d'identifiants d'app créés par semaine (chiffres non vérifiés ici : voir la documentation de SideStore).
- Les notifications push ne fonctionnent pas dans un build re-signé par SideStore : l'application n'est plus signée avec l'identité Apple attendue par le serveur, et Apple refuse le jeton (`DeviceTokenNotForTopic`) ; ni messages des administrateurs ni demandes d'inscription, et le test de Réglages › Notifications le signale. Utiliser la version App Store ou TestFlight pour les recevoir.
- Ne pas installer en parallèle la version TestFlight ou App Store : même identifiant `org.sauvbusard.app`, signatures différentes ; désinstaller l'une avant d'installer l'autre.
- Les mises à jour de la source sont publiées par une pull request automatique après chaque release : la source reflète `main`.
- L'iOS minimal indiqué dans la source est `15.0` (à confirmer à la première release).

## Vérifier l'authenticité

`SHA256SUMS.txt` de la release contient la somme de `SauvBusard-<version>-unsigned.ipa`, également présente dans `apps.json` (champ `sha256`).
