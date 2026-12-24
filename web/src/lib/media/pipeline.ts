import { drawableContext, type JpegBackend } from './backends';
import { contractViolation, inspectJpeg } from './jpeg';
import { sniffBlob } from './sniff';
import { encodeWithinCap, MediaEncodeError, planPhoto, qualityLadder, type PhotoOptions, type Size } from './plan';
import type { EncodedImage, EncodedPhoto } from './protocol';

export async function decodeOriented(file: Blob): Promise<ImageBitmap> {
  const format = await sniffBlob(file);
  if (format === 'empty') throw new MediaEncodeError('media_empty', 'empty file');
  if (format === 'pdf' || format === 'text') throw new MediaEncodeError('media_not_image', format);
  let failure: unknown;
  try {
    return await createImageBitmap(file, { imageOrientation: 'from-image' });
  } catch (err) {
    failure = err;
  }
  try {
    return await createImageBitmap(file);
  } catch (err) {
    failure = err;
  }
  const code = format === 'heic' || format === 'avif' ? 'media_unsupported_format' : 'media_decode_failed';
  throw new MediaEncodeError(code, `${format}: ${String(failure)}`);
}

async function resized(source: ImageBitmap, size: Size): Promise<ImageBitmap> {
  return createImageBitmap(source, {
    resizeWidth: size.width,
    resizeHeight: size.height,
    resizeQuality: 'high',
  });
}

function rasterize(bitmap: ImageBitmap): OffscreenCanvas {
  const canvas = new OffscreenCanvas(bitmap.width, bitmap.height);
  const ctx = drawableContext(canvas);
  ctx.fillStyle = '#ffffff';
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  ctx.drawImage(bitmap, 0, 0);
  return canvas;
}

function verify(bytes: Uint8Array, size: Size): void {
  const info = inspectJpeg(bytes);
  const violation = contractViolation(info);
  if (violation) throw new MediaEncodeError('media_encode_failed', `output violates contract: ${violation}`);
  if (info.width !== size.width || info.height !== size.height) {
    throw new MediaEncodeError('media_encode_failed', 'output dimensions differ');
  }
}

async function encodeCapped(
  backend: JpegBackend,
  canvas: OffscreenCanvas,
  quality: number,
  maxBytes: number,
  opts: PhotoOptions,
): Promise<EncodedImage> {
  const session = backend.fromCanvas(canvas);
  try {
    const size = { width: canvas.width, height: canvas.height };
    const ladder = qualityLadder(quality, opts.minQuality, opts.qualityStep);
    const result = await encodeWithinCap((q) => session.encode(q, opts.progressive), ladder, maxBytes);
    verify(result.bytes, size);
    return { bytes: result.bytes, quality: result.quality, ...size };
  } finally {
    session.dispose();
  }
}

export async function encodePhoto(backend: JpegBackend, file: Blob, opts: PhotoOptions): Promise<EncodedPhoto> {
  const source = await decodeOriented(file);
  let full: ImageBitmap | null = null;
  let thumb: ImageBitmap | null = null;
  try {
    const plan = planPhoto({ width: source.width, height: source.height }, opts);
    full = plan.full.width === source.width && plan.full.height === source.height ? source : await resized(source, plan.full);
    if (full !== source) source.close();
    thumb = await resized(full, plan.thumb);
    const fullCanvas = rasterize(full);
    full.close();
    const fullImage = await encodeCapped(backend, fullCanvas, opts.quality, opts.maxBytes, opts);
    const thumbImage = await encodeCapped(backend, rasterize(thumb), opts.thumbQuality, opts.thumbMaxBytes, opts);
    return { full: fullImage, thumb: thumbImage, encoder: backend.name };
  } finally {
    source.close();
    full?.close();
    thumb?.close();
  }
}

export async function encodePixels(
  backend: JpegBackend,
  pixels: Uint8Array,
  width: number,
  height: number,
  channels: 3 | 4,
  quality: number,
  progressive: boolean,
): Promise<Uint8Array> {
  if (pixels.byteLength !== width * height * channels) {
    throw new MediaEncodeError('media_encode_failed', 'pixel buffer size mismatch');
  }
  const session = backend.fromPixels(pixels, width, height, channels);
  try {
    return await session.encode(quality, progressive);
  } finally {
    session.dispose();
  }
}
