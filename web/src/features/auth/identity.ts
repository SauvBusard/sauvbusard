export interface IdentityInput {
  firstName: string;
  lastName: string;
  email: string;
}

export type IdentityErrors = Partial<Record<'first_name' | 'last_name' | 'email', string>>;

export const IDENTITY_HELP = 'Visibles des seuls administrateurs, pour vous reconnaître comme adhérent. Aucun e-mail ne vous sera envoyé.';
export const EMAIL_TAKEN = 'Cette adresse e-mail est déjà utilisée par un autre compte.';
export const NAME_MAX = 64;
export const EMAIL_MAX = 254;

export function validEmail(value: string): boolean {
  const s = value.trim();
  if (s.length < 3 || s.length > EMAIL_MAX || /\s/.test(s)) return false;
  const at = s.indexOf('@');
  if (at <= 0 || s.indexOf('@', at + 1) !== -1) return false;
  const domain = s.slice(at + 1);
  return domain.includes('.') && !domain.startsWith('.') && !domain.endsWith('.') && !domain.includes('..');
}

function validName(value: string): boolean {
  const s = value.trim();
  return s.length >= 1 && s.length <= NAME_MAX && !/\p{Cc}/u.test(s);
}

export function identityErrors(input: IdentityInput): IdentityErrors {
  const errors: IdentityErrors = {};
  if (!validName(input.firstName)) errors.first_name = 'Indiquez votre prénom.';
  if (!validName(input.lastName)) errors.last_name = 'Indiquez votre nom.';
  if (!validEmail(input.email)) errors.email = 'Adresse e-mail invalide.';
  return errors;
}

export function identityBody(input: IdentityInput): { first_name: string; last_name: string; email: string } {
  return { first_name: input.firstName.trim(), last_name: input.lastName.trim(), email: input.email.trim() };
}
