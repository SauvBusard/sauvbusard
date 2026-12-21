import { describe, expect, it } from 'vitest';
import { contractViolation, endsWithEoi, inspectJpeg, stripApplicationSegments } from './jpeg';

function segment(marker: number, body: number[]): number[] {
  const length = body.length + 2;
  return [0xff, marker, length >> 8, length & 0xff, ...body];
}

const text = (s: string) => [...s].map((c) => c.charCodeAt(0));
const jfif = segment(0xe0, [...text('JFIF\0'), 1, 1, 0, 0, 1, 0, 1, 0, 0]);
const exif = segment(0xe1, [...text('Exif\0\0'), 0x4d, 0x4d]);
const sof = (marker: number, w: number, h: number, comps = 3, precision = 8) =>
  segment(marker, [precision, h >> 8, h & 0xff, w >> 8, w & 0xff, comps, ...Array(comps * 3).fill(1)]);
const sos = segment(0xda, [1, 1, 0, 0, 63, 0]);
const entropy = [0x12, 0xff, 0x00, 0x34, 0xff, 0xd0, 0x56];

function jpeg(...parts: number[][]): Uint8Array {
  return new Uint8Array([0xff, 0xd8, ...parts.flat(), 0xff, 0xd9]);
}

describe('inspectJpeg', () => {
  it('reads a progressive frame and counts every scan', () => {
    const info = inspectJpeg(jpeg(jfif, sof(0xc2, 2048, 1536), sos, entropy, sos, entropy));
    expect(info).toMatchObject({ sof: 0xc2, width: 2048, height: 1536, components: 3, precision: 8, scans: 2 });
    expect(info.hasJfif).toBe(true);
    expect(info.hasExif).toBe(false);
    expect(contractViolation(info)).toBeNull();
  });

  it('finds an EXIF segment placed between scans', () => {
    const info = inspectJpeg(jpeg(jfif, sof(0xc0, 10, 10), sos, entropy, exif, sos, entropy));
    expect(info.hasExif).toBe(true);
    expect(contractViolation(info)).toBe('exif');
  });

  it('flags arithmetic, lossless and 12-bit frames', () => {
    expect(contractViolation(inspectJpeg(jpeg(sof(0xc9, 8, 8), sos)))).toBe('sof_c9');
    expect(contractViolation(inspectJpeg(jpeg(sof(0xc3, 8, 8), sos)))).toBe('sof_c3');
    expect(contractViolation(inspectJpeg(jpeg(sof(0xc1, 8, 8, 3, 12), sos)))).toBe('precision');
    expect(contractViolation(inspectJpeg(jpeg(sof(0xc0, 8, 8, 4), sos)))).toBe('components');
  });

  it('rejects data without SOI or without frame', () => {
    expect(() => inspectJpeg(new Uint8Array([0x89, 0x50, 0x4e, 0x47]))).toThrow(/SOI/);
    expect(() => inspectJpeg(jpeg(jfif))).toThrow(/SOF/);
    expect(() => inspectJpeg(jpeg(sof(0xc0, 8, 8), sof(0xc2, 8, 8)))).toThrow(/several/);
  });

  it('checks the trailing EOI', () => {
    expect(endsWithEoi(jpeg(sof(0xc0, 1, 1)))).toBe(true);
    expect(endsWithEoi(new Uint8Array([0xff, 0xd8, 0x00]))).toBe(false);
  });
});

describe('stripApplicationSegments', () => {
  it('removes APP1 to APP15 and COM but keeps JFIF, tables and scans', () => {
    const icc = segment(0xe2, [...text('ICC_PROFILE\0'), 1, 1, 9, 9]);
    const com = segment(0xfe, text('made by canvas'));
    const dqt = segment(0xdb, [0, ...Array(64).fill(1)]);
    const source = jpeg(jfif, icc, exif, dqt, com, sof(0xc0, 16, 8), sos, entropy);
    const out = stripApplicationSegments(source);
    const info = inspectJpeg(out);
    expect(info.segments.map((s) => s.marker)).toEqual([0xe0, 0xdb, 0xc0, 0xda]);
    expect(info.hasIcc).toBe(false);
    expect(info.hasExif).toBe(false);
    expect(out.length).toBe(source.length - icc.length - exif.length - com.length);
    expect(endsWithEoi(out)).toBe(true);
    expect(Array.from(out.slice(-9, -2))).toEqual(entropy);
  });

  it('returns the same buffer when nothing has to go', () => {
    const source = jpeg(jfif, sof(0xc2, 4, 4), sos);
    expect(stripApplicationSegments(source)).toBe(source);
  });
});
