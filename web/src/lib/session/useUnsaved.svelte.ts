import { registerUnsaved } from './unsaved';

export function trackUnsaved(dirty: () => boolean, inFlight: () => boolean = () => false): void {
  $effect(() => registerUnsaved(dirty, inFlight));
}
