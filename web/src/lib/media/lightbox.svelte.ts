import { mount, unmount } from 'svelte';
import Lightbox from './Lightbox.svelte';
import type { LightboxItem } from './types';

export interface LightboxOptions {
  origin?: HTMLElement | null;
  onclose?: () => void;
  onchange?: (item: LightboxItem, index: number) => void;
  onremoved?: (id: string) => void;
}

let current: (() => void) | null = null;

export function openLightbox(items: LightboxItem[], index: number, options: LightboxOptions = {}): () => void {
  current?.();
  if (!items.length) return () => {};
  const origin = options.origin ?? (document.activeElement instanceof HTMLElement ? document.activeElement : null);
  const target = document.createElement('div');
  document.body.appendChild(target);
  const component = mount(Lightbox, {
    target,
    props: {
      items,
      index,
      onclose: () => close(),
      onchange: options.onchange,
      onremoved: options.onremoved,
    },
  });
  let closed = false;
  function close() {
    if (closed) return;
    closed = true;
    if (current === close) current = null;
    void unmount(component);
    target.remove();
    if (origin?.isConnected) origin.focus();
    options.onclose?.();
  }
  current = close;
  return close;
}
