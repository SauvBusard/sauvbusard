<script lang="ts">
  import Field from './Field.svelte';

  let {
    label,
    value = $bindable(''),
    options,
    size = 'md',
    required = false,
    help,
    tip,
    error,
    hideLabel = false,
    testid,
    disabled = false,
  }: {
    label: string;
    value?: string;
    options: { value: string; label: string; hint?: string; disabled?: boolean }[];
    size?: 'sm' | 'md';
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
    <div
      {id}
      class={['group', size, { invalid }]}
      role="radiogroup"
      aria-label={label}
      aria-describedby={describedby}
      aria-required={required || undefined}
      aria-invalid={invalid || undefined}
      data-testid={testid}
    >
      {#each options as option (option.value)}
        <label class="segment">
          <input
            type="radio"
            name={id}
            value={option.value}
            bind:group={value}
            disabled={disabled || option.disabled}
            data-testid={testid ? `${testid}.${option.value}` : undefined}
          />
          <span>{option.label}{#if option.hint}<small class="hint">{option.hint}</small>{/if}</span>
        </label>
      {/each}
    </div>
  {/snippet}
</Field>

<style>
  .group {
    display: inline-flex;
    max-width: 100%;
    justify-self: start;
  }
  .segment {
    position: relative;
    display: inline-flex;
    margin-left: -1px;
  }
  .segment:first-child {
    margin-left: 0;
  }
  input {
    position: absolute;
    inset: 0;
    margin: 0;
    opacity: 0;
    cursor: pointer;
  }
  span {
    display: inline-flex;
    align-items: center;
    height: var(--control-h);
    padding: 0 var(--space-3);
    border: 1px solid var(--control-border);
    background: var(--surface);
    color: var(--text);
    font: var(--text-md);
    font-weight: 500;
    white-space: nowrap;
    transition:
      background-color var(--dur-fast) var(--ease),
      color var(--dur-fast) var(--ease);
  }
  .sm span {
    height: var(--control-h-sm);
    padding: 0 var(--space-2);
    font: var(--text-sm);
    font-weight: 500;
  }
  .segment:first-child span {
    border-radius: var(--radius-control) 0 0 var(--radius-control);
  }
  .segment:last-child span {
    border-radius: 0 var(--radius-control) var(--radius-control) 0;
  }
  .segment:only-child span {
    border-radius: var(--radius-control);
  }
  input:hover:not(:disabled):not(:checked) + span {
    background: var(--surface-muted);
  }
  input:checked + span {
    background: var(--primary-fill);
    border-color: var(--primary-fill);
    color: var(--on-primary);
    position: relative;
    z-index: 1;
  }
  input:focus-visible + span {
    outline: 2px solid var(--focus);
    outline-offset: 2px;
    z-index: 2;
    position: relative;
  }
  input:disabled {
    cursor: not-allowed;
  }
  input:disabled + span {
    background: var(--surface-muted);
    color: var(--text-disabled);
    border-color: var(--border);
  }
  input:disabled:checked + span {
    background: var(--border);
    color: var(--text-muted);
  }
  .hint {
    margin-inline-start: var(--space-2);
    font: var(--text-xs);
    font-weight: 400;
    opacity: 0.75;
  }
  .invalid span {
    border-color: var(--danger);
  }
  @media (max-width: 520px) {
    .group {
      display: grid;
      justify-self: stretch;
    }
    .segment {
      margin-left: 0;
      margin-top: -1px;
    }
    .segment:first-child {
      margin-top: 0;
    }
    span,
    .sm span {
      height: auto;
      min-height: var(--control-h-sm);
      padding-block: var(--space-1);
      white-space: normal;
    }
    .segment:first-child span,
    .segment:last-child span {
      border-radius: 0;
    }
    .segment:first-child:not(:only-child) span {
      border-radius: var(--radius-control) var(--radius-control) 0 0;
    }
    .segment:last-child:not(:only-child) span {
      border-radius: 0 0 var(--radius-control) var(--radius-control);
    }
  }
</style>
