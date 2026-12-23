import { reference } from '../../app/reference.svelte';

export const feedback = $state({ open: false });

export function openFeedback(): void {
  feedback.open = true;
}

export function feedbackEnabled(): boolean {
  return reference.value?.feedback_enabled === true;
}
