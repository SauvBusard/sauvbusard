export const TOKEN_FORMAT = /^sbp_[A-Za-z0-9_-]{43}$/;
const MASK = '[jeton masqué]';

let secret: string | null = null;

export function registerSecret(token: string | null): void {
  secret = token;
}

export function redact(value: string): string {
  let out = value;
  if (secret) out = out.split(secret).join(MASK);
  return out.replace(/sbp_[A-Za-z0-9_-]{12,}/g, MASK);
}
