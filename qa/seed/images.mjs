import { execFileSync } from 'node:child_process'
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const here = dirname(fileURLToPath(import.meta.url))
const outDir = join(here, 'images')
mkdirSync(outDir, { recursive: true })

function rationals(value) {
  const deg = Math.floor(value)
  const minFloat = (value - deg) * 60
  const min = Math.floor(minFloat)
  const sec = Math.round((minFloat - min) * 60 * 10000)
  return [[deg, 1], [min, 1], [sec, 10000]]
}

function exifSegment(lat, lon) {
  const entries = []
  const data = []
  const gpsIfdOffset = 8 + 2 + 12 + 4
  const gpsEntriesLen = 2 + 4 * 12 + 4
  let dataOffset = gpsIfdOffset + gpsEntriesLen
  const u16 = (v) => Buffer.from([(v >> 8) & 255, v & 255])
  const u32 = (v) => Buffer.from([(v >>> 24) & 255, (v >>> 16) & 255, (v >>> 8) & 255, v & 255])
  const entry = (tag, type, count, valueBuf) => Buffer.concat([u16(tag), u16(type), u32(count), valueBuf])
  const ascii = (s) => Buffer.concat([Buffer.from(s + '\0', 'ascii'), Buffer.alloc(4 - (s.length + 1))])
  const rationalEntry = (tag, triples) => {
    const buf = Buffer.concat(triples.flatMap(([n, d]) => [u32(n), u32(d)]))
    const e = entry(tag, 5, 3, u32(dataOffset))
    data.push(buf)
    dataOffset += buf.length
    return e
  }
  entries.push(entry(1, 2, 2, ascii(lat >= 0 ? 'N' : 'S')))
  entries.push(rationalEntry(2, rationals(Math.abs(lat))))
  entries.push(entry(3, 2, 2, ascii(lon >= 0 ? 'E' : 'W')))
  entries.push(rationalEntry(4, rationals(Math.abs(lon))))
  const ifd0 = Buffer.concat([u16(1), entry(0x8825, 4, 1, u32(gpsIfdOffset)), u32(0)])
  const gps = Buffer.concat([u16(4), ...entries, u32(0)])
  const tiff = Buffer.concat([Buffer.from('MM\0*', 'binary'), u32(8), ifd0, gps, ...data])
  const body = Buffer.concat([Buffer.from('Exif\0\0', 'binary'), tiff])
  return Buffer.concat([Buffer.from([0xff, 0xe1]), u16(body.length + 2), body])
}

function render(name, width, height, seed) {
  const raw = join(outDir, `${name}.raw.jpg`)
  const w = width
  const h = height
  execFileSync('convert', [
    '-seed', String(seed), '-size', `${w}x${h}`, 'plasma:skyblue-tan',
    '-fill', '#3a2a1a', '-draw', `polygon ${w * 0.3},${h * 0.55} ${w * 0.5},${h * 0.42} ${w * 0.7},${h * 0.55} ${w * 0.55},${h * 0.5} ${w * 0.5},${h * 0.6} ${w * 0.45},${h * 0.5}`,
    '-fill', '#f2efe6', '-draw', `circle ${w * 0.5},${h * 0.45} ${w * 0.5},${h * 0.47}`,
    '-attenuate', '0.4', '+noise', 'Gaussian',
    '-strip', '-sampling-factor', '4:2:0', '-quality', '88', raw
  ])
  const jpeg = readFileSync(raw)
  const out = Buffer.concat([jpeg.subarray(0, 2), exifSegment(48.68, 5.89), jpeg.subarray(2)])
  writeFileSync(join(outDir, `${name}.jpg`), out)
  execFileSync('rm', [raw])
}

function renderCard(name, w, h, number, tint) {
  const raw = join(outDir, `${name}.raw.jpg`)
  const s = w / 1600
  const px = (v) => Math.round(v * s)
  const text = (size, y, content, weight = 'FreeSans') => [
    '-font', weight, '-pointsize', String(Math.max(6, px(size))), '-fill', '#222222',
    '-annotate', `+${px(110)}+${px(y)}`, content
  ]
  execFileSync('convert', [
    '-size', `${w}x${h}`, 'xc:#f4f4f1',
    '-fill', tint, '-stroke', '#555555', '-strokewidth', String(Math.max(1, px(4))),
    '-draw', `roundrectangle ${px(60)},${px(60)} ${w - px(60)},${h - px(60)} ${px(40)},${px(40)}`,
    '-stroke', 'none',
    '-gravity', 'NorthWest',
    ...text(52, 150, 'CARTE DE MEMBRE — EXEMPLE FICTIF', 'FreeSans-Bold'),
    ...text(40, 270, 'Association Exemple des Oiseaux'),
    ...text(76, 520, 'Camille Exemple', 'FreeSans-Bold'),
    ...text(56, 700, `N° ${number}`),
    ...text(40, 860, "Valable jusqu'au 31/12/2027"),
    '-strip', '-sampling-factor', '4:2:0', '-quality', '90', raw
  ])
  const jpeg = readFileSync(raw)
  writeFileSync(join(outDir, `${name}.jpg`), Buffer.concat([jpeg.subarray(0, 2), exifSegment(48.68, 5.89), jpeg.subarray(2)]))
  execFileSync('rm', [raw])
}

render('harrier_1', 1600, 1200, 11)
render('harrier_2', 1200, 1600, 23)
renderCard('membership_card', 1600, 1000, 'EX-0000-0001', '#dbe8f4')
renderCard('membership_card_2', 1600, 1000, 'EX-0000-0002', '#e6f0d8')
renderCard('membership_card_tiny', 40, 30, 'EX-0000-0001', '#dbe8f4')
console.log('images written')
