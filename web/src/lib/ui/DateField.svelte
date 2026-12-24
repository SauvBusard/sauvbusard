<script lang="ts">
  import CalendarIcon from '@lucide/svelte/icons/calendar';
  import ChevronLeftIcon from '@lucide/svelte/icons/chevron-left';
  import ChevronRightIcon from '@lucide/svelte/icons/chevron-right';
  import { tick, untrack } from 'svelte';
  import type { HTMLInputAttributes } from 'svelte/elements';
  import {
    DAYS_FR,
    DAYS_FR_SHORT,
    addDays,
    addMonths,
    clampDate,
    endOfWeek,
    formatDate,
    fromIso,
    longDate,
    maskDate,
    monthGrid,
    monthTitle,
    parseDate,
    startOfWeek,
    toIso,
  } from './datetime';
  import Field from './Field.svelte';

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
    min,
    max,
    name,
    onchange,
    ...rest
  }: Omit<HTMLInputAttributes, 'value' | 'type' | 'min' | 'max' | 'onchange'> & {
    label: string;
    value?: string;
    required?: boolean;
    help?: string;
    tip?: string;
    error?: string | null;
    hideLabel?: boolean;
    testid?: string;
    disabled?: boolean;
    min?: string;
    max?: string;
    onchange?: (event: { currentTarget: HTMLInputElement }) => void;
  } = $props();

  const id = $props.id();
  const dialogId = `${id}-calendar`;
  let text = $state(formatDate(value));
  let invalid = $state(false);
  let open = $state(false);
  let active = $state('');
  let root = $state<HTMLElement>();
  let input = $state<HTMLInputElement>();
  let hidden = $state<HTMLInputElement>();
  let grid = $state<HTMLElement>();

  $effect(() => {
    const v = value;
    untrack(() => {
      if ((parseDate(text) ?? '') !== v) text = formatDate(v);
      if (v) invalid = false;
    });
  });

  const today = toIso({ y: new Date().getFullYear(), m: new Date().getMonth() + 1, d: new Date().getDate() });
  const shown = $derived(fromIso(active) ?? { y: 1970, m: 1, d: 1 });
  const weeks = $derived(monthGrid(shown.y, shown.m));
  const message = $derived(error ?? (invalid ? 'Date invalide : saisissez jj/mm/aaaa' : null));

  function emit(next: string) {
    if (next === value) return;
    value = next;
    if (hidden) hidden.value = next;
    onchange?.({ currentTarget: hidden as HTMLInputElement });
  }

  function oninput(event: Event & { currentTarget: HTMLInputElement }) {
    const typing = !(event instanceof InputEvent && event.inputType.startsWith('delete'));
    const raw = event.currentTarget.value;
    text = typing ? maskDate(raw) : raw;
    if (text === '') {
      invalid = false;
      emit('');
      return;
    }
    const parsed = parseDate(text);
    if (parsed) {
      invalid = false;
      emit(parsed);
    }
  }

  function onblur() {
    if (open) return;
    settle();
  }

  function settle() {
    if (text === '') {
      invalid = false;
      return;
    }
    const parsed = parseDate(text);
    if (parsed) {
      text = formatDate(parsed);
      invalid = false;
      emit(parsed);
    } else {
      invalid = true;
      emit('');
    }
  }

  function inBounds(iso: string): boolean {
    return (!min || iso >= min) && (!max || iso <= max);
  }

  async function show() {
    if (disabled) return;
    active = clampDate(parseDate(text) ?? (value || today), min, max);
    open = true;
    await tick();
    focusDay();
  }

  function hide(restore = true) {
    open = false;
    if (restore) input?.focus();
  }

  function focusDay() {
    grid?.querySelector<HTMLElement>('button[tabindex="0"]')?.focus();
  }

  function pick(iso: string) {
    if (!inBounds(iso)) return;
    text = formatDate(iso);
    invalid = false;
    emit(iso);
    hide();
  }

  async function move(next: string) {
    active = clampDate(next, min, max);
    await tick();
    focusDay();
  }

  function onGridKey(event: KeyboardEvent) {
    const keys: Record<string, () => string> = {
      ArrowLeft: () => addDays(active, -1),
      ArrowRight: () => addDays(active, 1),
      ArrowUp: () => addDays(active, -7),
      ArrowDown: () => addDays(active, 7),
      PageUp: () => addMonths(active, event.shiftKey ? -12 : -1),
      PageDown: () => addMonths(active, event.shiftKey ? 12 : 1),
      Home: () => startOfWeek(active),
      End: () => endOfWeek(active),
    };
    const step = keys[event.key];
    if (step) {
      event.preventDefault();
      void move(step());
    } else if (event.key === 'Enter' || event.key === ' ') {
      event.preventDefault();
      pick(active);
    }
  }

  function onRootKey(event: KeyboardEvent) {
    if (event.key === 'Escape' && open) {
      event.preventDefault();
      event.stopPropagation();
      hide();
    }
  }

  function onInputKey(event: KeyboardEvent) {
    if (event.key === 'ArrowDown' && !open) {
      event.preventDefault();
      void show();
    } else if (event.key === 'Enter') {
      settle();
    }
  }

  function shiftMonth(delta: number) {
    active = clampDate(addMonths(active, delta), min, max);
  }

  $effect(() => {
    if (!open) return;
    const onDown = (e: PointerEvent) => {
      if (root && !root.contains(e.target as Node)) {
        open = false;
        settle();
      }
    };
    document.addEventListener('pointerdown', onDown, true);
    return () => document.removeEventListener('pointerdown', onDown, true);
  });
</script>

<Field {id} {label} {tip} {required} {help} error={message} {hideLabel} {testid}>
  {#snippet children({ describedby, invalid: fieldInvalid })}
    <div class="wrap" bind:this={root} role="presentation" onkeydown={onRootKey} onfocusout={(e) => {
      if (open && root && e.relatedTarget instanceof Node && !root.contains(e.relatedTarget)) open = false;
    }}>
      <input
        {id}
        bind:this={input}
        type="text"
        inputmode="numeric"
        autocomplete="off"
        placeholder="jj/mm/aaaa"
        maxlength={10}
        value={text}
        {disabled}
        {oninput}
        {onblur}
        onkeydown={onInputKey}
        aria-describedby={describedby}
        aria-invalid={fieldInvalid || undefined}
        aria-required={required || undefined}
        data-testid={testid}
        {...rest}
      />
      <input type="hidden" bind:this={hidden} {name} {value} />
      <button type="button" class="cal" {disabled} aria-label="Ouvrir le calendrier" aria-haspopup="dialog" aria-expanded={open} aria-controls={open ? dialogId : undefined} tabindex="-1" onclick={() => (open ? hide() : void show())} data-testid={testid ? `${testid}.calendar` : undefined}>
        <CalendarIcon size={16} strokeWidth={1.75} aria-hidden="true" />
      </button>
      {#if open}
        <div class="popup" id={dialogId} role="dialog" aria-label={`Calendrier, ${monthTitle(active)}`} data-testid={testid ? `${testid}.popup` : undefined}>
          <div class="nav">
            <button type="button" class="step" aria-label="Mois précédent" onclick={() => shiftMonth(-1)}>
              <ChevronLeftIcon size={16} strokeWidth={1.75} aria-hidden="true" />
            </button>
            <div class="month" aria-live="polite">{monthTitle(active)}</div>
            <button type="button" class="step" aria-label="Mois suivant" onclick={() => shiftMonth(1)}>
              <ChevronRightIcon size={16} strokeWidth={1.75} aria-hidden="true" />
            </button>
          </div>
          <table role="grid" aria-label={monthTitle(active)} bind:this={grid} onkeydown={onGridKey}>
            <thead>
              <tr>
                {#each DAYS_FR as day, i (day)}
                  <th scope="col" abbr={day}>{DAYS_FR_SHORT[i]}</th>
                {/each}
              </tr>
            </thead>
            <tbody>
              {#each weeks as week (week[0]?.iso)}
                <tr>
                  {#each week as cell (cell.iso)}
                    <td role="gridcell" aria-selected={cell.iso === value}>
                      <button
                        type="button"
                        tabindex={cell.iso === active ? 0 : -1}
                        class={['day', { out: !cell.inMonth, today: cell.iso === today, selected: cell.iso === value }]}
                        disabled={!inBounds(cell.iso)}
                        aria-label={longDate(cell.iso)}
                        aria-current={cell.iso === today ? 'date' : undefined}
                        onclick={() => pick(cell.iso)}
                      >{cell.day}</button>
                    </td>
                  {/each}
                </tr>
              {/each}
            </tbody>
          </table>
          <div class="foot">
            <button type="button" class="link" disabled={!inBounds(today)} onclick={() => pick(today)}>Aujourd’hui</button>
            {#if !required && value}<button type="button" class="link" onclick={() => { text = ''; emit(''); hide(); }}>Effacer</button>{/if}
          </div>
        </div>
      {/if}
    </div>
  {/snippet}
</Field>

<style>
  .wrap {
    position: relative;
  }
  input[type='text'] {
    width: 100%;
    height: var(--control-h);
    padding: 0 calc(var(--control-h) + var(--space-1)) 0 var(--space-2);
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
  .cal {
    position: absolute;
    top: 0;
    right: 0;
    display: grid;
    place-items: center;
    width: var(--control-h);
    height: var(--control-h);
    border: 0;
    border-radius: var(--radius-control);
    background: transparent;
    color: var(--text-muted);
  }
  .cal:hover:not(:disabled) {
    background: var(--hover);
    color: var(--text);
  }
  .cal:disabled {
    color: var(--text-disabled);
  }
  .popup {
    position: absolute;
    z-index: 60;
    top: calc(var(--control-h) + 4px);
    left: 0;
    width: 280px;
    padding: var(--space-2);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface-raised);
    box-shadow: var(--shadow-2);
  }
  .nav {
    display: flex;
    align-items: center;
    justify-content: space-between;
    margin-bottom: var(--space-1);
  }
  .month {
    font: var(--text-md);
    font-weight: 600;
    text-transform: capitalize;
  }
  .step {
    display: grid;
    place-items: center;
    width: var(--control-h-sm);
    height: var(--control-h-sm);
    border: 0;
    border-radius: var(--radius-control);
    background: transparent;
    color: var(--text-muted);
  }
  .step:hover {
    background: var(--hover);
    color: var(--text);
  }
  table {
    width: 100%;
    border-collapse: collapse;
    table-layout: fixed;
  }
  th {
    padding: var(--space-1) 0;
    font: var(--text-xs);
    font-weight: 500;
    color: var(--text-muted);
    text-align: center;
  }
  td {
    padding: 1px;
    text-align: center;
  }
  .day {
    width: 100%;
    height: 32px;
    border: 0;
    border-radius: var(--radius-control);
    background: transparent;
    color: var(--text);
    font: var(--text-sm);
    font-variant-numeric: tabular-nums;
  }
  .day:hover:not(:disabled) {
    background: var(--hover);
  }
  .day.out {
    color: var(--text-muted);
  }
  .day.today {
    box-shadow: inset 0 0 0 1px var(--control-border);
  }
  .day.selected {
    background: var(--primary-fill);
    color: var(--on-primary);
  }
  .day:disabled {
    color: var(--text-disabled);
    text-decoration: line-through;
  }
  button:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 0;
  }
  .foot {
    display: flex;
    justify-content: space-between;
    margin-top: var(--space-1);
    padding-top: var(--space-1);
    border-top: 1px solid var(--border);
  }
  .link {
    border: 0;
    background: none;
    padding: var(--space-1) var(--space-2);
    color: var(--primary);
    font: var(--text-sm);
    border-radius: var(--radius-control);
  }
  .link:hover:not(:disabled) {
    background: var(--hover);
  }
  .link:disabled {
    color: var(--text-disabled);
  }
</style>
