import { describe, expect, it } from 'vitest';
import { normalizeValue } from './core';
import { auditLink, tabFromParams, targetFromParams, targetQuery, targetToParams } from './auditTarget';

describe('audit target filter', () => {
  it('reads the target from the url and ignores unknown types', () => {
    expect(targetFromParams(new URLSearchParams('cible=nest&cibleid=n1'))).toEqual({ type: 'nest', id: 'n1' });
    expect(targetFromParams(new URLSearchParams('cible=user&cibleid=n1'))).toEqual({ type: '', id: '' });
    expect(targetFromParams(new URLSearchParams('cibleid=n1'))).toEqual({ type: '', id: '' });
  });

  it('never sends entity_id without entity_type', () => {
    expect(targetQuery({ type: '', id: 'x' })).toEqual({ entity_type: null, entity_id: null });
    expect(targetQuery({ type: 'nest', id: '' })).toEqual({ entity_type: 'nest', entity_id: null });
    expect(targetQuery({ type: 'nest', id: ' n1 ' })).toEqual({ entity_type: 'nest', entity_id: 'n1' });
    expect(targetToParams({ type: '', id: 'x' })).toEqual({ cible: null, cibleid: null });
  });

  it('builds the link used by the nest and observation pages', () => {
    const link = auditLink('nest', '0b2f6c1e-1111-4222-8333-444455556666');
    expect(link).toBe('/admin/journal?journal=acces&cible=nest&cibleid=0b2f6c1e-1111-4222-8333-444455556666');
    const params = new URL(link, 'http://x').searchParams;
    expect(tabFromParams(params)).toBe('acces');
    expect(targetFromParams(params)).toEqual({ type: 'nest', id: '0b2f6c1e-1111-4222-8333-444455556666' });
  });

  it('registers the params so they survive a reload', () => {
    expect(normalizeValue('cible', 'nest')).toBe('nest');
    expect(normalizeValue('cible', 'user')).toBeNull();
    expect(normalizeValue('cibleid', 'n1')).toBe('n1');
    expect(normalizeValue('journal', 'acces')).toBe('acces');
    expect(normalizeValue('journal', 'actions')).toBeNull();
  });
});
