# Promotion d'un toast à ligne de vol dans core/ui

`SbToast` (`app/lib/core/ui/sb_overlays.dart`) n'a pas la ligne de vol or tracée une fois sous le texte demandée par `docs/design/app.md` §5 (confirmation d'enregistrement, 250 ms + 400 ms, sans mouvement si les animations sont réduites).

La version minimale vit dans `app/lib/features/capture/capture_toast.dart` (`showFlightLineToast`, mêmes clés QA, même action unique, `sbDuration` pour le mouvement réduit). Proposition : l'intégrer à `SbToast.show` (paramètre `flightLine`, vrai par défaut pour les confirmations) puis supprimer le fichier de la saisie.
