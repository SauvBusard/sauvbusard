import { describe, expect, it } from 'vitest';
import type { Viewer } from '../../lib/table/access';
import { stripSensitiveObservation } from '../../lib/table/access';
import { obsRow } from './fixtures';
import { observationView, project } from './privacy';

const alice: Viewer = { id: 'alice', role: 'confirmed_observer', sectorIds: [] };
const bruno: Viewer = { id: 'bruno', role: 'confirmed_observer', sectorIds: [] };
const dan: Viewer = { id: 'dan', role: 'admin', sectorIds: [], mfaSession: true };

describe('observation view', () => {
  it('shows everything to the author of an exact record', () => {
    const v = observationView(obsRow(), alice);
    expect(v).toMatchObject({ own: true, showNotes: true, canEdit: true, canTrash: true, canVote: false, canReport: false, canBlock: false });
  });

  it('lets another observer vote, report and block but not edit', () => {
    const v = observationView(obsRow(), bruno);
    expect(v).toMatchObject({ canEdit: false, canTrash: false, canVote: true, canReport: true, canBlock: true, authorLinkId: 'alice' });
  });

  it('shows the notes of a sensitive record to another approved member', () => {
    const v = observationView(obsRow({ sensitive: true, notes: 'Chasse au-dessus du colza' }), bruno);
    expect(v).toMatchObject({ showNotes: true });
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

  it('lets a content manager with a 2FA session edit and trash, and nobody without it', () => {
    expect(observationView(obsRow(), dan)).toMatchObject({ canTrash: true, canEdit: true });
    expect(observationView(obsRow(), { ...dan, mfaSession: false })).toMatchObject({ canTrash: false, canEdit: false });
    expect(observationView(obsRow(), { id: 'e', role: 'data_manager', sectorIds: [], mfaSession: true })).toMatchObject({ canTrash: true, canEdit: true });
  });

  it('keeps notes of a sensitive raw record and empties those of a hidden author', () => {
    const raw = { sensitive: true, notes: 'x', author_hidden: false };
    expect(project(raw).notes).toBe('x');
    expect(project(raw)).toEqual(stripSensitiveObservation(raw));
    expect(project({ ...raw, author_hidden: true }).notes).toBe('');
  });
});
