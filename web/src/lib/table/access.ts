import { gradeAtLeast } from '../session/grades';
import type { Me, Role } from '../session/types';

export interface Viewer {
  id: string;
  role: Role;
  sectorIds: string[];
  mfaSession?: boolean;
}

export function viewerOf(me: Me | null | undefined): Viewer | null {
  if (!me || me.status !== 'active') return null;
  return { id: me.id, role: me.role, sectorIds: me.coordinator_sector_ids ?? [], mfaSession: me.mfa_session === true };
}

export interface Owned {
  author_id: string | null;
  sector_id: string | null;
}

export const HIDDEN_AUTHOR = 'Utilisateur masqué';
export const ANONYMOUS_AUTHOR = 'Compte supprimé';

export function isAuthor(v: Viewer | null, r: Pick<Owned, 'author_id'>): boolean {
  return !!v && !!r.author_id && r.author_id === v.id;
}

export function coordinatesSector(v: Viewer | null, r: Pick<Owned, 'sector_id'>): boolean {
  return !!v && !!r.sector_id && v.sectorIds.includes(r.sector_id);
}

export function isAdminViewer(v: Viewer | null): boolean {
  return v?.role === 'admin';
}

export function canManageContent(v: Viewer | null): boolean {
  return !!v && v.mfaSession === true && gradeAtLeast(v.role, 'data_manager');
}

export function canEditObservation(v: Viewer | null, r: Pick<Owned, 'author_id'>): boolean {
  return isAuthor(v, r) || canManageContent(v);
}

export function canTrashObservation(v: Viewer | null, r: Pick<Owned, 'author_id'>): boolean {
  return isAuthor(v, r) || canManageContent(v);
}

export function needsAdminMfa(v: Viewer | null, foreign: number): boolean {
  return foreign > 0 && gradeAtLeast(v, 'data_manager') && v?.mfaSession !== true;
}

export const ADMIN_MFA_REASON = 'Double authentification requise pour modifier ou mettre à la corbeille le contenu des autres membres';

export function canEditNest(v: Viewer | null, r: Owned): boolean {
  return isAuthor(v, r) || canManageContent(v) || coordinatesSector(v, r);
}

export function canTrashNest(v: Viewer | null, r: Owned): boolean {
  return canEditNest(v, r);
}

export function canSeeFarmerContact(v: Viewer | null, r: Owned): boolean {
  return isAuthor(v, r) || canManageContent(v) || coordinatesSector(v, r);
}

export function canExportExactSheet(v: Viewer | null): boolean {
  return v !== null;
}

export function canExportSectorSheet(v: Viewer | null, r: Pick<Owned, 'sector_id'>): boolean {
  return gradeAtLeast(v, 'data_manager') || coordinatesSector(v, r);
}

export function allowedTransitions(
  v: Viewer | null,
  nest: Owned & { status: string },
  graph: Record<string, string[]>,
  all: string[],
): string[] {
  if (!canEditNest(v, nest)) return [];
  if (canManageContent(v) || coordinatesSector(v, nest)) return all.filter((s) => s !== nest.status);
  return (graph[nest.status] ?? []).filter((s) => s !== nest.status);
}

export function authorLabel(r: { author_hidden: boolean; author_pseudonym: string | null; author_id: string | null }): string {
  if (r.author_hidden) return HIDDEN_AUTHOR;
  return r.author_pseudonym ?? ANONYMOUS_AUTHOR;
}

export interface SelectionVerdict {
  allowed: boolean;
  foreign: number;
}

export function selectionVerdict<R extends Owned>(rows: R[], can: (r: R) => boolean): SelectionVerdict {
  const foreign = rows.filter((r) => !can(r)).length;
  return { allowed: rows.length > 0 && foreign === 0, foreign };
}

export function foreignReason(foreign: number): string {
  return foreign === 1 ? '1 élément ne vous appartient pas' : `${foreign} éléments ne vous appartiennent pas`;
}

export function stripSensitiveNest<T extends Record<string, unknown>>(record: T, v: Viewer | null): T {
  const out: Record<string, unknown> = { ...record };
  if (!canSeeFarmerContact(v, out as unknown as Owned)) delete out.farmer_contact;
  return out as T;
}

export function stripSensitiveObservation<T extends Record<string, unknown>>(record: T): T {
  const out: Record<string, unknown> = { ...record };
  if (out.author_hidden) {
    out.notes = '';
    out.photos = [];
    out.videos = [];
  }
  return out as T;
}

export interface NestPermissions {
  edit: boolean;
  transition: boolean;
  addChildren: boolean;
  trash: boolean;
  farmerContact: boolean;
  exactSheet: boolean;
  sectorSheet: boolean;
  authorHidden: boolean;
}

export function nestPermissions(nest: Owned & { author_hidden: boolean }, viewer: Viewer | null): NestPermissions {
  const edit = canEditNest(viewer, nest);
  return {
    edit,
    transition: edit,
    addChildren: edit,
    trash: canTrashNest(viewer, nest),
    farmerContact: canSeeFarmerContact(viewer, nest),
    exactSheet: canExportExactSheet(viewer),
    sectorSheet: canExportSectorSheet(viewer, nest),
    authorHidden: nest.author_hidden,
  };
}

export function nestView<T extends Owned & { author_hidden: boolean; author_pseudonym: string | null }>(detail: T, viewer: Viewer | null): T {
  const out = { ...detail } as unknown as Record<string, unknown>;
  if (!canSeeFarmerContact(viewer, detail)) delete out.farmer_contact;
  if (detail.author_hidden) {
    out.author_pseudonym = null;
    if ('photos' in out) out.photos = [];
    if ('videos' in out) out.videos = [];
  }
  return out as unknown as T;
}

export interface ObservationView {
  own: boolean;
  author: string;
  authorLinkId: string | null;
  showNotes: boolean;
  showMedia: boolean;
  showUnderReview: boolean;
  canEdit: boolean;
  canTrash: boolean;
  canVote: boolean;
  canReport: boolean;
  canBlock: boolean;
}

export function observationView(
  r: Owned & { author_pseudonym: string | null; author_hidden: boolean; under_review: boolean; notes: string },
  viewer: Viewer | null,
): ObservationView {
  const own = isAuthor(viewer, r);
  const privileged = own || isAdminViewer(viewer);
  const reviewed = r.under_review && !privileged;
  return {
    own,
    author: authorLabel(r),
    authorLinkId: r.author_hidden ? null : r.author_id,
    showNotes: !r.author_hidden && !reviewed && r.notes.trim() !== '',
    showMedia: !r.author_hidden,
    showUnderReview: r.under_review && privileged,
    canEdit: canEditObservation(viewer, r),
    canTrash: canTrashObservation(viewer, r),
    canVote: !!viewer && !own && !!r.author_id,
    canReport: !!viewer && !own,
    canBlock: !!viewer && !own && !!r.author_id && !r.author_hidden,
  };
}
