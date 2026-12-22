import { describe, expect, it } from 'vitest';
import { guardedPop, hasUnsavedWork, registerUnsaved } from './unsaved';

describe('unsaved registry', () => {
  it('is true while any registered source is dirty and stops after unregistering', () => {
    let a = false;
    let b = false;
    const offA = registerUnsaved(() => a);
    const offB = registerUnsaved(() => b);
    expect(hasUnsavedWork()).toBe(false);
    b = true;
    expect(hasUnsavedWork()).toBe(true);
    offB();
    expect(hasUnsavedWork()).toBe(false);
    a = true;
    expect(hasUnsavedWork()).toBe(true);
    offA();
    expect(hasUnsavedWork()).toBe(false);
  });
});

describe('guardedPop', () => {
  it('lets the browser go back when nothing is unsaved, without asking', () => {
    expect(guardedPop(false, () => { throw new Error('ne doit pas demander'); })).toBe('leave');
  });
  it('asks when dirty and stays if refused', () => {
    expect(guardedPop(true, () => false)).toBe('stay');
    expect(guardedPop(true, () => true)).toBe('leave');
  });
});
