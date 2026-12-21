import {
  authorLabel,
  canEditObservation,
  canNavigateTo,
  canTrashObservation,
  isAdminViewer,
  isAuthor,
  stripSensitiveObservation,
  type Viewer,
} from '../../lib/table/access';
import type { ObsRow } from './types';

type Projectable = Pick<
  ObsRow,
  'author_id' | 'author_pseudonym' | 'author_hidden' | 'under_review' | 'location_precision' | 'sensitive' | 'notes'
>;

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

export function observationView(r: Projectable, viewer: Viewer | null): ObservationView {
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

export function project<T extends Record<string, unknown>>(record: T): T {
  return stripSensitiveObservation(record);
}
