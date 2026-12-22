export interface Legal {
  dataController: string;
  contactEmail: string;
  policyVersion: string | null;
}

export function parseLegal(raw: unknown): Legal | null {
  if (typeof raw !== 'object' || raw === null) return null;
  const o = raw as Record<string, unknown>;
  const controller = o.data_controller;
  const email = o.privacy_contact_email;
  if (typeof controller !== 'string' || typeof email !== 'string' || !controller || !email) return null;
  return {
    dataController: controller,
    contactEmail: email,
    policyVersion: typeof o.privacy_policy_version === 'string' ? o.privacy_policy_version : null,
  };
}

export async function fetchLegal(url: string): Promise<Legal | null> {
  try {
    const response = await fetch(url, { headers: { Accept: 'application/json' } });
    if (!response.ok) return null;
    if (!(response.headers.get('content-type') ?? '').includes('json')) return null;
    return parseLegal(await response.json());
  } catch {
    return null;
  }
}
