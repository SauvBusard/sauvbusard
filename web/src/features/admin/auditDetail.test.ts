import { describe, expect, it } from 'vitest';
import { EVENT_LABEL, EVENT_SHORT } from './api';
import { auditDetail, detailSummary, humanise } from './auditDetail';

describe('auditDetail', () => {
  it('labels known keys and translates values', () => {
    const lines = auditDetail({ from_role: 'observer', role: 'data_manager', mode: 'anonymise', reason: 'Doublon' });
    expect(lines.map((l) => [l.label, l.value])).toEqual([
      ['Ancien rôle', 'Observateur'],
      ['Rôle', 'Manageur de données'],
      ['Mode', 'Anonymisation'],
      ['Motif', 'Doublon'],
    ]);
  });

  it('shows booleans as Oui and Non', () => {
    expect(auditDetail({ trashed: true, suspended: false }).map((l) => l.value)).toEqual(['Oui', 'Non']);
  });

  it('resolves sector names and keeps unknown ids short', () => {
    const lines = auditDetail({ sector_ids: ['s1', 's2'] }, { sectors: { s1: 'Nord' } });
    expect(lines[0]).toEqual({ key: 'sector_ids', label: 'Secteurs', value: 'Nord, …s2' });
  });

  it('formats dates and shortens identifiers', () => {
    const [date, author] = auditDetail({ until: '2026-03-04T10:30:00Z', author_id: '0190a1b2-c3d4-7e5f-8a9b-0c1d2e3f4a5b' });
    expect(date!.value).toMatch(/04\/03\/2026/);
    expect(author!.value).toBe('…2e3f4a5b');
  });

  it('drops empty values and hides secrets', () => {
    expect(auditDetail({ reason: null, note: '', list: [] })).toEqual([]);
    expect(auditDetail({ api_token: 'abc' })[0]!.value).toBe('•••');
  });

  it('humanises unknown keys', () => {
    expect(humanise('first_seen_at')).toBe('First seen at');
    expect(auditDetail({ weird_key: 3 })[0]).toEqual({ key: 'weird_key', label: 'Weird key', value: '3' });
  });

  it('summarises on one line', () => {
    expect(detailSummary(auditDetail({ decision: 'trash_and_suspend', trashed: true }))).toBe('Décision : Corbeille et suspension · Mis en corbeille : Oui');
  });

  it('names report reasons and known accounts', () => {
    const lines = auditDetail({ reason: 'false_data', author_id: 'u1' }, { reasons: { false_data: 'Données fausses' }, users: { u1: 'obs_alice' } });
    expect(lines.map((l) => l.value)).toEqual(['Données fausses', 'obs_alice']);
    expect(auditDetail({ reason: 'Doublon' }, { reasons: { false_data: 'Données fausses' } })[0]!.value).toBe('Doublon');
  });

  it('shows only the reason for the three card actions', () => {
    const requested = auditDetail({ reason: 'expired', pseudonym: 'obs_x', author_id: 'u1', extra: 1 }, { action: 'membership_card_requested' });
    expect(requested).toEqual([{ key: 'reason', label: 'Motif', value: 'Carte expirée : envoyez la carte de l’année en cours' }]);
    expect(auditDetail({}, { action: 'membership_card_viewed' })).toEqual([]);
    expect(auditDetail({ key: 'private/membership-cards/abc.jpg' }, { action: 'membership_card_viewed' })).toEqual([]);
    expect(auditDetail({ anything: 'x' }, { action: 'membership_card_verified' })).toEqual([]);
  });

  it('labels the card state of an approval in French', () => {
    expect(auditDetail({ membership_card: 'verified' }, { action: 'user_approved' })).toEqual([{ key: 'membership_card', label: 'Carte d’adhérent', value: 'Vérifiée' }]);
    expect(auditDetail({ membership_card: 'not_required' }, { action: 'user_approved' })[0]?.value).toBe('Non requise');
  });

  it('labels the three card actions in the journal', () => {
    expect(EVENT_LABEL.membership_card_viewed).toBe('a consulté la carte d’adhérent de');
    expect(EVENT_LABEL.membership_card_verified).toBe('a vérifié la carte d’adhérent de');
    expect(EVENT_LABEL.membership_card_requested).toBe('a demandé une nouvelle carte à');
    expect(EVENT_SHORT.membership_card_viewed).toBeUndefined();
  });
});

describe('territory journal entry', () => {
  it('describes the change in French', () => {
    expect(EVENT_SHORT.territory_updated).toBe('Territoire suivi modifié');
    expect(EVENT_LABEL.territory_updated).toBe('a modifié le territoire suivi');
    expect(auditDetail({ from: ['54', '55', '88'], to: ['54', '55'], outside_nests: 3, outside_observations: 12 }, { action: 'territory_updated' })).toEqual([
      { key: 'from', label: 'Avant', value: '54, 55, 88' },
      { key: 'to', label: 'Après', value: '54, 55' },
      { key: 'outside_nests', label: 'Nids hors territoire', value: '3' },
      { key: 'outside_observations', label: 'Observations hors territoire', value: '12' },
    ]);
  });
});
