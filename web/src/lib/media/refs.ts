import type { LightboxItem, MediaParent } from './types';

export interface PhotoLike {
  id: string;
  width: number;
  height: number;
  url_thumb: string;
  url_full: string;
}

export interface VideoLike {
  id: string;
  duration_ms: number | null;
  url_poster_thumb: string;
}

export interface RefContext {
  parent: MediaParent;
  title?: string;
  subtitle?: string;
  author?: string | null;
  authorId?: string | null;
  meId?: string | null;
}

export function posterUrl(thumb: string): string {
  return thumb.replace(/[?&]size=thumb$/, '');
}

export function lightboxItems(photos: PhotoLike[], videos: VideoLike[], ctx: RefContext): LightboxItem[] {
  const base = {
    title: ctx.title,
    subtitle: ctx.subtitle,
    author: ctx.author ?? null,
    authorId: ctx.authorId ?? null,
    parent: ctx.parent,
    mine: !!ctx.meId && ctx.authorId === ctx.meId,
  };
  return [
    ...photos.map((p): LightboxItem => ({ ...base, kind: 'photo', id: p.id, thumbUrl: p.url_thumb, fullUrl: p.url_full, width: p.width, height: p.height })),
    ...videos.map(
      (v): LightboxItem => ({ ...base, kind: 'video', id: v.id, thumbUrl: v.url_poster_thumb, fullUrl: posterUrl(v.url_poster_thumb), posterUrl: posterUrl(v.url_poster_thumb), video: null }),
    ),
  ];
}
