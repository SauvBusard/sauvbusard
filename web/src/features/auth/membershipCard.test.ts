import { describe, expect, it, vi } from 'vitest';
import { MediaEncodeError } from '../../lib/media/encoder';
import { ApiError } from '../../lib/session/problem';
import { CARD_ERRORS, cardErrorMessage, cardFailureMessage, uploadMembershipCard, type UploadDeps, type XhrLike } from './membershipCard';

class FakeXhr implements XhrLike {
  upload: XhrLike['upload'] = { onprogress: null };
  onload: (() => void) | null = null;
  onerror: (() => void) | null = null;
  onabort: (() => void) | null = null;
  status = 0;
  responseText = '';
  headers: Record<string, string> = {};
  method = '';
  url = '';
  sent: FormData | null = null;
  aborted = false;
  open(method: string, url: string) {
    this.method = method;
    this.url = url;
  }
  setRequestHeader(name: string, value: string) {
    this.headers[name] = value;
  }
  send(body: FormData) {
    this.sent = body;
  }
  abort() {
    this.aborted = true;
    this.onabort?.();
  }
  reply(status: number, body: unknown) {
    this.status = status;
    this.responseText = JSON.stringify(body);
    this.onload?.();
  }
}

function setup(token: string | null = 'tok') {
  const xhrs: FakeXhr[] = [];
  const refresh = vi.fn(async () => true);
  const deps: UploadDeps = {
    createXhr: () => {
      const x = new FakeXhr();
      xhrs.push(x);
      return x;
    },
    token: () => token,
    refresh,
    url: 'http://api.test/api/v1/me/membership-card',
  };
  return { xhrs, deps, refresh };
}

const CARD = { state: 'submitted', submitted_at: '2026-12-22T09:00:00Z', resubmit_reason: null, requested_at: null, verified_at: null };
const bytes = () => new Blob([new Uint8Array([0xff, 0xd8, 0xff])], { type: 'image/jpeg' });

describe('error table', () => {
  it('covers every code of the contract with the exact French text', () => {
    const tooLarge = 'Image trop lourde (1,5 Mo au plus). Recadrez la carte ou choisissez une autre photo.';
    const refused = 'Image refusée : choisissez une autre photo de votre carte.';
    expect(cardErrorMessage(413, 'payload_too_large')).toBe(tooLarge);
    expect(cardErrorMessage(422, 'media_too_large')).toBe(tooLarge);
    for (const code of ['media_unsupported_format', 'media_dimensions_exceeded', 'media_orientation_not_applied', 'validation']) expect(cardErrorMessage(422, code)).toBe(refused);
    expect(cardErrorMessage(409, 'membership_card_not_expected')).toBe('Votre compte n’attend pas de carte d’adhérent.');
    expect(cardErrorMessage(429, 'rate_limited')).toBe('Trop d’envois rapprochés. Réessayez dans quelques minutes.');
    expect(cardErrorMessage(507, 'storage_full')).toBe('Le serveur est plein. Réessayez plus tard ou prévenez l’association.');
    expect(cardErrorMessage(0, 'network')).toBe('Pas de connexion au serveur. Réessayez quand le réseau revient.');
    expect(cardErrorMessage(503, 'unavailable')).toBe('Pas de connexion au serveur. Réessayez quand le réseau revient.');
    expect(Object.keys(CARD_ERRORS).sort()).toEqual(
      ['media_dimensions_exceeded', 'media_orientation_not_applied', 'media_too_large', 'media_unsupported_format', 'membership_card_not_expected', 'network', 'payload_too_large', 'rate_limited', 'storage_full', 'validation'].sort(),
    );
  });

  it('falls back on the status when the code is unknown', () => {
    expect(cardErrorMessage(413, 'internal')).toContain('Image trop lourde');
    expect(cardErrorMessage(500, 'internal')).toContain('Pas de connexion');
  });

  it('maps local preparation failures', () => {
    expect(cardFailureMessage(new MediaEncodeError('media_dimensions_too_small'))).toBe('Image trop petite : photographiez la carte de plus près.');
    expect(cardFailureMessage(new MediaEncodeError('media_decode_failed'))).toBe('Impossible de lire cette image. Essayez une photo JPEG ou PNG, ou une autre image.');
    expect(cardFailureMessage(new MediaEncodeError('media_unsupported_format'))).toContain('HEIC');
    expect(cardFailureMessage(new MediaEncodeError('media_unsupported_format'))).toContain('JPEG ou PNG');
    expect(cardFailureMessage(new MediaEncodeError('media_empty'))).toBe('Le fichier est vide. Choisissez une autre image.');
    expect(cardFailureMessage(new MediaEncodeError('media_not_image'))).toContain('PDF');
    expect(cardFailureMessage(new MediaEncodeError('media_too_large'))).toContain('Image trop lourde');
    expect(cardFailureMessage(new ApiError(429, { type: '', title: '', status: 429, code: 'rate_limited' }))).toContain('Trop d’envois');
  });
});

describe('uploadMembershipCard', () => {
  it('sends a PUT with the bearer token and the file field', async () => {
    const { xhrs, deps } = setup();
    const done = uploadMembershipCard(bytes(), () => undefined, undefined, deps);
    const x = xhrs[0]!;
    expect(x.method).toBe('PUT');
    expect(x.url).toBe('http://api.test/api/v1/me/membership-card');
    expect(x.headers.Authorization).toBe('Bearer tok');
    expect(x.sent!.get('file')).toBeInstanceOf(Blob);
    x.reply(200, CARD);
    await expect(done).resolves.toEqual(CARD);
  });

  it('reports progress as a fraction and ends at 1', async () => {
    const { xhrs, deps } = setup();
    const seen: number[] = [];
    const done = uploadMembershipCard(bytes(), (f) => seen.push(f), undefined, deps);
    const x = xhrs[0]!;
    x.upload.onprogress?.({ lengthComputable: true, loaded: 25, total: 100 });
    x.upload.onprogress?.({ lengthComputable: false, loaded: 0, total: 0 });
    x.upload.onprogress?.({ lengthComputable: true, loaded: 100, total: 100 });
    x.reply(200, CARD);
    await done;
    expect(seen).toEqual([0.25, 1, 1]);
  });

  it('rejects with the problem code of the server', async () => {
    const { xhrs, deps } = setup();
    const done = uploadMembershipCard(bytes(), () => undefined, undefined, deps);
    xhrs[0]!.reply(422, { type: 'about:blank', title: 'x', status: 422, code: 'media_unsupported_format' });
    const error = (await done.catch((e) => e)) as ApiError;
    expect(error).toBeInstanceOf(ApiError);
    expect(error.code).toBe('media_unsupported_format');
    expect(cardFailureMessage(error)).toContain('Image refusée');
  });

  it('turns a network error into a status 0 error', async () => {
    const { xhrs, deps } = setup();
    const done = uploadMembershipCard(bytes(), () => undefined, undefined, deps);
    xhrs[0]!.onerror?.();
    const error = (await done.catch((e) => e)) as ApiError;
    expect(error.status).toBe(0);
    expect(cardFailureMessage(error)).toContain('Pas de connexion');
  });

  it('survives a non JSON error body', async () => {
    const { xhrs, deps } = setup();
    const done = uploadMembershipCard(bytes(), () => undefined, undefined, deps);
    xhrs[0]!.status = 502;
    xhrs[0]!.responseText = '<html>';
    xhrs[0]!.onload?.();
    const error = (await done.catch((e) => e)) as ApiError;
    expect(error.status).toBe(502);
  });

  it('refreshes the session once on 401 and sends again', async () => {
    const { xhrs, deps, refresh } = setup();
    const done = uploadMembershipCard(bytes(), () => undefined, undefined, deps);
    xhrs[0]!.reply(401, { type: '', title: '', status: 401, code: 'token_expired' });
    await vi.waitFor(() => expect(xhrs).toHaveLength(2));
    xhrs[1]!.reply(200, CARD);
    await expect(done).resolves.toEqual(CARD);
    expect(refresh).toHaveBeenCalledTimes(1);
  });

  it('does not loop when the refresh fails', async () => {
    const { xhrs, deps, refresh } = setup();
    refresh.mockResolvedValue(false);
    const done = uploadMembershipCard(bytes(), () => undefined, undefined, deps);
    xhrs[0]!.reply(401, { type: '', title: '', status: 401, code: 'unauthorized' });
    const error = (await done.catch((e) => e)) as ApiError;
    expect(error.status).toBe(401);
    expect(xhrs).toHaveLength(1);
  });

  it('aborts on signal', async () => {
    const { xhrs, deps } = setup();
    const controller = new AbortController();
    const done = uploadMembershipCard(bytes(), () => undefined, controller.signal, deps);
    controller.abort();
    expect(xhrs[0]!.aborted).toBe(true);
    await expect(done).rejects.toMatchObject({ name: 'AbortError' });
  });
});
