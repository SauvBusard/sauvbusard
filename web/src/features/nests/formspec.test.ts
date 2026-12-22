import { describe, expect, it } from 'vitest';
import { FIELDS, changesFrom, fromDraft, toDraft, validate } from './formspec';

const spec = (key: string) => FIELDS.find((f) => f.key === key)!;

describe('form spec', () => {
  it('round-trips values', () => {
    expect(fromDraft(spec('eggs_count'), toDraft(spec('eggs_count'), 4))).toBe(4);
    expect(fromDraft(spec('lieu_dit'), toDraft(spec('lieu_dit'), null))).toBeNull();
    expect(fromDraft(spec('protection_moves'), toDraft(spec('protection_moves'), [10, 25]))).toEqual([10, 25]);
  });
  it('only reports changed fields', () => {
    const record = { eggs_count: 4, habitat: 'BLE', stakes: false };
    const draft = { eggs_count: 12, habitat: 'ORH', stakes: false };
    expect(changesFrom(record, draft, () => true)).toEqual({ eggs_count: 12, habitat: 'ORH' });
  });
  it('leaves the farmer contact out when not allowed', () => {
    const changes = changesFrom({ farmer_contact: 'a' }, { farmer_contact: 'b' }, (s) => !s.contact);
    expect('farmer_contact' in changes).toBe(false);
  });
  it('validates integers, moves and INSEE codes', () => {
    expect(validate(spec('eggs_count'), -1)).not.toBeNull();
    expect(validate(spec('protection_moves'), '1, 2, 3, 4, 5, 6, 7')).not.toBeNull();
    expect(validate(spec('commune_insee'), '54528')).toBeNull();
    expect(validate(spec('commune_insee'), '5')).not.toBeNull();
  });
});
