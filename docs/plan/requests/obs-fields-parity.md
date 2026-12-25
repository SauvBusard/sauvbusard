# obs-fields-parity

Comparaison de la fiche de terrain de l'ancien outil des bénévoles (« Nid localisé au drone ») avec le contrat.

Résultat : aucun champ manquant au contrat. Aucune évolution serveur, openapi ni migration à proposer.

| Fiche de l'ancien outil | Champ du contrat | Formulaire app | Détail app | Formulaire site | Détail site |
|---|---|---|---|---|---|
| Avertissement « poser un jalon, prévenir l'agriculteur » | statut `located` : action attendue (reference.md, cycle de vie) | n/a | carte « prochaine étape » | n/a | « Action conseillée » |
| Espèce | `species` | oui | oui | oui | oui |
| Observé par | `author_id` / pseudonyme | auto | oui | auto | oui |
| Localisé le | `nest_found_on` (et `pair_found_on`) | oui | oui | oui | oui (nouveau : carte Identification) |
| Première visite | `first_visit_on` | oui | oui | oui | oui (nouveau) |
| Utilisation drone, nombre de survols | `drone_used`, `drone_flights` | oui | oui (« Oui, 2 survols », corrigé) | oui | oui (carte Identification) |
| Nombre d'œufs | `eggs_count`, `laying_code` | oui | oui | oui | oui (nouveau : code de comptage) |
| Date de ponte estimée | `laying_estimated_on` | oui | oui | oui | oui (nouveau) |
| Œufs non éclos | `eggs_unhatched` | oui | oui (nouveau) | oui | oui |
| Nombre max de jeunes | `chicks_max` | oui | oui | oui | oui |
| Jeunes morts | `chicks_dead_in_nest` | oui | oui (nouveau) | oui | oui (nouveau) |
| Jeunes disparus | `chicks_missing` | oui | oui (nouveau) | oui | oui (nouveau) |
| À l'envol avant moisson | `fledged_before_harvest` | oui | oui (nouveau) | oui | oui |
| À l'envol après moisson | `fledged_after_harvest` | oui | oui (nouveau) | oui | oui |
| Date d'envol | `fledging_on` | oui | oui | oui | oui (nouveau) |
| Accord agriculteur | `farmer_agreement`, `farmer_contacted_on` | oui | oui | oui | oui |
| Type de protection | `protection_method` | oui | oui | oui | oui |
| Jalon | `stakes` | oui | oui | oui | oui |
| Date pose / retrait protection | `protection_installed_on`, `protection_removed_on` | oui | oui | oui | oui |
| Type de culture | `habitat` | oui | oui | oui | oui |
| Date de fauche/moisson, précision | `harvest_on`, `harvest_precision` | oui | oui | oui | oui (précision ajoutée) |
| Notes | `remarks` | oui | oui | oui | oui |
| Photos | médias du nid | oui | oui | oui | oui |
| Rejoindre / Supprimer / Modifier | itinéraire, suppression, modification | oui | oui | oui | oui |

Écart de contenu relevé, sans changement de contrat : la fiche de l'ancien outil n'a pas de champ pour les bagués ni les adultes ; SauvBusard en a davantage (reference.md, « Champs »).
