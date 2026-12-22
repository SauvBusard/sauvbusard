<script lang="ts">
  import CircleAlertIcon from '@lucide/svelte/icons/circle-alert';
  import RotateCwIcon from '@lucide/svelte/icons/rotate-cw';
  import Button from './Button.svelte';

  let {
    title = 'Une erreur est survenue',
    message,
    code,
    onretry,
    align = 'start',
    heading = false,
    testid,
  }: {
    title?: string;
    message?: string;
    code?: string;
    onretry?: () => void;
    align?: 'start' | 'center';
    heading?: boolean;
    testid?: string;
  } = $props();
</script>

<div class={['error', align]} role="alert" data-testid={testid}>
  <span class="icon"><CircleAlertIcon size={24} strokeWidth={1.5} aria-hidden="true" /></span>
  {#if heading}<h1 class="title" tabindex="-1">{title}</h1>{:else}<p class="title">{title}</p>{/if}
  {#if message}<p class="message">{message}</p>{/if}
  {#if code}<p class="code mono">{code}</p>{/if}
  {#if onretry}
    <div class="action"><Button icon={RotateCwIcon} onclick={onretry} testid={testid ? `${testid}.retry` : undefined}>Réessayer</Button></div>
  {/if}
</div>

<style>
  .error {
    display: grid;
    gap: var(--space-1);
    justify-items: start;
    padding: var(--space-6) var(--space-4);
  }
  .center {
    justify-items: center;
    text-align: center;
  }
  p {
    margin: 0;
  }
  .icon {
    display: flex;
    margin-bottom: var(--space-1);
    color: var(--danger);
  }
  .title {
    font: var(--title-sm);
    font-size: 0.9375rem;
  }
  .message {
    max-width: 56ch;
    font: var(--text-md);
    color: var(--text-muted);
  }
  .code {
    font-size: 0.75rem;
    color: var(--text-muted);
  }
  .action {
    margin-top: var(--space-2);
  }
</style>
