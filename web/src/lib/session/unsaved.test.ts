import { describe, expect, it } from 'vitest';
import { guardedPop, hasLeavingWork, hasUnsavedWork, registerUnsaved } from './unsaved';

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

describe('in-flight work', () => {
  it('counts for the session but not for the leaving guard', () => {
    let dirty = true;
    let saving = false;
    const off = registerUnsaved(() => dirty, () => saving);
    expect(hasUnsavedWork()).toBe(true);
    expect(hasLeavingWork()).toBe(true);
    saving = true;
    expect(hasUnsavedWork()).toBe(true);
    expect(hasLeavingWork()).toBe(false);
    dirty = false;
    saving = false;
    expect(hasUnsavedWork()).toBe(false);
    expect(hasLeavingWork()).toBe(false);
    off();
  });
  it('an upload with a clean form still protects the session', () => {
    const off = registerUnsaved(() => false, () => true);
    expect(hasUnsavedWork()).toBe(true);
    expect(hasLeavingWork()).toBe(false);
    off();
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
