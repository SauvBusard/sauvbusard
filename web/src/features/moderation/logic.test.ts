import { describe, expect, it } from 'vitest';
import {
  ageHours,
  ageLabel,
  availability,
  decisionRecap,
  clampComment,
  COMMENT_MAX,
  dominantReason,
  effectText,
  filterGroups,
  isLate,
  reasonSummary,
  reportCount,
  reportBody,
  reportErrorMessage,
  targetText,
  triageAction,
  validateComment,
  type ReportGroup,
} from './logic';

const key = (key: string, mods: Partial<{ ctrlKey: boolean; shiftKey: boolean }> = {}) => ({ key, ctrlKey: false, metaKey: false, altKey: false, shiftKey: false, ...mods });

function group(over: Partial<ReportGroup> = {}): ReportGroup {
  return {
    target_type: 'photo',
    target_id: '019b0000-0000-7000-8000-000000000001',
    target_author_id: '019b0000-0000-7000-8000-0000000000aa',
    target_author_pseudonym: 'obs_bruno',
    target_label: 'Photo de Busard cendré',
    target_url_thumb: null,
    under_review: true,
    status: 'open',
    open_count: 3,
    first_reported_at: '2026-12-20T10:00:00Z',
    decision: null,
    resolved_at: null,
    reports: [
      { id: 'r1', reporter_id: 'u1', reporter_pseudonym: 'obs_temoin1', reason: 'inappropriate', comment: null, created_at: '2026-12-20T10:00:00Z' },
      { id: 'r2', reporter_id: 'u2', reporter_pseudonym: 'obs_temoin2', reason: 'inappropriate', comment: 'Texte fictif', created_at: '2026-12-20T11:00:00Z' },
      { id: 'r3', reporter_id: 'u3', reporter_pseudonym: 'obs_alice', reason: 'spam', comment: null, created_at: '2026-12-20T12:00:00Z' },
    ],
    ...over,
  };
}

describe('age', () => {
  const now = Date.parse('2026-12-21T12:00:00Z');
  it('counts whole hours', () => {
    expect(ageHours('2026-12-20T10:00:00Z', now)).toBe(26);
    expect(ageHours('2026-12-21T12:30:00Z', now)).toBe(0);
  });
  it('labels in hours then days', () => {
    expect(ageLabel(0)).toBe('< 1 h');
    expect(ageLabel(26)).toBe('26 h');
    expect(ageLabel(72)).toBe('3 j');
  });
  it('is late beyond 24 h only', () => {
    expect(isLate(24)).toBe(false);
    expect(isLate(25)).toBe(true);
  });
});

describe('groups', () => {
  it('filters by reason and type', () => {
    const photo = group();
    const user = group({ target_type: 'user', target_id: 'x', reports: [{ ...photo.reports[0]!, reason: 'harassment' }] });
    expect(filterGroups([photo, user], { reason: '', type: '' })).toHaveLength(2);
    expect(filterGroups([photo, user], { reason: 'harassment', type: '' })).toEqual([user]);
    expect(filterGroups([photo, user], { reason: '', type: 'photo' })).toEqual([photo]);
    expect(filterGroups([photo, user], { reason: 'spam', type: 'user' })).toEqual([]);
  });
  it('summarises and ranks reasons', () => {
    expect(reasonSummary(group())).toBe('Contenu choquant +1');
    expect(dominantReason(group())).toBe('inappropriate');
  });
});

describe('count', () => {
  it('uses open count while open, all reports once closed', () => {
    expect(reportCount(group())).toBe(3);
    expect(reportCount(group({ status: 'dismissed', open_count: 0 }))).toBe(3);
  });
});

describe('decisions', () => {
  it('forbids trash on a user target', () => {
    const a = availability(group({ target_type: 'user' }));
    expect(a).toEqual({ dismiss: true, trash: false, suspend: true, trash_and_suspend: false });
  });
  it('forbids suspension without an author', () => {
    const a = availability(group({ target_author_id: null }));
    expect(a.suspend).toBe(false);
    expect(a.trash_and_suspend).toBe(false);
    expect(a.trash).toBe(true);
  });
  it('allows nothing once closed', () => {
    expect(Object.values(availability(group({ status: 'dismissed' }))).some(Boolean)).toBe(false);
  });
  it('recaps the effect with the author and reason', () => {
    const text = effectText('trash', group(), 'inappropriate');
    expect(text).toContain('La photo passera en corbeille');
    expect(text).toContain('obs_bruno');
    expect(text).toContain('contenu choquant');
  });
});

describe('closed groups', () => {
  it('recaps every decision in the past tense', () => {
    expect(decisionRecap('dismiss')).toBe('Classé sans suite');
    expect(decisionRecap('trash')).toBe('Mis en corbeille');
    expect(decisionRecap('suspend')).toBe('Auteur suspendu');
    expect(decisionRecap('trash_and_suspend')).toBe('Mis en corbeille et auteur suspendu');
  });
});

describe('keyboard', () => {
  it('maps triage keys', () => {
    expect(triageAction(key('j'))).toBe('next');
    expect(triageAction(key('k'))).toBe('previous');
    expect(triageAction(key('d'))).toBe('dismiss');
    expect(triageAction(key('t'))).toBe('trash');
    expect(triageAction(key('s'))).toBe('suspend');
    expect(triageAction(key('b'))).toBe('trash_and_suspend');
    expect(triageAction(key('a'))).toBeNull();
  });
  it('ignores modified keys', () => {
    expect(triageAction(key('s', { ctrlKey: true }))).toBeNull();
    expect(triageAction(key('d', { shiftKey: true }))).toBeNull();
  });
});

describe('report form', () => {
  it('requires a comment for other', () => {
    expect(validateComment('other', '  ')).toBe('Précisez le motif');
    expect(validateComment('other', 'Texte fictif de test')).toBeNull();
    expect(validateComment('spam', '')).toBeNull();
  });
  it('clamps the comment to 500 characters', () => {
    expect(clampComment('a'.repeat(501))).toHaveLength(COMMENT_MAX);
    expect(clampComment('court')).toBe('court');
  });
  it('builds the request', () => {
    const body = reportBody('id1', { type: 'nest', id: 'n1' }, 'spam', '  ');
    expect(body).toEqual({ id: 'id1', target_type: 'nest', target_id: 'n1', reason: 'spam', comment: null });
    expect(reportBody('id1', { type: 'nest', id: 'n1' }, 'other', ' Texte ').comment).toBe('Texte');
  });
  it('explains server refusals', () => {
    expect(reportErrorMessage(429, 'rate_limited')).toContain('20 signalements');
    expect(reportErrorMessage(422, 'validation')).toContain('propre contenu');
    expect(reportErrorMessage(404, 'not_found')).toContain('plus disponible');
    expect(reportErrorMessage(0, 'network')).toContain('Connexion');
  });
});

describe('target text', () => {
  it('shows the specific label, or the type when the label is empty', () => {
    expect(targetText({ target_type: 'observation', target_label: 'Observation du 12/06/2026' })).toBe('Observation du 12/06/2026');
    expect(targetText({ target_type: 'photo', target_label: ' ' })).toBe('Photo');
  });
});
