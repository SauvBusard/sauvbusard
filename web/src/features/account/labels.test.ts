import { describe, expect, it } from 'vitest';
import { eventLabel, newEventCount, viewHref, type SecurityEvent } from './labels';

const event = (over: Partial<SecurityEvent>): SecurityEvent => ({ kind: 'mfa_enabled', at: '2026-12-01T10:00:00Z', by_admin: false, ...over });

describe('labels du compte', () => {
  it('ajoute le motif d’une modération', () => {
    expect(eventLabel(event({ kind: 'content_moderated', reason: 'spam' }))).toBe('Contenu modéré (Indésirable)');
    expect(eventLabel(event({}))).toBe('Double authentification activée');
    expect(eventLabel(event({ kind: 'registration_resubmitted' }))).toBe('Demande d’inscription renvoyée');
    expect(eventLabel(event({ kind: 'token_write', token_name: 'assistant MCP', token_action: 'update', target_type: 'observation', target_id: 'x' }))).toBe('Modification via jeton personnel « assistant MCP » (modification : observation)');
    expect(eventLabel(event({ kind: 'token_write', token_name: 'assistant MCP', token_action: 'create', target_type: 'nest_visit' }))).toBe('Modification via jeton personnel « assistant MCP » (création : visite de nid)');
  });

  it('affiche le grade reçu lors d’un changement ou d’une validation', () => {
    expect(eventLabel(event({ kind: 'role_changed', role: 'data_manager' }))).toBe('Rôle modifié : Manageur de données');
    expect(eventLabel(event({ kind: 'approved', role: 'observer' }))).toBe('Compte validé : Observateur');
    expect(eventLabel(event({ kind: 'role_changed' }))).toBe('Rôle modifié');
  });

  it('compte les événements postérieurs à la dernière lecture', () => {
    const list = [event({ at: '2026-12-03T00:00:00Z' }), event({ at: '2026-12-01T10:00:00Z' })];
    expect(newEventCount(list, '2026-12-02T00:00:00Z')).toBe(1);
    expect(newEventCount(list, null)).toBe(0);
  });

  it('construit le lien d’une vue enregistrée', () => {
    expect(viewHref('observations', 'species=cendre&sort=-date')).toBe('/observations?species=cendre&sort=-date');
    expect(viewHref('sql', 'SELECT 1')).toBe('/sql');
    expect(viewHref('inconnu', '')).toBeNull();
  });
});
