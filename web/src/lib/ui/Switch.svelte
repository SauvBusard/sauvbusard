<script lang="ts">
  import type { HTMLButtonAttributes } from 'svelte/elements';
  import HelpTip from '../glossary/LazyHelpTip.svelte';

  let {
    checked = $bindable(false),
    label,
    help,
    tip,
    error,
    required = false,
    testid,
    disabled = false,
    ...rest
  }: Omit<HTMLButtonAttributes, 'type' | 'role'> & {
    checked?: boolean;
    label: string;
    help?: string;
    tip?: string;
    error?: string | null;
    required?: boolean;
    testid?: string;
    disabled?: boolean;
  } = $props();

  const id = $props.id();
  const describedby = $derived([help ? `${id}-help` : '', error ? `${id}-error` : ''].filter(Boolean).join(' ') || undefined);
</script>

<div class="wrap">
  <div class="row">
  <button
    {id}
    type="button"
    role="switch"
    aria-checked={checked}
    aria-describedby={describedby}
    aria-invalid={error ? true : undefined}
    aria-required={required || undefined}
    {disabled}
    class={['switch', { on: checked }]}
    data-testid={testid}
    onclick={() => (checked = !checked)}
    {...rest}
  >
    <span class="track"><span class="thumb"></span></span>
    <span class="label">{label}{#if required}<span class="req" aria-hidden="true"> *</span><span class="sr-only"> (obligatoire)</span>{/if}</span>
  </button>
  {#if tip}<HelpTip field={tip} />{/if}
  </div>
  {#if help}<p class="help" id="{id}-help">{help}</p>{/if}
  {#if error}<p class="error" id="{id}-error">{error}</p>{/if}
</div>

<style>
  .wrap {
    display: grid;
    gap: 2px;
  }
  .row {
    display: flex;
    align-items: center;
    gap: 2px;
  }
  .switch {
    display: inline-flex;
    align-items: center;
    gap: var(--space-2);
    justify-self: start;
    min-height: var(--control-h-sm);
    padding: 0;
    border: 0;
    background: transparent;
    color: var(--text);
    font: var(--text-md);
    text-align: left;
  }
  .track {
    position: relative;
    flex: none;
    width: 28px;
    height: 16px;
    border: 1px solid var(--control-border);
    border-radius: var(--radius-pill);
    background: var(--surface-muted);
    transition:
      background-color var(--dur-fast) var(--ease),
      border-color var(--dur-fast) var(--ease);
  }
  .thumb {
    position: absolute;
    top: 1px;
    left: 1px;
    width: 12px;
    height: 12px;
    border-radius: 50%;
    background: var(--text-muted);
    transition:
      transform var(--dur-fast) var(--ease),
      background-color var(--dur-fast) var(--ease);
  }
  .on .track {
    background: var(--primary-fill);
    border-color: var(--primary-fill);
  }
  .on .thumb {
    transform: translateX(12px);
    background: var(--on-primary);
  }
  .switch:hover:not(:disabled) .track {
    border-color: var(--text-muted);
  }
  .on:hover:not(:disabled) .track {
    background: var(--primary-fill-hover);
    border-color: var(--primary-fill-hover);
  }
  .switch:focus-visible {
    outline: none;
  }
  .switch:focus-visible .track {
    outline: 2px solid var(--focus);
    outline-offset: 2px;
  }
  .switch:disabled {
    color: var(--text-disabled);
    cursor: not-allowed;
  }
  .switch:disabled .track {
    background: var(--surface-muted);
    border-color: var(--border);
  }
  .switch:disabled .thumb {
    background: var(--text-disabled);
  }
  .req {
    color: var(--danger);
  }
  .help,
  .error {
    margin-left: 36px;
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .error {
    color: var(--danger);
    font-weight: 500;
  }
</style>
