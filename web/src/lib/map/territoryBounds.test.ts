import { describe, expect, it } from 'vitest';
import { territoryBounds } from './territoryBounds';

describe('territoryBounds', () => {
  it('merges the boxes of the active départements', () => {
    const b = territoryBounds(['54', '55', '88'])!;
    expect(b[0]).toBeLessThan(5);
    expect(b[1]).toBeLessThan(47.9);
    expect(b[2]).toBeGreaterThan(7);
    expect(b[3]).toBeGreaterThan(49.5);
  });
  it('is null without a known département', () => {
    expect(territoryBounds([])).toBeNull();
    expect(territoryBounds(['ZZ'])).toBeNull();
    expect(territoryBounds(null)).toBeNull();
  });
});
