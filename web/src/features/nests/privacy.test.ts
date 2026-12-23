import { describe, expect, it } from 'vitest';
import type { Viewer } from '../../lib/table/access';
import { nestPermissions, nestView } from './privacy';
import type { NestDetailRecord } from './types';

const alice: Viewer = { id: 'a', role: 'confirmed_observer', sectorIds: [] };
const bruno: Viewer = { id: 'b', role: 'confirmed_observer', sectorIds: [] };
const chloe: Viewer = { id: 'c', role: 'confirmed_observer', sectorIds: ['nord'] };
const other: Viewer = { id: 'o', role: 'confirmed_observer', sectorIds: ['sud'] };
const dan: Viewer = { id: 'd', role: 'admin', sectorIds: [], mfaSession: true };

const nest = (over: Record<string, unknown> = {}) =>
  ({
    author_id: 'b',
    author_pseudonym: 'obs_bruno',
    author_hidden: false,
    sector_id: 'nord',
    lieu_dit: 'Le Grand Champ',
    commune_insee: '54528',
    local_code: 'A-01',
    national_code: '26CP54528A',
    remarks: 'à surveiller',
    failure_cause: 'prédation',
    farmer_contact: 'Agriculteur Fictif 00 00 00 00 00',
    photos: [{ id: 'p' }],
    videos: [],
    ...over,
  }) as unknown as NestDetailRecord;

describe('nestPermissions', () => {
  it('gives the author full rights on an exact nest', () => {
    expect(nestPermissions(nest(), bruno)).toMatchObject({ edit: true, transition: true, addChildren: true, trash: true, farmerContact: true, exactSheet: true });
  });
  it('gives a sector coordinator edit, contact and exact sheet', () => {
    expect(nestPermissions(nest(), chloe)).toMatchObject({ edit: true, farmerContact: true, exactSheet: true });
  });
  it('refuses a coordinator of another sector the edit and the contact but not the exact sheet', () => {
    expect(nestPermissions(nest(), other)).toMatchObject({ edit: false, farmerContact: false, exactSheet: true, trash: false });
  });
  it('gives an admin everything on an exact nest', () => {
    expect(nestPermissions(nest(), dan)).toMatchObject({ edit: true, farmerContact: true, exactSheet: true, trash: true });
  });
  it('refuses a plain observer who is not the author the edit and the contact but offers the exact sheet', () => {
    expect(nestPermissions(nest(), alice)).toMatchObject({ edit: false, transition: false, farmerContact: false, exactSheet: true, trash: false });
  });
  it('offers nothing to an anonymous viewer', () => {
    expect(nestPermissions(nest(), null)).toMatchObject({ edit: false, farmerContact: false, exactSheet: false });
  });
});

describe('nestView', () => {
  it('shows the locating fields to every approved member but not the contact', () => {
    const v = nestView(nest(), alice);
    expect(v).toMatchObject({ lieu_dit: 'Le Grand Champ', commune_insee: '54528', local_code: 'A-01', national_code: '26CP54528A', remarks: 'à surveiller', failure_cause: 'prédation' });
    expect('farmer_contact' in v).toBe(false);
  });
  it('keeps the contact for the sector coordinator and drops it for an observer', () => {
    expect(nestView(nest(), chloe).farmer_contact).toBe('Agriculteur Fictif 00 00 00 00 00');
    expect('farmer_contact' in nestView(nest(), alice)).toBe(false);
    expect('farmer_contact' in nestView(nest(), other)).toBe(false);
    expect('farmer_contact' in nestView(nest(), null)).toBe(false);
  });
  it('removes the author and media when hidden', () => {
    const v = nestView(nest({ author_hidden: true }), alice);
    expect(v.author_pseudonym).toBeNull();
    expect(v.photos).toEqual([]);
  });
  it('does not mutate its input', () => {
    const n = nest();
    nestView(n, alice);
    expect('farmer_contact' in n).toBe(true);
  });
});
