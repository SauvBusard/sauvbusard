import { ApiError, apiUrl } from '../api';
import { authorizedFetch } from '../session/index.svelte';
import { readProblem } from '../session/problem';
import type { Me } from '../session/types';

export type NationalScope = 'sector' | 'all';

export const XLSX_TYPE = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
export const NATIONAL_RESERVED = 'Réservé aux manageurs de données et aux administrateurs.';
export const NATIONAL_MFA = 'Reconnectez-vous avec la double authentification pour exporter au format national.';
export const NATIONAL_EXPORT_EMPTY = 'Aucun nid pour ces critères.';

export function canExportNationalXlsx(me: Me | null | undefined): boolean {
  if (!me || me.status !== 'active') return false;
  return me.role === 'data_manager' || (me.role === 'admin' && me.mfa_session);
}

export function nationalExportBlockedReason(me: Me | null | undefined): string | null {
  if (canExportNationalXlsx(me)) return null;
  return me?.role === 'admin' ? NATIONAL_MFA : NATIONAL_RESERVED;
}

export function nationalExportQuery(season: number, scope: NationalScope, sectorId: string | null): Record<string, string | number> {
  const query: Record<string, string | number> = { season, scope };
  if (scope === 'sector' && sectorId) query.sector_id = sectorId;
  return query;
}

export function nationalExportUrl(season: number, scope: NationalScope, sectorId: string | null): string {
  return apiUrl('/exports/nests.xlsx', nationalExportQuery(season, scope, sectorId));
}

export function nationalFileName(disposition: string | null, contentType: string | null, season: number): string {
  const match = disposition ? /filename\*?=(?:UTF-8'')?"?([^";]+)"?/i.exec(disposition) : null;
  if (match?.[1]) return decodeURIComponent(match[1]);
  return `nids_${season}.${contentType?.includes('zip') ? 'zip' : 'xlsx'}`;
}

export function nationalExportMessage(status: number, code: string | null | undefined): string {
  if (code === 'national_export_empty') return NATIONAL_EXPORT_EMPTY;
  if (code === 'national_export_forbidden') return NATIONAL_RESERVED;
  if (code === 'mfa_enrolment_required') return NATIONAL_MFA;
  if (code === 'validation' || status === 422) return 'Choisissez un secteur et une saison valides.';
  if (status === 404) return 'Ce secteur n’existe plus.';
  if (status === 0) return 'Export impossible : connexion perdue.';
  return 'Export au format national impossible.';
}

export async function downloadNationalExport(season: number, scope: NationalScope, sectorId: string | null): Promise<{ blob: Blob; filename: string }> {
  let response: Response;
  try {
    response = await authorizedFetch(nationalExportUrl(season, scope, sectorId));
  } catch {
    throw new ApiError(0, null);
  }
  if (!response.ok) throw new ApiError(response.status, await readProblem(response));
  const filename = nationalFileName(response.headers.get('Content-Disposition'), response.headers.get('Content-Type'), season);
  return { blob: await response.blob(), filename };
}
