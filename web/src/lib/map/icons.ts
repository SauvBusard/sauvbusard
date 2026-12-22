import type { Theme } from './palette';
import { nestPaint } from './palette';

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

function roundedSquare(ctx: CanvasRenderingContext2D, x: number, y: number, size: number, r: number): void {
  ctx.beginPath();
  ctx.roundRect(x, y, size, size, r);
}

export const IMAGE_OPTIONS = { pixelRatio: RATIO };

export function nestIcon(status: string, theme: Theme): ImageData {
  const p = nestPaint(status, theme);
  const size = 22;
  const [c, ctx] = canvas(size, size);
  const pad = 3;
  const inner = size - pad * 2;
  ctx.lineJoin = 'round';
  roundedSquare(ctx, pad - 1, pad - 1, inner + 2, 4.5);
  ctx.fillStyle = theme === 'light' ? 'rgba(255,255,255,0.96)' : 'rgba(15,26,33,0.96)';
  ctx.fill();
  const hollow = p.shape.startsWith('hollow');
  const struck = p.shape === 'struck' || p.shape === 'hollow-struck';
  roundedSquare(ctx, pad + 1, pad + 1, inner - 2, 3.5);
  if (!hollow) {
    ctx.fillStyle = p.fill;
    ctx.fill();
  } else if (p.shape === 'hollow-dashed') {
    ctx.fillStyle = theme === 'light' ? '#ffffff' : p.fill;
    ctx.fill();
  }
  ctx.strokeStyle = p.stroke;
  ctx.lineWidth = p.shape === 'hollow' || p.shape === 'hollow-struck' ? 2.4 : 1.6;
  if (p.shape === 'hollow-dashed') ctx.setLineDash([3, 2.4]);
  ctx.stroke();
  ctx.setLineDash([]);
  if (p.shape === 'filled-dot') {
    ctx.beginPath();
    ctx.arc(size / 2, size / 2, 2.4, 0, Math.PI * 2);
    ctx.fillStyle = p.glyph;
    ctx.fill();
  }
  if (struck) {
    ctx.beginPath();
    ctx.moveTo(pad + 3, size - pad - 3);
    ctx.lineTo(size - pad - 3, pad + 3);
    ctx.strokeStyle = hollow ? p.stroke : p.glyph;
    ctx.lineWidth = 2;
    ctx.lineCap = 'round';
    ctx.stroke();
  }
  return pixels(c);
}

export function hatchIcon(color: string): ImageData {
  const size = 12;
  const [c, ctx] = canvas(size, size);
  ctx.strokeStyle = color;
  ctx.lineWidth = 1.6;
  ctx.beginPath();
  for (const x of [-size, 0, size]) {
    ctx.moveTo(x, size);
    ctx.lineTo(x + size, 0);
  }
  ctx.stroke();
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
  if (kind === 'nest' && a && (b === 'light' || b === 'dark')) return nestIcon(a, b);
  if (kind === 'hatch' && a) return hatchIcon(a);
  if (kind === 'count' && a && (b === 'light' || b === 'dark')) {
    return textIcon(a, { color: b === 'light' ? '#ffffff' : '#0F1A21', size: 12 });
  }
  if (kind === 'cell' && a && (b === 'light' || b === 'dark')) {
    return textIcon(a, { color: b === 'light' ? '#0F1A21' : '#F3EEDC', pill: b === 'light' ? 'rgba(255,255,255,0.94)' : 'rgba(22,37,46,0.94)', size: 11 });
  }
  return null;
}
