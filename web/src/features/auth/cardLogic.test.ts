import { describe, expect, it } from 'vitest';
import type { MembershipCard } from '../../lib/session/types';
import { accountBlock, bannerText, cardOf, cardOptions, pendingBlock, REASON_LABEL, sendingText, senderBusy, senderReduce, showBanner, type SenderState } from './cardLogic';

const card = (over: Partial<MembershipCard> = {}): MembershipCard => ({
  state: 'missing',
  submitted_at: null,
  resubmit_reason: null,
  requested_at: null,
  verified_at: null,
  ...over,
});

describe('pendingBlock', () => {
  it('has no block when no card is required', () => {
    expect(pendingBlock(card({ state: 'not_required' }))).toBeNull();
  });

  it('maps every state to its exact text and button', () => {
    expect(pendingBlock(card())).toEqual({
      text: 'Il reste à envoyer votre carte d’adhérent LPO : un administrateur ne peut pas valider votre compte sans elle.',
      button: 'Envoyer ma carte',
    });
    expect(pendingBlock(card({ state: 'requested', resubmit_reason: 'expired' }))).toEqual({
      text: 'Un administrateur demande une nouvelle carte d’adhérent : Carte expirée : envoyez la carte de l’année en cours.',
      button: 'Envoyer une nouvelle carte',
    });
    expect(pendingBlock(card({ state: 'submitted', submitted_at: '2026-12-21T10:00:00Z' }))).toEqual({
      text: 'Carte d’adhérent envoyée le 21/12/2026. Un administrateur va la vérifier.',
      button: 'Remplacer la carte',
    });
    expect(pendingBlock(card({ state: 'verified' }))).toEqual({ text: 'Carte d’adhérent vérifiée.', button: 'Remplacer la carte' });
  });

  it('offers the picker exactly when the card is missing or requested, or can be replaced', () => {
    const buttons = (['missing', 'requested', 'submitted', 'verified'] as const).map((state) => pendingBlock(card({ state }))!.button);
    expect(buttons.every(Boolean)).toBe(true);
    expect(buttons).toEqual(['Envoyer ma carte', 'Envoyer une nouvelle carte', 'Remplacer la carte', 'Remplacer la carte']);
  });
});

describe('accountBlock', () => {
  it('maps every state', () => {
    expect(accountBlock(card({ state: 'not_required' }))).toEqual({ text: 'Aucune carte requise pour votre compte', canView: false, replace: null });
    expect(accountBlock(card())).toEqual({ text: 'Aucune carte envoyée', canView: false, replace: 'Envoyer une carte' });
    const sent = accountBlock(card({ state: 'submitted', submitted_at: '2026-12-21T10:00:00Z' }));
    expect(sent).toEqual({ text: 'Envoyée le 21/12/2026, en attente de vérification', canView: true, replace: 'Remplacer la carte' });
    expect(accountBlock(card({ state: 'verified', submitted_at: '2026-12-01T10:00:00Z', verified_at: '2026-12-02T10:00:00Z' })).text).toBe('Vérifiée le 02/12/2026');
    expect(accountBlock(card({ state: 'requested', resubmit_reason: 'unreadable', submitted_at: '2026-12-01T10:00:00Z' })).text).toBe(
      'Nouvelle carte demandée : Carte illisible (floue, coupée ou avec un reflet)',
    );
  });

  it('cannot view a card that was never sent', () => {
    expect(accountBlock(card({ state: 'requested', resubmit_reason: 'invalid' })).canView).toBe(false);
  });
});

describe('banner', () => {
  it('shows only for an active account with a requested card, until dismissed', () => {
    const me = { status: 'active', membership_card: card({ state: 'requested', resubmit_reason: 'invalid' }) };
    expect(showBanner(me, false)).toBe(true);
    expect(showBanner(me, true)).toBe(false);
    expect(showBanner({ ...me, status: 'pending' }, false)).toBe(false);
    expect(showBanner({ status: 'active', membership_card: card({ state: 'submitted' }) }, false)).toBe(false);
    expect(showBanner(null, false)).toBe(false);
  });

  it('names the reason', () => {
    expect(bannerText(card({ state: 'requested', resubmit_reason: 'invalid' }))).toBe(
      'Un administrateur demande une nouvelle carte d’adhérent : Carte non valide (autre association ou autre document).',
    );
    expect(Object.keys(REASON_LABEL)).toEqual(['unreadable', 'invalid', 'expired']);
  });
});

describe('limits', () => {
  it('turns the server policy into encoder options', () => {
    expect(cardOptions({ max_bytes: 1_572_864, max_long_side: 2048, min_short_side: 64 })).toEqual({ maxLongSide: 2048, minShortSide: 64, maxBytes: 1_572_864 });
  });

  it('treats a missing card object as not required', () => {
    expect(cardOf(null).state).toBe('not_required');
    expect(cardOf({}).state).toBe('not_required');
  });

  it('writes the progress sentence', () => {
    expect(sendingText(42.4)).toBe('Envoi de votre carte d’adhérent… 42 %');
  });
});

describe('sender state machine', () => {
  const idle: SenderState = { phase: 'idle' };

  it('goes idle, uploading, done', () => {
    let s = senderReduce(idle, { type: 'start' });
    expect(s).toEqual({ phase: 'uploading', percent: 0 });
    s = senderReduce(s, { type: 'progress', fraction: 0.5 });
    expect(s).toEqual({ phase: 'uploading', percent: 50 });
    s = senderReduce(s, { type: 'success' });
    expect(s).toEqual({ phase: 'done' });
  });

  it('never moves progress backwards and caps at 100', () => {
    let s = senderReduce(idle, { type: 'start' });
    s = senderReduce(s, { type: 'progress', fraction: 0.8 });
    s = senderReduce(s, { type: 'progress', fraction: 0.3 });
    expect(s).toEqual({ phase: 'uploading', percent: 80 });
    s = senderReduce(s, { type: 'progress', fraction: 3 });
    expect(s).toEqual({ phase: 'uploading', percent: 100 });
  });

  it('fails with a message and can start again', () => {
    let s = senderReduce(idle, { type: 'start' });
    s = senderReduce(s, { type: 'failure', message: 'Pas de connexion' });
    expect(s).toEqual({ phase: 'failed', message: 'Pas de connexion' });
    s = senderReduce(s, { type: 'start' });
    expect(s).toEqual({ phase: 'uploading', percent: 0 });
  });

  it('ignores a second start and a reset while uploading', () => {
    const s = senderReduce(idle, { type: 'start' });
    expect(senderReduce(s, { type: 'start' })).toBe(s);
    expect(senderReduce(s, { type: 'reset' })).toBe(s);
    expect(senderBusy(s)).toBe(true);
  });

  it('ignores events that do not apply', () => {
    expect(senderReduce(idle, { type: 'success' })).toBe(idle);
    expect(senderReduce(idle, { type: 'failure', message: 'x' })).toBe(idle);
    expect(senderReduce(idle, { type: 'progress', fraction: 0.5 })).toBe(idle);
    expect(senderBusy(idle)).toBe(false);
  });
});
