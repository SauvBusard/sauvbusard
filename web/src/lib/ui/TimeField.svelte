<script lang="ts">
  import { untrack } from 'svelte';
  import type { HTMLInputAttributes } from 'svelte/elements';
  import { isValidTime, maskTime, parseTime } from './datetime';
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
    name,
    onchange,
    ...rest
  }: Omit<HTMLInputAttributes, 'value' | 'type' | 'onchange'> & {
    label: string;
    value?: string;
    required?: boolean;
    help?: string;
    error?: string | null;
    hideLabel?: boolean;
    testid?: string;
    disabled?: boolean;
    onchange?: (event: { currentTarget: HTMLInputElement }) => void;
  } = $props();

  const id = $props.id();
  let text = $state(isValidTime(value) ? value : '');
  let invalid = $state(false);
  let hidden = $state<HTMLInputElement>();

  $effect(() => {
    const v = value;
    untrack(() => {
      if ((parseTime(text) ?? '') !== v) text = isValidTime(v) ? v : '';
      if (v) invalid = false;
    });
  });

  const message = $derived(error ?? (invalid ? 'Heure invalide : saisissez hh:mm (24 h)' : null));

  function emit(next: string) {
    if (next === value) return;
    value = next;
    if (hidden) hidden.value = next;
    onchange?.({ currentTarget: hidden as HTMLInputElement });
  }

  function oninput(event: Event & { currentTarget: HTMLInputElement }) {
    const typing = !(event instanceof InputEvent && event.inputType.startsWith('delete'));
    const raw = event.currentTarget.value;
    text = typing ? maskTime(raw) : raw;
    if (text === '') {
      invalid = false;
      emit('');
      return;
    }
    if (/^\d{1,2}:\d{2}$/.test(text)) {
      const parsed = parseTime(text);
      if (parsed) {
        invalid = false;
        emit(parsed);
      }
    }
  }

  function settle() {
    if (text === '') {
      invalid = false;
      return;
    }
    const parsed = parseTime(text);
    if (parsed) {
      text = parsed;
      invalid = false;
      emit(parsed);
    } else {
      invalid = true;
      emit('');
    }
  }
</script>

<Field {id} {label} {required} {help} error={message} {hideLabel} {testid}>
  {#snippet children({ describedby, invalid: fieldInvalid })}
    <input
      {id}
      type="text"
      inputmode="numeric"
      autocomplete="off"
      placeholder="hh:mm"
      maxlength={5}
      value={text}
      {disabled}
      {oninput}
      onblur={settle}
      onkeydown={(e) => e.key === 'Enter' && settle()}
      aria-describedby={describedby}
      aria-invalid={fieldInvalid || undefined}
      aria-required={required || undefined}
      data-testid={testid}
      {...rest}
    />
    <input type="hidden" bind:this={hidden} {name} {value} />
  {/snippet}
</Field>

<style>
  input[type='text'] {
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
  input[type='text']::placeholder {
    color: var(--text-disabled);
  }
  input[type='text']:hover:not(:disabled) {
    border-color: var(--text-muted);
  }
  input[type='text']:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 0;
    border-color: var(--focus);
  }
  input[type='text'][aria-invalid='true'] {
    border-color: var(--danger);
  }
  input[type='text']:disabled {
    background: var(--surface-muted);
    color: var(--text-disabled);
    border-color: var(--border);
  }
</style>
