import { rasterizeWithImg } from './imgFallback';
import { MediaEncodeError, PHOTO_DEFAULTS, type PhotoOptions } from './plan';
import type { EncodedPhoto, EncoderName, WorkerRequest, WorkerResponse } from './protocol';

export type { EncodedImage, EncodedPhoto, EncoderName } from './protocol';
export { MediaEncodeError, PHOTO_DEFAULTS, POSTER_DEFAULTS, type PhotoOptions } from './plan';

export interface WorkerLike {
  postMessage(message: WorkerRequest, transfer?: Transferable[]): void;
  terminate(): void;
  onmessage: ((event: MessageEvent<WorkerResponse>) => void) | null;
  onerror: ((event: ErrorEvent) => void) | null;
}

export interface PhotoEncoderConfig {
  wasmUrl: string;
  forceFallback: boolean;
  createWorker: () => WorkerLike;
  rasterize?: (blob: Blob, maxLongSide: number) => Promise<Blob>;
}

export interface PixelsInput {
  pixels: ArrayBuffer;
  width: number;
  height: number;
  channels: 3 | 4;
  quality: number;
  progressive: boolean;
}

export interface PhotoEncoder {
  encodePhoto(file: Blob, options?: Partial<PhotoOptions>, signal?: AbortSignal): Promise<EncodedPhoto>;
  encodePixels(input: PixelsInput, signal?: AbortSignal): Promise<{ bytes: Uint8Array; encoder: EncoderName }>;
  dispose(): void;
}

type Job = {
  id: number;
  request: WorkerRequest;
  transfer: Transferable[];
  signal: AbortSignal | undefined;
  resolve: (response: WorkerResponse) => void;
  reject: (err: unknown) => void;
};

function abortError(): DOMException {
  return new DOMException('Encoding aborted', 'AbortError');
}

export function createPhotoEncoder(config: PhotoEncoderConfig): PhotoEncoder {
  let worker: WorkerLike | null = null;
  let active: Job | null = null;
  const queue: Job[] = [];
  let nextId = 1;

  const kill = () => {
    worker?.terminate();
    worker = null;
  };

  const spawn = (): WorkerLike => {
    const w = config.createWorker();
    w.onmessage = (event) => {
      const job = active;
      if (!job || event.data.id !== job.id) return;
      finish(job);
      if (event.data.type === 'error') job.reject(new MediaEncodeError(event.data.code, event.data.message));
      else job.resolve(event.data);
    };
    w.onerror = (event) => {
      const job = active;
      kill();
      if (job) {
        finish(job);
        job.reject(new MediaEncodeError('media_encode_failed', event.message || 'worker error'));
      }
    };
    w.postMessage({ type: 'init', wasmUrl: config.wasmUrl, forceFallback: config.forceFallback });
    return w;
  };

  const onAbort = (job: Job) => () => {
    if (active === job) {
      kill();
      finish(job);
    } else {
      const index = queue.indexOf(job);
      if (index >= 0) queue.splice(index, 1);
    }
    job.reject(abortError());
  };

  const aborters = new Map<Job, () => void>();

  function finish(job: Job): void {
    const aborter = aborters.get(job);
    if (aborter) job.signal?.removeEventListener('abort', aborter);
    aborters.delete(job);
    if (active === job) active = null;
    pump();
  }

  function pump(): void {
    if (active) return;
    const job = queue.shift();
    if (!job) return;
    active = job;
    worker ??= spawn();
    worker.postMessage(job.request, job.transfer);
  }

  function submit(request: WorkerRequest & { id: number }, transfer: Transferable[], signal?: AbortSignal) {
    return new Promise<WorkerResponse>((resolve, reject) => {
      if (signal?.aborted) {
        reject(abortError());
        return;
      }
      const job: Job = { id: request.id, request, transfer, signal, resolve, reject };
      const aborter = onAbort(job);
      aborters.set(job, aborter);
      signal?.addEventListener('abort', aborter, { once: true });
      queue.push(job);
      pump();
    });
  }

  return {
    async encodePhoto(file, options, signal) {
      const merged = { ...PHOTO_DEFAULTS, ...options };
      const run = async (source: Blob): Promise<EncodedPhoto> => {
        const response = await submit({ type: 'photo', id: nextId++, file: source, options: merged }, [], signal);
        if (response.type !== 'photo') throw new MediaEncodeError('media_encode_failed', 'unexpected response');
        return response.photo;
      };
      try {
        return await run(file);
      } catch (e) {
        if (!(e instanceof MediaEncodeError) || e.code !== 'media_decode_failed' || !config.rasterize) throw e;
        let alternative: Blob;
        try {
          alternative = await config.rasterize(file, merged.maxLongSide);
        } catch {
          throw e;
        }
        return run(alternative);
      }
    },
    async encodePixels(input, signal) {
      const response = await submit({ type: 'pixels', id: nextId++, ...input }, [input.pixels], signal);
      if (response.type !== 'pixels') throw new MediaEncodeError('media_encode_failed', 'unexpected response');
      return { bytes: response.bytes, encoder: response.encoder };
    },
    dispose() {
      const pending = active ? [active, ...queue] : [...queue];
      queue.length = 0;
      active = null;
      kill();
      for (const job of pending) {
        const aborter = aborters.get(job);
        if (aborter) job.signal?.removeEventListener('abort', aborter);
        aborters.delete(job);
        job.reject(abortError());
      }
    },
  };
}

let shared: PhotoEncoder | null = null;

export function photoEncoder(overrides: Partial<PhotoEncoderConfig> = {}): PhotoEncoder {
  if (shared && Object.keys(overrides).length === 0) return shared;
  const encoder = createPhotoEncoder({
    wasmUrl: new URL(`${import.meta.env.BASE_URL}jpegli/jpegli.mjs`, globalThis.location.href).href,
    forceFallback: import.meta.env.VITE_FORCE_JPEG_FALLBACK === 'true',
    rasterize: rasterizeWithImg,
    createWorker: () =>
      new Worker(new URL('./jpeg.worker.ts', import.meta.url), { type: 'module', name: 'jpeg-encoder' }) as WorkerLike,
    ...overrides,
  });
  if (Object.keys(overrides).length === 0) shared = encoder;
  return encoder;
}
