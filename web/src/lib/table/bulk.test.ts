import { describe, expect, it } from 'vitest';
import { BATCH_FIELDS, chunk, commonTransitions, fieldChangeOps, parseValue, previewText, summarise, transitionOps, trashOps, undoFieldChange, undoTransition, restoreOps, restoreHint, trashedLabel, type BulkRow } from './bulk';

const row = (id: string, extra: Record<string, unknown> = {}): BulkRow => ({
  id,
  updated_at: `2026-06-15T10:00:0${id}Z`,
  author_id: 'a',
  sector_id: null,
  ...extra,
});

describe('bulk operations', () => {
  it('chunks by 200', () => {
    expect(chunk(Array.from({ length: 450 }, (_, i) => i)).map((c) => c.length)).toEqual([200, 200, 50]);
  });
  it('builds trash and restore ops', () => {
    expect(trashOps('nest', ['1'])).toEqual([{ op: 'delete', type: 'nest', id: '1' }]);
    expect(restoreOps('observation', ['1'])[0]?.op).toBe('restore');
  });
  it('uses updated_at as if_match for field changes', () => {
    const ops = fieldChangeOps('observation', [row('1'), row('2')], 'sex', 'female');
    expect(ops[1]).toEqual({ op: 'update', type: 'observation', id: '2', if_match: '2026-06-15T10:00:02Z', changes: { sex: 'female' } });
  });
  it('builds transitions with note', () => {
    expect(transitionOps(['1'], 'failed', 'prédation')[0]).toMatchObject({ op: 'transition', to_status: 'failed', note: 'prédation' });
    expect(transitionOps(['1'], 'fledged', '')[0]?.note).toBeNull();
  });
  it('undoes a field change with the new version and the old value', () => {
    const rows = [row('1', { sex: 'male' }), row('2', { sex: 'male' })];
    const undo = undoFieldChange('observation', rows, 'sex', [
      { index: 0, id: '1', status: 'applied', record: { updated_at: 'N1' } },
      { index: 1, id: '2', status: 'stale' },
    ]);
    expect(undo).toEqual([{ op: 'update', type: 'observation', id: '1', if_match: 'N1', changes: { sex: 'male' } }]);
  });
  it('summarises failures', () => {
    expect(summarise([{ index: 0, id: '1', status: 'applied' }, { index: 1, id: '2', status: 'stale' }])).toEqual({ ok: 1, failures: [{ id: '2', status: 'stale', code: 'stale' }] });
  });
  it('previews with one or several origin values', () => {
    const sex = BATCH_FIELDS.observations.find((f) => f.key === 'melanistic')!;
    expect(previewText('observations', [row('1', { melanistic: false }), row('2', { melanistic: false })], sex, true)).toBe('2 observations passeront de Non à Oui');
    expect(previewText('observations', [row('1', { melanistic: false }), row('2', { melanistic: true })], sex, true)).toBe('2 observations passeront de 2 valeurs différentes à Oui');
  });
  it('validates integers', () => {
    const count = BATCH_FIELDS.observations.find((f) => f.key === 'count')!;
    expect(parseValue(count, '0').error).not.toBeNull();
    expect(parseValue(count, '1000').error).not.toBeNull();
    expect(parseValue(count, '4')).toEqual({ value: 4, error: null });
  });
  it('intersects transitions', () => {
    expect(commonTransitions([['a', 'b'], ['b', 'c']])).toEqual(['b']);
    expect(commonTransitions([])).toEqual([]);
  });
});

describe('transition undo', () => {
  it('goes back to the previous status of applied nests only', () => {
    const rows = [row('1', { status: 'located' }), row('2', { status: 'marked' })];
    const results = [
      { index: 0, id: '1', status: 'applied' as const },
      { index: 1, id: '2', status: 'forbidden' as const },
    ];
    expect(undoTransition(rows, results)).toEqual([{ op: 'transition', type: 'nest', id: '1', to_status: 'located', note: null }]);
  });
  it('names the editable nest and observation fields in plain French', () => {
    expect(BATCH_FIELDS.nests.map((f) => f.label)).toEqual(['Type de culture', 'Méthode de protection', 'Accord de l’agriculteur', 'Jalons posés']);
    expect(BATCH_FIELDS.observations.find((f) => f.key === 'melanistic')?.label).toBe('Plumage sombre (mélanique)');
  });

  it('agrees the trash wording with the count and gender', () => {
    expect(restoreHint('observations', 1)).toBe('la restaurer');
    expect(restoreHint('nests', 1)).toBe('le restaurer');
    expect(restoreHint('nests', 2)).toBe('les restaurer');
    expect(trashedLabel('observations', 1)).toBe('mise à la corbeille');
    expect(trashedLabel('observations', 3)).toBe('mises à la corbeille');
    expect(trashedLabel('nests', 1)).toBe('mis à la corbeille');
  });
});
