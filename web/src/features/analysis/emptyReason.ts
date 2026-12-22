export type SectorChartKind = 'success' | 'agreement';

export function sectorEmptyText(sectorsDefined: number, kind: SectorChartKind): string {
  if (sectorsDefined === 0) return 'Aucun secteur défini : les secteurs sont créés par les administrateurs (import GeoJSON) et ne sont pas encore publiés.';
  return kind === 'success'
    ? 'Pas assez de nids : aucun secteur ne compte de nid terminé pour ces filtres.'
    : 'Pas assez de nids : aucun accord d’agriculteur n’est renseigné pour un secteur avec ces filtres.';
}
