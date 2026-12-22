export interface JpegSegment {
  marker: number;
  offset: number;
  length: number;
}

export interface JpegInfo {
  sof: number;
  precision: number;
  width: number;
  height: number;
  components: number;
  segments: JpegSegment[];
  scans: number;
  hasExif: boolean;
  hasIcc: boolean;
  hasJfif: boolean;
}

const SOF_MARKERS = new Set([0xc0, 0xc1, 0xc2, 0xc3, 0xc5, 0xc6, 0xc7, 0xc9, 0xca, 0xcb, 0xcd, 0xce, 0xcf]);
const ALLOWED_SOF = new Set([0xc0, 0xc1, 0xc2]);

function ascii(bytes: Uint8Array, start: number, text: string): boolean {
  for (let i = 0; i < text.length; i++) {
    if (bytes[start + i] !== text.charCodeAt(i)) return false;
  }
  return true;
}

export function inspectJpeg(bytes: Uint8Array): JpegInfo {
  if (bytes.length < 4 || bytes[0] !== 0xff || bytes[1] !== 0xd8) throw new Error('jpeg: missing SOI');
  const segments: JpegSegment[] = [];
  let frame: Pick<JpegInfo, 'sof' | 'precision' | 'width' | 'height' | 'components'> | null = null;
  let hasExif = false;
  let hasIcc = false;
  let hasJfif = false;
  let scans = 0;
  let pos = 2;
  while (pos + 4 <= bytes.length) {
    if (bytes[pos] !== 0xff) throw new Error(`jpeg: expected marker at ${pos}`);
    const marker = bytes[pos + 1]!;
    if (marker === 0xff) {
      pos++;
      continue;
    }
    if (marker === 0xd9) break;
    const length = (bytes[pos + 2]! << 8) | bytes[pos + 3]!;
    const body = pos + 4;
    segments.push({ marker, offset: pos, length });
    if (marker === 0xe0 && ascii(bytes, body, 'JFIF\0')) hasJfif = true;
    if (marker === 0xe1 && ascii(bytes, body, 'Exif\0')) hasExif = true;
    if (marker === 0xe2 && ascii(bytes, body, 'ICC_PROFILE\0')) hasIcc = true;
    if (SOF_MARKERS.has(marker)) {
      if (frame) throw new Error('jpeg: several SOF');
      frame = {
        sof: marker,
        precision: bytes[body]!,
        height: (bytes[body + 1]! << 8) | bytes[body + 2]!,
        width: (bytes[body + 3]! << 8) | bytes[body + 4]!,
        components: bytes[body + 5]!,
      };
    }
    pos += 2 + length;
    if (marker === 0xda) {
      scans++;
      while (pos + 1 < bytes.length) {
        const next = bytes[pos + 1]!;
        if (bytes[pos] === 0xff && next !== 0x00 && (next < 0xd0 || next > 0xd7)) break;
        pos++;
      }
    }
  }
  if (!frame) throw new Error('jpeg: missing SOF');
  return { ...frame, segments, scans, hasExif, hasIcc, hasJfif };
}

export function endsWithEoi(bytes: Uint8Array): boolean {
  return bytes.length >= 2 && bytes[bytes.length - 2] === 0xff && bytes[bytes.length - 1] === 0xd9;
}

export function contractViolation(info: JpegInfo): string | null {
  if (!ALLOWED_SOF.has(info.sof)) return `sof_${info.sof.toString(16)}`;
  if (info.precision !== 8) return 'precision';
  if (info.components !== 1 && info.components !== 3) return 'components';
  if (info.hasExif) return 'exif';
  if (info.hasIcc) return 'icc';
  return null;
}

export function stripApplicationSegments(bytes: Uint8Array): Uint8Array {
  const info = inspectJpeg(bytes);
  const drop = info.segments.filter((s) => (s.marker >= 0xe1 && s.marker <= 0xef) || s.marker === 0xfe);
  if (drop.length === 0) return bytes;
  const out = new Uint8Array(bytes.length - drop.reduce((n, s) => n + 2 + s.length, 0));
  let read = 0;
  let write = 0;
  for (const s of drop) {
    out.set(bytes.subarray(read, s.offset), write);
    write += s.offset - read;
    read = s.offset + 2 + s.length;
  }
  out.set(bytes.subarray(read), write);
  return out;
}
