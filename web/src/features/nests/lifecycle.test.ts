import { describe, expect, it } from 'vitest';
import { buildTimeline, chickAge, countLabel, nestWarnings, nextAction, shiftDate } from './lifecycle';

const table = [
  { age_days: 8, pygargus: 42, cyaneus: 47 },
  { age_days: 9, pygargus: 51, cyaneus: 55 },
  { age_days: 10, pygargus: 61, cyaneus: 64 },
  { age_days: 14, pygargus: 98, cyaneus: 98 },
  { age_days: 15, pygargus: 108, cyaneus: 107 },
];

describe('chickAge', () => {
  it('takes the nearest row and derives the birth date', () => {
    expect(chickAge('pygargus', 98, '2026-06-15', table)).toEqual({ age_days: 14, birth_on: '2026-06-01' });
  });
  it('picks the younger age on a tie', () => {
    expect(chickAge('pygargus', 56, '2026-06-15', table)).toMatchObject({ age_days: 9 });
  });
  it('returns null when more than 10 mm away', () => {
    expect(chickAge('pygargus', 135, '2026-06-15', table)).toBeNull();
    expect(chickAge('pygargus', 118, '2026-06-15', table)?.age_days).toBe(15);
  });
  it('returns null for unknown species or missing inputs', () => {
    expect(chickAge('maillardi', 98, '2026-06-15', table)).toBeNull();
    expect(chickAge('pygargus', null, '2026-06-15', table)).toBeNull();
    expect(chickAge('pygargus', 98, null, table)).toBeNull();
  });
  it('shifts dates across month boundaries', () => {
    expect(shiftDate('2026-03-05', -14)).toBe('2026-02-19');
  });
});

describe('nextAction', () => {
  it('maps every status', () => {
    expect(nextAction('protected')).toBe('Contrôler régulièrement');
    expect(nextAction('failed')).toBe('Aucune action');
  });
});

describe('buildTimeline', () => {
  const base = {
    pair_found_on: '2026-05-10',
    nest_found_on: '2026-05-20',
    first_visit_on: '2026-05-20',
    protection_installed_on: '2026-05-25',
    protection_removed_on: null,
    laying_estimated_on: '2026-05-05',
    fledging_on: '2026-07-01',
    harvest_on: '2026-07-12',
    harvest_precision: 'before',
  };
  it('sorts by date and keeps lifecycle order inside a day', () => {
    const t = buildTimeline({ ...base, visits: [{ id: 'v', visited_at: '2026-06-12T10:00:00Z', eggs_seen: 4, chicks_seen: 0 }] as never });
    expect(t.map((e) => e.kind)).toEqual(['laying', 'pair', 'found', 'first_visit', 'install', 'visit', 'fledging', 'harvest']);
  });
  it('shows the harvest precision', () => {
    const t = buildTimeline(base);
    expect(t.find((e) => e.kind === 'harvest')?.detail).toBe('date avant');
  });
  it('adds status events with danger tone for failures', () => {
    const t = buildTimeline({ ...base, status_history: [{ id: 'e', from_status: 'protected', to_status: 'failed_protected', changed_at: '2026-06-20T08:00:00Z', actor_pseudonym: 'x', note: 'prédation' }] });
    const e = t.find((x) => x.kind === 'status');
    expect(e).toMatchObject({ tone: 'danger', detail: 'prédation' });
  });
});

describe('nestWarnings', () => {
  it('flags unusual eggs', () => {
    expect(nestWarnings({ eggs_count: 12 })[0]).toMatchObject({ field: 'eggs_count', message: '12 œufs : valeur inhabituelle' });
    expect(nestWarnings({ eggs_count: 4 })).toEqual([]);
  });
  it('flags inconsistent counts and dates', () => {
    expect(nestWarnings({ eggs_count: 3, chicks_max: 4 }).some((w) => w.field === 'chicks_max')).toBe(true);
    expect(nestWarnings({ chicks_max: 2, fledged_before_harvest: 2, fledged_after_harvest: 1 }).some((w) => w.field === 'fledged_before_harvest')).toBe(true);
    expect(nestWarnings({ laying_estimated_on: '2026-06-01', harvest_on: '2026-05-01' })).toHaveLength(1);
  });
});

describe('countLabel', () => {
  it('pluralises from two', () => {
    expect(countLabel(0, 'œuf')).toBe('0 œuf');
    expect(countLabel(1, 'œuf')).toBe('1 œuf');
    expect(countLabel(2, 'œuf')).toBe('2 œufs');
    expect(countLabel(3, 'poussin')).toBe('3 poussins');
  });
});
