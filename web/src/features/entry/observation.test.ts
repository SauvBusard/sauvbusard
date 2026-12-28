import { describe, expect, it } from 'vitest';
import { changedFields, DEFAULT_LAST, emptyDraft, fromRecord, isSensitive, lastOf, loadLast, NEST_BREEDING_CODES, nestLink, nextAfterSave, normalizedRecord, orderedErrors, saveLast, toInput, validate } from './observation';

const now = new Date('2026-06-15T10:00:00');

function valid() {
  return { ...emptyDraft(DEFAULT_LAST, now), position: { lat: 48.68, lon: 5.89 }, time: '09:32', species: 'pygargus' };
}

describe('validate', () => {
  it('requires a position and a time', () => {
    const errors = validate(emptyDraft(DEFAULT_LAST, now), now);
    expect(errors.position).toBe('Choisissez la position');
    expect(errors.time).toBe('Indiquez l’heure');
    expect(orderedErrors(errors).map((e) => e.field)).toEqual(['position', 'time']);
  });
  it('accepts a complete draft', () => {
    expect(validate(valid(), now)).toEqual({});
  });
  it('refuses the future beyond five minutes, by date or by time', () => {
    expect(validate({ ...valid(), date: '2026-06-16' }, now).date).toBe('La date ne peut pas être dans le futur');
    expect(validate({ ...valid(), time: '10:03' }, now).time).toBeUndefined();
    expect(validate({ ...valid(), time: '10:30' }, now).time).toBe('La date ne peut pas être dans le futur');
  });
  it('bounds count, tag, ring and notes like the app', () => {
    expect(validate({ ...valid(), count: 0 }, now).count).toBe('Saisissez au moins 1');
    expect(validate({ ...valid(), count: 1000 }, now).count).toBe('Saisissez 999 au maximum');
    expect(validate({ ...valid(), count: null }, now).count).toBe('Saisissez un effectif entier');
    expect(validate({ ...valid(), wingTag: 'X'.repeat(17) }, now).wingTag).toBe('Limitez à 16 caractères');
    expect(validate({ ...valid(), ring: 'X'.repeat(33) }, now).ring).toBe('Limitez à 32 caractères');
    expect(validate({ ...valid(), notes: 'x'.repeat(2001) }, now).notes).toBe('Limitez à 2000 caractères');
  });
});

describe('toInput', () => {
  it('upper-cases the wing tag and keeps it only when read', () => {
    const read = toInput({ ...valid(), tagStatus: 'read', wingTag: 'r12', ring: 'frp-0001' }, { id: 'a' }, now);
    expect(read.wing_tag_code).toBe('R12');
    expect(read.ring_number).toBe('FRP-0001');
    const no = toInput({ ...valid(), tagStatus: 'no', wingTag: 'r12', ring: 'x' }, { id: 'a' }, now);
    expect(no.wing_tag_code).toBeNull();
    expect(no.ring_number).toBeNull();
  });
  it('writes the contract fields', () => {
    const input = toInput({ ...valid(), breeding: '5' }, { id: 'id-1' }, now);
    expect(input).toMatchObject({ id: 'id-1', lat: 48.68, lon: 5.89, location_source: 'map', breeding_index: 5, count: 1, deleted_at: null, nest_id: null });
    expect(new Date(input.observed_at).getTime()).toBe(new Date('2026-06-15T09:32:00').getTime());
  });
});

describe('sensitivity and carry-over', () => {
  it('flags breeding index 3 and above', () => {
    expect(isSensitive('2')).toBe(false);
    expect(isSensitive('3')).toBe(true);
    expect(isSensitive('5')).toBe(true);
    expect(isSensitive(null)).toBe(false);
  });
  it('keeps date, species and position after save and clears the rest', () => {
    const next = nextAfterSave({ ...valid(), date: '2026-06-14', species: 'cyaneus', notes: 'x', time: '09:32', ring: 'r', wingTag: 'q' }, DEFAULT_LAST, now);
    expect(next).toMatchObject({ date: '2026-06-14', species: 'cyaneus', time: '', notes: '', position: { lat: 48.68, lon: 5.89 } });
  });
  it('round-trips a record', () => {
    const draft = fromRecord({
      id: 'a', created_at: '', updated_at: '', observed_at: '2026-06-14T07:32:00Z', lat: 48.7, lon: 5.9, location_source: 'map', species: 'cyaneus', sex: 'female',
      breeding_index: 2, tag_status: 'read', wing_tag_code: 'R12', melanistic: true, count: 3, notes: 'n',
    });
    expect(draft).toMatchObject({ species: 'cyaneus', breeding: '2', wingTag: 'R12', count: 3, melanistic: true });
  });
  it('stores last choices without coordinates', () => {
    const store = new Map<string, string>();
    saveLast(lastOf(valid()), { setItem: (k, v) => void store.set(k, v) });
    expect(JSON.stringify([...store])).not.toMatch(/48\.68/);
    expect(loadLast({ getItem: (k) => store.get(k) ?? null }).species).toBe('pygargus');
    expect(loadLast({ getItem: () => 'nope' })).toEqual(DEFAULT_LAST);
  });
});

describe('conflict helpers', () => {
  const original = { observed_at: '2026-06-14T09:32:00Z', lat: 48.6, lon: 5.9, species: 'hen_harrier', count: 2, notes: '', wing_tag_code: null };

  it('keeps only the fields the user changed and ignores equivalent timestamps', () => {
    const input = { observed_at: '2026-06-14T09:32:00.000Z', lat: 48.6, lon: 5.9, species: 'hen_harrier', count: 3, notes: 'x', wing_tag_code: null };
    expect(changedFields(input, original)).toEqual({ count: 3, notes: 'x' });
  });

  it('treats a missing optional field as null', () => {
    expect(changedFields({ wing_tag_code: null }, { wing_tag_code: undefined })).toEqual({});
  });

  it('ignores the rounding of coordinates by the form', () => {
    expect(changedFields({ lat: 48.87357, lon: 6.17368 }, { lat: 48.873574800435456, lon: 6.173683018945157 })).toEqual({});
    expect(changedFields({ lat: 48.9, lon: 6.17368 }, { lat: 48.873574800435456, lon: 6.173683018945157 })).toEqual({ lat: 48.9 });
  });

  it('shows the timestamp in French for the conflict dialog', () => {
    expect(normalizedRecord({ observed_at: '2026-06-14T09:32:00Z' }).observed_at).toMatch(/^14\/06\/2026/);
  });
});

describe('nestLink', () => {
  it('carries species, position and date into the nest form', () => {
    const link = nestLink({ position: { lat: 48.68, lon: 5.89 }, species: 'pygargus', date: '2026-06-14' });
    expect(link).toBe('/nids/nouveau?espece=pygargus&lat=48.68&lon=5.89&date=2026-06-14');
  });
  it('omits unknown species and missing position', () => {
    expect(nestLink({ position: null, species: 'unknown', date: '' })).toBe('/nids/nouveau');
  });
  it('hides the nest behaviour codes', () => {
    expect(NEST_BREEDING_CODES).toEqual([6, 7, 8]);
  });
});
