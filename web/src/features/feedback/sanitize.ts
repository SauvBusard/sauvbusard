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
    /\b(farmer_name|farmer_phone|farmer_email|farmer_contact|farmer|agriculteur|exploitant|phone|telephone|tel|email|name|nom|prenom|first_name|last_name|display_name|pseudonym|pseudo|address|adresse|contact)\b(\s*[:=]\s*)("[^"]*"|'[^']*'|[^,;&]+)/gi,
    '$1$2<redacted>',
  ],
  [/\b(lat|lon|lng|latitude|longitude)\b(\s*[:=]\s*)-?\d+(\.\d+)?/gi, '$1$2<coord>'],
  [/([A-Za-z0-9/._~%-])\?[^\s]+/g, '$1?<query>'],
  [/(\/home\/|\/Users\/|[A-Za-z]:\\Users\\)[^/\\\s]+/g, '$1<user>'],
  [/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g, '<email>'],
  [/\b[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\b/g, '<id>'],
  [/\b[0-9A-Fa-f]{16,}\b/g, '<id>'],
  [/(\+33\s?|\b0)[1-9]([\s.-]?\d{2}){4}\b/g, '<phone>'],
  [/\+\d{1,3}([\s.-]?\d){7,14}\b/g, '<phone>'],
  [/\b\d{1,3}(\.\d{1,3}){3}\b/g, '<ip>'],
  [/\b([0-9A-Fa-f]{1,4}:){7}[0-9A-Fa-f]{1,4}\b/g, '<ip>'],
  [/\b([0-9A-Fa-f]{1,4}:)+:([0-9A-Fa-f]{1,4}(:[0-9A-Fa-f]{1,4})*)?/g, '<ip>'],
  [/-?\b\d{1,3}\.\d{3,}\s*[,; /]\s*-?\d{1,3}\.\d{3,}\b/g, '<coord>'],
  [/\b\d{6,7}(\.\d+)?\s*[,; /]\s*\d{6,7}(\.\d+)?\b/g, '<coord>'],
  [/-?\b\d{1,3}\.\d{4,}\b/g, '<coord>'],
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
  let out = Array.from(raw).slice(0, MAX_LINE_CHARS).join('');
  for (const [re, replacement] of RULES) out = out.replace(re, replacement);
  for (const re of names) for (let i = 0; i < 2; i++) out = out.replace(re, '$1<pseudo>$2');
  return out;
}

export function sanitizeLine(raw: string, names: readonly string[] = []): string {
  return line(raw, nameRules(names));
}

export function sanitizeLogs(raw: string, names: readonly string[] = []): string {
  const rules = nameRules(names);
  const lines = raw.split('\n').map((l) => l.replace(/\r$/, ''));
  if (lines.length && lines[lines.length - 1] === '') lines.pop();
  return lines
    .slice(-MAX_LINES)
    .map((l) => line(l, rules))
    .join('\n');
}
