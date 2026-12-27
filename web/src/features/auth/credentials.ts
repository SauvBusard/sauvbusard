export const PSEUDONYM_MIN = 3;
export const PSEUDONYM_MAX = 32;
export const PASSWORD_MIN = 10;
export const PASSWORD_MAX = 128;

export const PSEUDONYM_HELP = '3 à 32 caractères, sans espace ni accent : lettres, chiffres, point, tiret, tiret bas. Public : affiché sur vos observations.';
export const PSEUDONYM_RULES = '3 à 32 caractères, sans espace ni accent : lettres, chiffres, point, tiret, tiret bas';
export const PASSWORD_HELP = '10 caractères minimum ; une phrase de passe est idéale.';
export const PASSWORD_OK = 'Longueur suffisante';

const ALLOWED = /^[A-Za-z0-9_.-]$/;

const plural = (n: number) => (n === 1 ? `${n} caractère` : `${n} caractères`);

export function pseudonymProblem(value: string, complete: boolean): string | null {
  const chars = Array.from(value);
  const bad = chars.find((c) => !ALLOWED.test(c));
  if (bad !== undefined) {
    const shown = bad.trim() === '' ? 'espace' : bad;
    return `« ${shown} » n’est pas autorisé : lettres sans accent, chiffres, point, tiret, tiret bas`;
  }
  if (chars.length > PSEUDONYM_MAX) return `${PSEUDONYM_MAX} caractères maximum (${chars.length} saisis)`;
  if (complete && chars.length < PSEUDONYM_MIN) return `Encore ${plural(PSEUDONYM_MIN - chars.length)} (${PSEUDONYM_MIN} minimum)`;
  return null;
}

export interface PasswordStatus {
  message: string;
  ok: boolean;
  failed: boolean;
}

export function passwordStatus(length: number, showError: boolean): PasswordStatus {
  if (length === 0 && !showError) return { message: PASSWORD_HELP, ok: false, failed: false };
  if (length > PASSWORD_MAX) return { message: `${PASSWORD_MAX} caractères maximum (${length} saisis)`, ok: false, failed: showError };
  if (length < PASSWORD_MIN) return { message: `Encore ${plural(PASSWORD_MIN - length)}`, ok: false, failed: showError };
  return { message: PASSWORD_OK, ok: true, failed: false };
}

export function passwordValid(length: number): boolean {
  return length >= PASSWORD_MIN && length <= PASSWORD_MAX;
}
