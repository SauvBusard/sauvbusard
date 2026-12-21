import { describe, expect, it } from 'vitest';
import { parseLegal } from './legal';

describe('parseLegal', () => {
  it('accepts a complete file', () => {
    expect(parseLegal({ data_controller: 'Association', privacy_contact_email: 'privacy@example.test', privacy_policy_version: '2026-12-01' })).toEqual({
      dataController: 'Association',
      contactEmail: 'privacy@example.test',
      policyVersion: '2026-12-01',
    });
  });

  it('rejects missing or empty fields', () => {
    expect(parseLegal(null)).toBeNull();
    expect(parseLegal({ data_controller: 'A' })).toBeNull();
    expect(parseLegal({ data_controller: '', privacy_contact_email: 'x@example.test' })).toBeNull();
  });
});
