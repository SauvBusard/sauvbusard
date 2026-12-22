import { readFileSync, writeFileSync, existsSync, readdirSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const manifest = JSON.parse(readFileSync(resolve(here, 'icons.json'), 'utf8'));
const designed = resolve(here, '../../app/assets/icons-src');
const placeholders = resolve(here, 'placeholders');
const outFile = resolve(here, '../../app/lib/core/ui/sb_icon_set.dart');

const names = [...manifest.icons, ...manifest.illustrations];
const camel = (s) => s.replace(/_(\w)/g, (_, c) => c.toUpperCase());

const parseAttrs = (s) => {
  const attrs = {};
  for (const m of s.matchAll(/([\w:-]+)\s*=\s*"([^"]*)"/g)) attrs[m[1]] = m[2];
  return attrs;
};

const identity = [1, 0, 0, 1, 0, 0];
const mul = (a, b) => [
  a[0] * b[0] + a[2] * b[1],
  a[1] * b[0] + a[3] * b[1],
  a[0] * b[2] + a[2] * b[3],
  a[1] * b[2] + a[3] * b[3],
  a[0] * b[4] + a[2] * b[5] + a[4],
  a[1] * b[4] + a[3] * b[5] + a[5],
];
const parseTransform = (value) => {
  let m = identity;
  for (const t of (value ?? '').matchAll(/(\w+)\s*\(([^)]*)\)/g)) {
    const n = t[2].split(/[\s,]+/).filter(Boolean).map(Number);
    let next;
    switch (t[1]) {
      case 'translate': next = [1, 0, 0, 1, n[0], n[1] ?? 0]; break;
      case 'scale': next = [n[0], 0, 0, n[1] ?? n[0], 0, 0]; break;
      case 'rotate': {
        const a = (n[0] * Math.PI) / 180;
        const r = [Math.cos(a), Math.sin(a), -Math.sin(a), Math.cos(a), 0, 0];
        next = n.length === 3 ? mul(mul([1, 0, 0, 1, n[1], n[2]], r), [1, 0, 0, 1, -n[1], -n[2]]) : r;
        break;
      }
      case 'matrix': next = n; break;
      default: throw new Error(`transform not supported: ${t[1]}`);
    }
    m = mul(m, next);
  }
  return m;
};
const apply = (m, x, y) => [m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]];

const arcToCubics = (x1, y1, rx, ry, phi, fa, fs, x2, y2) => {
  if (rx === 0 || ry === 0) return [[x1, y1, x2, y2, x2, y2]];
  const ph = (phi * Math.PI) / 180;
  const cos = Math.cos(ph);
  const sin = Math.sin(ph);
  const dx = (x1 - x2) / 2;
  const dy = (y1 - y2) / 2;
  const x1p = cos * dx + sin * dy;
  const y1p = -sin * dx + cos * dy;
  rx = Math.abs(rx);
  ry = Math.abs(ry);
  const lam = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry);
  if (lam > 1) {
    rx *= Math.sqrt(lam);
    ry *= Math.sqrt(lam);
  }
  const num = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p;
  const den = rx * rx * y1p * y1p + ry * ry * x1p * x1p;
  const co = (fa === fs ? -1 : 1) * Math.sqrt(Math.max(0, num / den));
  const cxp = (co * rx * y1p) / ry;
  const cyp = (-co * ry * x1p) / rx;
  const cx = cos * cxp - sin * cyp + (x1 + x2) / 2;
  const cy = sin * cxp + cos * cyp + (y1 + y2) / 2;
  const ang = (ux, uy, vx, vy) => {
    const a = Math.atan2(ux * vy - uy * vx, ux * vx + uy * vy);
    return a;
  };
  const th1 = ang(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry);
  let dth = ang((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry);
  if (!fs && dth > 0) dth -= 2 * Math.PI;
  if (fs && dth < 0) dth += 2 * Math.PI;
  const segs = Math.ceil(Math.abs(dth) / (Math.PI / 2) - 1e-9);
  const d = dth / segs;
  const k = (4 / 3) * Math.tan(d / 4);
  const out = [];
  let t = th1;
  const pt = (a) => [cx + rx * Math.cos(a) * cos - ry * Math.sin(a) * sin, cy + rx * Math.cos(a) * sin + ry * Math.sin(a) * cos];
  const dpt = (a) => [-rx * Math.sin(a) * cos - ry * Math.cos(a) * sin, -rx * Math.sin(a) * sin + ry * Math.cos(a) * cos];
  for (let i = 0; i < segs; i++) {
    const p0 = pt(t);
    const p1 = pt(t + d);
    const d0 = dpt(t);
    const d1 = dpt(t + d);
    out.push([p0[0] + k * d0[0], p0[1] + k * d0[1], p1[0] - k * d1[0], p1[1] - k * d1[1], p1[0], p1[1]]);
    t += d;
  }
  return out;
};

const parsePath = (d) => {
  const tokens = [...d.matchAll(/([MmLlHhVvCcSsQqTtAaZz])|(-?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?)/gi)].map((m) => m[1] ?? Number(m[2]));
  const ops = [];
  let i = 0;
  let cmd = '';
  let x = 0, y = 0, sx = 0, sy = 0, lcx = 0, lcy = 0, lastCmd = '';
  const num = () => {
    const v = tokens[i++];
    if (typeof v !== 'number') throw new Error(`bad path: ${d}`);
    return v;
  };
  while (i < tokens.length) {
    if (typeof tokens[i] === 'string') cmd = tokens[i++];
    else if (cmd === 'M') cmd = 'L';
    else if (cmd === 'm') cmd = 'l';
    const rel = cmd === cmd.toLowerCase();
    const C = cmd.toUpperCase();
    const ox = rel ? x : 0;
    const oy = rel ? y : 0;
    switch (C) {
      case 'M': x = ox + num(); y = oy + num(); sx = x; sy = y; ops.push(['M', x, y]); break;
      case 'L': x = ox + num(); y = oy + num(); ops.push(['L', x, y]); break;
      case 'H': x = (rel ? x : 0) + num(); ops.push(['L', x, y]); break;
      case 'V': y = (rel ? y : 0) + num(); ops.push(['L', x, y]); break;
      case 'C': {
        const a = [ox + num(), oy + num(), ox + num(), oy + num(), ox + num(), oy + num()];
        ops.push(['C', ...a]); lcx = a[2]; lcy = a[3]; x = a[4]; y = a[5]; break;
      }
      case 'S': {
        const refl = lastCmd === 'C' || lastCmd === 'S' ? [2 * x - lcx, 2 * y - lcy] : [x, y];
        const a = [ox + num(), oy + num(), ox + num(), oy + num()];
        ops.push(['C', refl[0], refl[1], ...a]); lcx = a[0]; lcy = a[1]; x = a[2]; y = a[3]; break;
      }
      case 'Q': case 'T': {
        let qx, qy;
        if (C === 'Q') { qx = ox + num(); qy = oy + num(); }
        else if (lastCmd === 'Q' || lastCmd === 'T') { qx = 2 * x - lcx; qy = 2 * y - lcy; }
        else { qx = x; qy = y; }
        const ex = ox + num();
        const ey = oy + num();
        ops.push(['C', x + (2 / 3) * (qx - x), y + (2 / 3) * (qy - y), ex + (2 / 3) * (qx - ex), ey + (2 / 3) * (qy - ey), ex, ey]);
        lcx = qx; lcy = qy; x = ex; y = ey; break;
      }
      case 'A': {
        const rx = num(), ry = num(), phi = num(), fa = num(), fs = num();
        const ex = ox + num();
        const ey = oy + num();
        for (const c of arcToCubics(x, y, rx, ry, phi, fa, fs, ex, ey)) ops.push(['C', ...c]);
        x = ex; y = ey; break;
      }
      case 'Z': ops.push(['Z']); x = sx; y = sy; break;
      default: throw new Error(`path command ${cmd}`);
    }
    lastCmd = C;
  }
  return ops;
};

const K = 0.5522847498;
const ellipse = (cx, cy, rx, ry) => [
  ['M', cx + rx, cy],
  ['C', cx + rx, cy + K * ry, cx + K * rx, cy + ry, cx, cy + ry],
  ['C', cx - K * rx, cy + ry, cx - rx, cy + K * ry, cx - rx, cy],
  ['C', cx - rx, cy - K * ry, cx - K * rx, cy - ry, cx, cy - ry],
  ['C', cx + K * rx, cy - ry, cx + rx, cy - K * ry, cx + rx, cy],
  ['Z'],
];
const rect = (x, y, w, h, rx, ry) => {
  rx = Math.min(rx || ry || 0, w / 2);
  ry = Math.min(ry || rx || 0, h / 2);
  if (!rx) return [['M', x, y], ['L', x + w, y], ['L', x + w, y + h], ['L', x, y + h], ['Z']];
  return [
    ['M', x + rx, y], ['L', x + w - rx, y],
    ['C', x + w - rx + K * rx, y, x + w, y + ry - K * ry, x + w, y + ry],
    ['L', x + w, y + h - ry],
    ['C', x + w, y + h - ry + K * ry, x + w - rx + K * rx, y + h, x + w - rx, y + h],
    ['L', x + rx, y + h],
    ['C', x + rx - K * rx, y + h, x, y + h - ry + K * ry, x, y + h - ry],
    ['L', x, y + ry],
    ['C', x, y + ry - K * ry, x + rx - K * rx, y, x + rx, y],
    ['Z'],
  ];
};
const poly = (points, close) => {
  const n = points.trim().split(/[\s,]+/).map(Number);
  const ops = [];
  for (let i = 0; i < n.length; i += 2) ops.push([i === 0 ? 'M' : 'L', n[i], n[i + 1]]);
  if (close) ops.push(['Z']);
  return ops;
};

const parseSvg = (name, source) => {
  const root = source.match(/<svg\b([^>]*)>/);
  if (!root) throw new Error(`${name}: no <svg>`);
  const rootAttrs = parseAttrs(root[1]);
  const vb = (rootAttrs.viewBox ?? '').split(/[\s,]+/).map(Number);
  if (vb.length !== 4 || vb[0] !== 0 || vb[1] !== 0) throw new Error(`${name}: viewBox must start at 0 0`);
  const isIllus = manifest.illustrations.includes(name);
  const expected = isIllus ? [160, 120] : [24, 24];
  if (vb[2] !== expected[0] || vb[3] !== expected[1]) {
    throw new Error(`${name}: viewBox must be 0 0 ${expected.join(' ')}, got ${vb.join(' ')}`);
  }
  const paths = [];
  const stack = [{ style: { fill: 'currentColor', stroke: 'none', sw: 1, cap: 'butt', join: 'miter', dash: null, op: 1, fop: 1, sop: 1, rule: 'nonzero', miter: 4 }, m: parseTransform(rootAttrs.transform) }];
  const body = source.slice(root.index + root[0].length).replace(/<!--[\s\S]*?-->/g, '');
  if (body.includes('<!--')) throw new Error(`${name}: unterminated comment`);
  for (const tag of body.matchAll(/<(\/?)(\w+)\b([^>]*?)(\/?)>/g)) {
    const [, closing, el, rawAttrs, selfClosing] = tag;
    if (el === 'svg' || el === 'title' || el === 'desc' || el === 'defs') continue;
    if (closing) {
      if (el === 'g') stack.pop();
      continue;
    }
    const a = parseAttrs(rawAttrs);
    const parent = stack[stack.length - 1];
    const st = { ...parent.style };
    const m = a.transform ? mul(parent.m, parseTransform(a.transform)) : parent.m;
    const style = a.style ? Object.fromEntries(a.style.split(';').filter(Boolean).map((s) => s.split(':').map((p) => p.trim()))) : {};
    const get = (k) => style[k] ?? a[k];
    if (get('fill') !== undefined) st.fill = get('fill');
    if (get('stroke') !== undefined) st.stroke = get('stroke');
    if (get('stroke-width') !== undefined) st.sw = Number(get('stroke-width'));
    if (get('stroke-linecap') !== undefined) st.cap = get('stroke-linecap');
    if (get('stroke-linejoin') !== undefined) st.join = get('stroke-linejoin');
    if (get('stroke-dasharray') !== undefined) st.dash = get('stroke-dasharray') === 'none' ? null : get('stroke-dasharray').split(/[\s,]+/).map(Number);
    if (get('opacity') !== undefined) st.op *= Number(get('opacity'));
    if (get('fill-opacity') !== undefined) st.fop = Number(get('fill-opacity'));
    if (get('stroke-opacity') !== undefined) st.sop = Number(get('stroke-opacity'));
    if (get('fill-rule') !== undefined) st.rule = get('fill-rule');
    if (el === 'g') {
      if (!selfClosing) stack.push({ style: st, m });
      continue;
    }
    const n = (k, d = 0) => (a[k] === undefined ? d : Number(a[k]));
    let ops;
    switch (el) {
      case 'path': ops = parsePath(a.d ?? ''); break;
      case 'circle': ops = ellipse(n('cx'), n('cy'), n('r'), n('r')); break;
      case 'ellipse': ops = ellipse(n('cx'), n('cy'), n('rx'), n('ry')); break;
      case 'rect': ops = rect(n('x'), n('y'), n('width'), n('height'), n('rx'), n('ry')); break;
      case 'line': ops = [['M', n('x1'), n('y1')], ['L', n('x2'), n('y2')]]; break;
      case 'polyline': ops = poly(a.points, false); break;
      case 'polygon': ops = poly(a.points, true); break;
      default: throw new Error(`${name}: element <${el}> is not supported`);
    }
    const fill = st.fill !== 'none';
    const stroke = st.stroke !== 'none' && st.sw > 0;
    if (!fill && !stroke) continue;
    const scale = Math.sqrt(Math.abs(m[0] * m[3] - m[1] * m[2]));
    const flat = [];
    for (const op of ops) {
      const code = { M: 0, L: 1, C: 2, Z: 3 }[op[0]];
      flat.push(code);
      for (let i = 1; i < op.length; i += 2) {
        const [px, py] = apply(m, op[i], op[i + 1]);
        flat.push(px, py);
      }
    }
    if (fill) {
      paths.push({ ops: flat, fill: true, sw: 0, cap: 0, join: 0, dash: null, op: st.op * st.fop, rule: st.rule === 'evenodd' });
    }
    if (stroke) {
      paths.push({
        ops: flat, fill: false, sw: st.sw * scale,
        cap: { butt: 0, round: 1, square: 2 }[st.cap] ?? 0,
        join: { miter: 0, round: 1, bevel: 2 }[st.join] ?? 0,
        dash: st.dash ? st.dash.map((v) => v * scale) : null,
        op: st.op * st.sop, rule: false,
      });
    }
  }
  if (paths.length === 0) throw new Error(`${name}: empty drawing`);
  return { width: vb[2], height: vb[3], paths };
};

const fmt = (v) => {
  const r = Math.round(v * 1000) / 1000;
  return Number.isInteger(r) ? `${r}.0` : `${r}`;
};

const sources = {};
const fromDesigner = [];
for (const name of names) {
  const a = resolve(designed, `${name}.svg`);
  const b = resolve(placeholders, `${name}.svg`);
  if (existsSync(a)) { sources[name] = readFileSync(a, 'utf8'); fromDesigner.push(name); }
  else if (existsSync(b)) sources[name] = readFileSync(b, 'utf8');
  else throw new Error(`missing icon: ${name}`);
}
if (existsSync(designed)) {
  const unknown = readdirSync(designed).filter((f) => f.endsWith('.svg') && !names.includes(f.slice(0, -4)));
  if (unknown.length) console.warn(`unknown files in icons-src (ignored): ${unknown.join(', ')}`);
}

const out = [];
out.push('// Generated by brand/icons/build.mjs from app/assets/icons-src and brand/icons/placeholders. Do not edit.');
out.push("import 'sb_icon_data.dart';");
out.push('');
out.push('abstract final class SbIcons {');
for (const name of names) {
  const icon = parseSvg(name, sources[name]);
  out.push(`  static const ${camel(name)} = SbIconData('${name}', ${fmt(icon.width)}, ${fmt(icon.height)}, [`);
  for (const p of icon.paths) {
    const dash = p.dash ? `, dash: [${p.dash.map(fmt).join(', ')}]` : '';
    const extra = `${p.fill ? '' : `, strokeWidth: ${fmt(p.sw)}, cap: ${p.cap}, join: ${p.join}`}${dash}${p.op !== 1 ? `, opacity: ${fmt(p.op)}` : ''}${p.rule ? ', evenOdd: true' : ''}`;
    out.push(`    SbIconPath([${p.ops.map(fmt).join(', ')}]${p.fill ? '' : ', fill: false'}${extra}),`);
  }
  out.push('  ]);');
}
out.push('');
out.push('  static const all = <String, SbIconData>{');
for (const name of names) out.push(`    '${name}': ${camel(name)},`);
out.push('  };');
out.push('');
out.push('  static SbIconData? byName(String name) => all[name];');
out.push('}');
out.push('');
writeFileSync(outFile, out.join('\n'));
console.log(`${names.length} icons (${fromDesigner.length} designed, ${names.length - fromDesigner.length} placeholders)`);
