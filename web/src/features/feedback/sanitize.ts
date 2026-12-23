export const MAX_LINES = 300;
export const MAX_LINE_CHARS = 500;

const RULES: [RegExp, string][] = [
  [/\[\s*[[{"].*\]/g, '<json>'],
  [/\{.*\}/g, '<json>'],
  [/\b(authorization|proxy-authorization|cookie|set-cookie|x-api-key)\b\s*[:=].*/gi, '$1: <secret>'],
  [/\bbearer\s+[A-Za-z0-9._~+/=-]+/gi, 'Bearer <secret>'],
  [/\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)?/g, '<secret>'],
  [/\bsbp_[A-Za-z0-9_-]+/g, '<secret>'],
  [
    /\b(password|passwd|pwd|token|access_token|refresh_token|secret|code|totp|otp|recovery_code|recovery_codes|reset_code|api_key|session|sid)\b(\s*[:=]\s*)("[^"]*"|'[^']*'|[^\s,;&]+)/gi,
    '$1$2<secret>',
  ],
  [
    /\b(farmer_name|farmer_phone|farmer_email|farmer_contact|farmer|agriculteur|exploitant|phone|telephone|tel|email|name|nom|prenom|first_name|last_name|display_name|pseudonym|pseudo|address|adresse|contact|commune|lieu_dit|lieu-dit|lieudit|locality|place_name)\b(\s*[:=]\s*)("[^"]*"|'[^']*'|[^,;&]+)/gi,
    '$1$2<redacted>',
  ],
  [/\b(local_code|national_code|code_local|code_national|insee|code_insee)\b(\s*[:=]\s*)("[^"]*"|'[^']*'|[^\s,;&]+)/gi, '$1$2<code>'],
  [/\b(lat|lon|lng|latitude|longitude|x|y|easting|northing)\b(\s*[:=]\s*)-?\d+([.,]\d+)?/gi, '$1$2<coord>'],
  [/\bgeo:-?\d\S*/gi, 'geo:<coord>'],
  [/@-?\d{1,3}\.\d+,-?\d{1,3}\.\d+(,\d+(\.\d+)?z)?/g, '@<coord>'],
  [/\/\d{1,2}\/-?\d{1,3}\.\d+\/-?\d{1,3}\.\d+/g, '/<coord>'],
  [/([A-Za-z0-9/._~%-])#\S+/g, '$1#<fragment>'],
  [/([A-Za-z0-9/._~%-])\?\S+/g, '$1?<query>'],
  [/(\/home\/|\/Users\/|[A-Za-z]:\\Users\\)[^/\\\s]+/g, '$1<user>'],
  [/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g, '<email>'],
  [/\b[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\b/g, '<id>'],
  [/\b[0-9A-Fa-f]{16,}\b/g, '<id>'],
  [/\b\d{2}[A-Z]{2,3}(\d{5}|2[AB]\d{3})[A-Z]{1,2}\b/g, '<code>'],
  [/(\+33\s?|\b0)[1-9]([\s.-]?\d{2}){4}\b/g, '<phone>'],
  [/\+\d{1,3}([\s.-]?\d){7,14}\b/g, '<phone>'],
  [/\b\d{1,3}(\.\d{1,3}){3}\b/g, '<ip>'],
  [/\b([0-9A-Fa-f]{1,4}:){7}[0-9A-Fa-f]{1,4}\b/g, '<ip>'],
  [/\b([0-9A-Fa-f]{1,4}:)+:([0-9A-Fa-f]{1,4}(:[0-9A-Fa-f]{1,4})*)?/g, '<ip>'],
  [/\d{1,3}\s*°\s*\d{1,2}\s*['′’]\s*(\d{1,2}([.,]\d+)?\s*("|″|”|''))?\s*[NSEOW]?/g, '<coord>'],
  [/-?\d{1,3}([.,]\d+)?\s*°\s*[NSEOW]?/g, '<coord>'],
  [/-?\b\d{1,3}[.,]\d{2,}\s*[,; /]\s*-?\d{1,3}[.,]\d{2,}\b/g, '<coord>'],
  [/\b\d{6,7}([.,]\d+)?\s*[,; /]\s*\d{6,7}([.,]\d+)?\b/g, '<coord>'],
  [/-?\b\d{1,3}[.,]\d{4,}\b/g, '<coord>'],
  [/\b(\d{5}|2[AB]\d{3})\b/g, '<code>'],
  [/([A-Za-z_-]\/)\d+\b/g, '$1<id>'],
  [/\b[A-Za-z0-9]{32,}\b/g, '<secret>'],
  [/@[A-Za-z][A-Za-z0-9_.-]+/g, '@<pseudo>'],
];

const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\/]/g, '\\$&');

function nameRules(names: readonly string[]): RegExp[] {
  const kept = [...new Set(names.map((n) => n.trim()).filter((n) => Array.from(n).length >= 3))];
  kept.sort((a, b) => new TextEncoder().encode(b).length - new TextEncoder().encode(a).length);
  return kept.map((n) => new RegExp(`(^|[^\\p{L}\\p{N}_])${escape(n)}([^\\p{L}\\p{N}_]|$)`, 'giu'));
}

function line(raw: string, names: RegExp[]): string {
  return rules(Array.from(raw).slice(0, MAX_LINE_CHARS).join(''), names);
}

function rules(out: string, names: RegExp[]): string {
  for (const [re, replacement] of RULES) out = out.replace(re, replacement);
  for (const re of names) for (let i = 0; i < 2; i++) out = out.replace(re, '$1<pseudo>$2');
  return out;
}

export function sanitizeLine(raw: string, names: readonly string[] = []): string {
  return line(raw, nameRules(names));
}

function splitLines(raw: string): string[] {
  const lines = raw.split('\n').map((l) => l.replace(/\r$/, ''));
  if (lines.length && lines[lines.length - 1] === '') lines.pop();
  return lines;
}

export function sanitizeText(raw: string, names: readonly string[] = []): string {
  const byName = nameRules(names);
  return splitLines(raw)
    .map((l) => rules(l, byName))
    .join('\n');
}

const REPEAT = / \(×(\d+)\)$/;

const REQUEST = /\b(?:GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS) \S+ (?:[0-9]{3}|réseau)/;

export function similarityKey(line: string): string {
  const s = line.replace(/\b[0-9]+ ms\b/g, '0 ms').replace(/#[0-9A-Fa-f]{3,8}\b|(?:rgba?|hsla?|RGBA?|HSLA?)\([^)]*\)/g, '#');
  const numbers = (t: string) => t.replace(/[0-9]+/g, '0');
  const m = REQUEST.exec(s);
  return m ? numbers(s.slice(0, m.index)) + m[0] + numbers(s.slice(m.index + m[0].length)) : numbers(s);
}

export function collapseRepeats(lines: readonly string[]): string[] {
  const out: { text: string; key: string; count: number }[] = [];
  for (const l of lines) {
    const m = REPEAT.exec(l);
    const text = m ? l.slice(0, m.index) : l;
    const count = m ? Number(m[1]) || 1 : 1;
    const key = similarityKey(text);
    const last = out[out.length - 1];
    if (last && last.key === key) last.count += count;
    else out.push({ text, key, count });
  }
  return out.map((e) => (e.count > 1 ? `${e.text} (×${e.count})` : e.text));
}

export function sanitizeLogs(raw: string, names: readonly string[] = []): string {
  const byName = nameRules(names);
  return collapseRepeats(
    splitLines(raw)
      .slice(-MAX_LINES)
      .map((l) => line(l, byName)),
  ).join('\n');
}
