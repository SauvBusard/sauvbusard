export type Rotation = 0 | 90 | 180 | 270;

export interface CropBox {
  x: number;
  y: number;
  w: number;
  h: number;
}

export interface PhotoEdit {
  rotation: Rotation;
  crop: CropBox | null;
  brightness: number;
}

export const NO_EDIT: PhotoEdit = { rotation: 0, crop: null, brightness: 0 };

const MIN_CROP = 0.05;

export function isIdentity(edit: PhotoEdit): boolean {
  return edit.rotation === 0 && edit.crop === null && edit.brightness === 0;
}

export function rotate(rotation: Rotation, step: 90 | -90): Rotation {
  return ((((rotation + step) % 360) + 360) % 360) as Rotation;
}

export function rotatedSize(width: number, height: number, rotation: Rotation): { width: number; height: number } {
  return rotation === 90 || rotation === 270 ? { width: height, height: width } : { width, height };
}

export function clampCrop(crop: CropBox): CropBox {
  const w = Math.min(1, Math.max(MIN_CROP, crop.w));
  const h = Math.min(1, Math.max(MIN_CROP, crop.h));
  const x = Math.min(1 - w, Math.max(0, crop.x));
  const y = Math.min(1 - h, Math.max(0, crop.y));
  return { x, y, w, h };
}

export type CropHandle = 'move' | 'n' | 's' | 'e' | 'w' | 'ne' | 'nw' | 'se' | 'sw';

export function dragCrop(crop: CropBox, handle: CropHandle, dx: number, dy: number): CropBox {
  let { x, y, w, h } = crop;
  if (handle === 'move') return clampCrop({ x: x + dx, y: y + dy, w, h });
  if (handle.includes('w')) {
    const nx = Math.min(x + w - MIN_CROP, Math.max(0, x + dx));
    w += x - nx;
    x = nx;
  }
  if (handle.includes('e')) w = Math.min(1 - x, Math.max(MIN_CROP, w + dx));
  if (handle.includes('n')) {
    const ny = Math.min(y + h - MIN_CROP, Math.max(0, y + dy));
    h += y - ny;
    y = ny;
  }
  if (handle.includes('s')) h = Math.min(1 - y, Math.max(MIN_CROP, h + dy));
  return clampCrop({ x, y, w, h });
}

export function nudgeCrop(crop: CropBox, key: string, shift: boolean, step = 0.01): CropBox | null {
  const d = shift ? step * 5 : step;
  const moves: Record<string, [number, number]> = { ArrowLeft: [-d, 0], ArrowRight: [d, 0], ArrowUp: [0, -d], ArrowDown: [0, d] };
  const move = moves[key];
  if (!move) return null;
  return dragCrop(crop, 'move', move[0], move[1]);
}

export function resizeCropByKey(crop: CropBox, key: string, shift: boolean, step = 0.01): CropBox | null {
  const d = shift ? step * 5 : step;
  const moves: Record<string, [number, number]> = { ArrowLeft: [-d, 0], ArrowRight: [d, 0], ArrowUp: [0, -d], ArrowDown: [0, d] };
  const move = moves[key];
  if (!move) return null;
  return dragCrop(crop, 'se', move[0], move[1]);
}

export function brightnessFilter(brightness: number): string {
  const factor = Math.max(0, 1 + Math.max(-100, Math.min(100, brightness)) / 100);
  return `brightness(${factor.toFixed(2)})`;
}

export function outputSize(
  source: { width: number; height: number },
  edit: PhotoEdit,
  maxLongSide: number,
): { width: number; height: number; sx: number; sy: number; sw: number; sh: number } {
  const rotated = rotatedSize(source.width, source.height, edit.rotation);
  const crop = edit.crop ?? { x: 0, y: 0, w: 1, h: 1 };
  const sx = Math.round(crop.x * rotated.width);
  const sy = Math.round(crop.y * rotated.height);
  const sw = Math.max(1, Math.round(crop.w * rotated.width));
  const sh = Math.max(1, Math.round(crop.h * rotated.height));
  const scale = Math.min(1, maxLongSide / Math.max(sw, sh));
  return { width: Math.max(1, Math.round(sw * scale)), height: Math.max(1, Math.round(sh * scale)), sx, sy, sw, sh };
}

export async function renderEdit(bitmap: ImageBitmap, edit: PhotoEdit, maxLongSide: number): Promise<Blob> {
  const rotated = rotatedSize(bitmap.width, bitmap.height, edit.rotation);
  const stage = new OffscreenCanvas(rotated.width, rotated.height);
  const sctx = stage.getContext('2d')!;
  sctx.filter = brightnessFilter(edit.brightness);
  sctx.translate(rotated.width / 2, rotated.height / 2);
  sctx.rotate((edit.rotation * Math.PI) / 180);
  sctx.drawImage(bitmap, -bitmap.width / 2, -bitmap.height / 2);
  const out = outputSize(bitmap, edit, maxLongSide);
  const canvas = new OffscreenCanvas(out.width, out.height);
  const ctx = canvas.getContext('2d')!;
  ctx.imageSmoothingQuality = 'high';
  ctx.drawImage(stage, out.sx, out.sy, out.sw, out.sh, 0, 0, out.width, out.height);
  return canvas.convertToBlob({ type: 'image/png' });
}
