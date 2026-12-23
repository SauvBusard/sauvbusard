import { describe, expect, it } from 'vitest';
import { exportDisabledReason, objectOf, scopeOf, exportFileName, NOTHING_TO_EXPORT, NOT_READY_TO_EXPORT, parisDay, slug } from './filename';

const day = new Date('2026-12-21T12:00:00Z');

describe('exportFileName', () => {
  it('follows sauvbusard_<objet>_<filtres>_<date>.<ext>', () => {
    expect(exportFileName('nids', ['Saison 2026', 'Département 54'], 'csv', day)).toBe('sauvbusard_nids_saison-2026-departement-54_2026-12-21.csv');
  });
  it('folds accents and symbols and falls back to tous', () => {
    expect(exportFileName('Succès par culture', null, 'png', day)).toBe('sauvbusard_succes-par-culture_tous_2026-12-21.png');
    expect(exportFileName('requête', [], 'parquet', day)).toBe('sauvbusard_requete_tous_2026-12-21.parquet');
  });
  it('uses the Paris day around midnight', () => {
    expect(exportFileName('x', 'a', 'csv', new Date('2026-12-21T23:30:00Z'))).toBe('sauvbusard_x_a_2026-12-22.csv');
  });
  it('never contains path separators or spaces', () => {
    expect(exportFileName('../a b', ['c/d'], 'csv', day)).toMatch(/^sauvbusard_[a-z0-9-]+_[a-z0-9-]+_\d{4}-\d{2}-\d{2}\.csv$/);
    expect(slug('  Été / 2026 !! ')).toBe('ete-2026');
  });
});

describe('exportDisabledReason', () => {
  it('explains why an export is unavailable', () => {
    expect(exportDisabledReason(0)).toBe(NOTHING_TO_EXPORT);
    expect(exportDisabledReason(3, true)).toBe(NOT_READY_TO_EXPORT);
    expect(exportDisabledReason(3)).toBeNull();
    expect(exportDisabledReason(null)).toBeNull();
  });
});

describe('legacy chart names', () => {
  it('drops the brand prefix and keeps the scope before the sample size', () => {
    expect(objectOf('sauvbusard-succes-par-culture')).toBe('succes-par-culture');
    expect(scopeOf('Saison 2026 · Toutes les espèces · n = 12 nids · Données du 21/12/2026')).toEqual(['Saison 2026 · Toutes les espèces']);
    expect(scopeOf(undefined)).toEqual([]);
  });
});

describe('parisDay', () => {
  it('gives the Paris calendar day just after midnight, summer and winter', () => {
    expect(parisDay(new Date('2026-12-23T23:30:00Z'))).toBe('2026-12-24');
    expect(parisDay(new Date('2026-06-09T22:30:00Z'))).toBe('2026-06-10');
    expect(parisDay(new Date('2025-12-31T23:30:00Z'))).toBe('2026-01-01');
    expect(parisDay(new Date('2026-06-09T21:30:00Z'))).toBe('2026-06-09');
  });
});
