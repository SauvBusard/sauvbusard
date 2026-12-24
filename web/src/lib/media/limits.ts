export interface MediaLimits {
  photo_max_long_side: number;
  photo_min_short_side: number;
  photo_max_bytes: number;
  thumb_max_long_side: number;
  thumb_max_bytes: number;
  photo_max_per_observation: number;
  photo_max_per_nest: number;
  video_max_long_side: number;
  video_max_short_side: number;
  video_max_fps: number;
  video_min_duration_ms: number;
  video_max_duration_ms: number;
  video_target_bitrate_bps: number;
  video_max_bitrate_bps: number;
  video_max_bytes: number;
  video_max_per_observation: number;
  video_max_per_nest: number;
  video_chunk_bytes: number;
  poster_max_long_side: number;
  poster_max_bytes: number;
  video_quota_bytes_per_user: number;
}

export const DEFAULT_LIMITS: MediaLimits = {
  photo_max_long_side: 2048,
  photo_min_short_side: 64,
  photo_max_bytes: 1_572_864,
  thumb_max_long_side: 400,
  thumb_max_bytes: 102_400,
  photo_max_per_observation: 6,
  photo_max_per_nest: 12,
  video_max_long_side: 1920,
  video_max_short_side: 1080,
  video_max_fps: 30,
  video_min_duration_ms: 1000,
  video_max_duration_ms: 30_000,
  video_target_bitrate_bps: 3_000_000,
  video_max_bitrate_bps: 4_000_000,
  video_max_bytes: 16_777_216,
  video_max_per_observation: 1,
  video_max_per_nest: 2,
  video_chunk_bytes: 1_048_576,
  poster_max_long_side: 1280,
  poster_max_bytes: 307_200,
  video_quota_bytes_per_user: 536_870_912,
};

export interface Remaining {
  photos: number;
  videos: number;
}

export function remainingFor(
  type: 'observation' | 'nest',
  existing: { photos: number; videos: number },
  limits: MediaLimits = DEFAULT_LIMITS,
): Remaining {
  const maxPhotos = type === 'observation' ? limits.photo_max_per_observation : limits.photo_max_per_nest;
  const maxVideos = type === 'observation' ? limits.video_max_per_observation : limits.video_max_per_nest;
  return { photos: Math.max(0, maxPhotos - existing.photos), videos: Math.max(0, maxVideos - existing.videos) };
}

export type FileKind = 'photo' | 'video' | 'heic' | 'unsupported';

const HEIC = /\.(heic|heif)$/i;
const PHOTO = /\.(jpe?g|png|webp|gif|bmp|avif)$/i;
const VIDEO = /\.(mp4|m4v|mov|webm|mkv|avi)$/i;

export function classifyFile(file: { name: string; type: string }): FileKind {
  const type = file.type.toLowerCase();
  if (type === 'image/heic' || type === 'image/heif' || HEIC.test(file.name)) return 'heic';
  if (type.startsWith('image/') || PHOTO.test(file.name)) return 'photo';
  if (type.startsWith('video/') || VIDEO.test(file.name)) return 'video';
  return 'unsupported';
}

export interface Admission {
  accepted: { file: File; kind: 'photo' | 'video' | 'heic' | 'unsupported' }[];
  overflowPhotos: number;
  overflowVideos: number;
}

export function admit(files: File[], remaining: Remaining): Admission {
  let photos = remaining.photos;
  let videos = remaining.videos;
  const accepted: Admission['accepted'] = [];
  let overflowPhotos = 0;
  let overflowVideos = 0;
  for (const file of files) {
    const kind = classifyFile(file);
    if (kind === 'photo' || kind === 'heic') {
      if (photos > 0) {
        photos--;
        accepted.push({ file, kind });
      } else overflowPhotos++;
    } else if (kind === 'video') {
      if (videos > 0) {
        videos--;
        accepted.push({ file, kind });
      } else overflowVideos++;
    } else accepted.push({ file, kind });
  }
  return { accepted, overflowPhotos, overflowVideos };
}

export function limitMessage(photoMax: number, adm: Admission): string | null {
  if (adm.overflowPhotos) return `${photoMax} photos maximum : seules les places restantes sont prises.`;
  if (adm.overflowVideos) return 'Une seule vidéo par élément : les autres vidéos sont ignorées.';
  return null;
}
