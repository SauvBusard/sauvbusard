import { describe, expect, it } from 'vitest';
import type { Viewer } from '../../lib/table/access';
import { nestPermissions, nestView } from './privacy';
import type { NestDetailRecord } from './types';

const alice: Viewer = { id: 'a', role: 'observer', sectorIds: [] };
const bruno: Viewer = { id: 'b', role: 'observer', sectorIds: [] };
const chloe: Viewer = { id: 'c', role: 'coordinator', sectorIds: ['nord'] };
const other: Viewer = { id: 'o', role: 'coordinator', sectorIds: ['sud'] };
const dan: Viewer = { id: 'd', role: 'admin', sectorIds: [] };

const nest = (over: Record<string, unknown> = {}) =>
  ({
    author_id: 'b',
    author_pseudonym: 'obs_bruno',
    author_hidden: false,
    sector_id: 'nord',
    location_precision: 'exact',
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
    expect(nestPermissions(nest(), bruno)).toMatchObject({ edit: true, transition: true, addChildren: true, trash: true, farmerContact: true, exactSheet: false, directions: true });
  });
  it('gives a sector coordinator edit, contact and exact sheet', () => {
    expect(nestPermissions(nest(), chloe)).toMatchObject({ edit: true, farmerContact: true, exactSheet: true });
  });
  it('refuses a coordinator of another sector', () => {
    expect(nestPermissions(nest(), other)).toMatchObject({ edit: false, farmerContact: false, exactSheet: false, trash: false });
  });
  it('gives an admin everything on an exact nest', () => {
    expect(nestPermissions(nest(), dan)).toMatchObject({ edit: true, farmerContact: true, exactSheet: true, trash: true });
  });
  it('refuses a plain observer who is not the author', () => {
    expect(nestPermissions(nest(), alice)).toMatchObject({ edit: false, transition: false, farmerContact: false, exactSheet: false, trash: false });
  });
  it('gives no action at all on a blurred record, whoever looks', () => {
    for (const v of [alice, bruno, chloe, dan]) {
      expect(nestPermissions(nest({ location_precision: 'blurred' }), v)).toMatchObject({ edit: false, transition: false, addChildren: false, trash: false, farmerContact: false, exactSheet: false, directions: false });
    }
  });
});

describe('nestView', () => {
  it('removes locating fields and the contact of a blurred nest', () => {
    const v = nestView(nest({ location_precision: 'blurred' }), dan);
    expect(v).toMatchObject({ lieu_dit: null, commune_insee: null, local_code: null, national_code: null, remarks: null, failure_cause: null });
    expect('farmer_contact' in v).toBe(false);
  });
  it('keeps the contact for the sector coordinator and drops it for an observer', () => {
    expect(nestView(nest(), chloe).farmer_contact).toBe('Agriculteur Fictif 00 00 00 00 00');
    expect('farmer_contact' in nestView(nest(), alice)).toBe(false);
    expect('farmer_contact' in nestView(nest(), other)).toBe(false);
    expect('farmer_contact' in nestView(nest(), null)).toBe(false);
  });
  it('keeps locating fields of an exact nest', () => {
    expect(nestView(nest(), chloe).lieu_dit).toBe('Le Grand Champ');
  });
  it('removes the author and media when hidden', () => {
    const v = nestView(nest({ author_hidden: true }), alice);
    expect(v.author_pseudonym).toBeNull();
    expect(v.photos).toEqual([]);
  });
  it('does not mutate its input', () => {
    const n = nest({ location_precision: 'blurred' });
    nestView(n, alice);
    expect(n.lieu_dit).toBe('Le Grand Champ');
  });
});
