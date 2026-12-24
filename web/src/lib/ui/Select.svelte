<script lang="ts">
  import type { HTMLSelectAttributes } from 'svelte/elements';
  import ChevronDownIcon from '@lucide/svelte/icons/chevron-down';
  import Field from './Field.svelte';

  let {
    label,
    value = $bindable(''),
    options,
    placeholder,
    required = false,
    help,
    tip,
    error,
    hideLabel = false,
    testid,
    disabled = false,
    ...rest
  }: Omit<HTMLSelectAttributes, 'value'> & {
    label: string;
    value?: string;
    options: { value: string; label: string; disabled?: boolean }[];
    placeholder?: string;
    required?: boolean;
    help?: string;
    tip?: string;
    error?: string | null;
    hideLabel?: boolean;
    testid?: string;
    disabled?: boolean;
  } = $props();

  const id = $props.id();
</script>

<Field {id} {label} {tip} {required} {help} {error} {hideLabel} {testid}>
  {#snippet children({ describedby, invalid })}
    <div class="control">
      <select
        {id}
        bind:value
        {disabled}
        aria-describedby={describedby}
        aria-invalid={invalid || undefined}
        aria-required={required || undefined}
        data-testid={testid}
        {...rest}
      >
        {#if placeholder}<option value="" disabled={required}>{placeholder}</option>{/if}
        {#each options as option (option.value)}
          <option value={option.value} disabled={option.disabled}>{option.label}</option>
        {/each}
      </select>
      <span class="chevron"><ChevronDownIcon size={16} strokeWidth={1.75} aria-hidden="true" /></span>
    </div>
  {/snippet}
</Field>

<style>
  .control {
    position: relative;
  }
  select {
    width: 100%;
    height: var(--control-h);
    padding: 0 28px 0 var(--space-2);
    border: 1px solid var(--control-border);
    border-radius: var(--radius-control);
    background: var(--surface);
    color: var(--text);
    font: var(--text-md);
    appearance: none;
    text-overflow: ellipsis;
    transition: border-color var(--dur-fast) var(--ease);
  }
  select:hover:not(:disabled) {
    border-color: var(--text-muted);
  }
  select:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 0;
    border-color: var(--focus);
  }
  select[aria-invalid='true'] {
    border-color: var(--danger);
  }
  select:disabled {
    background: var(--surface-muted);
    color: var(--text-disabled);
    border-color: var(--border);
  }
  .chevron {
    position: absolute;
    right: var(--space-2);
    top: 50%;
    display: flex;
    transform: translateY(-50%);
    color: var(--text-muted);
    pointer-events: none;
  }
</style>
