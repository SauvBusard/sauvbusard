import { api, type Schema } from '../../lib/api';

export type VersionedType = Schema<'ContentVersion'>['entity_type'];
export type ContentVersion = Schema<'ContentVersion'>;
export type FieldChange = Schema<'FieldChange'>;
export type VersionList = Schema<'VersionList'>;
export type VersionDetail = Schema<'VersionDetail'>;
export type VersionFeedItem = Schema<'VersionFeedItem'>;
export type VersionFeed = Schema<'VersionFeed'>;
export type BulkRevertResponse = Schema<'BulkRevertResponse'>;
export type BulkRevertItem = Schema<'BulkRevertItem'>;

export const COLLECTION_PATH: Record<VersionedType, string> = {
  observation: 'observations',
  nest: 'nests',
  nest_visit: 'nest-visits',
  nest_chick: 'nest-chicks',
  field_day: 'field-days',
  photo: 'photos',
  video: 'videos',
};

export const ENTITY_TYPE_LABEL: Record<VersionedType, string> = {
  observation: 'Observation',
  nest: 'Nid',
  nest_visit: 'Visite de nid',
  nest_chick: 'Poussin',
  field_day: 'Journée de terrain',
  photo: 'Photo',
  video: 'Vidéo',
};

const base = (type: VersionedType, id: string) => `/${COLLECTION_PATH[type]}/${id}/versions`;

export const versionsKey = (type: VersionedType, id: string) => `${COLLECTION_PATH[type]}/${id}/versions`;

export const listVersions = (type: VersionedType, id: string, signal?: AbortSignal) => api<VersionList>(base(type, id), { signal });

export const getVersion = (type: VersionedType, id: string, n: number, compareTo?: number, signal?: AbortSignal) =>
  api<VersionDetail>(`${base(type, id)}/${n}`, { query: { compare_to: compareTo }, signal });

export const restoreVersion = (type: VersionedType, id: string, n: number, current: number, reason: string) =>
  api<VersionDetail>(`${base(type, id)}/${n}/restore`, {
    method: 'POST',
    ifMatch: ifMatchOf(current),
    body: reason.trim() ? { reason: reason.trim() } : {},
  });

export function ifMatchOf(current: number): string {
  return String(current);
}

export interface FeedQuery {
  actor_id?: string;
  entity_type?: string;
  from?: string;
  to?: string;
  cursor?: string | null;
  limit?: number;
}

export const adminVersions = (query: FeedQuery, signal?: AbortSignal) => api<VersionFeed>('/admin/versions', { query: { limit: 50, ...query }, signal });

export const bulkRevert = (body: { actor_id: string; since: string; until?: string | null; dry_run: boolean; expected_count?: number | null; reason?: string | null }) =>
  api<BulkRevertResponse>('/admin/versions/bulk-revert', { method: 'POST', body });
