const KEY = 'sb.u.security_seen';

export function readSeen(): string | null {
  try {
    return localStorage.getItem(KEY);
  } catch {
    return null;
  }
}

export function writeSeen(at: string): void {
  try {
    localStorage.setItem(KEY, at);
  } catch {
    return;
  }
}
