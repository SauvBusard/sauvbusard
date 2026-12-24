import { ApiError, api, apiUrl } from '../api';
import { authorizedFetch } from '../session/index.svelte';
import { readProblem } from '../session/problem';
import type { Me } from '../session/types';

export type NationalScope = 'sector' | 'all';

export interface NationalTemplate {
  id: string;
  version: number;
  filename: string;
  bytes: number;
  template_year: number | null;
  uploaded_at: string;
}

export interface AdminNationalTemplates {
  current: NationalTemplate | null;
  versions: (NationalTemplate & { uploaded_by_pseudonym: string | null })[];
}

export type TemplateStatus = { kind: 'ready'; template: NationalTemplate } | { kind: 'missing' } | { kind: 'error'; message: string };

export const XLSX_TYPE = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
export const TEMPLATE_MAX_BYTES = 20 * 1024 * 1024;
export const NATIONAL_RESERVED = 'Réservé aux manageurs de données et aux administrateurs.';
export const NATIONAL_MFA = 'Reconnectez-vous avec la double authentification pour exporter au format national.';
export const NATIONAL_TEMPLATE_MISSING = 'Aucun modèle national importé : demandez à un administrateur.';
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
  if (code === 'national_template_missing') return NATIONAL_TEMPLATE_MISSING;
  if (code === 'national_export_empty') return NATIONAL_EXPORT_EMPTY;
  if (code === 'national_export_forbidden') return NATIONAL_RESERVED;
  if (code === 'mfa_enrolment_required') return NATIONAL_MFA;
  if (code === 'validation' || status === 422) return 'Choisissez un secteur et une saison valides.';
  if (status === 404) return 'Ce secteur n’existe plus.';
  if (status === 0) return 'Export impossible : connexion perdue.';
  return 'Export au format national impossible.';
}

export async function fetchTemplateStatus(signal?: AbortSignal): Promise<TemplateStatus> {
  try {
    return { kind: 'ready', template: await api<NationalTemplate>('/exports/national-template', { signal }) };
  } catch (e) {
    if (e instanceof ApiError && (e.code === 'national_template_missing' || e.status === 404)) return { kind: 'missing' };
    if (e instanceof ApiError) return { kind: 'error', message: nationalExportMessage(e.status, e.code) };
    throw e;
  }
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

export async function uploadNationalTemplate(file: File): Promise<NationalTemplate> {
  const form = new FormData();
  form.set('file', file, file.name);
  let response: Response;
  try {
    response = await authorizedFetch(apiUrl('/admin/national-template'), { method: 'PUT', body: form });
  } catch {
    throw new ApiError(0, null);
  }
  if (!response.ok) throw new ApiError(response.status, await readProblem(response));
  return (await response.json()) as NationalTemplate;
}

export const getNationalTemplates = (signal?: AbortSignal) => api<AdminNationalTemplates>('/admin/national-template', { signal });

export function templateFileError(file: File): string | null {
  if (!/\.xlsx$/i.test(file.name)) return 'Choisissez un fichier Excel .xlsx.';
  if (file.size > TEMPLATE_MAX_BYTES) return 'Fichier trop lourd : 20 Mo au plus.';
  return null;
}

export function templateUploadMessage(error: unknown): string {
  if (!(error instanceof ApiError)) return 'Import impossible.';
  if (error.code === 'national_template_invalid') return `Ce fichier n’est pas le classeur national attendu.${error.problem?.detail ? ` ${error.problem.detail}` : ''}`;
  if (error.status === 413 || error.code === 'payload_too_large') return 'Fichier trop lourd : 20 Mo au plus.';
  if (error.code === 'storage_full') return 'Le stockage du serveur est plein : libérez de la place avant d’importer.';
  if (error.code === 'mfa_enrolment_required') return 'La double authentification est requise pour les actions d’administration.';
  if (error.status === 0) return 'Connexion impossible au serveur.';
  return 'Import impossible. Réessayez.';
}
