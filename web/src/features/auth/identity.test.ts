import { describe, expect, it } from 'vitest';
import { identityBody, identityErrors, validEmail } from './identity';

describe('identity validation', () => {
  it('accepts a complete identity and trims it', () => {
    const input = { firstName: ' Lou ', lastName: 'Martin ', email: ' lou.martin@example.test ' };
    expect(identityErrors(input)).toEqual({});
    expect(identityBody(input)).toEqual({ first_name: 'Lou', last_name: 'Martin', email: 'lou.martin@example.test' });
  });
  it('names each missing field in French', () => {
    expect(identityErrors({ firstName: ' ', lastName: '', email: 'x' })).toEqual({
      first_name: 'Indiquez votre prénom.',
      last_name: 'Indiquez votre nom.',
      email: 'Adresse e-mail invalide.',
    });
    expect(identityErrors({ firstName: 'a'.repeat(65), lastName: 'b', email: 'a@b.fr' }).first_name).toBeDefined();
  });
  it.each(['a@b.fr', 'prenom.nom+busard@example.test'])('accepts %s', (e) => expect(validEmail(e)).toBe(true));
  it.each(['', 'ab', '@example.test', 'a@b', 'a@@b.fr', 'a@b@c.fr', 'a b@c.fr', 'a@.fr', 'a@b.', 'a@b..fr'])('rejects %s', (e) =>
    expect(validEmail(e)).toBe(false),
  );
});
