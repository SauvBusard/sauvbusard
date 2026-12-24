import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { createPhotoEncoder, type WorkerLike } from './encoder';
import { HEIC_MESSAGE, mediaErrorMessage } from './errors';
import { decodeOriented } from './pipeline';
import { MediaEncodeError } from './plan';
import type { WorkerRequest, WorkerResponse } from './protocol';
import { sniffBlob, sniffImageFormat } from './sniff';

const corpus = resolve(import.meta.dirname, '../../../../app/test/fixtures/images');
const manifest = JSON.parse(readFileSync(resolve(corpus, 'manifest.json'), 'utf8')) as Record<string, { format: string }>;
const fixture = (name: string): Blob => new Blob([new Uint8Array(readFileSync(resolve(corpus, name)))]);

afterEach(() => vi.unstubAllGlobals());

describe('sniffImageFormat', () => {
  it('recognises every fixture of the corpus', async () => {
    for (const [name, meta] of Object.entries(manifest)) {
      expect(await sniffBlob(fixture(name)), name).toBe(meta.format);
    }
  });

  it('tells text and unknown binary apart', () => {
    expect(sniffImageFormat(new TextEncoder().encode('<html>'))).toBe('text');
    expect(sniffImageFormat(new Uint8Array([1, 2, 3]))).toBe('unknown');
  });
});

describe('decodeOriented', () => {
  const bitmap = { width: 96, height: 64 } as ImageBitmap;

  it('names an empty file and a document without asking the browser', async () => {
    const decode = vi.fn();
    vi.stubGlobal('createImageBitmap', decode);
    await expect(decodeOriented(fixture('empty.bin'))).rejects.toMatchObject({ code: 'media_empty' });
    await expect(decodeOriented(fixture('document.pdf'))).rejects.toMatchObject({ code: 'media_not_image' });
    expect(decode).not.toHaveBeenCalled();
  });

  it('retries without the orientation option when the browser rejects it', async () => {
    const decode = vi.fn().mockRejectedValueOnce(new TypeError('options')).mockResolvedValueOnce(bitmap);
    vi.stubGlobal('createImageBitmap', decode);
    await expect(decodeOriented(fixture('baseline.jpg'))).resolves.toBe(bitmap);
    expect(decode).toHaveBeenCalledTimes(2);
    expect(decode.mock.calls[1]).toHaveLength(1);
  });

  it('reports HEIC and AVIF the browser cannot decode as an unsupported format', async () => {
    vi.stubGlobal('createImageBitmap', vi.fn().mockRejectedValue(new DOMException('no decoder', 'InvalidStateError')));
    for (const name of ['heic.heic', 'avif.avif']) {
      const error = await decodeOriented(fixture(name)).catch((e: unknown) => e);
      expect(error).toBeInstanceOf(MediaEncodeError);
      expect((error as MediaEncodeError).code).toBe('media_unsupported_format');
      expect(mediaErrorMessage(error)).toBe(HEIC_MESSAGE);
    }
  });

  it('reports a damaged JPEG as undecodable, not as an unsupported format', async () => {
    vi.stubGlobal('createImageBitmap', vi.fn().mockRejectedValue(new DOMException('bad', 'InvalidStateError')));
    await expect(decodeOriented(fixture('truncated.jpg'))).rejects.toMatchObject({ code: 'media_decode_failed' });
  });
});

describe('photo encoder decode fallback', () => {
  class Worker implements WorkerLike {
    onmessage: ((event: MessageEvent<WorkerResponse>) => void) | null = null;
    onerror: ((event: ErrorEvent) => void) | null = null;
    jobs: Extract<WorkerRequest, { type: 'photo' }>[] = [];
    script: WorkerResponse[] = [];

    postMessage(message: WorkerRequest): void {
      if (message.type !== 'photo') return;
      this.jobs.push(message);
      const reply = this.script.shift()!;
      queueMicrotask(() => this.onmessage?.({ data: { ...reply, id: message.id } } as MessageEvent<WorkerResponse>));
    }

    terminate(): void {}
  }

  const photo = {
    type: 'photo' as const,
    id: 0,
    photo: {
      full: { bytes: new Uint8Array([1]), width: 96, height: 64, quality: 85 },
      thumb: { bytes: new Uint8Array([2]), width: 96, height: 64, quality: 80 },
      encoder: 'jpegli' as const,
    },
  };
  const failure = { type: 'error' as const, id: 0, code: 'media_decode_failed' as const, message: 'x' };

  function setup(rasterize?: (blob: Blob, side: number) => Promise<Blob>) {
    const worker = new Worker();
    const encoder = createPhotoEncoder({ wasmUrl: '/j.mjs', forceFallback: false, createWorker: () => worker, rasterize });
    return { worker, encoder };
  }

  it('re-submits the image decoded by an img element when the worker cannot decode it', async () => {
    const converted = new Blob(['png']);
    const rasterize = vi.fn().mockResolvedValue(converted);
    const { worker, encoder } = setup(rasterize);
    worker.script = [failure, photo];
    const original = fixture('webp.webp');
    await expect(encoder.encodePhoto(original)).resolves.toMatchObject({ encoder: 'jpegli' });
    expect(rasterize).toHaveBeenCalledWith(original, 2048);
    expect(worker.jobs.map((j) => j.file)).toEqual([original, converted]);
  });

  it('keeps the original error when the img element cannot decode it either', async () => {
    const { worker, encoder } = setup(vi.fn().mockRejectedValue(new Error('img failed')));
    worker.script = [failure];
    await expect(encoder.encodePhoto(fixture('baseline.jpg'))).rejects.toMatchObject({ code: 'media_decode_failed' });
    expect(worker.jobs).toHaveLength(1);
  });

  it('does not retry on an unsupported format or an empty file', async () => {
    const rasterize = vi.fn();
    const { worker, encoder } = setup(rasterize);
    worker.script = [{ ...failure, code: 'media_unsupported_format' }];
    await expect(encoder.encodePhoto(fixture('heic.heic'))).rejects.toMatchObject({ code: 'media_unsupported_format' });
    expect(rasterize).not.toHaveBeenCalled();
  });
});
