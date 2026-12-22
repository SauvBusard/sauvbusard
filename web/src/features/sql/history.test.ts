import { describe, expect, it } from 'vitest';
import { HISTORY_MAX, pushHistory, uuidv7, withoutSaved, withSaved, type HistoryEntry } from './history';

const entry = (sql: string): HistoryEntry => ({ sql, at: '2026-12-21T10:00:00Z', ms: 5, rows: 3 });

describe('pushHistory', () => {
  it('puts the latest first and removes duplicates', () => {
    const list = pushHistory(pushHistory([], entry('SELECT 1')), entry('SELECT 2'));
    expect(pushHistory(list, entry('SELECT 1 ')).map((e) => e.sql.trim())).toEqual(['SELECT 1', 'SELECT 2']);
  });

  it('keeps at most 50 entries', () => {
    let list: HistoryEntry[] = [];
    for (let i = 0; i < 60; i++) list = pushHistory(list, entry(`SELECT ${i}`));
    expect(list).toHaveLength(HISTORY_MAX);
    expect(list[0]!.sql).toBe('SELECT 59');
  });
});

describe('uuidv7', () => {
  it('has version and variant bits and a time prefix', () => {
    const id = uuidv7(1_800_000_000_000, (n) => new Uint8Array(n).fill(255));
    expect(id).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
    expect(id.replace('-', '').slice(0, 12)).toBe((1_800_000_000_000).toString(16).padStart(12, '0'));
  });
});

describe('saved queries', () => {
  const a = { id: 'a', name: 'A', sql: 'select 1', local: true };
  const b = { id: 'b', name: 'B', sql: 'select 2', local: false };
  it('removes one query by id and restores it once', () => {
    expect(withoutSaved([a, b], 'a')).toEqual([b]);
    expect(withSaved([b], a)).toEqual([a, b]);
    expect(withSaved([a, b], a)).toEqual([a, b]);
  });
});
