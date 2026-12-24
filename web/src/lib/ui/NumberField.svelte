<script lang="ts">
  import type { HTMLInputAttributes } from 'svelte/elements';
  import Field from './Field.svelte';

  let {
    label,
    value = $bindable(null),
    unit,
    required = false,
    help,
    tip,
    error,
    hideLabel = false,
    testid,
    disabled = false,
    ...rest
  }: Omit<HTMLInputAttributes, 'value' | 'type'> & {
    label: string;
    value?: number | null;
    unit?: string;
    required?: boolean;
    help?: string;
    tip?: string;
    error?: string | null;
    hideLabel?: boolean;
    testid?: string;
    disabled?: boolean;
  } = $props();

  const id = $props.id();

  function onwheel(event: WheelEvent) {
    if (document.activeElement === event.currentTarget) event.preventDefault();
  }
</script>

<Field {id} {label} {tip} {required} {help} {error} {hideLabel} {testid}>
  {#snippet children({ describedby, invalid })}
    <div class={['control', { invalid, disabled }]}>
      <input
        {id}
        type="number"
        bind:value
        {disabled}
        {onwheel}
        aria-describedby={describedby}
        aria-invalid={invalid || undefined}
        aria-required={required || undefined}
        data-testid={testid}
        {...rest}
      />
      {#if unit}<span class="unit">{unit}</span>{/if}
    </div>
  {/snippet}
</Field>

<style>
  .control {
    display: flex;
    align-items: center;
    height: var(--control-h);
    padding: 0 var(--space-2);
    gap: var(--space-1);
    border: 1px solid var(--control-border);
    border-radius: var(--radius-control);
    background: var(--surface);
    transition: border-color var(--dur-fast) var(--ease);
  }
  .control:hover:not(.disabled) {
    border-color: var(--text-muted);
  }
  .control:focus-within {
    outline: 2px solid var(--focus);
    outline-offset: 0;
    border-color: var(--focus);
  }
  .control.invalid {
    border-color: var(--danger);
  }
  .control.disabled {
    background: var(--surface-muted);
    border-color: var(--border);
  }
  input {
    flex: 1;
    min-width: 0;
    height: 100%;
    padding: 0;
    border: 0;
    outline: 0;
    background: transparent;
    color: var(--text);
    font: var(--text-md);
    font-variant-numeric: tabular-nums;
    text-align: right;
    appearance: textfield;
    -moz-appearance: textfield;
  }
  input::-webkit-outer-spin-button,
  input::-webkit-inner-spin-button {
    appearance: none;
    margin: 0;
  }
  input:disabled {
    color: var(--text-disabled);
  }
  .unit {
    flex: none;
    font: var(--text-sm);
    color: var(--text-muted);
  }
</style>
