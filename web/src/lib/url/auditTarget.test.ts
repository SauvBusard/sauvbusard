import { describe, expect, it } from 'vitest';
import { normalizeValue } from './core';
import { tabFromParams } from './auditTarget';

describe('audit tab', () => {
  it('opens the downloads tab only when asked and falls back to the admin actions', () => {
    expect(tabFromParams(new URLSearchParams('journal=telechargements'))).toBe('telechargements');
    expect(tabFromParams(new URLSearchParams('journal=acces'))).toBe('actions');
    expect(tabFromParams(new URLSearchParams(''))).toBe('actions');
  });

  it('registers the param so it survives a reload and drops the removed target params', () => {
    expect(normalizeValue('journal', 'telechargements')).toBe('telechargements');
    expect(normalizeValue('journal', 'actions')).toBeNull();
    expect(normalizeValue('journal', 'acces')).toBeNull();
    expect(normalizeValue('cible', 'nest')).toBeNull();
    expect(normalizeValue('cibleid', 'n1')).toBeNull();
  });
});
