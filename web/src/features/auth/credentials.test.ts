import { describe, expect, it } from 'vitest';
import { passwordStatus, passwordValid, pseudonymProblem } from './credentials';

describe('pseudonymProblem', () => {
  it('names the first forbidden character', () => {
    expect(pseudonymProblem('café', false)).toBe('« é » n’est pas autorisé : lettres sans accent, chiffres, point, tiret, tiret bas');
    expect(pseudonymProblem('a b', false)).toContain('« espace » n’est pas autorisé');
  });
  it('reports length only when relevant', () => {
    expect(pseudonymProblem('ab', false)).toBeNull();
    expect(pseudonymProblem('ab', true)).toBe('Encore 1 caractère (3 minimum)');
    expect(pseudonymProblem('', true)).toBe('Encore 3 caractères (3 minimum)');
    expect(pseudonymProblem('a'.repeat(33), false)).toBe('32 caractères maximum (33 saisis)');
    expect(pseudonymProblem('busard_lorrain-2.0', true)).toBeNull();
  });
});

describe('passwordStatus', () => {
  it('counts down, then confirms', () => {
    expect(passwordStatus(0, false)).toMatchObject({ ok: false, failed: false });
    expect(passwordStatus(1, false)).toEqual({ message: 'Encore 9 caractères', ok: false, failed: false });
    expect(passwordStatus(9, true)).toEqual({ message: 'Encore 1 caractère', ok: false, failed: true });
    expect(passwordStatus(10, true)).toEqual({ message: 'Longueur suffisante', ok: true, failed: false });
    expect(passwordStatus(129, false).failed).toBe(false);
    expect(passwordStatus(129, true)).toEqual({ message: '128 caractères maximum (129 saisis)', ok: false, failed: true });
    expect(passwordStatus(0, true).message).toBe('Encore 10 caractères');
  });
  it('validates bounds', () => {
    expect([9, 10, 128, 129].map(passwordValid)).toEqual([false, true, true, false]);
  });
});
