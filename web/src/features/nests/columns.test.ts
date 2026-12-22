import { describe, expect, it } from 'vitest';
import type { Viewer } from '../../lib/table/access';
import { NEST_DEFAULT_COLUMNS, nestColumns } from './columns';
import type { NestRow } from './types';

const row = (over: Partial<NestRow> = {}): NestRow =>
  ({
    id: 'n1',
    species: 'pygargus',
    status: 'protected',
    national_code: '26CP54528A',
    habitat: 'BLE',
    protection_method: 'CGT',
    farmer_agreement: 'yes',
    eggs_count: 4,
    author_id: 'b',
    author_pseudonym: 'obs_bruno',
    author_hidden: false,
    sector_id: 'nord',
    location_precision: 'exact',
    updated_at: '2026-06-12T10:00:00Z',
    visit_count: 2,
    ...over,
  }) as NestRow;

const chloe: Viewer = { id: 'c', role: 'coordinator', sectorIds: ['nord'] };
const alice: Viewer = { id: 'a', role: 'observer', sectorIds: [] };

describe('nest columns', () => {
  const cols = nestColumns(() => chloe);
  const by = (k: string) => cols.find((c) => c.key === k)!;

  it('declares the default columns of the wireframe', () => {
    expect(cols.filter((c) => c.defaultVisible).map((c) => c.key)).toEqual(NEST_DEFAULT_COLUMNS);
  });
  it('never invents a code for a blurred nest', () => {
    expect(by('national_code').text(row({ national_code: null, location_precision: 'blurred' }))).toBe('–');
    expect(by('national_code').text(row())).toBe('26CP54528A');
  });
  it('only maps API sort keys of the nest enum', () => {
    const allowed = ['updated_at', 'national_code', 'species', 'status', 'nest_found_on', 'fledging_on', 'fledged_total', 'departement'];
    for (const c of cols) if (c.serverSort) expect(allowed).toContain(c.serverSort);
  });
  it('allows inline edits for a sector coordinator on an exact nest only', () => {
    expect(by('habitat').editor!.canEdit(row())).toBe(true);
    expect(by('habitat').editor!.canEdit(row({ location_precision: 'blurred' }))).toBe(false);
    expect(by('habitat').editor!.canEdit(row({ sector_id: 'sud' }))).toBe(false);
    expect(nestColumns(() => alice).find((c) => c.key === 'eggs_count')!.editor!.canEdit(row())).toBe(false);
  });
  it('shows the hidden author label', () => {
    expect(by('author').text(row({ author_hidden: true }))).toBe('Utilisateur masqué');
  });
  it('exposes no sensitive column', () => {
    for (const c of cols) expect(['farmer_contact', 'remarks', 'failure_cause', 'lieu_dit', 'lat', 'lon']).not.toContain(c.key);
  });
});
