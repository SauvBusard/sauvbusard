<script lang="ts">
  import CircleAlertIcon from '@lucide/svelte/icons/circle-alert';
  import { TID } from './testids';

  let { message, testid = TID.error }: { message: string | null; testid?: string } = $props();
</script>

<div class="slot" aria-live="assertive">
  {#if message}
    <p class="error" role="alert" data-testid={testid}><CircleAlertIcon size={16} strokeWidth={1.75} aria-hidden="true" />{message}</p>
  {/if}
</div>

<style>
  .error {
    display: flex;
    align-items: flex-start;
    gap: var(--space-2);
    padding: var(--space-2) var(--space-3);
    border-radius: var(--radius-control);
    background: var(--danger-surface);
    color: var(--danger);
    font: var(--text-sm);
    font-weight: 500;
  }
  .error :global(svg) {
    flex: none;
    margin-top: 1px;
  }
</style>
