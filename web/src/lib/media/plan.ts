export interface Size {
  width: number;
  height: number;
}

export interface PhotoOptions {
  maxLongSide: number;
  minShortSide: number;
  maxBytes: number;
  thumbLongSide: number;
  thumbMaxBytes: number;
  quality: number;
  thumbQuality: number;
  minQuality: number;
  qualityStep: number;
  progressive: boolean;
}

export const PHOTO_DEFAULTS: PhotoOptions = {
  maxLongSide: 2048,
  minShortSide: 64,
  maxBytes: 1_572_864,
  thumbLongSide: 400,
  thumbMaxBytes: 102_400,
  quality: 85,
  thumbQuality: 80,
  minQuality: 60,
  qualityStep: 5,
  progressive: true,
};

export const POSTER_DEFAULTS: PhotoOptions = {
  ...PHOTO_DEFAULTS,
  maxLongSide: 1280,
  maxBytes: 307_200,
};

export type MediaEncodeErrorCode =
  | 'media_too_large'
  | 'media_dimensions_too_small'
  | 'media_decode_failed'
  | 'media_encode_failed'
  | 'media_unsupported_format'
  | 'media_empty'
  | 'media_not_image';

export class MediaEncodeError extends Error {
  readonly code: MediaEncodeErrorCode;

  constructor(code: MediaEncodeErrorCode, message: string = code) {
    super(message);
    this.name = 'MediaEncodeError';
    this.code = code;
  }
}

export function fitLongSide(src: Size, maxLongSide: number): Size {
  const long = Math.max(src.width, src.height);
  if (long <= maxLongSide) return { width: src.width, height: src.height };
  const scale = maxLongSide / long;
  if (src.width >= src.height) {
    return { width: maxLongSide, height: Math.max(1, Math.round(src.height * scale)) };
  }
  return { width: Math.max(1, Math.round(src.width * scale)), height: maxLongSide };
}

export function ratioMatches(full: Size, thumb: Size): boolean {
  return Math.abs(thumb.width * full.height - thumb.height * full.width) <= Math.max(full.width, full.height);
}

export function qualityLadder(start: number, floor: number, step: number): number[] {
  const top = Math.min(100, Math.max(1, Math.round(start)));
  const bottom = Math.min(top, Math.max(1, Math.round(floor)));
  const out: number[] = [];
  for (let q = top; q > bottom; q -= Math.max(1, step)) out.push(q);
  out.push(bottom);
  return out;
}

export interface PhotoPlan {
  full: Size;
  thumb: Size;
}

export function planPhoto(src: Size, opts: PhotoOptions): PhotoPlan {
  const full = fitLongSide(src, opts.maxLongSide);
  if (Math.min(full.width, full.height) < opts.minShortSide) {
    throw new MediaEncodeError('media_dimensions_too_small');
  }
  return { full, thumb: fitLongSide(full, opts.thumbLongSide) };
}

export async function encodeWithinCap(
  encode: (quality: number) => Promise<Uint8Array>,
  ladder: number[],
  maxBytes: number,
): Promise<{ bytes: Uint8Array; quality: number }> {
  for (const quality of ladder) {
    const bytes = await encode(quality);
    if (bytes.byteLength <= maxBytes) return { bytes, quality };
  }
  throw new MediaEncodeError('media_too_large');
}
