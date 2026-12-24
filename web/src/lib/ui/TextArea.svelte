<script lang="ts">
  import type { HTMLTextareaAttributes } from 'svelte/elements';
  import Field from './Field.svelte';
  import { formatInt } from './format';

  let {
    label,
    value = $bindable(''),
    required = false,
    help,
    tip,
    error,
    hideLabel = false,
    testid,
    disabled = false,
    rows = 3,
    maxlength,
    ...rest
  }: Omit<HTMLTextareaAttributes, 'value'> & {
    label: string;
    value?: string;
    required?: boolean;
    help?: string;
    tip?: string;
    error?: string | null;
    hideLabel?: boolean;
    testid?: string;
    disabled?: boolean;
  } = $props();

  const id = $props.id();
  const counter = $derived(maxlength ? `${formatInt(value.length)} / ${formatInt(maxlength)}` : undefined);
</script>

<Field {id} {label} {tip} {required} {help} {error} {hideLabel} {counter} {testid}>
  {#snippet children({ describedby, invalid })}
    <textarea
      {id}
      bind:value
      {rows}
      {maxlength}
      {disabled}
      aria-describedby={describedby}
      aria-invalid={invalid || undefined}
      aria-required={required || undefined}
      data-testid={testid}
      {...rest}
    ></textarea>
  {/snippet}
</Field>

<style>
  textarea {
    width: 100%;
    min-height: var(--control-h);
    padding: 6px var(--space-2);
    border: 1px solid var(--control-border);
    border-radius: var(--radius-control);
    background: var(--surface);
    color: var(--text);
    font: var(--text-md);
    resize: vertical;
    transition: border-color var(--dur-fast) var(--ease);
  }
  textarea::placeholder {
    color: var(--text-muted);
    opacity: 0.8;
  }
  textarea:hover:not(:disabled) {
    border-color: var(--text-muted);
  }
  textarea:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 0;
    border-color: var(--focus);
  }
  textarea[aria-invalid='true'] {
    border-color: var(--danger);
  }
  textarea:disabled {
    background: var(--surface-muted);
    color: var(--text-disabled);
    border-color: var(--border);
    resize: none;
  }
</style>
