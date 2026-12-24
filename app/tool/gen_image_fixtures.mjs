import { execFileSync } from 'node:child_process'
import { mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'
import { createDeflate } from 'node:zlib'
import { mkdtempSync } from 'node:fs'
import { tmpdir } from 'node:os'

const here = dirname(fileURLToPath(import.meta.url))
const out = join(here, '..', 'test', 'fixtures', 'images')
mkdirSync(out, { recursive: true })
const work = mkdtempSync(join(tmpdir(), 'sb-fixtures-'))
const W = 96
const H = 64

const run = (...args) => execFileSync('convert', args)

const art = join(work, 'art.png')
run('-size', `${W}x${H}`, 'gradient:#87ceeb-#d2b48c', '-fill', '#b22222', '-draw', 'circle 28,32 28,46', '-fill', '#ffffff', '-draw', 'rectangle 60,10 88,22', '-fill', '#1e90ff', '-draw', 'polygon 56,60 70,36 90,60', art)

const jpegFlags = ['-strip', '-quality', '85']
run(art, ...jpegFlags, '-interlace', 'None', '-sampling-factor', '4:2:0', join(out, 'baseline.jpg'))
run(art, ...jpegFlags, '-interlace', 'Plane', '-sampling-factor', '4:4:4', join(out, 'progressive.jpg'))
run(art, ...jpegFlags, '-colorspace', 'CMYK', join(out, 'cmyk.jpg'))
run(art, ...jpegFlags, '-colorspace', 'Gray', join(out, 'gray.jpg'))
run(art, '-alpha', 'set', '-region', '48x64+0+0', '-alpha', 'transparent', '+region', '-define', 'png:color-type=6', join(out, 'png_alpha.png'))
run(art, '-quality', '80', join(out, 'webp.webp'))
run(art, '-quality', '60', join(out, 'heic.heic'))
run(art, '-quality', '50', join(out, 'avif.avif'))
run(art, '-depth', '8', '-type', 'TrueColor', join(out, 'bmp.bmp'))

const baseline = readFileSync(join(out, 'baseline.jpg'))
writeFileSync(join(out, 'truncated.jpg'), baseline.subarray(0, Math.floor(baseline.length * 0.55)))
writeFileSync(join(out, 'empty.bin'), Buffer.alloc(0))
writeFileSync(join(out, 'document.pdf'), Buffer.from('%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 10 10]>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF\n'))

function withOrientation(jpeg, orientation) {
  const tiff = Buffer.concat([
    Buffer.from('MM\0*'), Buffer.from([0, 0, 0, 8]), Buffer.from([0, 1]),
    Buffer.from([0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, orientation, 0, 0]), Buffer.from([0, 0, 0, 0]),
  ])
  const body = Buffer.concat([Buffer.from('Exif\0\0'), tiff])
  const len = body.length + 2
  return Buffer.concat([jpeg.subarray(0, 2), Buffer.from([0xff, 0xe1, (len >> 8) & 255, len & 255]), body, jpeg.subarray(2)])
}

writeFileSync(join(out, 'exif_rotated.jpg'), withOrientation(baseline, 6))

const u16 = (v) => Buffer.from([v & 255, (v >> 8) & 255])
const u32 = (v) => Buffer.from([v & 255, (v >> 8) & 255, (v >> 16) & 255, (v >>> 24) & 255])

function ultraHdr(primary, gain) {
  const ifdEntries = 3
  const mpHeaderLen = 8 + 2 + ifdEntries * 12 + 4 + 2 * 16
  const segLen = 2 + 4 + mpHeaderLen
  const primarySize = primary.length + 2 + segLen
  const entryData = 8 + 2 + ifdEntries * 12 + 4
  const entry = (tag, type, count, value) => Buffer.concat([u16(tag), u16(type), u32(count), value])
  const ifd = Buffer.concat([
    u16(ifdEntries),
    entry(0xb000, 7, 4, Buffer.from('0100')),
    entry(0xb001, 4, 1, u32(2)),
    entry(0xb002, 7, 32, u32(entryData)),
    u32(0),
  ])
  const gainOffset = primarySize - (2 + 2 + 4)
  const mpEntries = Buffer.concat([
    u32(0x20030000), u32(primarySize), u32(0), u16(0), u16(0),
    u32(0x00000000), u32(gain.length), u32(gainOffset), u16(0), u16(0),
  ])
  const mp = Buffer.concat([Buffer.from('II*\0'), u32(8), ifd, mpEntries])
  const app2 = Buffer.concat([Buffer.from([0xff, 0xe2]), Buffer.from([(segLen >> 8) & 255, segLen & 255]), Buffer.from('MPF\0'), mp])
  const xmp = Buffer.from('http://ns.adobe.com/xap/1.0/\0<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"><rdf:Description xmlns:hdrgm="http://ns.adobe.com/hdr-gain-map/1.0/" hdrgm:Version="1.0"/></rdf:RDF></x:xmpmeta>')
  const app1 = Buffer.concat([Buffer.from([0xff, 0xe1]), Buffer.from([((xmp.length + 2) >> 8) & 255, (xmp.length + 2) & 255]), xmp])
  return Buffer.concat([primary.subarray(0, 2), app1, app2, primary.subarray(2), gain])
}

const gainPath = join(work, 'gain.jpg')
run(art, '-resize', '48x32', '-colorspace', 'Gray', ...jpegFlags, gainPath)
writeFileSync(join(out, 'ultrahdr.jpg'), ultraHdr(baseline, readFileSync(gainPath)))

function crc32(buf) {
  let c
  let crc = 0xffffffff
  for (let n = 0; n < buf.length; n++) {
    c = (crc ^ buf[n]) & 0xff
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1
    crc = (crc >>> 8) ^ c
  }
  return (crc ^ 0xffffffff) >>> 0
}

const be32 = (v) => Buffer.from([(v >>> 24) & 255, (v >>> 16) & 255, (v >>> 8) & 255, v & 255])
const chunk = (type, data) => {
  const body = Buffer.concat([Buffer.from(type), data])
  return Buffer.concat([be32(data.length), body, be32(crc32(body))])
}

async function hugePng(size) {
  const rowBytes = Math.ceil(size / 8)
  const row = Buffer.alloc(rowBytes + 1)
  const deflate = createDeflate({ level: 9 })
  const parts = []
  deflate.on('data', (d) => parts.push(d))
  const done = new Promise((resolve) => deflate.on('end', resolve))
  for (let y = 0; y < size; y++) {
    if (!deflate.write(row)) await new Promise((r) => deflate.once('drain', r))
  }
  deflate.end()
  await done
  const ihdr = Buffer.concat([be32(size), be32(size), Buffer.from([1, 0, 0, 0, 0])])
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr),
    chunk('IDAT', Buffer.concat(parts)),
    chunk('IEND', Buffer.alloc(0)),
  ])
}

writeFileSync(join(out, 'huge_dimensions.png'), await hugePng(16000))

const manifest = {
  'baseline.jpg': { format: 'jpeg', width: W, height: H },
  'progressive.jpg': { format: 'jpeg', width: W, height: H },
  'cmyk.jpg': { format: 'jpeg', width: W, height: H },
  'gray.jpg': { format: 'jpeg', width: W, height: H },
  'exif_rotated.jpg': { format: 'jpeg', width: H, height: W, orientation: 6 },
  'png_alpha.png': { format: 'png', width: W, height: H, alpha: true },
  'webp.webp': { format: 'webp', width: W, height: H },
  'heic.heic': { format: 'heic', width: W, height: H },
  'avif.avif': { format: 'avif', width: W, height: H },
  'bmp.bmp': { format: 'bmp', width: W, height: H },
  'ultrahdr.jpg': { format: 'jpeg', width: W, height: H },
  'truncated.jpg': { format: 'jpeg', truncated: true },
  'empty.bin': { format: 'empty' },
  'document.pdf': { format: 'pdf' },
  'huge_dimensions.png': { format: 'png', width: 16000, height: 16000 },
}
writeFileSync(join(out, 'manifest.json'), JSON.stringify(manifest, null, 2) + '\n')
rmSync(work, { recursive: true, force: true })
