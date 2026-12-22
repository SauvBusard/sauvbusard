import { uuidv7 } from '../../features/entry/ids';
import { blurScore, isBlurry } from './blur';
import { COMPRESSION_REDUCED_MESSAGE, HEIC_MESSAGE, mediaErrorMessage, VIDEO_UNSUPPORTED_MESSAGE } from './errors';
import { photoEncoder, type EncodedPhoto } from './encoder';
import { admit, DEFAULT_LIMITS, limitMessage, type MediaLimits, type Remaining } from './limits';
import { isIdentity, NO_EDIT, renderEdit, type PhotoEdit } from './imageEdit';
import type { MediaParent } from './types';
import { uploadPhoto, uploadVideo } from './transport';
import { probeVideo, transcodeVideo, videoSupported, type TranscodedVideo } from './video';
import { defaultWindow, localVideoError, windowAt, type Window } from './videoPlan';

export type ItemStatus = 'preparing' | 'ready' | 'trim' | 'transcoding' | 'uploading' | 'done' | 'error';

export interface QueueItem {
  key: string;
  kind: 'photo' | 'video';
  name: string;
  status: ItemStatus;
  progress: number;
  error: string | null;
  note: string | null;
  blurry: boolean;
  bytes: number;
  width: number;
  height: number;
  previewUrl: string | null;
  duration: number;
  window: Window | null;
  edit: PhotoEdit;
}

interface Internal {
  file: File;
  photo?: EncodedPhoto;
  video?: TranscodedVideo;
  bitmap?: ImageBitmap;
  controller: AbortController;
  mediaId: string;
}

export class MediaQueue {
  items = $state<QueueItem[]>([]);
  notice = $state<string | null>(null);
  videoOk = $state<boolean | null>(null);

  #internal = new Map<string, Internal>();
  #tracked = new Set<Promise<unknown>>();
  #limits: MediaLimits;
  #remaining: () => Remaining;
  #photoMax: () => number;

  constructor(options: { limits?: MediaLimits; remaining: () => Remaining; photoMax?: () => number }) {
    this.#limits = options.limits ?? DEFAULT_LIMITS;
    this.#remaining = options.remaining;
    this.#photoMax = options.photoMax ?? (() => this.#limits.photo_max_per_observation);
    void videoSupported().then((ok) => (this.videoOk = ok));
  }

  get live(): QueueItem[] {
    return this.items.filter((i) => i.status !== 'error');
  }

  get pending(): QueueItem[] {
    return this.items.filter((i) => i.status === 'ready' || i.status === 'uploading');
  }

  get readyCount(): number {
    return this.items.filter((i) => i.status === 'ready').length;
  }

  get busy(): boolean {
    return this.items.some((i) => i.status === 'preparing' || i.status === 'transcoding' || i.status === 'uploading');
  }

  get uploading(): boolean {
    return this.items.some((i) => i.status === 'uploading');
  }

  get counts(): { photos: number; videos: number } {
    const live = this.items.filter((i) => i.status !== 'error' && i.status !== 'done');
    return { photos: live.filter((i) => i.kind === 'photo').length, videos: live.filter((i) => i.kind === 'video').length };
  }

  #track<T>(promise: Promise<T>): Promise<T> {
    this.#tracked.add(promise);
    const done = () => this.#tracked.delete(promise);
    promise.then(done, done);
    return promise;
  }

  async settled(): Promise<void> {
    while (this.#tracked.size) await Promise.allSettled([...this.#tracked]);
  }

  get untranscoded(): QueueItem[] {
    return this.items.filter((i) => i.kind === 'video' && i.status === 'trim');
  }

  #available(): Remaining {
    const rest = this.#remaining();
    const used = this.counts;
    return { photos: Math.max(0, rest.photos - used.photos), videos: Math.max(0, rest.videos - used.videos) };
  }

  #patch(key: string, change: Partial<QueueItem>): void {
    const item = this.items.find((i) => i.key === key);
    if (item) Object.assign(item, change);
  }

  #push(kind: 'photo' | 'video', file: File, status: ItemStatus, error: string | null = null): string {
    const key = uuidv7();
    this.items.push({
      key,
      kind,
      name: file.name,
      status,
      progress: 0,
      error,
      note: null,
      blurry: false,
      bytes: 0,
      width: 0,
      height: 0,
      previewUrl: null,
      duration: 0,
      window: null,
      edit: { ...NO_EDIT },
    });
    this.#internal.set(key, { file, controller: new AbortController(), mediaId: uuidv7() });
    return key;
  }

  add(files: File[]): void {
    const adm = admit(files, this.#available());
    this.notice = limitMessage(this.#photoMax(), adm);
    for (const { file, kind } of adm.accepted) {
      if (kind === 'heic') this.#push('photo', file, 'error', HEIC_MESSAGE);
      else if (kind === 'unsupported') this.#push('photo', file, 'error', mediaErrorMessage(new Error('media_unsupported_format')));
      else if (kind === 'photo') void this.#track(this.#preparePhoto(this.#push('photo', file, 'preparing')));
      else void this.#track(this.#prepareVideo(this.#push('video', file, 'preparing')));
    }
  }

  async #preparePhoto(key: string, source?: Blob): Promise<void> {
    const state = this.#internal.get(key);
    if (!state) return;
    this.#patch(key, { status: 'preparing', error: null, progress: 0.2 });
    try {
      const blob = source ?? state.file;
      const photo = await photoEncoder().encodePhoto(blob, undefined, state.controller.signal);
      state.photo = photo;
      if (!source) {
        try {
          state.bitmap?.close();
          state.bitmap = await createImageBitmap(blob, { imageOrientation: 'from-image' });
          this.#patch(key, { blurry: isBlurry(await blurScore(state.bitmap)) });
        } catch {
          this.#patch(key, { blurry: false });
        }
      }
      const url = URL.createObjectURL(new Blob([photo.thumb.bytes as BlobPart], { type: 'image/jpeg' }));
      const previous = this.items.find((i) => i.key === key)?.previewUrl;
      if (previous) URL.revokeObjectURL(previous);
      this.#patch(key, {
        status: 'ready',
        progress: 1,
        bytes: photo.full.bytes.byteLength,
        width: photo.full.width,
        height: photo.full.height,
        previewUrl: url,
        note: photo.encoder === 'canvas' ? COMPRESSION_REDUCED_MESSAGE : null,
      });
    } catch (e) {
      if (e instanceof DOMException && e.name === 'AbortError') return;
      this.#patch(key, { status: 'error', error: mediaErrorMessage(e) });
    }
  }

  retouch(key: string, edit: PhotoEdit): Promise<void> {
    return this.#track(this.#retouch(key, edit));
  }

  async #retouch(key: string, edit: PhotoEdit): Promise<void> {
    const state = this.#internal.get(key);
    if (!state) return;
    this.#patch(key, { edit, status: 'preparing', progress: 0.1 });
    if (isIdentity(edit)) {
      await this.#preparePhoto(key);
      return;
    }
    try {
      state.bitmap ??= await createImageBitmap(state.file, { imageOrientation: 'from-image' });
      const edited = await renderEdit(state.bitmap, edit, this.#limits.photo_max_long_side);
      await this.#preparePhoto(key, edited);
    } catch (e) {
      this.#patch(key, { status: 'error', error: mediaErrorMessage(e) });
    }
  }

  bitmapOf(key: string): ImageBitmap | undefined {
    return this.#internal.get(key)?.bitmap;
  }

  fileOf(key: string): File | undefined {
    return this.#internal.get(key)?.file;
  }

  async loadBitmap(key: string): Promise<ImageBitmap | null> {
    const state = this.#internal.get(key);
    if (!state) return null;
    state.bitmap ??= await createImageBitmap(state.file, { imageOrientation: 'from-image' });
    return state.bitmap;
  }

  async #prepareVideo(key: string): Promise<void> {
    const state = this.#internal.get(key);
    if (!state) return;
    if (!(await videoSupported())) {
      this.#patch(key, { status: 'error', error: VIDEO_UNSUPPORTED_MESSAGE });
      return;
    }
    try {
      const probe = await probeVideo(state.file);
      const tooShort = localVideoError(probe.duration, this.#limits);
      if (tooShort) throw new Error(tooShort);
      const max = this.#limits.video_max_duration_ms / 1000;
      this.#patch(key, {
        status: 'trim',
        duration: probe.duration,
        width: probe.width,
        height: probe.height,
        window: defaultWindow(probe.duration, max),
      });
    } catch (e) {
      this.#patch(key, { status: 'error', error: mediaErrorMessage(e) });
    }
  }

  setStart(key: string, start: number): void {
    const item = this.items.find((i) => i.key === key);
    if (!item || item.status !== 'trim') return;
    item.window = windowAt(start, item.duration, this.#limits.video_max_duration_ms / 1000);
  }

  transcode(key: string): Promise<void> {
    return this.#track(this.#transcode(key));
  }

  async #transcode(key: string): Promise<void> {
    const state = this.#internal.get(key);
    const item = this.items.find((i) => i.key === key);
    if (!state || !item?.window) return;
    this.#patch(key, { status: 'transcoding', progress: 0, error: null });
    try {
      const result = await transcodeVideo(state.file, item.window, {
        limits: this.#limits,
        signal: state.controller.signal,
        onprogress: (p) => this.#patch(key, { progress: p }),
      });
      state.video = result;
      const url = URL.createObjectURL(new Blob([result.posterThumb.bytes as BlobPart], { type: 'image/jpeg' }));
      this.#patch(key, {
        status: 'ready',
        progress: 1,
        bytes: result.blob.size,
        width: result.width,
        height: result.height,
        duration: result.duration,
        previewUrl: url,
      });
    } catch (e) {
      if (e instanceof DOMException && e.name === 'AbortError') return;
      this.#patch(key, { status: 'trim', error: mediaErrorMessage(e), progress: 0 });
    }
  }

  retrim(key: string): void {
    const item = this.items.find((i) => i.key === key);
    const state = this.#internal.get(key);
    if (!item || !state || item.kind !== 'video') return;
    if (item.previewUrl) URL.revokeObjectURL(item.previewUrl);
    state.video = undefined;
    this.#patch(key, { status: 'trim', previewUrl: null, error: null });
  }

  remove(key: string): void {
    const state = this.#internal.get(key);
    const item = this.items.find((i) => i.key === key);
    state?.controller.abort();
    state?.bitmap?.close();
    if (item?.previewUrl) URL.revokeObjectURL(item.previewUrl);
    this.#internal.delete(key);
    this.items = this.items.filter((i) => i.key !== key);
    if (!this.items.some((i) => i.status !== 'error')) this.notice = null;
  }

  clear(): void {
    for (const key of this.items.map((i) => i.key)) this.remove(key);
    this.notice = null;
  }

  async uploadAll(parent: MediaParent): Promise<{ uploaded: number; failed: number }> {
    let uploaded = 0;
    let failed = 0;
    for (const item of this.items.filter((i) => i.status === 'ready' || (i.status === 'error' && (this.#internal.get(i.key)?.photo || this.#internal.get(i.key)?.video)))) {
      const state = this.#internal.get(item.key);
      if (!state) continue;
      this.#patch(item.key, { status: 'uploading', progress: 0, error: null });
      try {
        if (item.kind === 'photo' && state.photo) {
          await uploadPhoto(parent, { id: state.mediaId, full: state.photo.full.bytes, thumb: state.photo.thumb.bytes }, state.controller.signal);
        } else if (item.kind === 'video' && state.video) {
          await uploadVideo(
            { id: state.mediaId, parent, file: state.video.blob, poster: state.video.poster.bytes, posterThumb: state.video.posterThumb.bytes },
            this.#limits.video_chunk_bytes,
            (fraction) => this.#patch(item.key, { progress: fraction }),
            state.controller.signal,
          );
        } else continue;
        this.#patch(item.key, { status: 'done', progress: 1 });
        uploaded++;
      } catch (e) {
        failed++;
        this.#patch(item.key, { status: 'error', error: mediaErrorMessage(e) });
      }
    }
    return { uploaded, failed };
  }

  dispose(): void {
    this.clear();
  }
}
