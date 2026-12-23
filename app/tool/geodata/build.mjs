#!/usr/bin/env node
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { gzipSync } from 'node:zlib';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '../../..');
const APP_OUT = join(ROOT, 'app/assets/geodata/places.bin');
const WEB_OUT = join(ROOT, 'web/src/features/entry/geodata/places.bin.gz');
const CACHE = process.env.GEODATA_CACHE ?? join(tmpdir(), 'sauvbusard-geodata');
const CORE = ['54', '55', '88'];
const NEIGHBOURS = ['08', '51', '52', '57', '67', '68', '70', '90'];
const MARGIN_M = 3000;
const SIMPLIFY_M = 12;
const COMMUNE_Q = 1e5;
const PLACE_Q = 1e4;
const PLACE_KINDS = {
  lieu_dit_non_habite: ['Lieu-dit non habité', 'Bois'],
  zone_d_habitation: ['Lieu-dit habité', 'Moulin', 'Grange', 'Château', 'Ruines'],
};

mkdirSync(CACHE, { recursive: true });

async function cached(name, url) {
  const file = join(CACHE, name);
  if (!existsSync(file)) {
    const res = await fetch(url, { headers: { 'User-Agent': 'sauvbusard-geodata' } });
    if (!res.ok) throw new Error(`${url} -> ${res.status}`);
    writeFileSync(file, Buffer.from(await res.arrayBuffer()));
  }
  return JSON.parse(readFileSync(file, 'utf8'));
}

const GEO = 'https://geo.api.gouv.fr';
const WFS = 'https://data.geopf.fr/wfs/ows?service=WFS&version=2.0.0&request=GetFeature&outputFormat=application/json&sortBy=cleabs';

const rings = (geometry) => (geometry.type === 'Polygon' ? geometry.coordinates : geometry.coordinates.flat());

function metres(lat) {
  const k = Math.cos((lat * Math.PI) / 180);
  return { x: 111320 * k, y: 110540 };
}

function simplify(ring, tolerance) {
  const s = metres(ring[0][1]);
  const keep = new Uint8Array(ring.length);
  keep[0] = keep[ring.length - 1] = 1;
  const stack = [[0, ring.length - 1]];
  while (stack.length) {
    const [a, b] = stack.pop();
    const [ax, ay] = [ring[a][0] * s.x, ring[a][1] * s.y];
    const [bx, by] = [ring[b][0] * s.x, ring[b][1] * s.y];
    const dx = bx - ax;
    const dy = by - ay;
    const len = Math.hypot(dx, dy);
    let best = -1;
    let at = -1;
    for (let i = a + 1; i < b; i++) {
      const px = ring[i][0] * s.x - ax;
      const py = ring[i][1] * s.y - ay;
      const d = len === 0 ? Math.hypot(px, py) : Math.abs(px * dy - py * dx) / len;
      if (d > best) [best, at] = [d, i];
    }
    if (best > tolerance) {
      keep[at] = 1;
      stack.push([a, at], [at, b]);
    }
  }
  const out = ring.filter((_, i) => keep[i]);
  return out.length >= 4 ? out : ring;
}

function contains(commune, lon, lat) {
  const [minX, minY, maxX, maxY] = commune.bbox;
  if (lon < minX || lon > maxX || lat < minY || lat > maxY) return false;
  let inside = false;
  for (const ring of commune.rings) {
    for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      const [xi, yi] = ring[i];
      const [xj, yj] = ring[j];
      if (yi > lat !== yj > lat && lon < ((xj - xi) * (lat - yi)) / (yj - yi) + xi) inside = !inside;
    }
  }
  return inside;
}

function centroid(geometry) {
  if (geometry.type === 'Point') return geometry.coordinates;
  let a = 0;
  let cx = 0;
  let cy = 0;
  for (const ring of rings(geometry).slice(0, 1)) {
    for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      const f = ring[j][0] * ring[i][1] - ring[i][0] * ring[j][1];
      a += f;
      cx += (ring[j][0] + ring[i][0]) * f;
      cy += (ring[j][1] + ring[i][1]) * f;
    }
  }
  if (a === 0) return rings(geometry)[0][0];
  return [cx / (3 * a), cy / (3 * a)];
}

const fold = (s) => s.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim();

async function main() {
  const regions = new Map((await cached('regions.json', `${GEO}/regions?fields=code,nom`)).map((r) => [r.code, r.nom]));
  const deps = new Map((await cached('departements.json', `${GEO}/departements?fields=code,nom,codeRegion`)).map((d) => [d.code, d]));
  const load = async (dep) => {
    const list = await cached(`communes-${dep}.json`, `${GEO}/departements/${dep}/communes?fields=code,nom,codesPostaux,codeDepartement,contour&format=json`);
    return list
      .filter((c) => c.contour)
      .map((c) => {
        const rs = rings(c.contour).map((r) => simplify(r, SIMPLIFY_M));
        const xs = rs.flat().map((p) => p[0]);
        const ys = rs.flat().map((p) => p[1]);
        return { code: c.code, name: c.nom, dep: c.codeDepartement, postcodes: [...c.codesPostaux].sort(), rings: rs, bbox: [Math.min(...xs), Math.min(...ys), Math.max(...xs), Math.max(...ys)] };
      });
  };
  const core = (await Promise.all(CORE.map(load))).flat();
  const cell = 0.05;
  const key = (x, y) => `${Math.floor(x / cell)}:${Math.floor(y / cell)}`;
  const grid = new Map();
  for (const c of core) for (const p of c.rings.flat()) {
    const k = key(p[0], p[1]);
    if (!grid.has(k)) grid.set(k, []);
    grid.get(k).push(p);
  }
  const near = (p) => {
    const s = metres(p[1]);
    const [gx, gy] = [Math.floor(p[0] / cell), Math.floor(p[1] / cell)];
    for (let dx = -1; dx <= 1; dx++) for (let dy = -1; dy <= 1; dy++) {
      for (const q of grid.get(`${gx + dx}:${gy + dy}`) ?? []) {
        if (Math.hypot((q[0] - p[0]) * s.x, (q[1] - p[1]) * s.y) <= MARGIN_M) return true;
      }
    }
    return false;
  };
  const margin = (await Promise.all(NEIGHBOURS.map(load))).flat().filter((c) => c.rings.flat().some(near));
  const communes = [...core, ...margin].sort((a, b) => a.code.localeCompare(b.code));
  const depCodes = [...new Set(communes.map((c) => c.dep))].sort();
  const regionCodes = [...new Set(depCodes.map((d) => deps.get(d).codeRegion))].sort();

  const bbox = [
    Math.min(...communes.map((c) => c.bbox[0])),
    Math.min(...communes.map((c) => c.bbox[1])),
    Math.max(...communes.map((c) => c.bbox[2])),
    Math.max(...communes.map((c) => c.bbox[3])),
  ];
  const places = [];
  for (const [layer, kinds] of Object.entries(PLACE_KINDS)) {
    for (let start = 0; ; start += 5000) {
      const url = `${WFS}&typeName=BDTOPO_V3:${layer}&count=5000&startIndex=${start}&propertyName=nature,toponyme,geometrie&bbox=${bbox[1]},${bbox[0]},${bbox[3]},${bbox[2]},urn:ogc:def:crs:EPSG::4326`;
      const page = await cached(`${layer}-${start}.json`, url);
      for (const f of page.features) {
        const name = f.properties.toponyme?.trim();
        if (!name || !kinds.includes(f.properties.nature) || !f.geometry) continue;
        const [lon, lat] = centroid(f.geometry);
        const home = communes.find((c) => contains(c, lon, lat));
        if (!home) continue;
        if (f.properties.nature === 'Lieu-dit habité' && fold(name) === fold(home.name)) continue;
        places.push({ name, x: Math.round(lon * PLACE_Q), y: Math.round(lat * PLACE_Q) });
      }
      if (page.features.length < 5000) break;
    }
  }
  places.sort((a, b) => a.x - b.x || a.y - b.y || a.name.localeCompare(b.name));
  const unique = places.filter((p, i) => {
    for (let j = i - 1; j >= 0 && p.x - places[j].x <= 20; j--) {
      if (places[j].name === p.name && Math.abs(places[j].y - p.y) <= 20) return false;
    }
    return true;
  });

  const bytes = [];
  const uvar = (n) => {
    if (!Number.isInteger(n) || n < 0) throw new Error(`varint ${n}`);
    while (n >= 0x80) {
      bytes.push((n & 0x7f) | 0x80);
      n = Math.floor(n / 128);
    }
    bytes.push(n);
  };
  const svar = (n) => uvar(n < 0 ? -2 * n - 1 : 2 * n);
  const str = (s) => {
    const b = Buffer.from(s, 'utf8');
    uvar(b.length);
    bytes.push(...b);
  };
  bytes.push(...Buffer.from('SBG1'));
  str(new Date().toISOString().slice(0, 7));
  uvar(regionCodes.length);
  for (const r of regionCodes) {
    str(r);
    str(regions.get(r));
  }
  uvar(depCodes.length);
  for (const d of depCodes) {
    str(d);
    str(deps.get(d).nom);
    uvar(regionCodes.indexOf(deps.get(d).codeRegion));
    uvar(CORE.includes(d) ? 1 : 0);
  }
  uvar(communes.length);
  for (const c of communes) {
    str(c.code);
    str(c.name);
    uvar(depCodes.indexOf(c.dep));
    uvar(c.postcodes.length);
    for (const p of c.postcodes) uvar(Number(p));
    uvar(c.rings.length);
    let px = 0;
    let py = 0;
    for (const ring of c.rings) {
      const pts = ring.slice(0, -1).map(([x, y]) => [Math.round(x * COMMUNE_Q), Math.round(y * COMMUNE_Q)]);
      uvar(pts.length);
      for (const [x, y] of pts) {
        svar(x - px);
        svar(y - py);
        [px, py] = [x, y];
      }
    }
  }
  uvar(unique.length);
  let px = 0;
  let py = 0;
  for (const p of unique) {
    str(p.name);
    svar(p.x - px);
    svar(p.y - py);
    [px, py] = [p.x, p.y];
  }
  const out = Buffer.from(bytes);
  const gz = gzipSync(out, { level: 9 });
  for (const [file, data] of [[APP_OUT, out], [WEB_OUT, gz]]) {
    mkdirSync(dirname(file), { recursive: true });
    writeFileSync(file, data);
  }
  const sha = createHash('sha256').update(out).digest('hex');
  console.log(`${communes.length} communes (${core.length} en 54/55/88), ${unique.length} lieux-dits, ${out.length} octets (gzip ${gz.length}), sha256 ${sha}`);
}

await main();
