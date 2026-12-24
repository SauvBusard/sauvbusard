<script lang="ts">
  import type { Component } from 'svelte';
  import type { HTMLInputAttributes } from 'svelte/elements';
  import Field from './Field.svelte';

  let {
    label,
    value = $bindable(''),
    required = false,
    help,
    tip,
    error,
    hideLabel = false,
    mono = false,
    icon,
    testid,
    input = $bindable(),
    type = 'text',
    id: fixedId,
    ...rest
  }: Omit<HTMLInputAttributes, 'value'> & {
    label: string;
    value?: string;
    required?: boolean;
    help?: string;
    tip?: string;
    error?: string | null;
    hideLabel?: boolean;
    mono?: boolean;
    icon?: Component;
    testid?: string;
    input?: HTMLInputElement;
    passwordrules?: string;
  } = $props();

  const autoId = $props.id();
  const id = $derived(fixedId ?? autoId);
  const Icon = $derived(icon);
</script>

<Field {id} {label} {tip} {required} {help} {error} {hideLabel} {testid}>
  {#snippet children({ describedby, invalid })}
    <div class={["control", { "with-icon": !!icon }]}>
      {#if Icon}<span class="icon"><Icon size={16} strokeWidth={1.75} aria-hidden="true" /></span>{/if}
      <input
        {id}
        {type}
        bind:value
        bind:this={input}
        class={{ mono }}
        aria-describedby={describedby}
        aria-invalid={invalid || undefined}
        aria-required={required || undefined}
        data-testid={testid}
        {...rest}
      />
    </div>
  {/snippet}
</Field>

<style>
  .control {
    position: relative;
  }
  .icon {
    position: absolute;
    left: var(--space-2);
    top: 50%;
    transform: translateY(-50%);
    color: var(--text-muted);
    pointer-events: none;
  }
  input {
    width: 100%;
    height: var(--control-h);
    padding: 0 var(--space-2);
    border: 1px solid var(--control-border);
    border-radius: var(--radius-control);
    background: var(--surface);
    color: var(--text);
    font: var(--text-md);
    transition: border-color var(--dur-fast) var(--ease);
  }
  .with-icon input {
    padding-left: 30px;
  }
  input.mono {
    font-family: var(--font-mono);
    font-size: 0.8125rem;
    letter-spacing: 0.02em;
  }
  input::placeholder {
    color: var(--text-muted);
    opacity: 0.8;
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
  input[readonly] {
    background: var(--surface-muted);
  }
</style>
