import { describe, expect, it } from 'vitest';
import { decodeQuery, encodeQuery } from './share';

describe('share', () => {
  it('round-trips a query with special characters', () => {
    const sql = "SELECT 'é', count(*) FROM nests WHERE a = 1 AND b # 2";
    expect(decodeQuery(encodeQuery(sql))).toBe(sql);
  });

  it('returns null without q', () => {
    expect(decodeQuery('')).toBeNull();
    expect(decodeQuery('#other=1')).toBeNull();
  });

  it('returns null for malformed encoding', () => {
    expect(decodeQuery('#q=%E0%A4%A')).toBeNull();
  });
});
