import type { Me, Role } from '../session/types';

export interface Viewer {
  id: string;
  role: Role;
  sectorIds: string[];
}

export function viewerOf(me: Me | null | undefined): Viewer | null {
  if (!me || me.status !== 'active') return null;
  return { id: me.id, role: me.role, sectorIds: me.coordinator_sector_ids ?? [] };
}

export interface Owned {
  author_id: string | null;
  sector_id: string | null;
  location_precision: 'exact' | 'blurred';
}

export const HIDDEN_AUTHOR = 'Utilisateur masqué';
export const ANONYMOUS_AUTHOR = 'Compte supprimé';

export function isAuthor(v: Viewer | null, r: Pick<Owned, 'author_id'>): boolean {
  return !!v && !!r.author_id && r.author_id === v.id;
}

export function coordinatesSector(v: Viewer | null, r: Pick<Owned, 'sector_id'>): boolean {
  return !!v && v.role === 'coordinator' && !!r.sector_id && v.sectorIds.includes(r.sector_id);
}

export function isAdminViewer(v: Viewer | null): boolean {
  return v?.role === 'admin';
}

export function canEditObservation(v: Viewer | null, r: Pick<Owned, 'author_id'>): boolean {
  return isAuthor(v, r);
}

export function canTrashObservation(v: Viewer | null, r: Pick<Owned, 'author_id'>): boolean {
  return isAuthor(v, r) || isAdminViewer(v);
}

export function canEditNest(v: Viewer | null, r: Owned): boolean {
  return hasExactPosition(r) && (isAuthor(v, r) || isAdminViewer(v) || coordinatesSector(v, r));
}

export function canTrashNest(v: Viewer | null, r: Owned): boolean {
  return canEditNest(v, r);
}

export function canSeeFarmerContact(v: Viewer | null, r: Owned): boolean {
  if (r.location_precision !== 'exact') return false;
  return isAuthor(v, r) || isAdminViewer(v) || coordinatesSector(v, r);
}

export function canExportExactSheet(v: Viewer | null, r: Pick<Owned, 'sector_id'>): boolean {
  return isAdminViewer(v) || coordinatesSector(v, r);
}

export function hasExactPosition(r: Pick<Owned, 'location_precision'>): boolean {
  return r.location_precision === 'exact';
}

export function canNavigateTo(r: { location_precision: 'exact' | 'blurred'; sensitive: boolean }): boolean {
  return r.location_precision === 'exact' || !r.sensitive;
}

export function allowedTransitions(
  v: Viewer | null,
  nest: Owned & { status: string },
  graph: Record<string, string[]>,
  all: string[],
): string[] {
  if (!canEditNest(v, nest)) return [];
  if (isAdminViewer(v) || coordinatesSector(v, nest)) return all.filter((s) => s !== nest.status);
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
  const blurred = out.location_precision !== 'exact';
  if (blurred) {
    for (const k of ['commune_insee', 'lieu_dit', 'local_code', 'national_code', 'remarks', 'failure_cause']) out[k] = null;
  }
  if (!canSeeFarmerContact(v, out as unknown as Owned)) delete out.farmer_contact;
  return out as T;
}

export function stripSensitiveObservation<T extends Record<string, unknown>>(record: T): T {
  const out: Record<string, unknown> = { ...record };
  if (out.location_precision !== 'exact' && out.sensitive) out.notes = '';
  if (out.author_hidden) {
    out.notes = '';
    out.photos = [];
    out.videos = [];
  }
  return out as T;
}

const LOCATING = ['commune_insee', 'lieu_dit', 'local_code', 'national_code', 'remarks', 'failure_cause'] as const;

export interface NestPermissions {
  exact: boolean;
  edit: boolean;
  transition: boolean;
  addChildren: boolean;
  trash: boolean;
  farmerContact: boolean;
  exactSheet: boolean;
  directions: boolean;
  authorHidden: boolean;
}

export function nestPermissions(nest: Owned & { author_hidden: boolean }, viewer: Viewer | null): NestPermissions {
  const exact = hasExactPosition(nest);
  const edit = canEditNest(viewer, nest);
  return {
    exact,
    edit,
    transition: edit,
    addChildren: edit,
    trash: canTrashNest(viewer, nest),
    farmerContact: canSeeFarmerContact(viewer, nest),
    exactSheet: exact && canExportExactSheet(viewer, nest),
    directions: exact,
    authorHidden: nest.author_hidden,
  };
}

export function nestView<T extends Owned & { author_hidden: boolean; author_pseudonym: string | null }>(detail: T, viewer: Viewer | null): T {
  const out = { ...detail } as unknown as Record<string, unknown>;
  if (!hasExactPosition(detail)) for (const k of LOCATING) out[k] = null;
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
  showCoordinates: boolean;
  showUnderReview: boolean;
  canNavigate: boolean;
  canEdit: boolean;
  canTrash: boolean;
  canVote: boolean;
  canReport: boolean;
  canBlock: boolean;
}

export function observationView(
  r: Owned & { author_pseudonym: string | null; author_hidden: boolean; under_review: boolean; sensitive: boolean; notes: string },
  viewer: Viewer | null,
): ObservationView {
  const own = isAuthor(viewer, r);
  const privileged = own || isAdminViewer(viewer);
  const restricted = r.location_precision !== 'exact' && r.sensitive;
  const reviewed = r.under_review && !privileged;
  const navigable = canNavigateTo(r);
  return {
    own,
    author: authorLabel(r),
    authorLinkId: r.author_hidden ? null : r.author_id,
    showNotes: !r.author_hidden && !restricted && !reviewed && r.notes.trim() !== '',
    showMedia: !r.author_hidden,
    showCoordinates: navigable,
    showUnderReview: r.under_review && privileged,
    canNavigate: navigable,
    canEdit: canEditObservation(viewer, r),
    canTrash: canTrashObservation(viewer, r),
    canVote: !!viewer && !own && !!r.author_id,
    canReport: !!viewer && !own,
    canBlock: !!viewer && !own && !!r.author_id && !r.author_hidden,
  };
}
