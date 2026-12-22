import { describe, expect, it } from 'vitest';
import type { Viewer } from '../../lib/table/access';
import { stripSensitiveObservation } from '../../lib/table/access';
import { obsRow } from './fixtures';
import { observationView, project } from './privacy';

const alice: Viewer = { id: 'alice', role: 'observer', sectorIds: [] };
const bruno: Viewer = { id: 'bruno', role: 'observer', sectorIds: [] };
const dan: Viewer = { id: 'dan', role: 'admin', sectorIds: [] };

describe('observation view', () => {
  it('shows everything to the author of an exact record', () => {
    const v = observationView(obsRow(), alice);
    expect(v).toMatchObject({ own: true, showNotes: true, canNavigate: true, canEdit: true, canTrash: true, canVote: false, canReport: false, canBlock: false });
  });

  it('lets another observer vote, report and block but not edit', () => {
    const v = observationView(obsRow(), bruno);
    expect(v).toMatchObject({ canEdit: false, canTrash: false, canVote: true, canReport: true, canBlock: true, authorLinkId: 'alice' });
  });

  it('removes notes, directions and coordinates for a blurred sensitive record', () => {
    const v = observationView(obsRow({ location_precision: 'blurred', notes: '' }), bruno);
    expect(v).toMatchObject({ showNotes: false, canNavigate: false, showCoordinates: false });
  });

  it('keeps directions for a non sensitive record', () => {
    const v = observationView(obsRow({ sensitive: false, breeding_index: 1 }), bruno);
    expect(v.canNavigate).toBe(true);
  });

  it('projects a hidden author as an anonymous, media-less record', () => {
    const v = observationView(obsRow({ author_hidden: true, author_id: null, author_pseudonym: null }), bruno);
    expect(v).toMatchObject({ author: 'Utilisateur masqué', authorLinkId: null, showNotes: false, showMedia: false, canBlock: false });
  });

  it('reveals the review badge to the author and admins only and hides notes from others', () => {
    const rec = obsRow({ under_review: true });
    expect(observationView(rec, alice)).toMatchObject({ showUnderReview: true, showNotes: true });
    expect(observationView(rec, dan).showUnderReview).toBe(true);
    expect(observationView(rec, bruno)).toMatchObject({ showUnderReview: false, showNotes: false });
  });

  it('lets an admin trash but not edit', () => {
    expect(observationView(obsRow(), dan)).toMatchObject({ canTrash: true, canEdit: false });
  });

  it('strips sensitive fields from raw records', () => {
    const raw = { location_precision: 'blurred', sensitive: true, notes: 'x', author_hidden: false };
    expect(project(raw).notes).toBe('');
    expect(project(raw)).toEqual(stripSensitiveObservation(raw));
  });
});
