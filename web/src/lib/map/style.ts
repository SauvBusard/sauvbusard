import * as maplibregl from 'maplibre-gl';
import { config } from '../../app/config';
import type { Basemap } from './types';

const IGN_TILES =
  'https://data.geopf.fr/wmts?SERVICE=WMTS&REQUEST=GetTile&VERSION=1.0.0&LAYER=ORTHOIMAGERY.ORTHOPHOTOS&STYLE=normal&FORMAT=image/jpeg&TILEMATRIXSET=PM&TILEMATRIX={z}&TILEROW={y}&TILECOL={x}';

const CHECKER: Record<Basemap, [string, string]> = {
  plan: ['#e9e6dc', '#d8d4c6'],
  ortho: ['#56664a', '#475640'],
};

let registered = false;

export function registerCheckerProtocol(): void {
  if (registered) return;
  registered = true;
  maplibregl.addProtocol('sbcheck', async (params) => {
    const base = params.url.replace('sbcheck://', '').split('/')[0] as Basemap;
    const [a, b] = CHECKER[base] ?? CHECKER.plan;
    const canvas = document.createElement('canvas');
    canvas.width = 256;
    canvas.height = 256;
    const ctx = canvas.getContext('2d')!;
    for (let y = 0; y < 8; y++) {
      for (let x = 0; x < 8; x++) {
        ctx.fillStyle = (x + y) % 2 === 0 ? a : b;
        ctx.fillRect(x * 32, y * 32, 32, 32);
      }
    }
    const blob = await new Promise<Blob>((resolve, reject) => canvas.toBlob((r) => (r ? resolve(r) : reject(new Error('tile'))), 'image/png'));
    return { data: await blob.arrayBuffer() };
  });
}

function rasterStyle(tiles: string, attribution: string, maxzoom: number): maplibregl.StyleSpecification {
  return {
    version: 8,
    sources: { base: { type: 'raster', tiles: [tiles], tileSize: 256, maxzoom, attribution } },
    layers: [
      { id: 'bg', type: 'background', paint: { 'background-color': '#e9e6dc' } },
      { id: 'base', type: 'raster', source: 'base' },
    ],
  };
}

export const BLANK_STYLE: maplibregl.StyleSpecification = {
  version: 8,
  sources: {},
  layers: [{ id: 'bg', type: 'background', paint: { 'background-color': '#e9e6dc' } }],
};

export function basemapStyle(basemap: Basemap): string | maplibregl.StyleSpecification {
  if (config.qa) {
    registerCheckerProtocol();
    return rasterStyle(`sbcheck://${basemap}/{z}/{x}/{y}`, 'Fond de test local', 19);
  }
  if (basemap === 'ortho') return rasterStyle(IGN_TILES, '© IGN', 19);
  return config.mapStyleUrl;
}

