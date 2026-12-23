import { describe, expect, it } from 'vitest';
import { breedingGroups, breedingText, codeHint, fieldEntry, fieldId, fieldLabel, glossaryItems, glossaryOptions, groupItems, listLabel, listOfField, normalizeText, plainCodes, plainReference, plainSnapshotCode, searchGlossary } from './index';

describe('plain labels', () => {
  it('overrides the server labels of the five jargon lists only', () => {
    const ref = {
      sheet_types: [{ code: 'CPL', label_fr: 'Couple sans œufs ni jeunes' }],
      nest_types: [
        { code: 'hack', label_fr: 'Taquet' },
        { code: 'other', label_fr: 'Inconnu du glossaire' },
      ],
      habitats: [{ code: 'BLE', label_fr: 'Blé' }],
      protection_methods: [{ code: 'CGT', label_fr: 'CGT' }],
      adult_identities: [{ code: 'unknown', label_fr: 'Inconnu' }],
      sexes: [{ code: 'male', label_fr: 'Mâle' }],
    };
    const out = plainReference(ref);
    expect(out.sheet_types[0]!.label_fr).toBe('Couple cantonné (sans œufs ni poussins)');
    expect(out.nest_types.map((c) => c.label_fr)).toEqual(['Élevage au taquet', 'Inconnu du glossaire']);
    expect(out.habitats[0]!.label_fr).toBe('Blé (non barbu)');
    expect(out.protection_methods[0]!.label_fr).toBe('Cage-traîneau');
    expect(out.adult_identities[0]!.label_fr).toBe('Je ne sais pas');
    expect(out.sexes).toBe(ref.sexes);
    expect(out.sheet_types[0]!.code).toBe('CPL');
    expect(ref.sheet_types[0]!.label_fr).toBe('Couple sans œufs ni jeunes');
  });

  it('keeps codes untouched and tolerates a missing list', () => {
    expect(plainCodes(undefined, 'habitat')).toBeUndefined();
    expect(plainCodes([{ code: 'XXX', label_fr: 'Libellé' }], 'habitat')).toEqual([{ code: 'XXX', label_fr: 'Libellé' }]);
  });

  it('maps snapshot lists to the glossary', () => {
    expect(plainSnapshotCode('nest_type', 'care_center')).toBe('Centre de soins');
    expect(plainSnapshotCode('habitat', 'ORH')).toBe('Orge d\'hiver');
    expect(plainSnapshotCode('species', 'pygargus')).toBeNull();
    expect(plainSnapshotCode('habitat', 'ZZZ')).toBeNull();
  });

  it('exposes labels, hints and options', () => {
    expect(fieldLabel('habitat')).toBe('Type de culture');
    expect(listLabel('nest_type', 'hack')).toBe('Élevage au taquet');
    expect(listLabel('nest_type', 'nope')).toBe('nope');
    expect(codeHint('sheet_type', 'CPL')).toBe('CPL');
    expect(codeHint('nest_type', 'release_site')).toBe('');
    expect(glossaryOptions('date_precision', ['exact', 'before', 'after']).map((o) => o.label)).toEqual(['Date exacte', 'Moisson avant cette date', 'Moisson après cette date']);
    expect(glossaryOptions('nest_type').find((o) => o.value === 'care_center')).toEqual({ value: 'care_center', label: 'Centre de soins', hint: 'CDS' });
  });

  it('resolves form keys to glossary fields and lists', () => {
    expect(fieldId('male_tag_code')).toBe('tag_code');
    expect(fieldId('female_melanistic')).toBe('melanistic');
    expect(fieldId('protection_moves')).toBe('moves');
    expect(fieldId('species')).toBeNull();
    expect(fieldEntry('nest_type')?.label).toBe('Type de nid');
    expect(listOfField('harvest_precision')).toBe('date_precision');
    expect(listOfField('male_identity')).toBe('adult_identity');
    expect(listOfField('local_code')).toBeNull();
  });
});

describe('glossary search', () => {
  const items = glossaryItems();

  it('lists fields, list options and terms with unique ids', () => {
    expect(new Set(items.map((i) => i.id)).size).toBe(items.length);
    expect(items.some((i) => i.id === 'nest_type.hack' && i.group === 'nest_type')).toBe(true);
    expect(items.some((i) => i.id === 'baguage' && i.group === 'terms')).toBe(true);
    expect(items.some((i) => i.id === 'sheet_type' && i.group === 'fields')).toBe(true);
  });

  it('ignores accents and case, across label, code and help', () => {
    expect(normalizeText('Élevage Œufs')).toBe('elevage œufs');
    expect(searchGlossary(items, 'TAQUET').map((i) => i.id)).toEqual(expect.arrayContaining(['nest_type.hack']));
    expect(searchGlossary(items, 'elevage au taquet').map((i) => i.id)).toContain('nest_type.hack');
    expect(searchGlossary(items, 'cpl').map((i) => i.id)).toContain('sheet_type.CPL');
    expect(searchGlossary(items, 'piquets plantes').map((i) => i.id)).toContain('stakes');
    expect(searchGlossary(items, '   ')).toBe(items);
    expect(searchGlossary(items, 'zzzzzz')).toEqual([]);
  });

  it('groups results in display order', () => {
    const groups = groupItems(items);
    expect(groups[0]!.title).toBe('Champs de la fiche');
    expect(groups.at(-1)!.title).toBe('Autres mots');
    expect(groups.map((g) => g.group)).toContain('protection_method');
    expect(groupItems(searchGlossary(items, 'zzzzzz'))).toEqual([]);
  });
});

describe('breeding behaviours', () => {
  it('groups the ten behaviours under four headings in order', () => {
    const groups = breedingGroups();
    expect(groups.map((g) => g.label)).toEqual(['Hors nidification', 'Nidification possible', 'Nidification probable', 'Nidification certaine']);
    expect(groups.map((g) => g.items.map((i) => i.code))).toEqual([[0], [1], [2, 3, 4], [5, 6, 7, 8, 9]]);
    expect(groups[3]!.items[0]).toMatchObject({ label: 'Passage de proie', code: 5 });
  });

  it('never prints a bare number', () => {
    expect(breedingText(5)).toBe('Passage de proie · 5');
    expect(breedingText('0')).toBe('Hors période de nidification · 0');
    expect(breedingText(null)).toBe('–');
  });

  it('overrides the server labels of the behaviour list', () => {
    const out = plainReference({ breeding_indices: [{ code: 3, label_fr: 'Alarme' }] });
    expect(out.breeding_indices[0]!.label_fr).toBe("Cris d'alarme, oiseau agité");
  });
});
