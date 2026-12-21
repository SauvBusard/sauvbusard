import type { EncoderName } from './protocol';
import { stripApplicationSegments } from './jpeg';
import { MediaEncodeError } from './plan';

export interface EncodeSession {
  encode(quality: number, progressive: boolean): Promise<Uint8Array>;
  dispose(): void;
}

export interface JpegBackend {
  name: EncoderName;
  fromCanvas(canvas: OffscreenCanvas): EncodeSession;
  fromPixels(pixels: Uint8Array, width: number, height: number, channels: 3 | 4): EncodeSession;
}

export async function selectBackend(
  load: () => Promise<JpegBackend>,
  fallback: () => JpegBackend,
  forceFallback: boolean,
): Promise<JpegBackend> {
  if (forceFallback) return fallback();
  try {
    return await load();
  } catch {
    return fallback();
  }
}

interface JpegliModule {
  HEAPU8: Uint8Array;
  _malloc(size: number): number;
  _free(ptr: number): void;
  _jpegli_encode(
    pixels: number,
    width: number,
    height: number,
    channels: number,
    quality: number,
    progressive: number,
    outLen: number,
  ): number;
}

type JpegliFactory = () => Promise<JpegliModule>;

export function drawableContext(canvas: OffscreenCanvas): OffscreenCanvasRenderingContext2D {
  const ctx = canvas.getContext('2d', { willReadFrequently: true });
  if (!ctx) throw new MediaEncodeError('media_encode_failed', 'no 2d context');
  return ctx;
}

export async function loadJpegliBackend(wasmUrl: string): Promise<JpegBackend> {
  const mod = (await import(/* @vite-ignore */ wasmUrl)) as { default: JpegliFactory };
  let instance: JpegliModule | null = await mod.default();

  const session = (pixels: Uint8Array, width: number, height: number, channels: 3 | 4): EncodeSession => {
    if (!instance) throw new MediaEncodeError('media_encode_failed', 'jpegli instance lost');
    const m = instance;
    const ptr = m._malloc(pixels.byteLength);
    const lenPtr = m._malloc(4);
    if (!ptr || !lenPtr) throw new MediaEncodeError('media_encode_failed', 'out of memory');
    m.HEAPU8.set(pixels, ptr);
    let live = true;
    return {
      async encode(quality, progressive) {
        if (!live) throw new MediaEncodeError('media_encode_failed', 'session disposed');
        let out: number;
        try {
          out = m._jpegli_encode(ptr, width, height, channels, quality, progressive ? 1 : 0, lenPtr);
        } catch (err) {
          live = false;
          instance = null;
          void mod
            .default()
            .then((fresh) => (instance = fresh))
            .catch(() => undefined);
          throw new MediaEncodeError('media_encode_failed', String(err));
        }
        if (!out) throw new MediaEncodeError('media_encode_failed', 'jpegli rejected the input');
        const heap = m.HEAPU8;
        const len = new DataView(heap.buffer, lenPtr, 4).getUint32(0, true);
        const bytes = heap.slice(out, out + len);
        m._free(out);
        return bytes;
      },
      dispose() {
        if (!live) return;
        live = false;
        m._free(ptr);
        m._free(lenPtr);
      },
    };
  };

  return {
    name: 'jpegli',
    fromCanvas(canvas) {
      const data = drawableContext(canvas).getImageData(0, 0, canvas.width, canvas.height).data;
      return session(new Uint8Array(data.buffer, data.byteOffset, data.byteLength), canvas.width, canvas.height, 4);
    },
    fromPixels: session,
  };
}

export function canvasBackend(): JpegBackend {
  const fromCanvas = (canvas: OffscreenCanvas): EncodeSession => ({
    async encode(quality) {
      const blob = await canvas.convertToBlob({ type: 'image/jpeg', quality: quality / 100 });
      return stripApplicationSegments(new Uint8Array(await blob.arrayBuffer()));
    },
    dispose() {
      canvas.width = 0;
      canvas.height = 0;
    },
  });
  return {
    name: 'canvas',
    fromCanvas,
    fromPixels(pixels, width, height, channels) {
      const rgba = new Uint8ClampedArray(width * height * 4);
      if (channels === 4) {
        rgba.set(pixels);
      } else {
        for (let i = 0, j = 0; i < pixels.length; i += 3, j += 4) {
          rgba[j] = pixels[i]!;
          rgba[j + 1] = pixels[i + 1]!;
          rgba[j + 2] = pixels[i + 2]!;
          rgba[j + 3] = 255;
        }
      }
      const canvas = new OffscreenCanvas(width, height);
      drawableContext(canvas).putImageData(new ImageData(rgba, width, height), 0, 0);
      return fromCanvas(canvas);
    },
  };
}
