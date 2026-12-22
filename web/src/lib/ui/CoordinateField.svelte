<script lang="ts">
  import { untrack } from 'svelte';
  import Field from './Field.svelte';
  import { formatCoordinates, formatDecimal, isInFrance, parseCoordinates, type Coordinates } from './coordinates';

  let {
    label,
    value = $bindable(null),
    required = false,
    help,
    error,
    hideLabel = false,
    testid,
    disabled = false,
    placeholder = '48.68000, 5.89000',
  }: {
    label: string;
    value?: Coordinates | null;
    required?: boolean;
    help?: string;
    error?: string | null;
    hideLabel?: boolean;
    testid?: string;
    disabled?: boolean;
    placeholder?: string;
  } = $props();

  const id = $props.id();
  let text = $state(value ? formatDecimal(value) : '');

  const parsed = $derived(parseCoordinates(text));
  const unrecognized = $derived(text.trim() !== '' && !parsed);

  $effect(() => {
    const current = parsed;
    untrack(() => {
      if (current?.lat !== value?.lat || current?.lon !== value?.lon) value = current;
    });
  });

  $effect(() => {
    const external = value;
    const current = untrack(() => parsed);
    if (external?.lat === current?.lat && external?.lon === current?.lon) return;
    text = external ? formatDecimal(external) : '';
  });

  const message = $derived(error ?? (unrecognized ? 'Coordonnées non reconnues' : null));
</script>

<Field {id} {label} {required} {help} error={message} {hideLabel} {testid}>
  {#snippet children({ describedby, invalid })}
    <input
      {id}
      type="text"
      class="mono"
      inputmode="text"
      autocomplete="off"
      spellcheck="false"
      bind:value={text}
      {placeholder}
      {disabled}
      aria-describedby={[describedby, parsed ? `${id}-preview` : ''].filter(Boolean).join(' ') || undefined}
      aria-invalid={invalid || undefined}
      aria-required={required || undefined}
      data-testid={testid}
    />
    {#if parsed}
      <p class="preview mono" id="{id}-preview" aria-live="polite" data-testid={testid ? `${testid}.preview` : undefined}>
        {formatCoordinates(parsed)}
      </p>
      {#if !isInFrance(parsed)}<p class="warn">Position hors de France.</p>{/if}
    {/if}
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
    font-family: var(--font-mono);
    font-size: 0.8125rem;
    letter-spacing: 0.02em;
    transition: border-color var(--dur-fast) var(--ease);
  }
  input::placeholder {
    font-family: var(--font-sans);
    letter-spacing: normal;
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
  .preview {
    margin: var(--space-1) 0 0;
    font-size: 0.75rem;
    color: var(--text-muted);
  }
  .warn {
    margin: 2px 0 0;
    font: var(--text-xs);
    color: var(--warning-text);
  }
</style>
