import { describe, expect, it } from 'vitest';
import { conflictFormat, conflictLabels } from './conflict';
import type { ColumnDef } from './types';

const columns = [
  {
    key: 'sex',
    label: 'Sexe',
    editor: { kind: 'select', field: 'sex', canEdit: () => true, options: () => [{ value: 'female', label: 'Femelle' }] },
  },
  { key: 'count', label: 'Effectif', editor: { kind: 'integer', field: 'count', canEdit: () => true } },
  { key: 'plain', label: 'Autre' },
] as unknown as ColumnDef<unknown>[];

describe('conflict helpers', () => {
  it('labels editable fields in French', () => {
    expect(conflictLabels(columns)).toEqual({ sex: 'Sexe', count: 'Effectif' });
  });
  it('shows option labels and keeps other values', () => {
    const format = conflictFormat(columns);
    expect(format('sex', 'female')).toBe('Femelle');
    expect(format('sex', null)).toBeNull();
    expect(format('count', 4)).toBe(4);
  });
});
