import { describe, expect, it } from 'vitest';
import { withBom } from './download';

describe('withBom', () => {
  it('prefixes CSV once so spreadsheet tools read accents as UTF-8', () => {
    expect(withBom('a,é\r\n', 'text/csv;charset=utf-8')).toBe('\uFEFFa,é\r\n');
    expect(withBom('\uFEFFa\r\n', 'text/csv')).toBe('\uFEFFa\r\n');
  });
  it('leaves other types alone', () => {
    expect(withBom('{}', 'application/json')).toBe('{}');
  });
});
