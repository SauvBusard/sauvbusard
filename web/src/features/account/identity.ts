import type { Me } from '../../lib/session/types';
import type { IdentityInput } from '../auth/identity';

export function identityPatch(me: Pick<Me, 'first_name' | 'last_name' | 'email'> | null, input: IdentityInput): Record<string, string> {
  const patch: Record<string, string> = {};
  const fields: [keyof IdentityInput, 'first_name' | 'last_name' | 'email'][] = [
    ['firstName', 'first_name'],
    ['lastName', 'last_name'],
    ['email', 'email'],
  ];
  for (const [key, field] of fields) {
    const value = input[key].trim();
    if (value !== (me?.[field] ?? '')) patch[field] = value;
  }
  return patch;
}
