<script lang="ts">
  import type { Snippet } from 'svelte';
  import type { HTMLInputAttributes } from 'svelte/elements';
  import HelpTip from '../glossary/LazyHelpTip.svelte';

  let {
    checked = $bindable(false),
    indeterminate = false,
    label,
    help,
    tip,
    error,
    required = false,
    testid,
    children,
    ...rest
  }: Omit<HTMLInputAttributes, 'checked'> & {
    checked?: boolean;
    indeterminate?: boolean;
    label?: string;
    help?: string;
    tip?: string;
    error?: string | null;
    required?: boolean;
    testid?: string;
    children?: Snippet;
  } = $props();
  const id = $props.id();
</script>

<div class={["check", { invalid: !!error, tipped: !!tip }]}>
  <input
    {id}
    type="checkbox"
    bind:checked
    {indeterminate}
    aria-describedby={[help ? `${id}-help` : '', error ? `${id}-error` : ''].filter(Boolean).join(' ') || undefined}
    aria-invalid={error ? true : undefined}
    aria-required={required || undefined}
    data-testid={testid}
    {...rest}
  />
  <label for={id}>
    {#if children}{@render children()}{:else}{label}{/if}{#if required}<span class="req" aria-hidden="true"> *</span><span
        class="sr-only"> (obligatoire)</span
      >{/if}
  </label>
  {#if tip}<HelpTip field={tip} />{/if}
  {#if help}<p class="help" id="{id}-help">{help}</p>{/if}
  {#if error}<p class="error" id="{id}-error">{error}</p>{/if}
</div>

<style>
  .check {
    display: grid;
    grid-template-columns: 16px 1fr;
    column-gap: var(--space-2);
    align-items: start;
  }
  .tipped {
    grid-template-columns: 16px max-content 1fr;
    align-items: center;
  }
  .tipped input {
    margin: 0;
  }
  input {
    appearance: none;
    width: 16px;
    height: 16px;
    margin: 2px 0 0;
    border: 1px solid var(--control-border);
    border-radius: 3px;
    background: var(--surface) center / 12px no-repeat;
    cursor: pointer;
    transition:
      background-color var(--dur-fast) var(--ease),
      border-color var(--dur-fast) var(--ease);
  }
  input:hover:not(:disabled) {
    border-color: var(--text-muted);
  }
  input:checked,
  input:indeterminate {
    background-color: var(--primary-fill);
    border-color: var(--primary-fill);
  }
  input:checked {
    background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 12 12'%3E%3Cpath d='M2.5 6.2 5 8.6 9.6 3.6' fill='none' stroke='white' stroke-width='1.8' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E");
  }
  :global([data-theme='dark']) input:checked {
    background-image: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 12 12'%3E%3Cpath d='M2.5 6.2 5 8.6 9.6 3.6' fill='none' stroke='%230F1A21' stroke-width='1.8' stroke-linecap='round' stroke-linejoin='round'/%3E%3C/svg%3E");
  }
  input:indeterminate {
    background-image: linear-gradient(var(--on-primary), var(--on-primary));
    background-size: 8px 2px;
  }
  input:disabled {
    background-color: var(--surface-muted);
    border-color: var(--border);
    cursor: not-allowed;
  }
  input[aria-invalid='true'] {
    border-color: var(--danger);
  }
  label {
    font: var(--text-md);
    cursor: pointer;
  }
  input:disabled + label {
    color: var(--text-disabled);
    cursor: not-allowed;
  }
  .req {
    color: var(--danger);
  }
  .help,
  .error {
    grid-column: 2;
    font: var(--text-xs);
    color: var(--text-muted);
    margin-top: 2px;
  }
  .error {
    color: var(--danger);
    font-weight: 500;
  }
</style>
