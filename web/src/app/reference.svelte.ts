import { config } from './config';

export interface PublicReference {
  privacy_policy_version: string;
  terms_version: string | null;
  data_controller: string;
  privacy_contact_email: string;
  support_contact: string | null;
  registration_open: boolean;
  account_deletion_grace_days: number | null;
  blur_grid_m: number | null;
}

export const reference = $state<{ value: PublicReference | null; status: 'idle' | 'loading' | 'ready' | 'error' }>({
  value: null,
  status: 'idle',
});

let started: Promise<PublicReference | null> | null = null;

function normalize(raw: Record<string, unknown>): PublicReference | null {
  const s = (k: string) => (typeof raw[k] === 'string' && raw[k] ? (raw[k] as string) : null);
  const controller = s('data_controller');
  const email = s('privacy_contact_email');
  if (!controller || !email) return null;
  return {
    privacy_policy_version: s('privacy_policy_version') ?? '',
    terms_version: s('terms_version'),
    data_controller: controller,
    privacy_contact_email: email,
    support_contact: s('support_contact') ?? email,
    registration_open: raw.registration_open !== false,
    account_deletion_grace_days: typeof raw.account_deletion_grace_days === 'number' ? raw.account_deletion_grace_days : null,
    blur_grid_m: typeof raw.blur_grid_m === 'number' ? raw.blur_grid_m : null,
  };
}

async function fetchJson(url: string): Promise<Record<string, unknown> | null> {
  try {
    const response = await fetch(url, { headers: { Accept: 'application/json' }, credentials: 'omit' });
    if (!response.ok || !(response.headers.get('content-type') ?? '').includes('json')) return null;
    return (await response.json()) as Record<string, unknown>;
  } catch {
    return null;
  }
}

export function loadReference(): Promise<PublicReference | null> {
  started ??= (async () => {
    reference.status = 'loading';
    const raw = (await fetchJson(`${config.apiUrl}/reference`)) ?? (await fetchJson(config.publicUrl('legal.json')));
    reference.value = raw ? normalize(raw) : null;
    reference.status = reference.value ? 'ready' : 'error';
    if (!reference.value) started = null;
    return reference.value;
  })();
  return started;
}
