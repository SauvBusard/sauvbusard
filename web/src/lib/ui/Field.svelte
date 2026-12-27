<script lang="ts">
  import type { Snippet } from 'svelte';
  import { helpTipComponent } from '../glossary/tipContext';
  import CircleAlertIcon from '@lucide/svelte/icons/circle-alert';

  let {
    id,
    label,
    required = false,
    help,
    tip,
    error,
    counter,
    hideLabel = false,
    children,
    testid,
  }: {
    id: string;
    label: string;
    required?: boolean;
    help?: string;
    tip?: string;
    error?: string | null;
    counter?: string;
    hideLabel?: boolean;
    testid?: string;
    children: Snippet<[{ describedby: string | undefined; invalid: boolean }]>;
  } = $props();

  const Tip = helpTipComponent();

  const describedby = $derived([help ? `${id}-help` : '', error ? `${id}-error` : ''].filter(Boolean).join(' ') || undefined);
</script>

<div class={["field", { invalid: !!error }]}>
  <div class={["head", { "sr-only": hideLabel }]}>
    <span class="lab">
      <label for={id}>
        {label}{#if required}<span class="req" aria-hidden="true"> *</span><span class="sr-only"> (obligatoire)</span>{/if}
      </label>
      {#if tip && Tip}<Tip field={tip} />{/if}
    </span>
    {#if counter}<span class="counter tnum" aria-live="polite">{counter}</span>{/if}
  </div>
  {@render children({ describedby, invalid: !!error })}
  {#if error}
    <p class="error" id="{id}-error" data-testid={testid ? `${testid}.error` : undefined}>
      <CircleAlertIcon size={14} strokeWidth={2} aria-hidden="true" />{error}
    </p>
  {:else if help}
    <p class="help" id="{id}-help" data-testid={testid ? `${testid}.help` : undefined}>{help}</p>
  {/if}
  {#if error && help}<p class="help" id="{id}-help" data-testid={testid ? `${testid}.help` : undefined}>{help}</p>{/if}
</div>

<style>
  .field {
    display: grid;
    align-content: start;
    gap: var(--space-1);
    min-width: 0;
  }
  .head {
    display: flex;
    align-items: baseline;
    justify-content: space-between;
    gap: var(--space-2);
  }
  .lab {
    display: inline-flex;
    align-items: center;
    gap: 2px;
    min-width: 0;
  }
  label {
    font: var(--text-sm);
    font-weight: 500;
    color: var(--text);
  }
  .req {
    color: var(--danger);
  }
  .counter {
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .help,
  .error {
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .error {
    display: flex;
    align-items: center;
    gap: var(--space-1);
    color: var(--danger);
    font-weight: 500;
  }
  .error :global(svg) {
    flex: none;
  }
</style>
