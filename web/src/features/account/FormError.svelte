<script lang="ts">
  let { message, testid = 'account.error' }: { message: string | null; testid?: string } = $props();
</script>

{#if message}
  <p class="error" role="alert" data-testid={testid}>{message}</p>
{/if}

<style>
  .error {
    padding: var(--space-2) var(--space-3);
    border-radius: var(--radius-control);
    background: var(--danger-surface);
    color: var(--danger);
    font: var(--text-sm);
  }
</style>
