import { api, apiUrl, type Schema } from '../../lib/api';
import { downloadBlob } from '../../lib/export/download';
import { exportFileName } from '../../lib/export/filename';
import { authorizedFetch } from '../../lib/session/index.svelte';
import type { Me } from '../../lib/session/types';

export type FieldDay = Schema<'FieldDay'>;
export type FieldDayInput = Schema<'FieldDayInput'>;
export type FieldDayPage = Schema<'FieldDayPage'>;
export type FieldDayPoint = Schema<'FieldDayPoint'>;
export type FieldDayMode = Schema<'FieldDayMode'>;
export type StatsFieldDays = Schema<'StatsFieldDays'>;
export type StatsRow = Schema<'StatsFieldDaysRow'>;
export type HomeCommune = Schema<'HomeCommune'>;

export interface DayFilters {
  year?: number | null;
  sectorId?: string | null;
  mine?: boolean;
}

export const listFieldDays = (f: DayFilters = {}, signal?: AbortSignal) =>
  api<FieldDayPage>('/field-days', { query: { year: f.year ?? undefined, sector_id: f.sectorId ?? undefined, mine: f.mine ? true : undefined }, signal });

export const getFieldDay = (id: string) => api<FieldDay>(`/field-days/${id}`);

export const fieldDayPoints = (day: string, signal?: AbortSignal) => api<FieldDayPoint[]>('/field-days/points', { query: { day }, signal });

export const createFieldDay = (body: FieldDayInput) => api<FieldDay>('/field-days', { method: 'POST', body });

export const putFieldDay = (id: string, body: FieldDayInput, ifMatch: string) => api<FieldDay>(`/field-days/${id}`, { method: 'PUT', body, ifMatch });

export const deleteFieldDay = (id: string) => api<void>(`/field-days/${id}`, { method: 'DELETE' });

export const restoreFieldDay = (id: string) => api<void>(`/trash/field_day/${id}/restore`, { method: 'POST' });

export const statsFieldDays = (f: Pick<DayFilters, 'year' | 'sectorId'> = {}, signal?: AbortSignal) =>
  api<StatsFieldDays>('/stats/field-days', { query: { year: f.year ?? undefined, sector_id: f.sectorId ?? undefined }, signal });

export const setHomeCommune = (home_commune: HomeCommune | null) => api<Me>('/me', { method: 'PATCH', body: { home_commune } });

export const setUserStaff = (id: string, staff: boolean) => api<unknown>(`/admin/users/${id}/staff`, { method: 'PUT', body: { staff } });

export function csvUrl(f: DayFilters = {}): string {
  return apiUrl('/exports/field-days.csv', { year: f.year ?? undefined, sector_id: f.sectorId ?? undefined, mine: f.mine ? true : undefined });
}

export async function downloadCsv(f: DayFilters = {}, label: string[] = []): Promise<void> {
  const response = await authorizedFetch(csvUrl(f));
  if (!response.ok) throw new Error(String(response.status));
  downloadBlob(await response.blob(), exportFileName('journees-terrain', label, 'csv'));
}
