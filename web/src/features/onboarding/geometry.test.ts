import { describe, expect, it } from 'vitest';
import { cutoutPath, intersect, lerpBox, needsScroll, padBox, place, radiusOf, visibleBox } from './geometry';

const view = { w: 1440, h: 900 };
const opts = { gap: 14, margin: 12, arrowInset: 18 };
const overlaps = (a: { x: number; y: number; w: number; h: number }, b: { x: number; y: number; w: number; h: number }) => intersect(a, b) !== null;

describe('découpe', () => {
  it('suit le rayon de l’élément, agrandi de la marge, borné par la taille', () => {
    expect(radiusOf('4px', 6, { w: 100, h: 40 })).toBe(10);
    expect(radiusOf('999px', 6, { w: 100, h: 40 })).toBe(20);
    expect(radiusOf('', 6, { w: 100, h: 40 })).toBe(6);
  });

  it('dessine le cadre puis le trou arrondi (règle evenodd)', () => {
    const d = cutoutPath(view, { x: 10, y: 20, w: 100, h: 40 }, 8);
    expect(d.startsWith('M0 0H1440V900H0Z')).toBe(true);
    expect(d).toContain('M18 20H102A8 8 0 0 1 110 28');
    expect(cutoutPath(view, null, 8)).toBe('M0 0H1440V900H0Z');
  });

  it('rogne la cible par la fenêtre et ses conteneurs défilants', () => {
    const rect = { x: 100, y: 800, w: 200, h: 200 };
    const visible = visibleBox(rect, [{ x: 0, y: 48, w: 1440, h: 800 }], view);
    expect(visible).toEqual({ x: 100, y: 800, w: 200, h: 48 });
    expect(needsScroll(rect, visible, view)).toBe(true);
    expect(needsScroll({ x: 0, y: 0, w: 10, h: 10 }, { x: 0, y: 0, w: 10, h: 10 }, view)).toBe(false);
    expect(visibleBox({ x: 0, y: 2000, w: 10, h: 10 }, [], view)).toBeNull();
  });

  it('padBox et lerpBox', () => {
    expect(padBox({ x: 10, y: 10, w: 10, h: 10 }, 6)).toEqual({ x: 4, y: 4, w: 22, h: 22 });
    expect(lerpBox({ x: 0, y: 0, w: 0, h: 0 }, { x: 100, y: 0, w: 0, h: 0 }, 1).x).toBe(100);
    expect(lerpBox({ x: 0, y: 0, w: 0, h: 0 }, { x: 100, y: 0, w: 0, h: 0 }, 0).x).toBe(0);
  });
});

describe('placement de la bulle', () => {
  const pop = { w: 360, h: 180 };

  it('respecte la préférence quand la place suffit, sans recouvrir la cible, flèche pointée sur son centre', () => {
    const hole = { x: 600, y: 100, w: 200, h: 40 };
    const p = place(hole, pop, view, opts);
    expect(p.side).toBe('bottom');
    expect(p.y).toBe(154);
    expect(p.x + (p.arrow ?? 0)).toBe(700);
    expect(overlaps({ x: p.x, y: p.y, ...pop }, hole)).toBe(false);
    expect(place(hole, pop, view, { ...opts, prefer: ['right'] }).side).toBe('right');
  });

  it('bascule quand la place manque et reste dans la fenêtre', () => {
    const bottom = place({ x: 1300, y: 820, w: 120, h: 32 }, pop, view, opts);
    expect(bottom.side).toBe('top');
    expect(bottom.x + pop.w).toBeLessThanOrEqual(view.w - 12);
    expect(bottom.overlap).toBe(false);
    const sidebar = place({ x: 0, y: 0, w: 232, h: 900 }, pop, view, { ...opts, prefer: ['right'] });
    expect(sidebar.side).toBe('right');
    expect(sidebar.x).toBe(246);
  });

  it('borne la flèche quand la bulle est poussée contre un bord', () => {
    const p = place({ x: 4, y: 860, w: 40, h: 32 }, pop, view, { ...opts, prefer: ['right'] });
    expect(p.side).toBe('right');
    expect(p.arrow).toBeLessThanOrEqual(pop.h - 18);
    expect(p.arrow).toBeGreaterThanOrEqual(18);
  });

  it('centre la bulle sans cible et signale une cible trop grande pour l’éviter', () => {
    expect(place(null, pop, view, opts)).toEqual({ x: 540, y: 360, side: 'center', arrow: null, overlap: false });
    expect(place({ x: 0, y: 0, w: 1440, h: 900 }, pop, view, opts).overlap).toBe(true);
  });

  it('tient à 720 px de large (zoom 200 %)', () => {
    const small = { w: 720, h: 450 };
    const p = place({ x: 20, y: 60, w: 680, h: 40 }, { w: 352, h: 200 }, small, opts);
    expect(p.side).toBe('bottom');
    expect(p.x).toBeGreaterThanOrEqual(12);
    expect(p.x + 352).toBeLessThanOrEqual(708);
  });
});
