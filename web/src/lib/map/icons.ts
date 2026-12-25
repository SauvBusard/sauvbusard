import type { Theme } from './palette';
import { BADGE, CHIP, DOT, GLYPH_ORIGIN, GLYPH_SCALE, MARKER_BOX, STRIKE, nestMarker, observationMarker, type Marker } from './pictos';

const RATIO = 2;
const FONT = '"IBM Plex Sans Variable", system-ui, sans-serif';

function canvas(w: number, h: number): [HTMLCanvasElement, CanvasRenderingContext2D] {
  const c = document.createElement('canvas');
  c.width = w * RATIO;
  c.height = h * RATIO;
  const ctx = c.getContext('2d')!;
  ctx.scale(RATIO, RATIO);
  return [c, ctx];
}

function pixels(c: HTMLCanvasElement): ImageData {
  return c.getContext('2d')!.getImageData(0, 0, c.width, c.height);
}

export const IMAGE_OPTIONS = { pixelRatio: RATIO };

export function markerIcon(m: Marker): ImageData {
  const [c, ctx] = canvas(MARKER_BOX, MARKER_BOX);
  const ctr = BADGE.c;
  const o = ctr - BADGE.side / 2;
  const outline = (grow: number) => {
    ctx.beginPath();
    if (m.badge === 'circle') ctx.arc(ctr, ctr, BADGE.r + grow, 0, Math.PI * 2);
    else ctx.roundRect(o - grow, o - grow, BADGE.side + grow * 2, BADGE.side + grow * 2, BADGE.radius + grow);
  };
  outline(1.6);
  ctx.fillStyle = m.halo;
  ctx.fill();
  outline(0);
  ctx.fillStyle = m.fill;
  ctx.fill();
  if (m.strokeWidth) {
    ctx.strokeStyle = m.stroke;
    ctx.lineWidth = m.strokeWidth;
    if (m.dash) ctx.setLineDash(m.dash);
    ctx.stroke();
    ctx.setLineDash([]);
  }
  ctx.save();
  ctx.translate(GLYPH_ORIGIN, GLYPH_ORIGIN);
  ctx.scale(GLYPH_SCALE, GLYPH_SCALE);
  ctx.fillStyle = m.glyph;
  for (const d of m.shapes.solid) ctx.fill(new Path2D(d));
  ctx.lineCap = 'round';
  for (const cut of m.shapes.cuts) {
    const p = new Path2D(cut.d);
    if (cut.w) {
      ctx.strokeStyle = m.cut;
      ctx.lineWidth = cut.w;
      ctx.stroke(p);
    } else {
      ctx.fillStyle = m.cut;
      ctx.fill(p);
    }
  }
  ctx.restore();
  if (m.strike) {
    ctx.strokeStyle = m.strike;
    ctx.lineWidth = 2.4;
    ctx.lineCap = 'round';
    ctx.stroke(new Path2D(STRIKE));
  }
  if (m.dot) {
    ctx.beginPath();
    ctx.arc(DOT.x, DOT.y, DOT.r, 0, Math.PI * 2);
    ctx.fillStyle = m.dot;
    ctx.fill();
  }
  if (m.letter) {
    ctx.beginPath();
    ctx.arc(CHIP.x, CHIP.y, CHIP.r, 0, Math.PI * 2);
    ctx.fillStyle = m.halo;
    ctx.fill();
    ctx.strokeStyle = m.letter.color;
    ctx.lineWidth = 1.2;
    ctx.stroke();
    ctx.font = `700 9px ${FONT}`;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillStyle = m.letter.color;
    ctx.fillText(m.letter.text, CHIP.x, CHIP.y + 0.4);
  }
  return pixels(c);
}

export function textIcon(text: string, options: { color: string; halo?: string; pill?: string; size?: number }): ImageData {
  const fontSize = options.size ?? 12;
  const probe = document.createElement('canvas').getContext('2d')!;
  probe.font = `600 ${fontSize}px ${FONT}`;
  const textW = Math.ceil(probe.measureText(text).width);
  const padX = options.pill ? 6 : 3;
  const w = textW + padX * 2;
  const h = fontSize + (options.pill ? 8 : 6);
  const [c, ctx] = canvas(w, h);
  if (options.pill) {
    ctx.beginPath();
    ctx.roundRect(0.5, 0.5, w - 1, h - 1, h / 2);
    ctx.fillStyle = options.pill;
    ctx.fill();
  }
  ctx.font = `600 ${fontSize}px ${FONT}`;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  if (options.halo) {
    ctx.lineWidth = 3;
    ctx.lineJoin = 'round';
    ctx.strokeStyle = options.halo;
    ctx.strokeText(text, w / 2, h / 2 + 0.5);
  }
  ctx.fillStyle = options.color;
  ctx.fillText(text, w / 2, h / 2 + 0.5);
  return pixels(c);
}

export function resolveMissing(id: string): ImageData | null {
  const [kind, a, b] = id.split('|');
  if (kind === 'name') {
    const theme = id.slice(id.lastIndexOf('|') + 1);
    const text = id.slice(5, id.lastIndexOf('|'));
    if (!text || (theme !== 'light' && theme !== 'dark')) return null;
    return textIcon(text, { color: theme === 'light' ? '#0F1A21' : '#F3EEDC', halo: theme === 'light' ? 'rgba(255,255,255,0.92)' : 'rgba(15,26,33,0.92)', size: 12 });
  }
  if (kind === 'nest' && a && (b === 'light' || b === 'dark')) return markerIcon(nestMarker(a, b));
  if (kind === 'obs' && a && (b === 'light' || b === 'dark')) return markerIcon(observationMarker(a, b));
  if (kind === 'count' && a && (b === 'light' || b === 'dark')) {
    return textIcon(a, { color: b === 'light' ? '#ffffff' : '#0F1A21', size: 14 });
  }
  return null;
}
