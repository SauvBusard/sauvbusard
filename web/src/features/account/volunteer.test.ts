import { describe, expect, it } from 'vitest';
import { volunteerIdError } from './volunteer';

describe('volunteerIdError', () => {
  it('accepts an empty value or up to ten digits', () => {
    expect(volunteerIdError('')).toBeNull();
    expect(volunteerIdError(' 1234 ')).toBeNull();
    expect(volunteerIdError('1234567890')).toBeNull();
  });

  it('refuses letters and longer numbers', () => {
    expect(volunteerIdError('12a')).toBe('Chiffres uniquement, 10 au plus.');
    expect(volunteerIdError('12345678901')).toBe('Chiffres uniquement, 10 au plus.');
  });
});
