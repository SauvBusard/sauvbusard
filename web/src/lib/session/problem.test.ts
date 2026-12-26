import { describe, expect, it } from 'vitest';
import { ApiError, fieldMessage, messageFor, problemMessage } from './problem';

const problem = (code: string, detail?: string) => ({ type: 'x', title: 'Validation failed', status: 422, code, detail }) as never;

describe('French messages for every failure class', () => {
  it.each([401, 403, 404, 409, 412, 422, 429, 500, 502, 503, 504, 0])('status %i has a French message without raw English', (status) => {
    const message = messageFor(status, status === 0 ? 'network' : 'internal_x');
    expect(message).toMatch(/[a-zéèêàç]/i);
    expect(message).not.toMatch(/Validation failed|Not found|Forbidden|Internal|HTTP/i);
  });
  it('never exposes the English title or detail of a problem', () => {
    const e = new ApiError(422, problem('something_new', 'at most 512 characters'));
    expect(e.message).toBe('Certaines valeurs sont invalides.');
    expect(problemMessage(e)).toBe('Certaines valeurs sont invalides.');
    expect(problemMessage(new ApiError(503, null))).toMatch(/indisponible/);
    expect(problemMessage(new ApiError(0, null))).toBe('Connexion impossible au serveur.');
    expect(problemMessage(new TypeError('boom'))).toBe('Une erreur est survenue.');
  });
  it('translates field errors and hides unknown English', () => {
    expect(fieldMessage('required')).toBe('Champ obligatoire.');
    expect(fieldMessage('at most 512 characters')).toBe('512 caractères au plus.');
    expect(fieldMessage('must not be in the future')).toBe('La date ne peut pas être dans le futur.');
    expect(fieldMessage('Le code est déjà utilisé')).toBe('Le code est déjà utilisé');
    expect(fieldMessage('weird thing is not ok')).toBe('Valeur invalide.');
    expect(fieldMessage('terms_required')).toBe('Valeur invalide.');
  });
});

describe('email already used', () => {
  it('says so in French', () => {
    expect(problemMessage(new ApiError(409, problem('email_taken')))).toBe('Cette adresse e-mail est déjà utilisée par un autre compte.');
  });
});

describe('outside territory refusal', () => {
  it('names the territory and tells what to do next', () => {
    const e = new ApiError(422, problem('outside_territory', 'Hors du territoire suivi : Meurthe-et-Moselle, Meuse, Vosges'));
    expect(problemMessage(e)).toBe('Hors du territoire suivi : Meurthe-et-Moselle, Meuse, Vosges. Déplacez le repère à l’intérieur du territoire, ou demandez à un administrateur de l’étendre.');
    expect(problemMessage(new ApiError(422, problem('outside_territory')))).toMatch(/^Hors du territoire suivi\./);
  });
});
