import { toast } from '../ui/toasts.svelte';

export const EXPORT_NOTICE = 'Export réservé au travail de conservation : ne diffusez pas les localisations de nids.';

export function exportNotice(): void {
  toast(EXPORT_NOTICE);
}
