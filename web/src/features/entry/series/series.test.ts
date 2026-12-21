import { describe, expect, it } from 'vitest';
import { TAG_STATUS, TAG_STATUS_HELP } from '../../../lib/table/tagstatus';
import {
  applyFix,
  applyResults,
  buildOperations,
  canonicalCell,
  chunk,
  fieldForHeader,
  importRows,
  mapResult,
  newRow,
  parseDate,
  parseTime,
  parseTsv,
  planImport,
  proposeFixes,
  resolveListValue,
  rowsWithoutPosition,
  summarize,
  templateCsv,
  validateRow,
  type SeriesRef,
} from './series';

export const SERIE_TSV = [
  'Date\tHeure\tLatitude\tLongitude\tEspèce\tSexe\tIndice\tMarquage\tMarque\tEffectif\tNotes',
  '14/06/2026\t09:32\t48,68000\t5,89000\tBusard cendré\tMâle\t5\tLu\tr12\t3\tChasse au-dessus du colza',
  '14/06/2026\t10:05\t48.69120\t5.90310\tBusard Saint-Martin\tFemelle\t2\tNon défini\t\t1\t',
  '14/06/2026\t\t48.7\t5.9\tBusard cendré\tFemelle\t2\t\t\t1\t',
  '15/06/2026\t07:15\t48.71\t5.91\tBSM\tFemelle\t3\t\t\t2\tPassage de proie',
  '15/06/2026\t08h40\t48.72\t5.92\tBusard des roseaux\tMâle\t1\t\t\t1\t',
].join('\n');

const ref: SeriesRef = {
  species: [
    { code: 'pygargus', label_fr: 'Busard cendré', national_code: 'CP', map_abbr: 'BC', scientific_name: 'Circus pygargus' },
    { code: 'cyaneus', label_fr: 'Busard Saint-Martin', national_code: 'CC', map_abbr: 'BSM', scientific_name: 'Circus cyaneus' },
    { code: 'aeruginosus', label_fr: 'Busard des roseaux', national_code: 'CA', map_abbr: 'BDR', scientific_name: 'Circus aeruginosus' },
    { code: 'unknown', label_fr: 'Busard indéterminé', national_code: null, map_abbr: 'B?', scientific_name: 'Circus sp.' },
  ],
  sexes: [
    { code: 'male', label_fr: 'Mâle' },
    { code: 'female', label_fr: 'Femelle' },
    { code: 'pair', label_fr: 'Couple' },
    { code: 'unknown', label_fr: 'Indéterminé' },
  ],
  tag_statuses: [
    { code: 'no', label_fr: 'Non marqué' },
    { code: 'unread', label_fr: 'Marque non lue' },
    { code: 'read', label_fr: 'Marque lue' },
    { code: 'undefined', label_fr: 'Indéterminé' },
  ],
  breeding_indices: [],
};

const NOW = new Date(2026, 5, 15, 12, 0).getTime();

describe('parseTsv', () => {
  it('handles CRLF, quotes, embedded tabs and newlines', () => {
    expect(parseTsv('a\tb\r\n"x\ty"\t"l1\nl2"\r\n')).toEqual([
      ['a', 'b'],
      ['x\ty', 'l1\nl2'],
    ]);
  });
  it('unescapes doubled quotes and drops trailing empty lines', () => {
    expect(parseTsv('"dit ""oui"""\tz\n\n\n')).toEqual([['dit "oui"', 'z']]);
  });
  it('falls back to semicolons for CSV templates', () => {
    expect(parseTsv('\uFEFFa;b\r\n1;2')).toEqual([
      ['a', 'b'],
      ['1', '2'],
    ]);
  });
  it('keeps empty cells', () => {
    expect(parseTsv('a\t\tc')).toEqual([['a', '', 'c']]);
  });
});

describe('headers', () => {
  it('recognises labels, codes and accents', () => {
    expect(fieldForHeader('Espèce')).toBe('species');
    expect(fieldForHeader('ESPECE')).toBe('species');
    expect(fieldForHeader('breeding_index')).toBe('breeding_index');
    expect(fieldForHeader('Sexe/âge')).toBe('sex');
    expect(fieldForHeader('Marque alaire')).toBe('wing_tag_code');
    expect(fieldForHeader('inconnu')).toBeNull();
  });
  it('plans a complete import from a header row', () => {
    const plan = planImport(parseTsv(SERIE_TSV))!;
    expect(plan.hasHeader).toBe(true);
    expect(plan.complete).toBe(true);
    expect(plan.data).toHaveLength(5);
    expect(plan.columns[4]).toBe('species');
  });
  it('flags unknown columns and duplicates as incomplete', () => {
    const plan = planImport(parseTsv('Date\tHeure\tTruc\n14/06/2026\t09:00\tx'))!;
    expect(plan.hasHeader).toBe(true);
    expect(plan.complete).toBe(false);
    expect(plan.columns).toEqual(['date', 'time', null]);
    expect(planImport(parseTsv('Date\tDate\n1\t2'))!.complete).toBe(false);
  });
  it('guesses by position without header', () => {
    const plan = planImport(parseTsv('14/06/2026\t09:32\t48.6\t5.8'))!;
    expect(plan.hasHeader).toBe(false);
    expect(plan.complete).toBe(false);
    expect(plan.columns.slice(0, 4)).toEqual(['date', 'time', 'lat', 'lon']);
    expect(plan.data).toHaveLength(1);
  });
});

describe('value parsing', () => {
  it('parses dates', () => {
    expect(parseDate('14/06/2026')).toBe('2026-06-14');
    expect(parseDate('4.6.26')).toBe('2026-06-04');
    expect(parseDate('2026-06-14')).toBe('2026-06-14');
    expect(parseDate('31/02/2026')).toBeNull();
    expect(parseDate('hier')).toBeNull();
  });
  it('parses times', () => {
    expect(parseTime('9:32')).toBe('09:32');
    expect(parseTime('09h32')).toBe('09:32');
    expect(parseTime('9h')).toBe('09:00');
    expect(parseTime('24:00')).toBeNull();
    expect(parseTime('')).toBeNull();
  });
  it('canonicalises pasted cells', () => {
    expect(canonicalCell('lat', '48,68', ref)).toBe('48.68');
    expect(canonicalCell('species', 'busard cendre', ref)).toBe('Busard cendré');
    expect(canonicalCell('species', 'BSM', ref)).toBe('BSM');
    expect(canonicalCell('breeding_index', '5 – Passage de proie', ref)).toBe('5');
    expect(canonicalCell('sex', 'female', ref)).toBe('Femelle');
  });
});

describe('import and validation', () => {
  const rows = importRows(planImport(parseTsv(SERIE_TSV))!, ref);
  const validations = rows.map((r) => validateRow(r, ref, NOW));

  it('imports five rows and keeps canonical values', () => {
    expect(rows).toHaveLength(5);
    expect(rows[0]!.cells.date).toBe('14/06/2026');
    expect(rows[0]!.cells.lat).toBe('48.68');
    expect(rows[0]!.cells.species).toBe('Busard cendré');
    expect(rows[4]!.cells.time).toBe('08:40');
  });

  it('finds 3 valid and 2 invalid rows', () => {
    const summary = summarize(rows, validations);
    expect(summary.total).toBe(5);
    expect(summary.valid).toBe(3);
    expect(summary.invalid).toBe(2);
    expect(validations[2]!.errors.time).toBe('Heure obligatoire');
    expect(validations[3]!.errors.species).toBe('Espèce « BSM » : choisir parmi la liste ([BSM→cyaneus])');
    expect(summary.messages[0]).toContain('Ligne 3 : Heure obligatoire');
  });

  it('builds the contract record and forces the wing tag only when read', () => {
    const r = validations[0]!.record!;
    expect(r).toMatchObject({ species: 'pygargus', sex: 'male', breeding_index: 5, tag_status: 'read', wing_tag_code: 'R12', count: 3, lat: 48.68, lon: 5.89, location_source: 'map', ring_number: null, melanistic: false, nest_id: null, deleted_at: null });
    expect(new Date(r.observed_at).getTime()).toBe(new Date(2026, 5, 14, 9, 32).getTime());
    const other = newRow({ ...rows[0]!.cells, tag_status: 'Marque non lue' });
    expect(validateRow(other, ref, NOW).record!.wing_tag_code).toBeNull();
  });

  it('accepts official tag status labels, codes and the short forms of the help, ignoring case and accents', () => {
    const codeOf = (raw: string) => validateRow(newRow({ date: '2026-06-14', time: '10:00', lat: '48', lon: '5', tag_status: raw }), ref, NOW).record?.tag_status;
    const cases: [string, string][] = [
      ['Non marqué', 'no'], ['NON MARQUE', 'no'], ['Non', 'no'], ['no', 'no'],
      ['Marque non lue', 'unread'], ['Non lu', 'unread'], ['non lue', 'unread'], ['unread', 'unread'],
      ['Marque lue', 'read'], ['Lu', 'read'], ['lu', 'read'], ['LUE', 'read'], ['read', 'read'],
      ['Indéterminé', 'undefined'], ['indetermine', 'undefined'], ['Non défini', 'undefined'], ['non defini', 'undefined'], ['undefined', 'undefined'],
    ];
    for (const [raw, code] of cases) expect(codeOf(raw), raw).toBe(code);
    expect(codeOf('peut-être')).toBeUndefined();
  });

  it('advertises in the help only values the parser accepts', () => {
    for (const s of TAG_STATUS) {
      expect(TAG_STATUS_HELP).toContain(s.label);
      for (const raw of [s.label, s.code, ...s.short]) expect(resolveListValue('tag_status', raw, ref), raw).toBe(s.code);
    }
  });

  it('applies defaults to blank list cells', () => {
    const r = validateRow(newRow({ date: '2026-06-14', time: '10:00', lat: '48', lon: '5' }), ref, NOW).record!;
    expect(r).toMatchObject({ species: 'unknown', sex: 'unknown', tag_status: 'undefined', breeding_index: 1, count: 1, notes: '' });
  });

  it('rejects out-of-range, future and malformed values', () => {
    const bad = newRow({ date: '2026-06-16', time: '10:00', lat: '95', lon: 'x', count: '0', breeding_index: 'a', notes: 'n'.repeat(2001) });
    const v = validateRow(bad, ref, NOW);
    expect(v.record).toBeNull();
    expect(v.errors.time).toBe('Date et heure dans le futur');
    expect(v.errors.lat).toContain('Latitude invalide');
    expect(v.errors.lon).toContain('Longitude invalide');
    expect(v.errors.count).toContain('1 à 999');
    expect(v.errors.breeding_index).toContain('0 à 9');
    expect(v.errors.notes).toContain('2 000');
    expect(validateRow(newRow({ date: '2026-06-15', time: '12:04', lat: '1', lon: '1' }), ref, NOW).record).not.toBeNull();
  });

  it('proposes one bulk fix per distinct unknown value and applies it', () => {
    const fixes = proposeFixes(rows, ref);
    expect(fixes).toEqual([{ field: 'species', from: 'BSM', to: 'cyaneus', toLabel: 'Busard Saint-Martin', rows: 1 }]);
    const fixed = applyFix(rows, fixes[0]!);
    expect(fixed[3]!.cells.species).toBe('Busard Saint-Martin');
    expect(fixed[4]!.cells.species).toBe('Busard des roseaux');
    expect(fixed[0]!.cells.species).toBe('Busard cendré');
    expect(proposeFixes(fixed, ref)).toEqual([]);
  });

  it('suggests close misspellings and Saint-Martin shortcuts only when unambiguous', () => {
    const r = [newRow({ species: 'busard st martin' }), newRow({ species: 'Busrad cendre' }), newRow({ species: 'zzz' })];
    const fixes = proposeFixes(r, ref);
    expect(fixes.map((f) => f.to)).toEqual(['cyaneus', 'pygargus']);
  });
});

describe('batch', () => {
  it('chunks at 200 and builds create operations', () => {
    expect(chunk(Array.from({ length: 450 }, (_, i) => i)).map((c) => c.length)).toEqual([200, 200, 50]);
    const rec = validateRow(newRow({ date: '2026-06-14', time: '10:00', lat: '48', lon: '5' }), ref, NOW).record!;
    expect(buildOperations([rec])[0]).toMatchObject({ op: 'create', type: 'observation', id: rec.id });
  });

  it('maps server errors to cells and removes created rows', () => {
    const a = newRow({ date: '2026-06-14' });
    const b = newRow({ date: '2026-06-15' });
    const c = newRow({ date: '2026-06-16' });
    const { rows, created } = applyResults([a, b, c], [
      { index: 0, id: a.id, status: 'applied' },
      { index: 1, id: b.id, status: 'invalid', error: { errors: [{ field: 'observed_at', message: 'Date trop ancienne' }, { field: 'photos', message: 'autre' }] } },
      { index: 2, id: c.id, status: 'forbidden' },
    ]);
    expect(created).toBe(1);
    expect(rows).toHaveLength(2);
    expect(rows[0]!.serverErrors.date).toBe('Date trop ancienne');
    expect(rows[0]!.rowError).toBe('autre');
    expect(rows[1]!.rowError).toBe('Refusé : droits insuffisants.');
    expect(mapResult({ index: 0, id: 'x', status: 'invalid', error: { detail: 'boum' } }).rowError).toBe('boum');
  });

  it('counts a server-refused row as invalid in the summary', () => {
    const row = { ...newRow({ date: '2026-06-14', time: '10:00', lat: '48', lon: '5' }), rowError: 'Refusé' };
    const s = summarize([row], [validateRow(row, ref, NOW)]);
    expect(s.valid).toBe(0);
    expect(s.messages[0]).toBe('Ligne 1 : Refusé');
  });
});

describe('misc', () => {
  it('finds rows to place on the map', () => {
    const rows = [newRow({ date: '2026-06-14' }), newRow({ date: '2026-06-14', lat: '1', lon: '2' }), newRow()];
    expect(rowsWithoutPosition(rows)).toEqual([0]);
  });
  it('produces a template whose header round-trips', () => {
    const plan = planImport(parseTsv(templateCsv()))!;
    expect(plan.complete).toBe(true);
    const rows = importRows(plan, ref);
    expect(rows).toHaveLength(1);
    expect(validateRow(rows[0]!, ref, NOW + 365 * 86_400_000).record).not.toBeNull();
  });
});
