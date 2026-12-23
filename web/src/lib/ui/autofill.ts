export const OTP_LENGTH = 6;

export const PASSWORD_RULES = 'minlength: 10; maxlength: 128;';

export function otpDigits(raw: string): string {
  return raw.replace(/\D/g, '').slice(0, OTP_LENGTH);
}

export function groupSecret(secret: string): string {
  return (secret.replace(/\s/g, '').match(/.{1,4}/g) ?? []).join(' ');
}
