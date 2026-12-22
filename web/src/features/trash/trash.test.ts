import { describe, expect, it } from 'vitest';
import { childrenNote, daysLeft, daysLeftLabel, restoreOrder, trashLabel, urgency, type TrashItem } from './trash';

const item = (id: string, over: Partial<TrashItem> = {}): TrashItem => ({
  type: 'observation',
  id,
  author_id: null,
  author_pseudonym: null,
  label: id,
  deleted_at: '2026-12-01T00:00:00Z',
  purge_at: '2027-03-01T00:00:00Z',
  parent_type: null,
  parent_id: null,
  ...over,
});

describe('corbeille', () => {
  const now = Date.parse('2026-12-21T12:00:00Z');

  it('compte les jours restants par excès', () => {
    expect(daysLeft('2027-03-01T00:00:00Z', now)).toBe(70);
    expect(daysLeft('2026-12-22T00:00:00Z', now)).toBe(1);
    expect(daysLeft('2026-12-20T00:00:00Z', now)).toBe(0);
  });

  it('formule les durées et l’urgence', () => {
    expect(daysLeftLabel(0)).toBe('Effacement imminent');
    expect(daysLeftLabel(1)).toBe('1 jour');
    expect(daysLeftLabel(12)).toBe('12 jours');
    expect(urgency(2)).toBe('danger');
    expect(urgency(10)).toBe('warning');
    expect(urgency(60)).toBe('neutral');
  });

  it('restaure les parents avant leurs enfants', () => {
    const list = [item('photo', { type: 'photo', parent_type: 'observation', parent_id: 'obs' }), item('obs'), item('autre')];
    expect(restoreOrder(list).map((i) => i.id)).toEqual(['obs', 'autre', 'photo']);
  });

  it('annonce les visites et poussins restaurés avec le nid', () => {
    expect(childrenNote(0)).toBe('');
    expect(childrenNote(undefined)).toBe('');
    expect(childrenNote(1)).toBe('avec 1 visite ou poussin');
    expect(childrenNote(3)).toBe('avec 3 visites et poussins');
    expect(trashLabel({ label: 'Busard cendré, 14/06/2026', children_count: 3 })).toBe('Busard cendré, 14/06/2026 (avec 3 visites et poussins)');
  });

  it('garde le libellé du serveur tel quel, sans relire ses dates', () => {
    expect(trashLabel({ label: 'Nid 2026-06-14', children_count: 0 })).toBe('Nid 2026-06-14');
  });
});
