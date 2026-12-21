import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { brotliCompressSync, constants, gzipSync } from 'node:zlib'

const dir = process.argv[2] ?? join(import.meta.dirname, '../../public/jpegli')
const wasm = readFileSync(join(dir, 'jpegli.wasm'))
const brotli = brotliCompressSync(wasm, { params: { [constants.BROTLI_PARAM_QUALITY]: 11 } }).length
const gzip = gzipSync(wasm, { level: 9 }).length
const kib = (n) => `${(n / 1024).toFixed(1)} KiB`
console.log(`jpegli.wasm ${kib(wasm.length)} raw, ${kib(gzip)} gzip -9, ${kib(brotli)} brotli -11`)
if (wasm.length > 600 * 1024 || brotli > 250 * 1024) {
  console.error('jpegli.wasm over budget (600 KiB raw, 250 KiB brotli)')
  process.exit(1)
}
