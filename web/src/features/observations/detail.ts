import { normalizeObservation } from './columns';
import type { ObsDetail, PhotoRef, VideoRef } from './types';

export function normalizeDetail(raw: Record<string, unknown>): ObsDetail {
  const row = normalizeObservation(raw);
  const hidden = row.author_hidden;
  const photos = hidden || !Array.isArray(raw.photos) ? [] : (raw.photos as PhotoRef[]);
  const videos = hidden || !Array.isArray(raw.videos) ? [] : (raw.videos as VideoRef[]);
  return {
    ...row,
    photo_count: photos.length,
    video_count: videos.length,
    location_source: typeof raw.location_source === 'string' ? raw.location_source : null,
    gps_accuracy_m: typeof raw.gps_accuracy_m === 'number' ? raw.gps_accuracy_m : null,
    my_vote: raw.my_vote === 1 || raw.my_vote === -1 ? raw.my_vote : null,
    photos,
    videos,
    possible_duplicate_ids: Array.isArray(raw.possible_duplicate_ids) ? (raw.possible_duplicate_ids as string[]) : [],
  };
}
