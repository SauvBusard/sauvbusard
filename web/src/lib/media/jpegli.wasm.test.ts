import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { describe, expect, it } from 'vitest';
import { loadJpegliBackend } from './backends';
import { inspectJpeg } from './jpeg';
import { encodePixels } from './pipeline';

const module = resolve(import.meta.dirname, '../../../public/jpegli/jpegli.mjs');

function sampling(bytes: Uint8Array): number[] {
  const frame = inspectJpeg(bytes).segments.find((s) => s.marker >= 0xc0 && s.marker <= 0xc2)!;
  const body = frame.offset + 4;
  return [0, 1, 2].map((i) => bytes[body + 6 + i * 3 + 1]!);
}

function gradient(width: number, height: number): Uint8Array {
  const px = new Uint8Array(width * height * 3);
  for (let i = 0; i < width * height; i++) {
    px[i * 3] = (i * 7) & 255;
    px[i * 3 + 1] = (i >> 3) & 255;
    px[i * 3 + 2] = (i * 3) & 255;
  }
  return px;
}

describe.skipIf(!existsSync(module))('jpegli wasm output', () => {
  const encode = async (progressive: boolean) => {
    const backend = await loadJpegliBackend(pathToFileURL(module).href);
    return encodePixels(backend, gradient(256, 192), 256, 192, 3, 85, progressive);
  };

  it('writes a progressive frame without chroma subsampling', async () => {
    const info = inspectJpeg(await encode(true));
    expect(info.sof).toBe(0xc2);
    expect(info.scans).toBeGreaterThan(1);
    expect(sampling(await encode(true))).toEqual([0x11, 0x11, 0x11]);
  });

  it('writes a baseline frame when progressive is off', async () => {
    const bytes = await encode(false);
    expect(inspectJpeg(bytes).sof).toBe(0xc0);
    expect(sampling(bytes)).toEqual([0x11, 0x11, 0x11]);
  });
});
