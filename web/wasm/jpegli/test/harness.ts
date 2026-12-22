import { photoEncoder, type PhotoOptions } from '../../../src/lib/media/encoder';
import { inspectJpeg } from '../../../src/lib/media/jpeg';

const params = new URLSearchParams(location.search);
const encoder = photoEncoder({ forceFallback: params.get('fallback') === '1' });

function rng(seed: number): () => number {
  let s = seed >>> 0;
  return () => {
    s = (s * 1664525 + 1013904223) >>> 0;
    return s / 2 ** 32;
  };
}

type Kind = 'photo' | 'noise' | 'flat' | 'text' | 'gradient';

function paint(kind: Kind, width: number, height: number, seed = 1): OffscreenCanvas {
  const canvas = new OffscreenCanvas(width, height);
  const ctx = canvas.getContext('2d')!;
  const rand = rng(seed);
  if (kind === 'noise') {
    const img = ctx.createImageData(width, height);
    for (let i = 0; i < img.data.length; i += 4) {
      img.data[i] = rand() * 256;
      img.data[i + 1] = rand() * 256;
      img.data[i + 2] = rand() * 256;
      img.data[i + 3] = 255;
    }
    ctx.putImageData(img, 0, 0);
    return canvas;
  }
  const g = ctx.createLinearGradient(0, 0, width, height);
  g.addColorStop(0, '#5b8fd0');
  g.addColorStop(0.5, '#e8d9a8');
  g.addColorStop(1, '#3d6b2a');
  ctx.fillStyle = kind === 'flat' ? '#f4f1ea' : g;
  ctx.fillRect(0, 0, width, height);
  if (kind === 'gradient') return canvas;
  if (kind === 'text') {
    ctx.fillStyle = '#1b1b1b';
    ctx.font = `${Math.round(height / 40)}px sans-serif`;
    for (let y = 40; y < height; y += height / 30) ctx.fillText('Busard cendré, nid 54-012, observé le 12 juin', 20, y);
    return canvas;
  }
  const shapes = kind === 'flat' ? 12 : 1500;
  for (let i = 0; i < shapes; i++) {
    ctx.fillStyle = `hsla(${rand() * 360},${30 + rand() * 50}%,${20 + rand() * 60}%,${kind === 'flat' ? 1 : 0.35})`;
    ctx.beginPath();
    ctx.arc(rand() * width, rand() * height, (kind === 'flat' ? 0.15 : 0.03) * width * rand(), 0, Math.PI * 2);
    ctx.fill();
  }
  if (kind === 'photo') {
    const img = ctx.getImageData(0, 0, width, height);
    for (let i = 0; i < img.data.length; i += 4) {
      const n = (rand() - 0.5) * 24;
      img.data[i] = img.data[i]! + n;
      img.data[i + 1] = img.data[i + 1]! + n;
      img.data[i + 2] = img.data[i + 2]! + n;
    }
    ctx.putImageData(img, 0, 0);
  }
  return canvas;
}

function exifOrientationSegment(orientation: number): Uint8Array {
  const tiff = [0x4d, 0x4d, 0x00, 0x2a, 0, 0, 0, 8, 0, 1, 0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, orientation, 0, 0, 0, 0, 0, 0];
  const body = [0x45, 0x78, 0x69, 0x66, 0, 0, ...tiff];
  const len = body.length + 2;
  return new Uint8Array([0xff, 0xe1, len >> 8, len & 0xff, ...body]);
}

async function jpegFile(canvas: OffscreenCanvas, quality = 0.95, orientation?: number): Promise<Blob> {
  const blob = await canvas.convertToBlob({ type: 'image/jpeg', quality });
  if (orientation === undefined) return blob;
  const bytes = new Uint8Array(await blob.arrayBuffer());
  return new Blob([bytes.slice(0, 2), exifOrientationSegment(orientation), bytes.slice(2)], { type: 'image/jpeg' });
}

async function orientedFixture(): Promise<Blob> {
  const canvas = new OffscreenCanvas(300, 200);
  const ctx = canvas.getContext('2d')!;
  ctx.fillStyle = '#808080';
  ctx.fillRect(0, 0, 300, 200);
  ctx.fillStyle = '#ff0000';
  ctx.fillRect(0, 0, 150, 100);
  return jpegFile(canvas, 0.95, 6);
}

async function decode(bytes: Uint8Array) {
  const bitmap = await createImageBitmap(new Blob([bytes as BlobPart], { type: 'image/jpeg' }));
  const canvas = new OffscreenCanvas(bitmap.width, bitmap.height);
  const ctx = canvas.getContext('2d')!;
  ctx.drawImage(bitmap, 0, 0);
  const at = (fx: number, fy: number) => {
    const d = ctx.getImageData(Math.floor(fx * bitmap.width), Math.floor(fy * bitmap.height), 1, 1).data;
    return [d[0]!, d[1]!, d[2]!];
  };
  return { width: bitmap.width, height: bitmap.height, topLeft: at(0.2, 0.2), topRight: at(0.8, 0.2) };
}

function summary(bytes: Uint8Array) {
  const info = inspectJpeg(bytes);
  return {
    size: bytes.byteLength,
    sof: info.sof,
    width: info.width,
    height: info.height,
    scans: info.scans,
    hasExif: info.hasExif,
    hasJfif: info.hasJfif,
    markers: info.segments.map((s) => s.marker),
    soi: bytes[0] === 0xff && bytes[1] === 0xd8,
    eoi: bytes[bytes.length - 2] === 0xff && bytes[bytes.length - 1] === 0xd9,
  };
}

async function encodeFile(file: Blob, options: Partial<PhotoOptions> = {}) {
  const t0 = performance.now();
  const photo = await encoder.encodePhoto(file, options);
  const ms = performance.now() - t0;
  return {
    ms,
    encoder: photo.encoder,
    full: { ...summary(photo.full.bytes), quality: photo.full.quality, decoded: await decode(photo.full.bytes) },
    thumb: { ...summary(photo.thumb.bytes), quality: photo.thumb.quality, decoded: await decode(photo.thumb.bytes) },
  };
}

function toBase64(bytes: Uint8Array): string {
  let s = '';
  for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(s);
}

async function rgbaOf(source: ImageBitmap): Promise<{ data: Uint8ClampedArray; canvas: OffscreenCanvas }> {
  const canvas = new OffscreenCanvas(source.width, source.height);
  const ctx = canvas.getContext('2d', { willReadFrequently: true })!;
  ctx.fillStyle = '#fff';
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.drawImage(source, 0, 0);
  return { data: ctx.getImageData(0, 0, canvas.width, canvas.height).data, canvas };
}

async function measure(url: string, jpegliQualities: number[], canvasQualities: number[]) {
  const blob = await (await fetch(url)).blob();
  const src = await createImageBitmap(blob, { imageOrientation: 'from-image' });
  const long = Math.max(src.width, src.height);
  const scale = Math.min(1, 2048 / long);
  const w = Math.round(src.width * scale);
  const h = Math.round(src.height * scale);
  const sized = scale < 1 ? await createImageBitmap(src, { resizeWidth: w, resizeHeight: h, resizeQuality: 'high' }) : src;
  const { data, canvas } = await rgbaOf(sized);
  const png = new Uint8Array(await (await canvas.convertToBlob({ type: 'image/png' })).arrayBuffer());
  const out: { encoder: string; quality: number; size: number; ms: number; b64: string }[] = [];
  for (const q of jpegliQualities) {
    const copy = data.slice().buffer;
    const t0 = performance.now();
    const r = await encoder.encodePixels({ pixels: copy, width: w, height: h, channels: 4, quality: q, progressive: true });
    out.push({ encoder: r.encoder, quality: q, size: r.bytes.byteLength, ms: performance.now() - t0, b64: toBase64(r.bytes) });
  }
  for (const q of canvasQualities) {
    const t0 = performance.now();
    const b = new Uint8Array(await (await canvas.convertToBlob({ type: 'image/jpeg', quality: q / 100 })).arrayBuffer());
    out.push({ encoder: 'canvas', quality: q, size: b.byteLength, ms: performance.now() - t0, b64: toBase64(b) });
  }
  return { source: { width: src.width, height: src.height }, width: w, height: h, png: toBase64(png), out };
}

async function timeRaw12mp(runs: number) {
  const canvas = paint('photo', 4000, 3000, 7);
  const data = canvas.getContext('2d')!.getImageData(0, 0, 4000, 3000).data;
  const times: number[] = [];
  let encoderName = '';
  for (let i = 0; i < runs; i++) {
    const t0 = performance.now();
    const r = await encoder.encodePixels({ pixels: data.slice().buffer, width: 4000, height: 3000, channels: 4, quality: 85, progressive: true });
    times.push(performance.now() - t0);
    encoderName = r.encoder;
  }
  return { encoder: encoderName, times };
}

async function timePipeline(file: Blob, runs: number) {
  const times: number[] = [];
  let last: Awaited<ReturnType<typeof encodeFile>> | null = null;
  for (let i = 0; i < runs; i++) {
    last = await encodeFile(file);
    times.push(last.ms);
  }
  return { times, last };
}

async function cancelThenEncode() {
  const big = await jpegFile(paint('photo', 4000, 3000, 3));
  const ctrl = new AbortController();
  const cancelled = encoder.encodePhoto(big, {}, ctrl.signal).then(
    () => 'resolved',
    (e: unknown) => (e instanceof DOMException ? e.name : String(e)),
  );
  setTimeout(() => ctrl.abort(), 30);
  const after = await encodeFile(await jpegFile(paint('photo', 640, 480, 4)));
  return { cancelled: await cancelled, after: { encoder: after.encoder, width: after.full.width } };
}

const harness = {
  ready: true,
  async synthetic(kind: Kind, width: number, height: number, options: Partial<PhotoOptions> = {}, png = false) {
    const canvas = paint(kind, width, height);
    const file = png ? await canvas.convertToBlob({ type: 'image/png' }) : await jpegFile(canvas);
    return encodeFile(file, options);
  },
  async oriented() {
    return encodeFile(await orientedFixture());
  },
  async fromUrl(url: string, options: Partial<PhotoOptions> = {}) {
    return encodeFile(await (await fetch(url)).blob(), options);
  },
  async rgb(progressive: boolean) {
    const w = 33;
    const h = 17;
    const px = new Uint8Array(w * h * 3).map((_, i) => (i * 7) & 255);
    const r = await encoder.encodePixels({ pixels: px.buffer, width: w, height: h, channels: 3, quality: 85, progressive });
    return { encoder: r.encoder, detached: px.buffer.byteLength === 0, ...summary(r.bytes), decoded: await decode(r.bytes) };
  },
  cancelThenEncode,
  measure,
  async syntheticUrl(kind: Kind, width: number, height: number) {
    return URL.createObjectURL(await paint(kind, width, height, 11).convertToBlob({ type: 'image/png' }));
  },
  timeRaw12mp,
  async timePipelineUrl(url: string, runs: number) {
    return timePipeline(await (await fetch(url)).blob(), runs);
  },
  async timePipelineSynthetic(runs: number) {
    return timePipeline(await jpegFile(paint('photo', 4000, 3000, 9), 0.92), runs);
  },
};

(window as unknown as { harness: typeof harness }).harness = harness;
