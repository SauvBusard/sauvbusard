import { describe, expect, it } from 'vitest';
import { groupSecret, otpDigits, PASSWORD_RULES } from './autofill';

describe('otpDigits', () => {
  it('strips spaces and separators from a pasted code', () => {
    expect(otpDigits('123 456')).toBe('123456');
    expect(otpDigits(' 123-456 ')).toBe('123456');
  });
  it('keeps at most six digits and drops letters', () => {
    expect(otpDigits('12a3456789')).toBe('123456');
    expect(otpDigits('abc')).toBe('');
  });
});

describe('groupSecret', () => {
  it('splits the base32 secret into groups of four', () => {
    expect(groupSecret('JBSWY3DPEHPK3PXPJBSW')).toBe('JBSW Y3DP EHPK 3PXP JBSW');
    expect(groupSecret('ABCDEF')).toBe('ABCD EF');
  });
});

describe('PASSWORD_RULES', () => {
  it('matches the server policy of 10 to 128 characters', () => {
    expect(PASSWORD_RULES).toBe('minlength: 10; maxlength: 128;');
  });
});
