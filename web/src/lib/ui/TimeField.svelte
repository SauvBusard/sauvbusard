<script lang="ts">
  import type { HTMLInputAttributes } from 'svelte/elements';
  import Field from './Field.svelte';

  let {
    label,
    value = $bindable(''),
    required = false,
    help,
    error,
    hideLabel = false,
    testid,
    disabled = false,
    ...rest
  }: Omit<HTMLInputAttributes, 'value' | 'type'> & {
    label: string;
    value?: string;
    required?: boolean;
    help?: string;
    error?: string | null;
    hideLabel?: boolean;
    testid?: string;
    disabled?: boolean;
  } = $props();

  const id = $props.id();
</script>

<Field {id} {label} {required} {help} {error} {hideLabel} {testid}>
  {#snippet children({ describedby, invalid })}
    <input
      {id}
      type="time"
      lang="fr"
      bind:value
      {disabled}
      aria-describedby={describedby}
      aria-invalid={invalid || undefined}
      aria-required={required || undefined}
      data-testid={testid}
      {...rest}
    />
  {/snippet}
</Field>

<style>
  input {
    width: 100%;
    height: var(--control-h);
    padding: 0 var(--space-2);
    border: 1px solid var(--control-border);
    border-radius: var(--radius-control);
    background: var(--surface);
    color: var(--text);
    font: var(--text-md);
    font-variant-numeric: tabular-nums;
    transition: border-color var(--dur-fast) var(--ease);
  }
  input:hover:not(:disabled) {
    border-color: var(--text-muted);
  }
  input:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 0;
    border-color: var(--focus);
  }
  input[aria-invalid='true'] {
    border-color: var(--danger);
  }
  input:disabled {
    background: var(--surface-muted);
    color: var(--text-disabled);
    border-color: var(--border);
  }
  :global([data-theme='dark']) input {
    color-scheme: dark;
  }
</style>
