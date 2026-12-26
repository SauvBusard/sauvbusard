import { describe, expect, it } from 'vitest';
import { fullName, rejectReasonReady } from './api';

describe('admin identity and refusal', () => {
  it('joins first and last name, null when unknown', () => {
    expect(fullName({ first_name: 'Lou', last_name: 'Martin' })).toBe('Lou Martin');
    expect(fullName({ first_name: null, last_name: 'Martin' })).toBe('Martin');
    expect(fullName({ first_name: null, last_name: null })).toBeNull();
    expect(fullName({})).toBeNull();
  });
  it('requires a non-empty reason of at most 280 characters to reject', () => {
    expect(rejectReasonReady('')).toBe(false);
    expect(rejectReasonReady('   ')).toBe(false);
    expect(rejectReasonReady('Carte illisible')).toBe(true);
    expect(rejectReasonReady('x'.repeat(280))).toBe(true);
    expect(rejectReasonReady('x'.repeat(281))).toBe(false);
  });
});
