import { describe, expect, it } from 'vitest';
import { identityPatch } from './identity';

describe('identity patch', () => {
  const me = { first_name: 'Lou', last_name: 'Martin', email: 'lou@example.test' };
  it('sends only the changed fields, trimmed', () => {
    expect(identityPatch(me, { firstName: 'Lou', lastName: ' Martin-Roy ', email: 'lou@example.test' })).toEqual({ last_name: 'Martin-Roy' });
  });
  it('is empty when nothing changed, including an older account left blank', () => {
    expect(identityPatch(me, { firstName: 'Lou', lastName: 'Martin', email: 'lou@example.test' })).toEqual({});
    expect(identityPatch({ first_name: null, last_name: null, email: null }, { firstName: '', lastName: ' ', email: '' })).toEqual({});
  });
  it('keeps an emptied field so validation refuses it', () => {
    expect(identityPatch(me, { firstName: '', lastName: 'Martin', email: 'lou@example.test' })).toEqual({ first_name: '' });
  });
});
