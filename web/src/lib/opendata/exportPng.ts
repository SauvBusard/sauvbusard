import * as Plot from '@observablehq/plot';
import type { ChartSpec } from './charts';
import { downloadBlob, canvasToBlob } from '../export/download';
import { formatDate } from '../ui/format';
import { LIGHT } from './plot.svelte';

const WIDTH = 1200;
const SCALE = 2;

function wrap(ctx: CanvasRenderingContext2D, text: string, maxWidth: number): string[] {
  const words = text.split(' ');
  const lines: string[] = [];
  let line = '';
  for (const word of words) {
    const test = line ? `${line} ${word}` : word;
    if (ctx.measureText(test).width > maxWidth && line) {
      lines.push(line);
      line = word;
    } else line = test;
  }
  if (line) lines.push(line);
  return lines;
}

async function svgImage(svg: SVGSVGElement, width: number, height: number): Promise<HTMLImageElement> {
  const clone = svg.cloneNode(true) as SVGSVGElement;
  clone.setAttribute('xmlns', 'http://www.w3.org/2000/svg');
  clone.setAttribute('width', String(width));
  clone.setAttribute('height', String(height));
  const xml = new XMLSerializer().serializeToString(clone);
  const image = new Image();
  image.decoding = 'sync';
  await new Promise<void>((resolve, reject) => {
    image.onload = () => resolve();
    image.onerror = () => reject(new Error('Impossible de rendre le graphique en image.'));
    image.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(xml)}`;
  });
  return image;
}

export async function composePng(source: CanvasImageSource, innerWidth: number, height: number, title: string, subtitle: string, snapshotDate: string): Promise<Blob> {
  const width = innerWidth + 48;
  const font = LIGHT.font;
  const probe = document.createElement('canvas').getContext('2d')!;
  probe.font = `14px ${font}`;
  const subLines = wrap(probe, subtitle, width - 48);
  const headH = 24 + 28 + subLines.length * 20 + 12;
  const footH = 36;
  const canvas = document.createElement('canvas');
  canvas.width = Math.round(width * SCALE);
  canvas.height = Math.round((headH + height + footH) * SCALE);
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('Canvas indisponible.');
  ctx.scale(SCALE, SCALE);
  ctx.fillStyle = LIGHT.surface;
  ctx.fillRect(0, 0, width, headH + height + footH);
  ctx.fillStyle = LIGHT.text;
  ctx.font = `600 20px ${font}`;
  ctx.textBaseline = 'top';
  ctx.fillText(title, 24, 24);
  ctx.fillStyle = LIGHT.muted;
  ctx.font = `14px ${font}`;
  subLines.forEach((l, i) => ctx.fillText(l, 24, 24 + 28 + i * 20));
  ctx.drawImage(source, 24, headH, innerWidth, height);
  ctx.fillStyle = LIGHT.muted;
  ctx.font = `12px ${font}`;
  ctx.fillText(`SauvBusard · Données du ${snapshotDate} · Licence ODbL 1.0, Contributeurs SauvBusard`, 24, headH + height + 12);
  return canvasToBlob(canvas);
}

export async function exportChartPng(spec: ChartSpec, generatedAt: string | null, filename: string): Promise<void> {
  const chart = Plot.plot(spec.options(LIGHT, WIDTH - 48)) as SVGSVGElement | HTMLElement;
  const svg = (chart instanceof SVGSVGElement ? chart : chart.querySelector('svg')) as SVGSVGElement;
  const width = Number(svg.getAttribute('width')) || WIDTH - 48;
  const height = Number(svg.getAttribute('height')) || spec.height;
  const image = await svgImage(svg, width, height);
  const blob = await composePng(image, width, height, spec.title, spec.subtitle, formatDate(generatedAt));
  downloadBlob(blob, `${filename}.png`);
}
