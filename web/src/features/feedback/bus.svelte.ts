import { router } from '../../app/router.svelte';

export const feedback = $state({ open: false, route: null as string | null });

export function openFeedback(): void {
  feedback.route = router.match?.def.path ?? null;
  feedback.open = true;
}
