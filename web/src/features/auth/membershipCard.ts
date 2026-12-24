import { apiUrl } from '../../lib/api';
import { authorizedFetch, getAccessToken, manager } from '../../lib/session/index.svelte';
import { ApiError, messageFor, readProblem } from '../../lib/session/problem';
import type { MembershipCard } from '../../lib/session/types';
import { MediaEncodeError } from '../../lib/media/encoder';
import { CARD_TEXT } from './cardLogic';

const TOO_LARGE = 'Image trop lourde (1,5 Mo au plus). Recadrez la carte ou choisissez une autre photo.';
const REFUSED = 'Image refusée : choisissez une autre photo de votre carte.';
const OFFLINE = 'Pas de connexion au serveur. Réessayez quand le réseau revient.';

export const CARD_ERRORS: Record<string, string> = {
  media_too_large: TOO_LARGE,
  payload_too_large: TOO_LARGE,
  media_unsupported_format: REFUSED,
  media_dimensions_exceeded: REFUSED,
  media_orientation_not_applied: REFUSED,
  validation: REFUSED,
  membership_card_not_expected: 'Votre compte n’attend pas de carte d’adhérent.',
  rate_limited: 'Trop d’envois rapprochés. Réessayez dans quelques minutes.',
  storage_full: 'Le serveur est plein. Réessayez plus tard ou prévenez l’association.',
  network: OFFLINE,
};

export function cardErrorMessage(status: number, code: string): string {
  if (CARD_ERRORS[code]) return CARD_ERRORS[code]!;
  if (status === 413) return TOO_LARGE;
  if (status === 422) return REFUSED;
  if (status === 429) return CARD_ERRORS.rate_limited!;
  if (status === 507) return CARD_ERRORS.storage_full!;
  if (status === 0 || status >= 500) return OFFLINE;
  return messageFor(status, code);
}

export function cardFailureMessage(error: unknown): string {
  if (error instanceof ApiError) return cardErrorMessage(error.status, error.code);
  if (error instanceof MediaEncodeError) {
    if (error.code === 'media_dimensions_too_small') return CARD_TEXT.tooSmall;
    if (error.code === 'media_too_large') return TOO_LARGE;
    if (error.code === 'media_unsupported_format') return CARD_TEXT.unsupportedFormat;
    if (error.code === 'media_empty') return CARD_TEXT.empty;
    if (error.code === 'media_not_image') return CARD_TEXT.notImage;
    return CARD_TEXT.unreadable;
  }
  return OFFLINE;
}

export interface XhrLike {
  upload: { onprogress: ((event: { lengthComputable: boolean; loaded: number; total: number }) => void) | null };
  onload: (() => void) | null;
  onerror: (() => void) | null;
  onabort: (() => void) | null;
  status: number;
  responseText: string;
  open(method: string, url: string): void;
  setRequestHeader(name: string, value: string): void;
  send(body: FormData): void;
  abort(): void;
}

export interface UploadDeps {
  createXhr: () => XhrLike;
  token: () => string | null;
  refresh: () => Promise<boolean>;
  url: string;
}

const defaultDeps = (): UploadDeps => ({
  createXhr: () => new XMLHttpRequest() as unknown as XhrLike,
  token: getAccessToken,
  refresh: () => manager.refresh(),
  url: apiUrl('/me/membership-card'),
});

function once(deps: UploadDeps, bytes: Blob, onProgress: (fraction: number) => void, signal?: AbortSignal): Promise<MembershipCard> {
  return new Promise((resolve, reject) => {
    if (signal?.aborted) return reject(new DOMException('Upload aborted', 'AbortError'));
    const xhr = deps.createXhr();
    xhr.open('PUT', deps.url);
    const token = deps.token();
    if (token) xhr.setRequestHeader('Authorization', `Bearer ${token}`);
    xhr.setRequestHeader('Accept', 'application/json');
    xhr.upload.onprogress = (event) => {
      if (event.lengthComputable && event.total > 0) onProgress(event.loaded / event.total);
    };
    const abort = () => xhr.abort();
    signal?.addEventListener('abort', abort, { once: true });
    const done = () => signal?.removeEventListener('abort', abort);
    xhr.onload = () => {
      done();
      if (xhr.status >= 200 && xhr.status < 300) {
        try {
          onProgress(1);
          resolve(JSON.parse(xhr.responseText) as MembershipCard);
        } catch {
          reject(new ApiError(0, null));
        }
        return;
      }
      let problem = null;
      try {
        const body = JSON.parse(xhr.responseText) as { code?: unknown };
        if (typeof body?.code === 'string') problem = body as never;
      } catch {
        problem = null;
      }
      reject(new ApiError(xhr.status, problem));
    };
    xhr.onerror = () => {
      done();
      reject(new ApiError(0, null));
    };
    xhr.onabort = () => {
      done();
      reject(new DOMException('Upload aborted', 'AbortError'));
    };
    const form = new FormData();
    form.set('file', bytes, 'carte.jpg');
    xhr.send(form);
  });
}

export async function uploadMembershipCard(
  bytes: Blob,
  onProgress: (fraction: number) => void,
  signal?: AbortSignal,
  deps: UploadDeps = defaultDeps(),
): Promise<MembershipCard> {
  try {
    return await once(deps, bytes, onProgress, signal);
  } catch (e) {
    if (e instanceof ApiError && e.status === 401 && (await deps.refresh())) return once(deps, bytes, onProgress, signal);
    throw e;
  }
}

export async function fetchMembershipCardBlob(path: string, signal?: AbortSignal): Promise<Blob> {
  let response: Response;
  try {
    response = await authorizedFetch(apiUrl(path), { signal, cache: 'no-store', headers: { Accept: 'image/jpeg' } });
  } catch (e) {
    if (e instanceof DOMException && e.name === 'AbortError') throw e;
    throw new ApiError(0, null);
  }
  if (!response.ok) throw new ApiError(response.status, await readProblem(response));
  return response.blob();
}
