import type { MediaItem } from '../../lib/media/types';
import { mediaId } from '../../lib/media/types';

const items = new Map<string, MediaItem>();

export function registerMedia(list: MediaItem[]): void {
  for (const item of list) items.set(mediaId(item), item);
}

export function lookupMedia(id: string): MediaItem | undefined {
  return items.get(id);
}
