export type ImageFormat =
  | 'empty'
  | 'jpeg'
  | 'png'
  | 'gif'
  | 'webp'
  | 'bmp'
  | 'tiff'
  | 'pdf'
  | 'heic'
  | 'avif'
  | 'text'
  | 'unknown';

const ascii = (b: Uint8Array, at: number, n: number): string =>
  b.length < at + n ? '' : String.fromCharCode(...b.subarray(at, at + n));

const starts = (b: Uint8Array, magic: number[], at = 0): boolean =>
  b.length >= at + magic.length && magic.every((m, i) => b[at + i] === m);

export function sniffImageFormat(b: Uint8Array): ImageFormat {
  if (b.length === 0) return 'empty';
  if (starts(b, [0xff, 0xd8, 0xff])) return 'jpeg';
  if (starts(b, [0x89, 0x50, 0x4e, 0x47])) return 'png';
  if (starts(b, [0x47, 0x49, 0x46, 0x38])) return 'gif';
  if (starts(b, [0x52, 0x49, 0x46, 0x46]) && ascii(b, 8, 4) === 'WEBP') return 'webp';
  if (starts(b, [0x42, 0x4d])) return 'bmp';
  if (starts(b, [0x49, 0x49, 0x2a, 0x00]) || starts(b, [0x4d, 0x4d, 0x00, 0x2a])) return 'tiff';
  if (starts(b, [0x25, 0x50, 0x44, 0x46])) return 'pdf';
  if (ascii(b, 4, 4) === 'ftyp') {
    const brand = ascii(b, 8, 4);
    if (brand === 'avif' || brand === 'avis') return 'avif';
    if (['heic', 'heix', 'hevc', 'hevx', 'heim', 'heis', 'mif1', 'msf1'].includes(brand)) return 'heic';
  }
  const sample = b.subarray(0, 64);
  if (sample.every((c) => c === 9 || c === 10 || c === 13 || (c >= 32 && c < 127))) return 'text';
  return 'unknown';
}

export async function sniffBlob(blob: Blob): Promise<ImageFormat> {
  try {
    return sniffImageFormat(new Uint8Array(await blob.slice(0, 32).arrayBuffer()));
  } catch {
    return 'unknown';
  }
}
