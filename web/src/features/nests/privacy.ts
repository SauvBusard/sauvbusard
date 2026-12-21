import { HIDDEN_AUTHOR, authorLabel, canEditNest, canExportExactSheet, canSeeFarmerContact, canTrashNest, hasExactPosition, type Viewer } from '../../lib/table/access';
import type { NestDetailRecord, NestRecord } from './types';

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

export function nestPermissions(nest: Pick<NestRecord, 'author_id' | 'sector_id' | 'location_precision' | 'author_hidden'>, viewer: Viewer | null): NestPermissions {
  const exact = hasExactPosition(nest);
  const edit = exact && canEditNest(viewer, nest);
  return {
    exact,
    edit,
    transition: edit,
    addChildren: edit,
    trash: exact && canTrashNest(viewer, nest),
    farmerContact: canSeeFarmerContact(viewer, nest),
    exactSheet: exact && canExportExactSheet(viewer, nest),
    directions: exact,
    authorHidden: nest.author_hidden,
  };
}

export function nestView<T extends NestRecord | NestDetailRecord>(detail: T, viewer: Viewer | null): T {
  const out: T = { ...detail };
  if (!hasExactPosition(detail)) {
    for (const k of LOCATING) (out as unknown as Record<string, unknown>)[k] = null;
  }
  if (!canSeeFarmerContact(viewer, detail)) delete (out as { farmer_contact?: unknown }).farmer_contact;
  if (detail.author_hidden) {
    out.author_pseudonym = null;
    if ('photos' in out) (out as NestDetailRecord).photos = [];
    if ('videos' in out) (out as unknown as { videos: unknown[] }).videos = [];
  }
  return out;
}

export function nestAuthor(nest: Pick<NestRecord, 'author_hidden' | 'author_pseudonym' | 'author_id'>): string {
  return authorLabel(nest);
}

export { HIDDEN_AUTHOR };
