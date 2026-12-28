import { describe, expect, it } from 'vitest';
import type { AdminMembershipCard } from './api';
import { adminCardLine, approvalBlocked, APPROVE_BLOCKED, cardActions, cardFilterState, eventParts, eventSuffix, eventText, newestFirst, journalAction, requestTooltip } from './cards';

const card = (over: Partial<AdminMembershipCard> = {}): AdminMembershipCard => ({
  state: 'submitted',
  submitted_at: '2026-12-21T10:00:00Z',
  resubmit_reason: null,
  requested_at: null,
  verified_at: null,
  verified_by_pseudonym: null,
  file_stored: true,
  ...over,
});
type U = { status: 'pending' | 'active' | 'rejected' | 'suspended'; membership_card: AdminMembershipCard };
const user = (status: U['status'], over: Partial<AdminMembershipCard> = {}): U => ({ status, membership_card: card(over) });

describe('approval availability', () => {
  it('blocks a pending account whose card is missing or requested, when the option is on', () => {
    expect(approvalBlocked(user('pending', { state: 'missing', file_stored: false }), true)).toBe(true);
    expect(approvalBlocked(user('pending', { state: 'requested' }), true)).toBe(true);
    expect(approvalBlocked(user('rejected', { state: 'missing' }), true)).toBe(true);
  });

  it('allows submitted, verified and not_required', () => {
    for (const state of ['submitted', 'verified', 'not_required'] as const) expect(approvalBlocked(user('pending', { state }), true)).toBe(false);
  });

  it('never blocks when the option is off or the account is already active', () => {
    expect(approvalBlocked(user('pending', { state: 'missing' }), false)).toBe(false);
    expect(approvalBlocked(user('active', { state: 'requested' }), true)).toBe(false);
  });

  it('uses the exact refusal message', () => {
    expect(APPROVE_BLOCKED).toBe('Impossible de valider : la carte d’adhérent n’a pas été envoyée.');
  });
});

describe('card actions per account state', () => {
  it('pending: approve, request, reject, view; no verify', () => {
    expect(cardActions(user('pending'), true)).toEqual({ view: true, approve: { shown: true, blocked: false }, verify: false, request: true, reject: true });
  });

  it('pending and missing: approve shown but blocked, nothing to view', () => {
    expect(cardActions(user('pending', { state: 'missing', file_stored: false }), true)).toEqual({
      view: false,
      approve: { shown: true, blocked: true },
      verify: false,
      request: true,
      reject: true,
    });
  });

  it('active and submitted: verify and request, no approve or reject', () => {
    expect(cardActions(user('active'), true)).toEqual({ view: true, approve: { shown: false, blocked: false }, verify: true, request: true, reject: false });
  });

  it('active and verified: request only', () => {
    expect(cardActions(user('active', { state: 'verified' }), true)).toMatchObject({ verify: false, request: true });
  });

  it('suspended and rejected accounts cannot be asked for a card', () => {
    expect(cardActions(user('suspended'), true).request).toBe(false);
    expect(cardActions(user('rejected'), true).request).toBe(false);
  });

  it('nothing on oneself', () => {
    const a = cardActions(user('active'), true, true);
    expect(a.verify).toBe(false);
    expect(a.request).toBe(false);
  });
});

describe('list filters', () => {
  it('maps each filter to the server card state', () => {
    expect(cardFilterState('all')).toBeNull();
    expect(cardFilterState('to_verify')).toBe('submitted');
    expect(cardFilterState('missing')).toBe('missing');
    expect(cardFilterState('requested')).toBe('requested');
  });
});

describe('journal sentences', () => {
  const ev = (action: string, detail: Record<string, unknown> = {}) => ({ action, target_type: 'user', target_id: '0198a7b2-1234-7abc-8def-0123456789ab', detail });

  it('writes the three card actions as in the reference, in the journal and on the home page', () => {
    expect(eventText(ev('membership_card_viewed'))).toBe('a consulté la carte d’adhérent de 456789ab');
    expect(eventText(ev('membership_card_verified'))).toBe('a vérifié la carte d’adhérent de 456789ab');
    expect(eventText(ev('membership_card_requested', { reason: 'expired' }))).toBe('a demandé une nouvelle carte à 456789ab (carte expirée)');
    for (const action of ['membership_card_viewed', 'membership_card_verified', 'membership_card_requested']) expect(journalAction(ev(action))).toBe(eventText(ev(action)));
  });

  it('keeps short labels for the other actions', () => {
    expect(journalAction(ev('user_approved'))).toBe('Compte validé');
    expect(journalAction(ev('unknown_action'))).toBe('unknown_action');
  });
});

describe('user record line', () => {
  it('writes each state with the exact text', () => {
    expect(adminCardLine(card({ state: 'verified', verified_at: '2026-12-02T10:00:00Z', verified_by_pseudonym: 'admin_dan' }))).toBe('Carte vérifiée le 02/12/2026 par admin_dan');
    expect(adminCardLine(card({ state: 'verified', verified_at: '2026-12-02T10:00:00Z', verified_by_pseudonym: null }))).toBe('Carte vérifiée le 02/12/2026 par un administrateur supprimé');
    expect(adminCardLine(card())).toBe('Carte reçue le 21/12/2026, à vérifier');
    expect(adminCardLine(card({ verified_at: '2026-01-02T10:00:00Z', verified_by_pseudonym: 'admin_dan' }))).toBe(
      'Carte reçue le 21/12/2026, à vérifier (précédente carte vérifiée le 02/01/2026 par admin_dan)',
    );
    expect(adminCardLine(card({ state: 'requested', requested_at: '2026-12-20T10:00:00Z', resubmit_reason: 'expired' }))).toBe(
      'Nouvelle carte demandée le 20/12/2026 : Carte expirée : envoyez la carte de l’année en cours',
    );
    expect(adminCardLine(card({ state: 'missing' }))).toBe('Carte d’adhérent manquante');
    expect(adminCardLine(card({ state: 'not_required' }))).toBe('Carte d’adhérent non requise (compte antérieur ou créé par un administrateur)');
  });

  it('tooltip gives the reason and date', () => {
    expect(requestTooltip(card({ state: 'requested', resubmit_reason: 'invalid', requested_at: '2026-12-20T10:00:00Z' }))).toBe(
      'Carte non valide (autre association ou autre document) (demandée le 20/12/2026)',
    );
  });
});

describe('journal suffix', () => {
  it('adds the short reason to a request only', () => {
    expect(eventSuffix('membership_card_requested', { reason: 'expired' })).toBe(' (carte expirée)');
    expect(eventSuffix('membership_card_requested', { reason: 'unreadable' })).toBe(' (carte illisible)');
    expect(eventSuffix('membership_card_viewed', {})).toBe('');
    expect(eventSuffix('user_approved', { reason: 'expired' })).toBe('');
  });
});

describe('home log sentences', () => {
  const ev = (action: string, target_type = 'user', detail: Record<string, unknown> = {}) => ({ action, target_type, target_id: '0198a7b2-1234-7abc-8def-0123456789ab', detail });

  it('uses a resolved name, then a type-named fallback, never the raw id', () => {
    const id = ev('membership_card_viewed').target_id;
    expect(eventParts(ev('membership_card_viewed'), { [id]: 'obs_carte' })).toEqual({ lead: 'a consulté la carte d’adhérent de', subject: 'obs_carte', href: `/admin/utilisateurs/${id}`, trail: '' });
    expect(eventParts(ev('content_deleted', 'photo'))).toMatchObject({ subject: 'cette photo', href: null });
    expect(eventParts(ev('content_restored', 'observation'))).toMatchObject({ subject: 'cette observation', href: `/observations/${id}` });
    expect(eventParts(ev('user_approved'))).toMatchObject({ subject: null, href: null });
  });

  it('sorts newest first', () => {
    const list = [{ at: '2026-12-27T10:00:00Z' }, { at: '2026-12-28T09:00:00Z' }, { at: '2026-12-26T10:00:00Z' }];
    expect(newestFirst(list).map((e) => e.at)).toEqual(['2026-12-28T09:00:00Z', '2026-12-27T10:00:00Z', '2026-12-26T10:00:00Z']);
  });
});
