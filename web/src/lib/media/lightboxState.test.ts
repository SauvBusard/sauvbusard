import { describe, expect, it } from 'vitest';
import { clampPan, clampZoom, formatDuration, removeItem, stepIndex, stepZoom, wrapIndex } from './lightboxState';

describe('lightbox state', () => {
  it('clamps zoom', () => {
    expect(clampZoom(0.2)).toBe(1);
    expect(clampZoom(99)).toBe(6);
    expect(stepZoom(1, -1)).toBe(1);
    expect(stepZoom(1, 1)).toBeGreaterThan(1);
  });
  it('bounds and wraps indexes', () => {
    expect(stepIndex(0, 5, -1)).toBe(0);
    expect(stepIndex(4, 5, 1)).toBe(4);
    expect(stepIndex(1, 5, 1)).toBe(2);
    expect(wrapIndex(-1, 5)).toBe(4);
    expect(wrapIndex(5, 5)).toBe(0);
  });
  it('limits pan to the zoomed overflow', () => {
    expect(clampPan(500, 1, 800)).toBe(0);
    expect(clampPan(500, 2, 800)).toBe(400);
    expect(clampPan(-500, 2, 800)).toBe(-400);
  });
  it('removes an item and keeps the index valid', () => {
    const items = [{ id: 'a' }, { id: 'b' }, { id: 'c' }];
    expect(removeItem(items, 1, 'b')).toEqual({ items: [{ id: 'a' }, { id: 'c' }], index: 1 });
    expect(removeItem(items, 2, 'c').index).toBe(1);
    expect(removeItem(items, 2, 'a').index).toBe(1);
    expect(removeItem([{ id: 'a' }], 0, 'a')).toEqual({ items: [], index: 0 });
  });
  it('formats durations', () => {
    expect(formatDuration(30000)).toBe('0:30');
    expect(formatDuration(75000)).toBe('1:15');
    expect(formatDuration(null)).toBeNull();
  });
});
