import { describe, expect, it } from 'vitest';
import type { Me } from '../session/types';
import {
  allowedTransitions,
  authorLabel,
  canEditNest,
  canExportExactSheet,
  canSeeFarmerContact,
  canEditObservation,
  canTrashNest,
  canTrashObservation,
  needsAdminMfa,
  viewerOf,
  selectionVerdict,
  stripSensitiveNest,
  stripSensitiveObservation,
  type Owned,
  type Viewer,
} from './access';

const alice: Viewer = { id: 'a', role: 'observer', sectorIds: [] };
const chloe: Viewer = { id: 'c', role: 'coordinator', sectorIds: ['nord'] };
const dan: Viewer = { id: 'd', role: 'admin', sectorIds: [], mfa: true };
const nest = (over: Partial<Owned> = {}): Owned => ({ author_id: 'b', sector_id: 'nord', ...over });

describe('farmer contact', () => {
  it('is visible to author, sector coordinator and admin', () => {
    expect(canSeeFarmerContact({ ...alice, id: 'b' }, nest())).toBe(true);
    expect(canSeeFarmerContact(chloe, nest())).toBe(true);
    expect(canSeeFarmerContact(dan, nest())).toBe(true);
  });
  it('is hidden from other observers and coordinators of another sector', () => {
    expect(canSeeFarmerContact(alice, nest())).toBe(false);
    expect(canSeeFarmerContact({ ...chloe, sectorIds: ['sud'] }, nest())).toBe(false);
    expect(canSeeFarmerContact(null, nest())).toBe(false);
  });
});

describe('records seen by an approved member', () => {
  const rec = { lieu_dit: 'Le Grand Champ', commune_insee: '54528', local_code: 'A-01', national_code: '26CP54528A', remarks: 'x', failure_cause: 'y', farmer_contact: 'Agriculteur Fictif', sector_id: 'nord', author_id: 'b' };
  it('keeps the localising fields of a nest and drops only the contact for a plain observer', () => {
    const out = stripSensitiveNest(rec, alice);
    expect(out).toMatchObject({ lieu_dit: 'Le Grand Champ', commune_insee: '54528', local_code: 'A-01', national_code: '26CP54528A', remarks: 'x', failure_cause: 'y' });
    expect('farmer_contact' in out).toBe(false);
  });
  it('keeps the contact of a nest for its author, its sector coordinator and an admin only', () => {
    expect(stripSensitiveNest(rec, chloe).farmer_contact).toBe('Agriculteur Fictif');
    expect(stripSensitiveNest(rec, dan).farmer_contact).toBe('Agriculteur Fictif');
    expect(stripSensitiveNest(rec, { ...alice, id: 'b' }).farmer_contact).toBe('Agriculteur Fictif');
    expect('farmer_contact' in stripSensitiveNest(rec, { ...chloe, sectorIds: ['sud'] })).toBe(false);
  });
  it('keeps the notes of a sensitive observation and empties those of a hidden author', () => {
    expect(stripSensitiveObservation({ sensitive: true, notes: 'ok', author_hidden: false }).notes).toBe('ok');
    const hidden = stripSensitiveObservation({ sensitive: false, notes: 'n', author_hidden: true, photos: [1], videos: [2] });
    expect(hidden).toMatchObject({ notes: '', photos: [], videos: [] });
  });
});

describe('permissions', () => {
  it('opens the exact sheet export to every approved member', () => {
    for (const v of [alice, chloe, dan]) expect(canExportExactSheet(v)).toBe(true);
    expect(canExportExactSheet(null)).toBe(false);
  });
  it('limits transitions to the graph for authors and opens them to coordinators', () => {
    const graph = { protected: ['fledged', 'failed_protected'], located: ['marked'] };
    const all = ['suspected', 'located', 'marked', 'protected', 'fledged', 'fledged_cleared', 'failed_protected', 'failed'];
    const mine = { ...nest({ author_id: 'a' }), status: 'protected' };
    expect(allowedTransitions(alice, mine, graph, all)).toEqual(['fledged', 'failed_protected']);
    expect(allowedTransitions(chloe, { ...mine, author_id: 'b' }, graph, all)).toHaveLength(7);
    expect(allowedTransitions(alice, { ...mine, author_id: 'b' }, graph, all)).toEqual([]);
  });
  it('trashes observations by author or admin only', () => {
    expect(canTrashObservation(alice, { author_id: 'a' })).toBe(true);
    expect(canTrashObservation(alice, { author_id: 'b' })).toBe(false);
    expect(canTrashObservation(dan, { author_id: 'b' })).toBe(true);
    expect(canTrashObservation(chloe, { author_id: 'b' })).toBe(false);
    expect(canTrashObservation({ ...dan, mfa: false }, { author_id: 'b' })).toBe(false);
    expect(canTrashObservation({ ...dan, mfa: false }, { author_id: 'd' })).toBe(true);
  });

  it('asks an admin without a 2FA session to enable it before trashing others', () => {
    expect(needsAdminMfa({ ...dan, mfa: false }, 1)).toBe(true);
    expect(needsAdminMfa({ ...dan, mfa: false }, 0)).toBe(false);
    expect(needsAdminMfa(dan, 1)).toBe(false);
    expect(needsAdminMfa(alice, 1)).toBe(false);
    expect(canEditObservation(dan, { author_id: 'b' })).toBe(true);
    expect(canEditObservation({ ...dan, mfa: false }, { author_id: 'b' })).toBe(false);
    expect(canEditObservation(chloe, { author_id: 'b' })).toBe(false);
    expect(canEditNest({ ...dan, mfa: false }, nest({ author_id: 'b' }))).toBe(false);
    expect(canEditNest(dan, nest({ author_id: 'b' }))).toBe(true);
    expect(viewerOf({ id: 'd', role: 'admin', status: 'active', mfa_session: true } as Me)?.mfa).toBe(true);
  });
  it('counts foreign items of a selection', () => {
    const rows = [nest({ author_id: 'a' }), nest({ author_id: 'b' })];
    expect(selectionVerdict(rows, (r) => r.author_id === 'a')).toEqual({ allowed: false, foreign: 1 });
  });
  it('labels hidden and deleted authors', () => {
    expect(authorLabel({ author_hidden: true, author_pseudonym: null, author_id: null })).toBe('Utilisateur masqué');
    expect(authorLabel({ author_hidden: false, author_pseudonym: null, author_id: null })).toBe('Compte supprimé');
    expect(authorLabel({ author_hidden: false, author_pseudonym: 'obs_alice', author_id: 'a' })).toBe('obs_alice');
  });
});

describe('nest editing is unchanged', () => {
  it('lets the author, a sector coordinator and an admin edit, and nobody else', () => {
    const mine = { ...nest({ author_id: 'a' }), status: 'protected' };
    expect(canEditNest(alice, mine)).toBe(true);
    expect(canEditNest(chloe, mine)).toBe(true);
    expect(canEditNest(dan, mine)).toBe(true);
    expect(canEditNest({ ...alice, id: 'z' }, mine)).toBe(false);
    expect(canTrashNest({ ...chloe, sectorIds: ['sud'] }, mine)).toBe(false);
  });
});
