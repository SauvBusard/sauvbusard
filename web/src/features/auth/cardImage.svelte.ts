import { ApiError } from '../../lib/session/problem';
import { fetchMembershipCardBlob } from './membershipCard';

export interface BlobUrls {
  create(blob: Blob): string;
  revoke(url: string): void;
}

const realUrls: BlobUrls = { create: (b) => URL.createObjectURL(b), revoke: (u) => URL.revokeObjectURL(u) };

export class CardImage {
  url = $state<string | null>(null);
  loading = $state(false);
  error = $state<ApiError | null>(null);
  #controller: AbortController | null = null;
  #urls: BlobUrls;
  #fetch: (path: string, signal?: AbortSignal) => Promise<Blob>;

  constructor(urls: BlobUrls = realUrls, fetcher: (path: string, signal?: AbortSignal) => Promise<Blob> = fetchMembershipCardBlob) {
    this.#urls = urls;
    this.#fetch = fetcher;
  }

  async load(path: string): Promise<void> {
    this.release();
    const controller = new AbortController();
    this.#controller = controller;
    this.loading = true;
    this.error = null;
    try {
      const blob = await this.#fetch(path, controller.signal);
      if (controller.signal.aborted) return;
      this.url = this.#urls.create(blob);
    } catch (e) {
      if (controller.signal.aborted) return;
      this.error = e instanceof ApiError ? e : new ApiError(0, null);
    } finally {
      if (this.#controller === controller) {
        this.loading = false;
        this.#controller = null;
      }
    }
  }

  release(): void {
    this.#controller?.abort();
    this.#controller = null;
    if (this.url) this.#urls.revoke(this.url);
    this.url = null;
    this.loading = false;
  }
}
