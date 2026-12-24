import { describe, expect, it } from 'vitest';
import { emptyFilters } from '../url/core';
import { describeFilters, footerText, layoutCaption, wrapText } from './caption';

const measure = (text: string) => text.length * 8;

describe('describeFilters', () => {
  it('describes active filters with labels and skips empty ones', () => {
    const lines = describeFilters(
      { ...emptyFilters(), esp: ['pygargus', 'cineraceus'], annee: 2026, du: '2026-04-01', au: '2026-07-31', indice: '3', mes: true, q: 'ferme' },
      { esp: { pygargus: 'Busard cendré' } },
    );
    expect(lines).toEqual(['Espèces : Busard cendré, cineraceus', 'Saison 2026', expect.stringMatching(/^Du 01\/04\/2026 au 31\/07\/2026$/), 'Comportement : cris d’alarme ou plus (indice 3 et plus)', 'Mes données', 'Recherche « ferme »']);
    expect(describeFilters(emptyFilters())).toEqual([]);
  });
});

describe('wrapText', () => {
  it('wraps on word boundaries within the width and keeps long words whole', () => {
    expect(wrapText(measure, 'un deux trois quatre', 80)).toEqual(['un deux', 'trois', 'quatre']);
    expect(wrapText(measure, 'anticonstitutionnellement', 40)).toEqual(['anticonstitutionnellement']);
    expect(wrapText(measure, '', 40)).toEqual([]);
  });
});

describe('layoutCaption', () => {
  it('carries title, filters, n and date, and grows with wrapped lines', () => {
    const meta = { title: 'Nids par statut', filters: ['Saison 2026', 'Département 54'], n: 1234, date: new Date('2026-12-21T10:00:00Z') };
    const wide = layoutCaption(meta, 1000, measure);
    expect(wide.titleLines).toEqual(['Nids par statut']);
    expect(wide.filterLines).toEqual(['Saison 2026 · Département 54']);
    expect(wide.footer).toBe(`n = 1${'\u202f'}234 · Données du 21/12/2026 · SauvBusard`);
    const narrow = layoutCaption(meta, 150, measure);
    expect(narrow.headerHeight).toBeGreaterThan(wide.headerHeight);
  });

  it('says so when no filter applies and omits n when unknown', () => {
    const layout = layoutCaption({ title: 'T', date: new Date('2026-01-02T12:00:00Z') }, 600, measure);
    expect(layout.filterLines).toEqual(['Aucun filtre']);
    expect(footerText({ title: 'T', n: null, date: new Date('2026-01-02T12:00:00Z') })).toBe('Données du 02/01/2026 · SauvBusard');
  });

  it('scales padding and line heights for retina output', () => {
    const one = layoutCaption({ title: 'T' }, 600, measure, 1);
    const two = layoutCaption({ title: 'T' }, 600, measure, 2);
    expect(two.headerHeight).toBe(one.headerHeight * 2);
  });
});
