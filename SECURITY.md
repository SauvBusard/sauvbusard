# Politique de sécurité

## Signaler une vulnérabilité

Ne créez pas d'issue publique. Utilisez le signalement privé GitHub : onglet **Security** du dépôt `SauvBusard/sauvbusard`, puis **Report a vulnerability** (GitHub Security Advisories).

Indiquez le composant (`app/`, `server/`, `web/`), la version, les étapes de reproduction et l'impact. Ne joignez aucune donnée personnelle réelle.

## Ce que nous faisons

- Accusé de réception sous 7 jours.
- Évaluation et correctif ou plan de correction dans les meilleurs délais, selon la gravité.
- Publication d'un avis de sécurité et crédit du signalement si vous le souhaitez.

## Périmètre

Dernière version publiée du serveur, de l'app et du site d'analyse. Sont notamment sensibles : authentification et jetons, floutage des positions, contact agriculteur, photos (EXIF), export RGPD. Voir [`docs/privacy.md`](docs/privacy.md).

## Hors périmètre

Attaques par déni de service, ingénierie sociale, services tiers (fonds de carte, hébergeur).

## Atteinte aux données personnelles

Une fuite de données personnelles est traitée comme un incident de sécurité : signalez-la de la même façon.
