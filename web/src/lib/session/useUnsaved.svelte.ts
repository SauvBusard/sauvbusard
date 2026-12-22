import { registerUnsaved } from './unsaved';

export function trackUnsaved(active: () => boolean): void {
  $effect(() => registerUnsaved(active));
}
