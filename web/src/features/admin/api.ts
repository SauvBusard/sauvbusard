import { api, apiUrl } from '../../lib/api';
import { authorizedFetch } from '../../lib/session/index.svelte';
import { ApiError, readProblem } from '../../lib/session/problem';
import { GRADE_LABEL } from '../../lib/session/grades';
import type { MembershipCard, MembershipCardReason, MembershipCardState, Role } from '../../lib/session/types';

export type AccountStatus = 'pending' | 'active' | 'rejected' | 'suspended';
export type DeadKind = 'inactive' | 'pending_stale' | 'never_synced';
export type UserSort = 'created_at' | 'last_seen_at' | 'media_bytes' | 'pseudonym';
export type TrashType = 'observation' | 'nest' | 'nest_visit' | 'nest_chick' | 'photo' | 'video' | 'field_day';
export type BulkAction = 'approve' | 'reject' | 'suspend' | 'reactivate' | 'delete_anonymise' | 'delete';

export interface AdminMembershipCard extends MembershipCard {
  verified_by_pseudonym: string | null;
  file_stored: boolean;
}

export interface Page<T> {
  items: T[];
  next_cursor: string | null;
}

export interface AdminSummary {
  users_by_status: Record<string, number>;
  pending_count: number;
  oldest_pending_at: string | null;
  open_reports: number;
  deletion_pending_count: number;
  dead_counts: Record<DeadKind, number>;
  trash_items: number;
  media_bytes: number;
  media_cap_bytes: number | null;
  database_bytes: number;
  membership_cards_to_review: number;
}

export interface AdminUser {
  id: string;
  pseudonym: string;
  display_name: string | null;
  role: Role;
  status: AccountStatus;
  status_reason: string | null;
  registration_note: string | null;
  created_at: string;
  status_changed_at: string | null;
  last_seen_at: string;
  last_sync_at: string | null;
  observation_count: number;
  nest_count: number;
  media_bytes: number;
  totp_enabled: boolean;
  coordinator_sector_ids: string[];
  deletion_due_at: string | null;
  membership_card: AdminMembershipCard;
  staff?: boolean;
  national_volunteer_id?: string | null;
}

export interface BulkResponse {
  results: { user_id: string; ok: boolean; error?: { code: string; title: string; detail?: string } }[];
}

export interface ResetCode {
  code: string;
  expires_at: string;
}

export interface AdminStorage {
  photos_bytes: number;
  videos_bytes: number;
  posters_bytes: number;
  membership_cards_bytes: number;
  trash_bytes: number;
  uploads_in_progress_bytes: number;
  media_cap_bytes: number | null;
  database_bytes: number;
  wal_bytes: number;
  video_quota_bytes_per_user: number;
  users: { user_id: string; pseudonym: string; photos_bytes: number; videos_bytes: number; trash_bytes: number }[];
  next_cursor: string | null;
}

export interface AdminHealth {
  version: string;
  started_at: string;
  database_ok: boolean;
  store_ok: boolean;
  store_kind: 'fs' | 's3';
  last_purge_at: string | null;
  last_snapshot_at: string | null;
  backup: { source: 'litestream_metrics' | 'unknown'; last_replicated_at: string | null };
}

export interface TrashItem {
  type: TrashType;
  id: string;
  author_id: string | null;
  author_pseudonym: string | null;
  label: string;
  deleted_at: string;
  purge_at: string;
  parent_type: 'observation' | 'nest' | null;
  parent_id: string | null;
  children_count?: number;
  bytes?: number | null;
  url_thumb?: string | null;
}

export interface AdminEvent {
  id: string;
  actor_id: string;
  actor_pseudonym: string;
  action: string;
  target_type: string;
  target_id: string;
  detail: Record<string, unknown>;
  at: string;
}

export interface AuditEntry {
  actor_id: string;
  actor_pseudonym: string;
  entity_type: 'export';
  entity_id: string;
  day: string;
  first_at: string;
}

export interface SectorFeature {
  type: 'Feature';
  id: string;
  geometry: { type: 'Polygon'; coordinates: number[][][] };
  properties: { name: string; coordinator_pseudonyms: string[]; season_year: number; season_nest_count: number };
}

export interface SectorCollection {
  type: 'FeatureCollection';
  features: SectorFeature[];
}

export const getSummary = (signal?: AbortSignal) => api<AdminSummary>('/admin/summary', { signal });
export const getHealth = (signal?: AbortSignal) => api<AdminHealth>('/admin/health', { signal });
export const getStorage = (cursor?: string | null, signal?: AbortSignal) =>
  api<AdminStorage>('/admin/storage', { query: { limit: 100, cursor }, signal });
export const getEvents = (query: Record<string, string | number | null | undefined>, signal?: AbortSignal) =>
  api<Page<AdminEvent>>('/admin/events', { query, signal });
export const getAudit = (query: Record<string, string | number | null | undefined>, signal?: AbortSignal) =>
  api<Page<AuditEntry>>('/admin/audit', { query, signal });
export const getTrash = (query: Record<string, string | number | null | undefined>, signal?: AbortSignal) =>
  api<Page<TrashItem>>('/admin/trash', { query, signal });
export const getUsers = (query: Record<string, string | number | null | undefined>, signal?: AbortSignal) =>
  api<Page<AdminUser>>('/admin/users', { query, signal });
export const getUser = (id: string, signal?: AbortSignal) => api<AdminUser>(`/admin/users/${id}`, { signal });
export const setStatus = (id: string, status: 'active' | 'rejected' | 'suspended', reason?: string | null, role?: Role) =>
  api<AdminUser>(`/admin/users/${id}/status`, { method: 'PUT', body: { status, reason: reason || null, ...(role ? { role } : {}) } });
export const setRole = (id: string, role: Role, sectorIds?: string[]) =>
  api<unknown>(`/admin/users/${id}/role`, { method: 'PUT', body: { role, sector_ids: role === 'observer' ? undefined : (sectorIds ?? []) } });
export const issueResetCode = (id: string) => api<ResetCode>(`/admin/users/${id}/reset-code`, { method: 'POST' });
export const resetTotp = (id: string) => api<void>(`/admin/users/${id}/2fa`, { method: 'DELETE' });
export const eraseUser = (id: string, mode: 'anonymise' | 'delete') => api<void>(`/admin/users/${id}`, { method: 'DELETE', query: { mode } });
export const bulkUsers = (action: BulkAction, userIds: string[], reason?: string | null, role?: Role) =>
  api<BulkResponse>('/admin/users/bulk', { method: 'POST', body: { action, user_ids: userIds, reason: reason || null, ...(role ? { role } : {}) } });
export const verifyMembershipCard = (id: string) => api<AdminUser>(`/admin/users/${id}/membership-card/verify`, { method: 'POST' });
export const requestMembershipCard = (id: string, reason: MembershipCardReason) =>
  api<AdminUser>(`/admin/users/${id}/membership-card/request`, { method: 'POST', body: { reason } });
export const setNationalVolunteerId = (id: string, value: string | null) =>
  api<AdminUser>(`/admin/users/${id}/national-volunteer-id`, { method: 'PUT', body: { national_volunteer_id: value } });
export type { MembershipCardReason, MembershipCardState };
export const getSectors = (signal?: AbortSignal) => api<SectorCollection>('/sectors', { signal });
export const createSector = (name: string, geometry: SectorFeature['geometry']) => api<SectorFeature>('/sectors', { method: 'POST', body: { name, geometry } });
export const putSector = (id: string, name: string, geometry: SectorFeature['geometry']) =>
  api<SectorFeature>(`/sectors/${id}`, { method: 'PUT', body: { name, geometry } });
export const deleteSector = (id: string) => api<void>(`/sectors/${id}`, { method: 'DELETE' });
export const restoreTrash = (type: TrashType, id: string) => api<unknown>(`/trash/${type}/${id}/restore`, { method: 'POST' });
export const purgeTrash = (type: TrashType, id: string) => api<void>(`/trash/${type}/${id}`, { method: 'DELETE' });

export const BULK_PAGE = 200;

export function adminMessage(error: unknown): string {
  const code = (error as { code?: string } | null)?.code;
  if (code === 'mfa_enrolment_required') return 'La double authentification est requise pour les actions d’administration.';
  if (code === 'forbidden') return 'Action refusée : vous ne pouvez pas agir sur votre propre compte.';
  if (code === 'membership_card_missing') return 'Impossible de valider : la carte d’adhérent n’a pas été envoyée.';
  if (code === 'validation') return (error as Error).message && (error as Error).message !== 'HTTP 422' ? (error as Error).message : 'Cette action n’est pas possible dans l’état actuel.';
  if (code === 'not_found') return 'Élément introuvable : il a peut-être déjà été traité.';
  if (code === 'network') return 'Connexion impossible au serveur.';
  if (code === 'feedback_unavailable') return 'GitHub est injoignable ou l’envoi de retours n’est pas activé : réessayez plus tard.';
  return 'Une erreur est survenue. Réessayez.';
}

export const STATUS_LABEL: Record<AccountStatus, string> = { pending: 'En attente', active: 'Actif', rejected: 'Refusé', suspended: 'Suspendu' };
export const STATUS_TONE: Record<AccountStatus, 'neutral' | 'info' | 'success' | 'warning' | 'danger' | 'accent'> = {
  pending: 'warning',
  active: 'success',
  rejected: 'danger',
  suspended: 'danger',
};
export const ROLE_LABEL = GRADE_LABEL;
export const TYPE_LABEL: Record<TrashType, string> = {
  observation: 'Observation',
  nest: 'Nid',
  nest_visit: 'Visite de nid',
  nest_chick: 'Poussin',
  photo: 'Photo',
  video: 'Vidéo',
  field_day: 'Journée de terrain',
};

export function ageDays(iso: string, now: number = Date.now()): number {
  return Math.max(0, Math.floor((now - new Date(iso).getTime()) / 86_400_000));
}

export const EVENT_LABEL: Record<string, string> = {
  user_approved: 'a validé le compte',
  user_rejected: 'a refusé le compte',
  user_suspended: 'a suspendu le compte',
  user_reactivated: 'a réactivé le compte',
  user_deleted: 'a effacé le compte',
  role_changed: 'a changé le rôle de',
  reset_code_issued: 'a émis un code de réinitialisation pour',
  mfa_reset: 'a réinitialisé la 2FA de',
  content_deleted: 'a mis en corbeille',
  content_restored: 'a restauré',
  content_purged: 'a supprimé définitivement',
  content_updated: 'a modifié le contenu d’un autre membre :',
  sector_created: 'a créé le secteur',
  sector_updated: 'a modifié le secteur',
  sector_deleted: 'a supprimé le secteur',
  report_dismissed: 'a classé sans suite le signalement de',
  report_actioned: 'a donné suite au signalement de',
  membership_card_viewed: 'a consulté la carte d’adhérent de',
  membership_card_verified: 'a vérifié la carte d’adhérent de',
  membership_card_requested: 'a demandé une nouvelle carte à',
};
export const EVENT_SHORT: Record<string, string> = {
  user_approved: 'Compte validé',
  user_rejected: 'Compte refusé',
  user_suspended: 'Compte suspendu',
  user_reactivated: 'Compte réactivé',
  user_deleted: 'Compte effacé',
  role_changed: 'Rôle changé',
  reset_code_issued: 'Code de réinitialisation',
  mfa_reset: '2FA réinitialisée',
  content_deleted: 'Mis en corbeille',
  content_restored: 'Restauré',
  content_purged: 'Supprimé définitivement',
  content_updated: 'Modifié par un administrateur',
  sector_created: 'Secteur créé',
  sector_updated: 'Secteur modifié',
  sector_deleted: 'Secteur supprimé',
  report_dismissed: 'Signalement sans suite',
  report_actioned: 'Signalement traité',
};
export const TARGET_LABEL: Record<string, string> = { user: 'Compte', sector: 'Secteur', ...TYPE_LABEL };
export interface FeedbackReport {
  id: string;
  reference: number;
  url: string;
  category: 'bug' | 'idea' | 'question';
  surface: 'app' | 'site';
  created_at: string;
  account: { id: string; pseudonym: string };
}

export const getFeedback = (signal?: AbortSignal) => api<{ items: FeedbackReport[] }>('/admin/feedback', { signal });

export const FEEDBACK_CATEGORY_LABEL: Record<FeedbackReport['category'], string> = { bug: 'Bug', idea: 'Idée ou amélioration', question: 'Question' };
export const FEEDBACK_SURFACE_LABEL: Record<FeedbackReport['surface'], string> = { app: 'App', site: 'Site' };

export interface FeedbackMedia {
  id: string;
  feedback_id: string;
  reference: number;
  url: string;
  kind: 'photo' | 'video';
  bytes: number;
  created_at: string;
  account: { id: string; pseudonym: string };
}

export const getFeedbackMedia = (signal?: AbortSignal) => api<{ items: FeedbackMedia[] }>('/admin/feedback/media', { signal });

export const approveFeedbackMedia = (id: string) =>
  api<{ status: 'approved'; public_url: string }>(`/admin/feedback/media/${encodeURIComponent(id)}/approve`, { method: 'POST' });

export const rejectFeedbackMedia = (id: string) => api<{ status: 'rejected' }>(`/admin/feedback/media/${encodeURIComponent(id)}/reject`, { method: 'POST' });

export async function fetchFeedbackMedia(id: string, signal?: AbortSignal): Promise<Blob> {
  let response: Response;
  try {
    response = await authorizedFetch(apiUrl(`/admin/feedback/media/${encodeURIComponent(id)}`), { signal, cache: 'no-store' });
  } catch (e) {
    if (e instanceof DOMException && e.name === 'AbortError') throw e;
    throw new ApiError(0, null);
  }
  if (!response.ok) throw new ApiError(response.status, await readProblem(response));
  return response.blob();
}
