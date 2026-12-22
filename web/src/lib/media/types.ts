export type MediaParentType = 'observation' | 'nest';

export interface MediaParent {
  type: MediaParentType;
  id: string;
}

export interface PhotoRecord {
  id: string;
  observation_id: string | null;
  nest_id: string | null;
  author_id: string | null;
  width: number;
  height: number;
  bytes: number;
  created_at: string;
  url_thumb: string;
  url_full: string;
  under_review: boolean;
}

export interface VideoRecord {
  id: string;
  observation_id: string | null;
  nest_id: string | null;
  author_id: string | null;
  status: 'uploading' | 'ready';
  bytes: number;
  received_bytes: number;
  width: number | null;
  height: number | null;
  rotation: 0 | 90 | 180 | 270 | null;
  duration_ms: number | null;
  frame_rate: number | null;
  codec: string | null;
  poster_width: number;
  poster_height: number;
  created_at: string;
  ready_at: string | null;
  url_poster_thumb: string;
  url_poster: string;
  content_url: string | null;
  content_url_expires_at: string | null;
  under_review: boolean;
}

export interface MediaItem {
  kind: 'photo' | 'video';
  photo: PhotoRecord | null;
  video: VideoRecord | null;
  parent_type: MediaParentType;
  parent_id: string;
  parent_label: string;
  species: string;
  date: string;
  author_pseudonym: string | null;
  author_hidden: boolean;
}

export interface MediaPage {
  items: MediaItem[];
  next_cursor: string | null;
}

export interface LightboxItem {
  kind: 'photo' | 'video';
  id: string;
  thumbUrl: string;
  fullUrl: string;
  posterUrl?: string;
  width?: number | null;
  height?: number | null;
  title?: string;
  subtitle?: string;
  author?: string | null;
  authorId?: string | null;
  parent?: MediaParent;
  mine?: boolean;
  video?: VideoRecord | null;
}

export function mediaId(item: MediaItem): string {
  return (item.photo?.id ?? item.video?.id) as string;
}

export function toLightboxItem(item: MediaItem, meId?: string | null): LightboxItem {
  const label = item.parent_label;
  const base = {
    title: label,
    subtitle: item.date,
    author: item.author_hidden ? null : item.author_pseudonym,
    parent: { type: item.parent_type, id: item.parent_id } as MediaParent,
  };
  if (item.kind === 'photo' && item.photo) {
    return {
      ...base,
      kind: 'photo',
      id: item.photo.id,
      thumbUrl: item.photo.url_thumb,
      fullUrl: item.photo.url_full,
      width: item.photo.width,
      height: item.photo.height,
      authorId: item.photo.author_id,
      mine: !!meId && item.photo.author_id === meId,
    };
  }
  const v = item.video as VideoRecord;
  return {
    ...base,
    kind: 'video',
    id: v.id,
    thumbUrl: v.url_poster_thumb,
    fullUrl: v.url_poster,
    posterUrl: v.url_poster,
    width: v.width,
    height: v.height,
    authorId: v.author_id,
    mine: !!meId && v.author_id === meId,
    video: v,
  };
}
