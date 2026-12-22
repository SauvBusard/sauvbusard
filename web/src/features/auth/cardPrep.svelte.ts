import { renderEdit, isIdentity, NO_EDIT, type PhotoEdit } from '../../lib/media/imageEdit';
import { MediaEncodeError, photoEncoder, type EncodedPhoto, type PhotoOptions } from '../../lib/media/encoder';
import { cardFailureMessage } from './membershipCard';
import type { BlobUrls } from './cardImage.svelte';

export interface Prepared {
  bytes: Uint8Array;
  width: number;
  height: number;
  reducedCompression: boolean;
}

export interface PrepDeps {
  encode: (blob: Blob, options: Partial<PhotoOptions>, signal: AbortSignal) => Promise<EncodedPhoto>;
  decode: (blob: Blob) => Promise<ImageBitmap>;
  render: (bitmap: ImageBitmap, edit: PhotoEdit, maxLongSide: number) => Promise<Blob>;
  urls: BlobUrls;
}

const defaultDeps = (): PrepDeps => ({
  encode: (blob, options, signal) => photoEncoder().encodePhoto(blob, options, signal),
  decode: (blob) => createImageBitmap(blob, { imageOrientation: 'from-image' }),
  render: renderEdit,
  urls: { create: (b) => URL.createObjectURL(b), revoke: (u) => URL.revokeObjectURL(u) },
});

export class CardPrep {
  phase = $state<'empty' | 'preparing' | 'ready' | 'error'>('empty');
  prepared = $state<Prepared | null>(null);
  previewUrl = $state<string | null>(null);
  error = $state<string | null>(null);
  edit = $state<PhotoEdit>({ ...NO_EDIT });
  #source: File | null = null;
  #bitmap: ImageBitmap | null = null;
  #controller: AbortController | null = null;
  #options: Partial<PhotoOptions>;
  #deps: PrepDeps;

  constructor(options: Partial<PhotoOptions>, deps: PrepDeps = defaultDeps()) {
    this.#options = options;
    this.#deps = deps;
  }

  get source(): File | null {
    return this.#source;
  }

  async pick(file: File): Promise<void> {
    this.#dropBitmap();
    this.#source = file;
    this.edit = { ...NO_EDIT };
    await this.#run(file);
  }

  async retouch(edit: PhotoEdit): Promise<void> {
    if (!this.#source) return;
    this.edit = edit;
    if (isIdentity(edit)) {
      await this.#run(this.#source);
      return;
    }
    this.#begin();
    const controller = this.#controller!;
    try {
      this.#bitmap ??= await this.#deps.decode(this.#source);
      const edited = await this.#deps.render(this.#bitmap, edit, this.#options.maxLongSide ?? 2048);
      await this.#encode(edited, controller);
    } catch (e) {
      this.#fail(e, controller);
    }
  }

  async bitmap(): Promise<ImageBitmap | null> {
    if (!this.#source) return null;
    try {
      this.#bitmap ??= await this.#deps.decode(this.#source);
    } catch {
      return null;
    }
    return this.#bitmap;
  }

  clear(): void {
    this.#controller?.abort();
    this.#controller = null;
    this.#dropBitmap();
    this.#revokePreview();
    this.#source = null;
    this.prepared = null;
    this.error = null;
    this.edit = { ...NO_EDIT };
    this.phase = 'empty';
  }

  dispose(): void {
    this.clear();
  }

  #begin(): void {
    this.#controller?.abort();
    this.#controller = new AbortController();
    this.error = null;
    this.phase = 'preparing';
  }

  async #run(blob: Blob): Promise<void> {
    this.#begin();
    const controller = this.#controller!;
    try {
      await this.#encode(blob, controller);
    } catch (e) {
      this.#fail(e, controller);
    }
  }

  async #encode(blob: Blob, controller: AbortController): Promise<void> {
    const photo = await this.#deps.encode(blob, this.#options, controller.signal);
    if (controller.signal.aborted) return;
    this.#revokePreview();
    this.previewUrl = this.#deps.urls.create(new Blob([photo.full.bytes as BlobPart], { type: 'image/jpeg' }));
    this.prepared = { bytes: photo.full.bytes, width: photo.full.width, height: photo.full.height, reducedCompression: photo.encoder === 'canvas' };
    this.phase = 'ready';
  }

  #fail(e: unknown, controller: AbortController): void {
    if (controller.signal.aborted || (e instanceof DOMException && e.name === 'AbortError')) return;
    this.#revokePreview();
    this.prepared = null;
    this.error = cardFailureMessage(e instanceof MediaEncodeError ? e : new MediaEncodeError('media_decode_failed'));
    this.phase = 'error';
  }

  #dropBitmap(): void {
    this.#bitmap?.close();
    this.#bitmap = null;
  }

  #revokePreview(): void {
    if (this.previewUrl) this.#deps.urls.revoke(this.previewUrl);
    this.previewUrl = null;
  }
}
