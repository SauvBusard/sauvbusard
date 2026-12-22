import { describe, expect, it, vi } from 'vitest';
import { selectBackend, type JpegBackend } from './backends';
import { createPhotoEncoder, type WorkerLike } from './encoder';
import type { WorkerRequest, WorkerResponse } from './protocol';

class FakeWorker implements WorkerLike {
  onmessage: ((event: MessageEvent<WorkerResponse>) => void) | null = null;
  onerror: ((event: ErrorEvent) => void) | null = null;
  sent: { message: WorkerRequest; transfer: Transferable[] | undefined }[] = [];
  terminated = false;

  postMessage(message: WorkerRequest, transfer?: Transferable[]): void {
    this.sent.push({ message, transfer });
  }

  terminate(): void {
    this.terminated = true;
  }

  lastId(): number {
    const last = this.sent.at(-1)?.message;
    if (!last || last.type === 'init') throw new Error('no job sent');
    return last.id;
  }

  answer(response: WorkerResponse): void {
    this.onmessage?.({ data: response } as MessageEvent<WorkerResponse>);
  }
}

function setup(forceFallback = false) {
  const workers: FakeWorker[] = [];
  const encoder = createPhotoEncoder({
    wasmUrl: '/jpegli/jpegli.mjs',
    forceFallback,
    createWorker: () => {
      const w = new FakeWorker();
      workers.push(w);
      return w;
    },
  });
  return { encoder, workers };
}

const pixelsInput = () => ({
  pixels: new ArrayBuffer(12),
  width: 2,
  height: 2,
  channels: 3 as const,
  quality: 85,
  progressive: true,
});

describe('createPhotoEncoder', () => {
  it('starts no worker before the first encode', () => {
    const { workers } = setup();
    expect(workers).toHaveLength(0);
  });

  it('initialises the worker with the wasm url and the fallback flag', async () => {
    const { encoder, workers } = setup(true);
    const done = encoder.encodePixels(pixelsInput());
    const w = workers[0]!;
    expect(w.sent[0]!.message).toEqual({ type: 'init', wasmUrl: '/jpegli/jpegli.mjs', forceFallback: true });
    w.answer({ type: 'pixels', id: w.lastId(), bytes: new Uint8Array([0xff, 0xd8]), encoder: 'canvas' });
    await expect(done).resolves.toMatchObject({ encoder: 'canvas' });
  });

  it('transfers the pixel buffer instead of copying it', () => {
    const { encoder, workers } = setup();
    const input = pixelsInput();
    void encoder.encodePixels(input);
    expect(workers[0]!.sent[1]!.transfer).toEqual([input.pixels]);
  });

  it('runs one job at a time in order', async () => {
    const { encoder, workers } = setup();
    const first = encoder.encodePixels(pixelsInput());
    const second = encoder.encodePixels(pixelsInput());
    const w = workers[0]!;
    expect(w.sent).toHaveLength(2);
    w.answer({ type: 'pixels', id: w.lastId(), bytes: new Uint8Array([1]), encoder: 'jpegli' });
    await first;
    expect(w.sent).toHaveLength(3);
    w.answer({ type: 'pixels', id: w.lastId(), bytes: new Uint8Array([2]), encoder: 'jpegli' });
    await expect(second).resolves.toMatchObject({ bytes: new Uint8Array([2]) });
  });

  it('cancels the running job by terminating the worker and continues on a fresh one', async () => {
    const { encoder, workers } = setup();
    const ctrl = new AbortController();
    const running = encoder.encodePixels(pixelsInput(), ctrl.signal);
    const next = encoder.encodePixels(pixelsInput());
    ctrl.abort();
    await expect(running).rejects.toMatchObject({ name: 'AbortError' });
    expect(workers[0]!.terminated).toBe(true);
    const fresh = workers[1]!;
    expect(fresh.sent[0]!.message.type).toBe('init');
    fresh.answer({ type: 'pixels', id: fresh.lastId(), bytes: new Uint8Array([3]), encoder: 'jpegli' });
    await expect(next).resolves.toMatchObject({ bytes: new Uint8Array([3]) });
  });

  it('drops a queued job on abort without touching the worker', async () => {
    const { encoder, workers } = setup();
    const ctrl = new AbortController();
    const running = encoder.encodePixels(pixelsInput());
    const queued = encoder.encodePixels(pixelsInput(), ctrl.signal);
    ctrl.abort();
    await expect(queued).rejects.toMatchObject({ name: 'AbortError' });
    const w = workers[0]!;
    expect(w.terminated).toBe(false);
    w.answer({ type: 'pixels', id: w.lastId(), bytes: new Uint8Array([4]), encoder: 'jpegli' });
    await running;
    expect(w.sent).toHaveLength(2);
  });

  it('rejects at once with an already aborted signal', async () => {
    const { encoder, workers } = setup();
    await expect(encoder.encodePixels(pixelsInput(), AbortSignal.abort())).rejects.toMatchObject({
      name: 'AbortError',
    });
    expect(workers).toHaveLength(0);
  });

  it('maps worker errors to MediaEncodeError codes', async () => {
    const { encoder, workers } = setup();
    const done = encoder.encodePhoto(new Blob([]));
    const w = workers[0]!;
    const request = w.sent[1]!.message;
    expect(request).toMatchObject({ type: 'photo', options: { maxLongSide: 2048, thumbLongSide: 400 } });
    w.answer({ type: 'error', id: w.lastId(), code: 'media_too_large', message: 'too big' });
    await expect(done).rejects.toMatchObject({ name: 'MediaEncodeError', code: 'media_too_large' });
  });

  it('fails the running job when the worker crashes', async () => {
    const { encoder, workers } = setup();
    const done = encoder.encodePixels(pixelsInput());
    workers[0]!.onerror?.({ message: 'boom' } as ErrorEvent);
    await expect(done).rejects.toMatchObject({ code: 'media_encode_failed' });
    expect(workers[0]!.terminated).toBe(true);
  });

  it('rejects everything on dispose', async () => {
    const { encoder, workers } = setup();
    const a = encoder.encodePixels(pixelsInput());
    const b = encoder.encodePixels(pixelsInput());
    encoder.dispose();
    await expect(a).rejects.toMatchObject({ name: 'AbortError' });
    await expect(b).rejects.toMatchObject({ name: 'AbortError' });
    expect(workers[0]!.terminated).toBe(true);
  });
});

describe('selectBackend', () => {
  const fake = (name: 'jpegli' | 'canvas') => ({ name }) as JpegBackend;

  it('uses jpegli when it loads', async () => {
    await expect(selectBackend(async () => fake('jpegli'), () => fake('canvas'), false)).resolves.toMatchObject({
      name: 'jpegli',
    });
  });

  it('falls back to canvas only when jpegli fails to load', async () => {
    const backend = await selectBackend(
      () => Promise.reject(new Error('CompileError: SIMD unsupported')),
      () => fake('canvas'),
      false,
    );
    expect(backend.name).toBe('canvas');
  });

  it('never loads jpegli when the fallback is forced', async () => {
    const load = vi.fn(async () => fake('jpegli'));
    const backend = await selectBackend(load, () => fake('canvas'), true);
    expect(backend.name).toBe('canvas');
    expect(load).not.toHaveBeenCalled();
  });
});
