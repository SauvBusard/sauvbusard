import { describe, expect, it } from 'vitest';
import { apply, clampPan, FIT, stepZoom, viewerKey, zoomLabel, ZOOM_STEPS } from './viewerState';

const key = (k: string, over = {}) => ({ key: k, ctrlKey: false, metaKey: false, altKey: false, ...over });

describe('zoom', () => {
  it('walks through the steps 1, 1.5, 2, 3, 4 and stops at the ends', () => {
    expect([...ZOOM_STEPS]).toEqual([1, 1.5, 2, 3, 4]);
    let s = { ...FIT };
    const seen = [s.zoom];
    for (let i = 0; i < 6; i++) {
      s = apply(s, 'zoom_in');
      seen.push(s.zoom);
    }
    expect(seen).toEqual([1, 1.5, 2, 3, 4, 4, 4]);
    for (let i = 0; i < 6; i++) s = apply(s, 'zoom_out');
    expect(s.zoom).toBe(1);
  });

  it('snaps to a step from an arbitrary value', () => {
    expect(stepZoom(1.2, 1)).toBe(1.5);
    expect(stepZoom(1.2, -1)).toBe(1);
  });

  it('recentres when back at fit size', () => {
    const s = apply({ zoom: 1.5, turns: 0, panX: 30, panY: -20 }, 'zoom_out');
    expect(s).toMatchObject({ zoom: 1, panX: 0, panY: 0 });
  });

  it('announces the zoom in percent', () => {
    expect(zoomLabel(2)).toBe('Zoom 200 %');
    expect(zoomLabel(1.5)).toBe('Zoom 150 %');
  });
});

describe('rotation and fit', () => {
  it('rotates a quarter turn at a time, display only', () => {
    let s = { ...FIT };
    const turns = [];
    for (let i = 0; i < 5; i++) {
      s = apply(s, 'rotate');
      turns.push(s.turns);
    }
    expect(turns).toEqual([1, 2, 3, 0, 1]);
  });

  it('fit resets zoom and pan but keeps the rotation', () => {
    expect(apply({ zoom: 3, turns: 2, panX: 10, panY: 10 }, 'fit')).toEqual({ zoom: 1, turns: 2, panX: 0, panY: 0 });
  });
});

describe('keyboard', () => {
  it('maps + - 0 t', () => {
    expect(viewerKey(key('+'))).toBe('zoom_in');
    expect(viewerKey(key('-'))).toBe('zoom_out');
    expect(viewerKey(key('0'))).toBe('fit');
    expect(viewerKey(key('t'))).toBe('rotate');
  });

  it('ignores modified and other keys', () => {
    expect(viewerKey(key('+', { ctrlKey: true }))).toBeNull();
    expect(viewerKey(key('a'))).toBeNull();
    expect(viewerKey(key('Escape'))).toBeNull();
  });
});

describe('pan', () => {
  it('cannot move at fit size and is bounded when zoomed', () => {
    expect(clampPan(50, 1, 800)).toBe(0);
    expect(clampPan(900, 2, 800)).toBe(400);
    expect(clampPan(-900, 2, 800)).toBe(-400);
  });
});
