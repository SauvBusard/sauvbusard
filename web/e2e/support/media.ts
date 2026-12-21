import { execFileSync } from 'node:child_process'
import { existsSync, mkdirSync } from 'node:fs'
import { join } from 'node:path'

const seedDir = process.env.QA_SEED_DIR ?? join(process.cwd(), 'seed')
const source = join(seedDir, 'images', 'harrier_1.jpg')

export type Media = { jpg: string; blurry: string; heic: string | null; many: string[] }

export function makeMedia(dir: string): Media {
  mkdirSync(dir, { recursive: true })
  const blurry = join(dir, 'blurry.jpg')
  if (!existsSync(blurry)) execFileSync('convert', [source, '-resize', '900x', '-blur', '0x14', '-strip', '-quality', '80', blurry])
  const heic = join(dir, 'harrier.heic')
  let heicPath: string | null = heic
  if (!existsSync(heic)) {
    try {
      execFileSync('convert', [source, '-resize', '900x', heic])
    } catch {
      heicPath = null
    }
  }
  const many = Array.from({ length: 7 }, (_, i) => {
    const out = join(dir, `lot_${i + 1}.jpg`)
    if (!existsSync(out)) execFileSync('convert', [source, '-resize', '640x', '-modulate', `${90 + i * 4}`, '-strip', '-quality', '70', out])
    return out
  })
  return { jpg: source, blurry, heic: heicPath, many }
}

export function makeClip(dir: string): string {
  mkdirSync(dir, { recursive: true })
  const out = join(dir, 'harrier_clip_45s.mp4')
  if (!existsSync(out)) {
    execFileSync('ffmpeg', ['-y', '-f', 'lavfi', '-i', 'testsrc2=size=1280x720:rate=24', '-f', 'lavfi', '-i', 'sine=frequency=440', '-t', '45', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-shortest', out], { stdio: 'ignore' })
  }
  return out
}
