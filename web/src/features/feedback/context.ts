import { sanitizeLine } from './sanitize';

export interface ContextEnv {
  version: string;
  userAgent: string;
  platformHint: string | null;
  width: number;
  height: number;
  dpr: number;
  locale: string;
  theme: string;
  online: boolean;
  route: string | null;
}

export type FeedbackContext = Record<string, string>;

const OS: [RegExp, string][] = [
  [/Windows NT 10/, 'Windows 10+'],
  [/Windows/, 'Windows'],
  [/Android (\d+)/, 'Android $1'],
  [/(iPhone|iPad).*OS (\d+)/, 'iOS $2'],
  [/Mac OS X/, 'macOS'],
  [/CrOS/, 'ChromeOS'],
  [/Linux/, 'Linux'],
];

const BROWSERS: [RegExp, string][] = [
  [/Edg\/(\d+)/, 'Edge $1'],
  [/Firefox\/(\d+)/, 'Firefox $1'],
  [/Chrome\/(\d+)/, 'Chrome $1'],
  [/Version\/(\d+).*Safari/, 'Safari $1'],
];

function family(ua: string, table: [RegExp, string][]): string | null {
  for (const [re, label] of table) {
    const m = re.exec(ua);
    if (m) return label.replace(/\$(\d)/g, (_, i: string) => m[Number(i)] ?? '');
  }
  return null;
}

export function osVersion(ua: string, platformHint: string | null): string {
  const os = family(ua, OS) ?? platformHint ?? 'inconnu';
  const browser = family(ua, BROWSERS);
  return browser ? `${os}, ${browser}` : os;
}

export function deviceClass(width: number): 'phone' | 'tablet' | 'desktop' {
  return width < 600 ? 'phone' : width < 1024 ? 'tablet' : 'desktop';
}

export function buildContext(env: ContextEnv, names: readonly string[] = []): FeedbackContext {
  const raw: FeedbackContext = {
    app_version: env.version,
    platform: 'web',
    os_version: osVersion(env.userAgent, env.platformHint),
    device_class: deviceClass(env.width),
    screen: `${env.width}x${env.height}@${Math.round(env.dpr * 100) / 100}`,
    locale: env.locale,
    theme: env.theme,
    network: env.online ? 'online' : 'offline',
    route: env.route ?? 'inconnue',
  };
  return Object.fromEntries(Object.entries(raw).map(([k, v]) => [k, sanitizeLine(v, names).slice(0, 120)]));
}
