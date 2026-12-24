import { describe, expect, it, vi } from 'vitest';
import { MediaEncodeError, type EncodedPhoto } from '../../lib/media/encoder';
import { NO_EDIT } from '../../lib/media/imageEdit';
import { CardPrep, type PrepDeps } from './cardPrep.svelte';

const photo = (encoder: 'jpegli' | 'canvas' = 'jpegli'): EncodedPhoto => ({
  full: { bytes: new Uint8Array([1, 2, 3]), quality: 85, width: 1200, height: 760 },
  thumb: { bytes: new Uint8Array([1]), quality: 80, width: 400, height: 253 },
  encoder,
});

function setup(over: Partial<PrepDeps> = {}) {
  let n = 0;
  const revoked: string[] = [];
  const close = vi.fn();
  const deps: PrepDeps = {
    encode: vi.fn(async () => photo()),
    decode: vi.fn(async () => ({ width: 1200, height: 760, close }) as unknown as ImageBitmap),
    render: vi.fn(async () => new Blob(['edited'])),
    urls: { create: () => `blob:prep-${++n}`, revoke: (u) => revoked.push(u) },
    ...over,
  };
  const prep = new CardPrep({ maxLongSide: 2048, minShortSide: 64, maxBytes: 1_572_864 }, deps);
  return { prep, deps, revoked, close };
}

const file = () => new File(['x'], 'carte.jpg', { type: 'image/jpeg' });

describe('CardPrep states', () => {
  it('starts empty, prepares, then is ready with a preview URL and the full image only', async () => {
    const { prep, deps } = setup();
    expect(prep.phase).toBe('empty');
    const done = prep.pick(file());
    expect(prep.phase).toBe('preparing');
    await done;
    expect(prep.phase).toBe('ready');
    expect(prep.prepared?.bytes).toEqual(new Uint8Array([1, 2, 3]));
    expect(prep.prepared?.reducedCompression).toBe(false);
    expect(prep.previewUrl).toBe('blob:prep-1');
    expect(deps.encode).toHaveBeenCalledWith(expect.any(File), { maxLongSide: 2048, minShortSide: 64, maxBytes: 1_572_864 }, expect.any(AbortSignal));
  });

  it('flags the reduced compression fallback', async () => {
    const { prep } = setup({ encode: vi.fn(async () => photo('canvas')) });
    await prep.pick(file());
    expect(prep.prepared?.reducedCompression).toBe(true);
  });

  it('shows the exact message for a too small image', async () => {
    const { prep } = setup({
      encode: vi.fn(async () => {
        throw new MediaEncodeError('media_dimensions_too_small');
      }),
    });
    await prep.pick(file());
    expect(prep.phase).toBe('error');
    expect(prep.error).toBe('Image trop petite : photographiez la carte de plus près.');
    expect(prep.prepared).toBeNull();
    expect(prep.previewUrl).toBeNull();
  });

  it('shows the unreadable message for a decode failure and for any other failure', async () => {
    const decode = setup({
      encode: vi.fn(async () => {
        throw new MediaEncodeError('media_decode_failed');
      }),
    });
    await decode.prep.pick(file());
    expect(decode.prep.error).toBe('Impossible de lire cette image. Essayez une photo JPEG ou PNG, ou une autre image.');
    const other = setup({
      encode: vi.fn(async () => {
        throw new Error('boom');
      }),
    });
    await other.prep.pick(file());
    expect(other.prep.error).toBe('Impossible de lire cette image. Essayez une photo JPEG ou PNG, ou une autre image.');
  });

  it('recovers from an error with another file', async () => {
    let fail = true;
    const { prep } = setup({
      encode: vi.fn(async () => {
        if (fail) throw new MediaEncodeError('media_decode_failed');
        return photo();
      }),
    });
    await prep.pick(file());
    fail = false;
    await prep.pick(file());
    expect(prep.phase).toBe('ready');
    expect(prep.error).toBeNull();
  });
});

describe('CardPrep blob URLs', () => {
  it('revokes the preview when the picture changes and when cleared', async () => {
    const { prep, revoked } = setup();
    await prep.pick(file());
    await prep.pick(file());
    expect(revoked).toEqual(['blob:prep-1']);
    prep.clear();
    expect(revoked).toEqual(['blob:prep-1', 'blob:prep-2']);
    expect(prep.phase).toBe('empty');
    expect(prep.previewUrl).toBeNull();
  });

  it('revokes on dispose and closes the decoded bitmap', async () => {
    const { prep, revoked, close } = setup();
    await prep.pick(file());
    await prep.bitmap();
    prep.dispose();
    expect(revoked).toEqual(['blob:prep-1']);
    expect(close).toHaveBeenCalledTimes(1);
  });

  it('revokes the preview when preparation fails after a ready state', async () => {
    let fail = false;
    const { prep, revoked } = setup({
      encode: vi.fn(async () => {
        if (fail) throw new MediaEncodeError('media_decode_failed');
        return photo();
      }),
    });
    await prep.pick(file());
    fail = true;
    await prep.pick(file());
    expect(revoked).toEqual(['blob:prep-1']);
    expect(prep.previewUrl).toBeNull();
  });
});

describe('CardPrep retouch', () => {
  it('renders the edit and encodes the result', async () => {
    const { prep, deps } = setup();
    await prep.pick(file());
    await prep.retouch({ rotation: 90, crop: null, brightness: 0 });
    expect(deps.render).toHaveBeenCalledWith(expect.anything(), { rotation: 90, crop: null, brightness: 0 }, 2048);
    expect(prep.phase).toBe('ready');
    expect(prep.edit.rotation).toBe(90);
  });

  it('an identity edit re-encodes the original file', async () => {
    const { prep, deps } = setup();
    await prep.pick(file());
    await prep.retouch({ ...NO_EDIT });
    expect(deps.render).not.toHaveBeenCalled();
    expect(deps.encode).toHaveBeenCalledTimes(2);
  });
});
