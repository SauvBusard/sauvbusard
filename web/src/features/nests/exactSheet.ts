import { apiUrl } from '../../lib/api';

export const EXACT_SHEET_CONFIRM =
  'Le fichier contient la position exacte, les codes, le lieu-dit, les remarques et la cause d’échec de ce nid. Il est réservé aux membres vérifiés : ne le partagez pas en dehors de l’association.';

export function exactSheetUrl(nestId: string): string {
  return apiUrl('/exports/nests.csv', { exact: true, nest_id: nestId });
}

export function exactSheetError(status: number): string {
  if (status === 403) return 'Votre compte n’est pas autorisé à exporter cette fiche.';
  if (status === 404) return 'Ce nid n’existe plus ou est dans la corbeille.';
  if (status === 429) return 'Trop d’exports : patientez une minute.';
  return 'Export de la fiche impossible.';
}
