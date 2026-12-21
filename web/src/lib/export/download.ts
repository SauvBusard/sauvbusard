export function downloadBlob(blob: Blob, filename: string): void {
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = filename;
  document.body.appendChild(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(url), 10_000);
}

export function withBom(text: string, type: string): string {
  return type.startsWith('text/csv') && !text.startsWith('\uFEFF') ? `\uFEFF${text}` : text;
}

export function downloadText(text: string, filename: string, type = 'text/csv;charset=utf-8'): void {
  downloadBlob(new Blob([withBom(text, type)], { type }), filename);
}

import { layoutCaption, type PngMeta } from './caption';

export type { PngMeta } from './caption';

export async function svgToPngBlob(svg: SVGSVGElement, scale = 2, meta?: PngMeta): Promise<Blob> {
  const clone = svg.cloneNode(true) as SVGSVGElement;
  const box = svg.getBoundingClientRect();
  const width = Number(svg.getAttribute('width')) || box.width;
  const height = Number(svg.getAttribute('height')) || box.height;
  clone.setAttribute('xmlns', 'http://www.w3.org/2000/svg');
  clone.setAttribute('width', String(width));
  clone.setAttribute('height', String(height));
  const xml = new XMLSerializer().serializeToString(clone);
  const url = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(xml)}`;
  const image = new Image();
  image.decoding = 'sync';
  await new Promise<void>((resolve, reject) => {
    image.onload = () => resolve();
    image.onerror = () => reject(new Error("Impossible de rendre le graphique en image."));
    image.src = url;
  });
  const canvas = document.createElement('canvas');
  canvas.width = Math.round(width * scale);
  canvas.height = Math.round(height * scale);
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('Canvas indisponible.');
  ctx.fillStyle = '#ffffff';
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.drawImage(image, 0, 0, canvas.width, canvas.height);
  return canvasToBlob(meta ? annotateCanvas(canvas, meta, scale) : canvas);
}

export function canvasToBlob(canvas: HTMLCanvasElement): Promise<Blob> {
  return new Promise((resolve, reject) => {
    canvas.toBlob((blob) => (blob ? resolve(blob) : reject(new Error('Export PNG impossible.'))), 'image/png');
  });
}

export function annotateCanvas(source: HTMLCanvasElement, meta: PngMeta, scale = Math.min(3, Math.max(1, Math.round(source.width / 700)))): HTMLCanvasElement {
  const probe = document.createElement('canvas').getContext('2d');
  if (!probe) throw new Error('Canvas indisponible.');
  const font = (bold: boolean, size: number) => `${bold ? 600 : 400} ${size * scale}px "IBM Plex Sans Variable", "IBM Plex Sans", system-ui, sans-serif`;
  const layout = layoutCaption(
    meta,
    source.width,
    (text, bold) => {
      probe.font = font(bold, bold ? 18 : 13);
      return probe.measureText(text).width;
    },
    scale,
  );
  const canvas = document.createElement('canvas');
  canvas.width = source.width;
  canvas.height = Math.round(layout.headerHeight + source.height + layout.footerHeight);
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('Canvas indisponible.');
  ctx.fillStyle = '#ffffff';
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.textBaseline = 'top';
  let y = layout.pad;
  ctx.fillStyle = '#1a2b33';
  ctx.font = font(true, 18);
  for (const line of layout.titleLines) {
    ctx.fillText(line, layout.pad, y);
    y += 26 * scale;
  }
  ctx.fillStyle = '#4c606b';
  ctx.font = font(false, 13);
  for (const line of layout.filterLines) {
    ctx.fillText(line, layout.pad, y);
    y += 20 * scale;
  }
  ctx.drawImage(source, 0, layout.headerHeight);
  ctx.fillStyle = '#4c606b';
  ctx.fillText(layout.footer, layout.pad, layout.headerHeight + source.height + 8 * scale);
  return canvas;
}

export async function exportSvgPng(svg: SVGSVGElement | null, filename: string, meta?: PngMeta): Promise<void> {
  if (!svg) return;
  downloadBlob(await svgToPngBlob(svg, 2, meta), filename);
}

export async function exportCanvasPng(canvas: HTMLCanvasElement, filename: string, meta?: PngMeta): Promise<void> {
  downloadBlob(await canvasToBlob(meta ? annotateCanvas(canvas, meta) : canvas), filename);
}
