import { apiUrl } from '../../lib/api';

export const EXACT_SHEET_CONFIRM =
  'Le fichier contient la position exacte, les codes, les remarques et le contact de ce nid. Cet accès est enregistré dans le journal d’audit : il y apparaît à votre nom.';

export function exactSheetUrl(nestId: string): string {
  return apiUrl('/exports/nests.csv', { exact: true, nest_id: nestId });
}

export function exactSheetError(status: number): string {
  if (status === 403) return 'Ce nid est hors de votre secteur : l’export est refusé.';
  if (status === 404) return 'Ce nid n’existe plus ou est dans la corbeille.';
  if (status === 429) return 'Trop d’exports : patientez une minute.';
  return 'Export de la fiche impossible.';
}
