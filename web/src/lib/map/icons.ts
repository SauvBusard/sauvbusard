import type { Theme } from './palette';
import { BIRD_OUTLINE, BIRD_SHADOW_DY, BIRD_TRANSFORM, CHIP, CHIP_TEXT, CUP_SHADOW, CUP_TRANSFORM, CUP_WEAVE, CUP_WHITE, EGG_ICON, MARKER_BOX, NEST_PATHS, nestMarker, observationMarker, type Marker } from './pictos';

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

function drawCup(ctx: CanvasRenderingContext2D, m: Marker): void {
  const cup = new Path2D(NEST_PATHS.cup);
  const egg = new Path2D(NEST_PATHS.egg);
  const twigs = new Path2D(NEST_PATHS.twigs);
  const weave = new Path2D(NEST_PATHS.weave);
  const e = m.egg!;
  const line = (p: Path2D, c: string, w: number) => {
    ctx.strokeStyle = c;
    ctx.lineWidth = w;
    ctx.stroke(p);
  };
  ctx.save();
  ctx.translate(CUP_TRANSFORM.x, CUP_TRANSFORM.y);
  ctx.scale(CUP_TRANSFORM.scale, CUP_TRANSFORM.scale);
  ctx.lineCap = 'round';
  ctx.lineJoin = 'round';
  ctx.save();
  ctx.translate(0, 1.5);
  line(cup, CUP_SHADOW, 3.2);
  ctx.restore();
  line(egg, CUP_WHITE, 3.2);
  line(cup, CUP_WHITE, 3.2);
  line(twigs, CUP_WHITE, 4.6);
  ctx.fillStyle = e.fill;
  ctx.fill(egg);
  if (e.dash) ctx.setLineDash(e.dash);
  line(egg, e.stroke, 1.2);
  ctx.setLineDash([]);
  ctx.save();
  ctx.translate(EGG_ICON.x, EGG_ICON.y);
  ctx.scale(EGG_ICON.scale, EGG_ICON.scale);
  ctx.fillStyle = e.glyph;
  ctx.fill(new Path2D(m.egg!.icon));
  ctx.restore();
  line(twigs, m.color, 1.8);
  ctx.fillStyle = m.color;
  ctx.fill(cup);
  line(weave, CUP_WEAVE, 1.1);
  ctx.restore();
}

function drawBird(ctx: CanvasRenderingContext2D, m: Marker): void {
  const path = new Path2D(m.bird!);
  ctx.save();
  ctx.translate(BIRD_TRANSFORM.x, BIRD_TRANSFORM.y);
  ctx.scale(BIRD_TRANSFORM.scale, BIRD_TRANSFORM.scale);
  ctx.lineJoin = 'round';
  ctx.lineWidth = BIRD_OUTLINE;
  ctx.save();
  ctx.translate(0, BIRD_SHADOW_DY);
  ctx.fillStyle = CUP_SHADOW;
  ctx.strokeStyle = CUP_SHADOW;
  ctx.fill(path);
  ctx.stroke(path);
  ctx.restore();
  ctx.fillStyle = CUP_WHITE;
  ctx.strokeStyle = CUP_WHITE;
  ctx.fill(path);
  ctx.stroke(path);
  ctx.fillStyle = m.color;
  ctx.fill(path);
  ctx.restore();
}

export function markerIcon(m: Marker): ImageData {
  const [c, ctx] = canvas(MARKER_BOX, MARKER_BOX);
  if (m.egg) drawCup(ctx, m);
  else drawBird(ctx, m);
  ctx.beginPath();
  ctx.arc(CHIP.x, CHIP.y, CHIP.r, 0, Math.PI * 2);
  ctx.fillStyle = m.letter.fill;
  ctx.fill();
  ctx.strokeStyle = CUP_WHITE;
  ctx.lineWidth = 1.2;
  ctx.stroke();
  ctx.font = `800 9px ${FONT}`;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillStyle = CHIP_TEXT;
  ctx.fillText(m.letter.text, CHIP.x, CHIP.y + 0.4);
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

export function nestBadge(text: string, theme: 'light' | 'dark'): ImageData {
  const fontSize = 10;
  const probe = document.createElement('canvas').getContext('2d')!;
  probe.font = `700 ${fontSize}px ${FONT}`;
  const textW = Math.ceil(probe.measureText(text).width);
  const h = 16;
  const w = 17 + textW + 4;
  const [c, ctx] = canvas(w, h);
  ctx.beginPath();
  ctx.roundRect(0.5, 0.5, w - 1, h - 1, h / 2);
  ctx.fillStyle = theme === 'light' ? '#ffffff' : '#16252E';
  ctx.fill();
  ctx.strokeStyle = theme === 'light' ? '#8A5A00' : '#F2B632';
  ctx.lineWidth = 1;
  ctx.stroke();
  ctx.save();
  ctx.translate(3, 2.5);
  ctx.scale(0.4, 0.4);
  ctx.fillStyle = theme === 'light' ? '#8A5A00' : '#F2B632';
  ctx.fill(new Path2D(NEST_PATHS.cup));
  ctx.restore();
  ctx.font = `700 ${fontSize}px ${FONT}`;
  ctx.textAlign = 'left';
  ctx.textBaseline = 'middle';
  ctx.fillStyle = theme === 'light' ? '#0F1A21' : '#F3EEDC';
  ctx.fillText(text, 17, h / 2 + 0.5);
  return pixels(c);
}

export function resolveMissing(id: string): ImageData | null {
  const [kind, a, b, c] = id.split('|');
  if (kind === 'name') {
    const theme = id.slice(id.lastIndexOf('|') + 1);
    const text = id.slice(5, id.lastIndexOf('|'));
    if (!text || (theme !== 'light' && theme !== 'dark')) return null;
    return textIcon(text, { color: theme === 'light' ? '#0F1A21' : '#F3EEDC', halo: theme === 'light' ? 'rgba(255,255,255,0.92)' : 'rgba(15,26,33,0.92)', size: 12 });
  }
  if (kind === 'nest' && a && b && (c === 'light' || c === 'dark')) return markerIcon(nestMarker(a, c, b));
  if (kind === 'obs' && a && (b === 'light' || b === 'dark')) return markerIcon(observationMarker(a, b));
  if (kind === 'clnest' && a && (b === 'light' || b === 'dark')) return nestBadge(a, b);
  if (kind === 'count' && a && (b === 'light' || b === 'dark')) {
    return textIcon(a, { color: b === 'light' ? '#ffffff' : '#0F1A21', size: 14 });
  }
  return null;
}
