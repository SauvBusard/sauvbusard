import { describe, expect, it } from 'vitest';
import type { Viewer } from '../../lib/table/access';
import { fullReference, type FullReference } from '../../lib/table/reference.svelte';
import { buildObservationColumns, mediaText, normalizeObservation, OBSERVATION_COLUMN_KEYS } from './columns';
import { obsRow } from './fixtures';

const alice: Viewer = { id: 'alice', role: 'observer', sectorIds: [] };
const bruno: Viewer = { id: 'bruno', role: 'observer', sectorIds: [] };

describe('observation columns', () => {
  const columns = buildObservationColumns(() => alice);
  const col = (key: string) => columns.find((c) => c.key === key)!;

  it('declares every key once, with the wireframe default set', () => {
    expect(columns.map((c) => c.key)).toEqual([...OBSERVATION_COLUMN_KEYS]);
    expect(columns.filter((c) => c.defaultVisible).map((c) => c.key)).toEqual([
      'observed_at', 'species', 'sex', 'breeding_index', 'wing_tag_code', 'count', 'departement_code', 'author', 'score', 'media',
    ]);
  });

  it('formats text and export values', () => {
    const row = obsRow();
    expect(col('count').text(row)).toBe('3');
    expect(col('score').text(row)).toBe('0,62');
    expect(col('observed_at').csv!(row)).toBe('2026-06-14');
    expect(col('media').text(row)).toBe('▦ 2 ▶ 1');
    expect(mediaText(obsRow({ photo_count: 0, video_count: 0 }))).toBe('–');
    expect(col('wing_tag_code').csv!(obsRow({ wing_tag_code: null }))).toBe('');
    fullReference.value = { breeding_indices: [{ code: 0, label_fr: 'Hors période de nidification' }, { code: 4, label_fr: 'Construction du nid' }] } as unknown as FullReference;
    expect(col('breeding_index').text(obsRow({ breeding_index: 0 }))).toBe('Hors période de nidification · 0');
    expect(col('breeding_index').text(obsRow({ breeding_index: 4 }))).toBe('Construction du nid · 4');
    fullReference.value = null;
  });

  it('offers server sort keys from the contract only', () => {
    const keys = columns.map((c) => c.serverSort).filter(Boolean);
    expect(keys.sort()).toEqual(['author', 'breeding_index', 'count', 'departement', 'observed_at', 'score', 'species', 'updated_at']);
  });

  it('allows inline edits only to the author', () => {
    const own = obsRow();
    const foreign = obsRow({ author_id: 'bruno' });
    expect(col('count').editor!.canEdit(own)).toBe(true);
    expect(col('count').editor!.canEdit(foreign)).toBe(false);
    const asBruno = buildObservationColumns(() => bruno).find((c) => c.key === 'count')!;
    expect(asBruno.editor!.canEdit(own)).toBe(false);
    expect(col('breeding_index').editor!.toChange!('4', own)).toBe(4);
  });

  it('has no coordinate column and never prints lat or lon', () => {
    expect(columns.some((c) => /lat|lon|coord/.test(c.key))).toBe(false);
    const row = obsRow({ lat: 48.70123, lon: 5.91456 });
    for (const c of columns) {
      expect(c.text(row)).not.toContain('48.70');
      expect(c.text(row)).not.toContain('5.91');
      expect(c.csv?.(row) ?? '').not.toContain('48.70');
    }
  });
});

describe('projection', () => {
  it('hides author, notes and media for a hidden author', () => {
    const row = normalizeObservation({ ...obsRow(), author_hidden: true, notes: 'secret', photo_count: 2 });
    expect(row).toMatchObject({ author_id: null, author_pseudonym: null, notes: '', photo_count: 0, video_count: 0 });
    const cols = buildObservationColumns(() => alice);
    expect(cols.find((c) => c.key === 'author')!.text(row)).toBe('Utilisateur masqué');
    expect(cols.find((c) => c.key === 'notes')!.csv!(row)).toBe('');
    expect(cols.find((c) => c.key === 'media')!.text(row)).toBe('–');
  });

  it('keeps the notes of a sensitive observation', () => {
    const row = normalizeObservation({ ...obsRow(), sensitive: true, notes: 'Le Grand Champ' });
    expect(row.notes).toBe('Le Grand Champ');
    expect(buildObservationColumns(() => alice).find((c) => c.key === 'notes')!.csv!(row)).toBe('Le Grand Champ');
  });

  it('counts media from a full record', () => {
    const { photo_count: _p, video_count: _v, ...rest } = obsRow();
    const row = normalizeObservation({ ...rest, photos: [{}, {}, {}], videos: [] });
    expect(row.photo_count).toBe(3);
    expect(row.video_count).toBe(0);
  });
});
