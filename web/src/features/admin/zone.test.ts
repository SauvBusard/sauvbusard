import { describe, expect, it } from 'vitest';
import { addPoint, canClose, closeShape, edges, emptyDraft, fromSector, insertPoint, isEmpty, matchesText, movePoint, removePoint, toSource, type Shape } from './zone';

const tri = (): Shape[] => closeShape(addPoint(addPoint(addPoint([], [0, 0]), [1, 0]), [1, 1]));

describe('drawing a zone', () => {
  it('adds points to one open shape then starts a new one after closing', () => {
    let s = addPoint(addPoint([], [0, 0]), [1, 0]);
    expect(s).toHaveLength(1);
    expect(canClose(s)).toBe(false);
    expect(closeShape(s)).toEqual(s);
    s = closeShape(addPoint(s, [1, 1]));
    expect(s[0]!.closed).toBe(true);
    s = addPoint(s, [5, 5]);
    expect(s).toHaveLength(2);
    expect(s[1]!.closed).toBe(false);
  });

  it('inserts a point on an edge, including the closing edge', () => {
    const s = tri();
    const e = edges(s[0]!);
    expect(e).toHaveLength(3);
    expect(e[2]!.mid).toEqual([0.5, 0.5]);
    const next = insertPoint(s, 0, 2, [0.5, 0.5]);
    expect(next[0]!.points).toEqual([[0, 0], [1, 0], [1, 1], [0.5, 0.5]]);
  });

  it('moves a point without touching the others', () => {
    const s = movePoint(tri(), 0, 1, [2, 2]);
    expect(s[0]!.points[1]).toEqual([2, 2]);
    expect(s[0]!.points[0]).toEqual([0, 0]);
  });

  it('removes a point, and the whole shape once a closed shape would have fewer than 3 points', () => {
    const four = insertPoint(tri(), 0, 2, [0.5, 0.5]);
    expect(removePoint(four, 0, 3)[0]!.points).toHaveLength(3);
    expect(removePoint(tri(), 0, 0)).toEqual([]);
    expect(removePoint(addPoint([], [0, 0]), 0, 0)).toEqual([]);
  });

  it('only closed shapes go to the source', () => {
    const draft = { ...emptyDraft(), shapes: addPoint(tri(), [9, 9]) };
    expect(toSource(draft).drawn).toEqual([[[0, 0], [1, 0], [1, 1]]]);
    expect(isEmpty(toSource(emptyDraft()))).toBe(true);
  });
});

describe('reopening a sector', () => {
  it('turns a sector without source into an imported zone', () => {
    const g = { type: 'Polygon' as const, coordinates: [] };
    expect(fromSector(null, g).imported).toBe(g);
  });

  it('restores drawn shapes as closed and the picked lists', () => {
    const d = fromSector({ drawn: [[[0, 0], [1, 0], [1, 1]]], departements: [{ code: '55', name: 'Meuse' }], communes: [], imported: null }, { type: 'Polygon', coordinates: [] });
    expect(d.shapes[0]!.closed).toBe(true);
    expect(d.departements[0]!.name).toBe('Meuse');
  });
});

describe('searching names', () => {
  it('ignores accents and case', () => {
    expect(matchesText('Vandœuvre-lès-Nancy', 'LES')).toBe(true);
    expect(matchesText('Meuse', 'mèu')).toBe(true);
    expect(matchesText('Meuse', 'vosges')).toBe(false);
  });
});
