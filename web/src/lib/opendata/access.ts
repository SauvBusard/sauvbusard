import { authorizedFetch } from '../session/index.svelte';

const INACTIVE_CODES = new Set(['account_pending', 'account_rejected', 'account_suspended', 'account_deletion_pending']);
import { readProblem } from '../session/problem';

export type AccessFailure = 'unauthenticated' | 'inactive' | 'offline' | 'unavailable';

const MESSAGES: Record<AccessFailure, string> = {
  unauthenticated: 'Votre session a expiré : reconnectez-vous pour accéder aux données.',
  inactive: 'Votre compte n’est pas (ou plus) actif : les données ne sont accessibles qu’aux membres inscrits et validés.',
  offline: 'Connexion impossible au serveur : vérifiez votre connexion puis réessayez.',
  unavailable: 'Le serveur de données est momentanément indisponible. Réessayez dans un instant.',
};

export class SnapshotAccessError extends Error {
  readonly kind: AccessFailure;
  readonly file: string;
  readonly status: number;

  constructor(kind: AccessFailure, file: string, status = 0) {
    super(MESSAGES[kind]);
    this.name = 'SnapshotAccessError';
    this.kind = kind;
    this.file = file;
    this.status = status;
  }
}

export type Fetcher = (url: string, init?: RequestInit) => Promise<Response>;

export async function snapshotFetch(url: URL, file: string, fresh = false, fetcher: Fetcher = authorizedFetch): Promise<Response> {
  let response: Response;
  try {
    response = await fetcher(url.toString(), { cache: fresh ? 'reload' : 'no-cache', credentials: 'omit' });
  } catch {
    throw new SnapshotAccessError('offline', file);
  }
  if (response.ok) return response;
  if (response.status === 401) throw new SnapshotAccessError('unauthenticated', file, 401);
  if (response.status === 403) {
    const problem = await readProblem(response);
    throw new SnapshotAccessError(problem && INACTIVE_CODES.has(problem.code) ? 'inactive' : 'unavailable', file, 403);
  }
  throw new SnapshotAccessError('unavailable', file, response.status);
}

export function failureOf(error: unknown): AccessFailure {
  return error instanceof SnapshotAccessError ? error.kind : 'unavailable';
}

export function messageOf(error: unknown): string {
  return error instanceof SnapshotAccessError ? error.message : MESSAGES.unavailable;
}
