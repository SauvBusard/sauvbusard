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

export interface PngLegendItem {
  text: string;
  color: string;
  kind?: 'box' | 'dot' | 'hatch';
}

export interface PngLegend {
  title: string;
  items: PngLegendItem[];
}

function legendLayout(ctx: CanvasRenderingContext2D, legend: PngLegend, maxWidth: number): { rows: { item: PngLegendItem; x: number; y: number }[]; titleWidth: number; height: number } {
  ctx.font = `600 12px ${LIGHT.font}`;
  const titleWidth = ctx.measureText(legend.title).width + 16;
  ctx.font = `12px ${LIGHT.font}`;
  const rows: { item: PngLegendItem; x: number; y: number }[] = [];
  let x = 0;
  let y = 0;
  for (const item of legend.items) {
    const w = 22 + ctx.measureText(item.text).width + 18;
    if (x > 0 && x + w > maxWidth) {
      x = 0;
      y += 20;
    }
    rows.push({ item, x, y });
    x += w;
  }
  return { rows, titleWidth, height: y + 20 };
}

function drawLegend(ctx: CanvasRenderingContext2D, legend: PngLegend, left: number, top: number, maxWidth: number): void {
  ctx.textBaseline = 'middle';
  ctx.font = `600 12px ${LIGHT.font}`;
  ctx.fillStyle = LIGHT.text;
  ctx.fillText(legend.title, left, top + 8);
  const { rows } = legendLayout(ctx, legend, maxWidth);
  ctx.font = `12px ${LIGHT.font}`;
  for (const { item, x, y } of rows) {
    const bx = left + x;
    const by = top + 20 + y;
    if (item.kind === 'dot') {
      ctx.fillStyle = item.color;
      ctx.beginPath();
      ctx.arc(bx + 6, by + 8, 5, 0, Math.PI * 2);
      ctx.fill();
    } else if (item.kind === 'hatch') {
      ctx.save();
      ctx.beginPath();
      ctx.rect(bx, by + 3, 14, 10);
      ctx.clip();
      ctx.strokeStyle = item.color;
      ctx.lineWidth = 1.5;
      for (let k = -10; k < 24; k += 4) {
        ctx.beginPath();
        ctx.moveTo(bx + k, by + 13);
        ctx.lineTo(bx + k + 10, by + 3);
        ctx.stroke();
      }
      ctx.restore();
      ctx.strokeStyle = LIGHT.muted;
      ctx.lineWidth = 1;
      ctx.strokeRect(bx + 0.5, by + 3.5, 13, 9);
    } else {
      ctx.fillStyle = item.color;
      ctx.fillRect(bx, by + 3, 14, 10);
      ctx.strokeStyle = LIGHT.muted;
      ctx.lineWidth = 1;
      ctx.strokeRect(bx + 0.5, by + 3.5, 13, 9);
    }
    ctx.fillStyle = LIGHT.text;
    ctx.fillText(item.text, bx + 22, by + 8);
  }
  ctx.textBaseline = 'top';
}

export async function composePng(source: CanvasImageSource, innerWidth: number, height: number, title: string, subtitle: string, snapshotDate: string, legend?: PngLegend): Promise<Blob> {
  const width = innerWidth + 48;
  const font = LIGHT.font;
  const probe = document.createElement('canvas').getContext('2d')!;
  probe.font = `14px ${font}`;
  const subLines = wrap(probe, subtitle, width - 48);
  const headH = 24 + 28 + subLines.length * 20 + 12;
  const legendH = legend ? legendLayout(probe, legend, width - 48).height + 28 : 0;
  const footH = 36 + legendH;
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
  if (legend) drawLegend(ctx, legend, 24, headH + height + 8, width - 48);
  ctx.fillStyle = LIGHT.muted;
  ctx.font = `12px ${font}`;
  ctx.textBaseline = 'top';
  ctx.fillText(`SauvBusard · Données du ${snapshotDate} · Licence ODbL 1.0, Contributeurs SauvBusard`, 24, headH + height + legendH + 12);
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
