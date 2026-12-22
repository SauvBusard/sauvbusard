import { describe, expect, it } from 'vitest';
import { DEFAULT_CARD_POLICY, normalizeCardPolicy } from './reference.svelte';

describe('normalizeCardPolicy', () => {
  it('reads the server policy', () => {
    const policy = normalizeCardPolicy({
      required: true,
      max_bytes: 1572864,
      max_long_side: 2048,
      min_short_side: 64,
      resubmit_reasons: [{ code: 'expired', label_fr: 'Carte expirée' }, { code: 1 }],
    });
    expect(policy).toEqual({ required: true, max_bytes: 1572864, max_long_side: 2048, min_short_side: 64, resubmit_reasons: [{ code: 'expired', label: 'Carte expirée' }] });
  });

  it('is not required when the server says nothing', () => {
    expect(normalizeCardPolicy(undefined)).toEqual(DEFAULT_CARD_POLICY);
    expect(normalizeCardPolicy({}).required).toBe(false);
    expect(normalizeCardPolicy({ required: 'yes' }).required).toBe(false);
  });
});
