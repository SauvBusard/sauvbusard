<script lang="ts">
  import { tick, untrack } from 'svelte';
  import ChevronDownIcon from '@lucide/svelte/icons/chevron-down';
  import { breedingGroups } from '../../lib/glossary';
  import { NEST_BREEDING_CODES } from './observation';
  import Field from '../../lib/ui/Field.svelte';

  let {
    label,
    value = $bindable(null),
    required = false,
    error,
    testid,
  }: {
    label: string;
    value?: string | null;
    required?: boolean;
    error?: string | null;
    testid?: string;
  } = $props();

  const id = $props.id();
  const kept = untrack(() => value);
  const groups = breedingGroups()
    .map((g) => ({ ...g, items: g.items.filter((i) => !NEST_BREEDING_CODES.includes(i.code) || String(i.code) === kept) }))
    .filter((g) => g.items.length > 0);
  const items = groups.flatMap((g) => g.items);

  let open = $state(false);
  let active = $state(0);
  let root = $state<HTMLElement>();
  let trigger = $state<HTMLButtonElement>();
  let list = $state<HTMLElement>();

  const current = $derived(items.find((i) => String(i.code) === value));
  const optionId = (n: number) => `${id}-opt-${n}`;

  async function show() {
    active = Math.max(0, items.findIndex((i) => String(i.code) === value));
    open = true;
    await tick();
    list?.focus();
    list?.querySelector('[aria-selected="true"], [role="option"]')?.scrollIntoView({ block: 'nearest' });
  }

  function hide(restore = true) {
    open = false;
    if (restore) trigger?.focus();
  }

  function pick(n: number) {
    value = String(n);
    hide();
  }

  function move(to: number) {
    active = Math.max(0, Math.min(items.length - 1, to));
    document.getElementById(optionId(items[active]!.code))?.scrollIntoView({ block: 'nearest' });
  }

  function onTriggerKey(e: KeyboardEvent) {
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault();
      void show();
    }
  }

  function onListKey(e: KeyboardEvent) {
    if (e.key === 'ArrowDown') move(active + 1);
    else if (e.key === 'ArrowUp') move(active - 1);
    else if (e.key === 'Home') move(0);
    else if (e.key === 'End') move(items.length - 1);
    else if (e.key === 'Enter' || e.key === ' ') pick(items[active]!.code);
    else if (e.key === 'Escape') hide();
    else if (e.key === 'Tab') hide(false);
    else return;
    e.preventDefault();
    e.stopPropagation();
  }

  $effect(() => {
    if (!open) return;
    const onDown = (e: PointerEvent) => {
      if (root && !root.contains(e.target as Node)) hide(false);
    };
    document.addEventListener('pointerdown', onDown, true);
    return () => document.removeEventListener('pointerdown', onDown, true);
  });
</script>

<Field {id} {label} {required} {error} {testid}>
  {#snippet children({ describedby, invalid })}
    <div class="root" bind:this={root}>
      <button
        bind:this={trigger}
        {id}
        type="button"
        class={['trigger', { invalid }]}
        role="combobox"
        aria-haspopup="listbox"
        aria-expanded={open}
        aria-controls="{id}-list"
        aria-describedby={describedby}
        aria-required={required || undefined}
        aria-invalid={invalid || undefined}
        data-testid={testid}
        onclick={() => (open ? hide() : void show())}
        onkeydown={onTriggerKey}
      >
        {#if current}
          <span class="text">
            <span class="name">{current.label} · {current.code}</span>
            <span class="desc">{current.help}</span>
          </span>
        {:else}
          <span class="text"><span class="name placeholder">Choisir un comportement</span></span>
        {/if}
        <ChevronDownIcon size={16} strokeWidth={2} aria-hidden="true" />
      </button>
      {#if open}
        <div
          bind:this={list}
          id="{id}-list"
          class="list"
          role="listbox"
          tabindex="-1"
          aria-label={label}
          aria-activedescendant={optionId(items[active]!.code)}
          data-testid={testid ? `${testid}.list` : undefined}
          onkeydown={onListKey}
        >
          {#each groups as group (group.id)}
            <div class="group" role="group" aria-label={group.label}>
              <p class="title" aria-hidden="true">{group.label}</p>
              {#each group.items as item (item.code)}
                <div
                  id={optionId(item.code)}
                  role="option"
                  tabindex="-1"
                  aria-selected={value === String(item.code)}
                  class={['row', { selected: value === String(item.code), active: items[active]?.code === item.code }]}
                  data-testid={testid ? `${testid}.option.${item.code}` : undefined}
                  onclick={() => pick(item.code)}
                  onkeydown={(e) => e.key === 'Enter' && pick(item.code)}
                  onpointermove={() => (active = items.findIndex((i) => i.code === item.code))}
                >
                  <span class="text">
                    <span class="name">{item.label}</span>
                    <span class="desc">{item.help}</span>
                  </span>
                  <span class="num tnum">{item.code}</span>
                </div>
              {/each}
            </div>
          {/each}
        </div>
      {/if}
    </div>
  {/snippet}
</Field>

<style>
  .root {
    position: relative;
  }
  .trigger {
    display: grid;
    grid-template-columns: minmax(0, 1fr) auto;
    align-items: center;
    gap: var(--space-2);
    width: 100%;
    min-height: 44px;
    padding: var(--space-2) var(--space-3);
    border: 1px solid var(--border-strong, var(--border));
    border-radius: var(--radius-control);
    background: var(--surface);
    color: var(--text);
    text-align: start;
    cursor: pointer;
  }
  .trigger:focus-visible,
  .list:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 1px;
  }
  .trigger.invalid {
    border-color: var(--danger);
  }
  .list {
    position: absolute;
    z-index: 20;
    inset-inline: 0;
    top: calc(100% + 4px);
    display: grid;
    gap: var(--space-2);
    max-height: min(60vh, 440px);
    overflow-y: auto;
    padding: var(--space-2);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface-raised);
    box-shadow: var(--shadow-2);
  }
  .group {
    display: grid;
    gap: 2px;
  }
  .title {
    margin: 0;
    padding: 0 var(--space-2);
    font: var(--text-xs);
    font-weight: 600;
    letter-spacing: 0.04em;
    text-transform: uppercase;
    color: var(--text-muted);
  }
  .row {
    display: grid;
    grid-template-columns: minmax(0, 1fr) auto;
    align-items: start;
    gap: var(--space-2);
    padding: var(--space-2);
    border-radius: var(--radius-control);
    cursor: pointer;
  }
  .row.active {
    background: var(--hover);
  }
  .row.selected {
    background: var(--surface-selected);
    box-shadow: inset 0 0 0 1px var(--primary-fill);
  }
  .text {
    display: grid;
    gap: 1px;
    min-width: 0;
  }
  .name {
    font: var(--text-md);
    font-weight: 500;
    color: var(--text);
  }
  .placeholder {
    color: var(--text-muted);
    font-weight: 400;
  }
  .desc {
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .num {
    min-width: 20px;
    padding: 0 6px;
    border: 1px solid var(--border);
    border-radius: var(--radius-pill);
    font: var(--text-xs);
    text-align: center;
    color: var(--text-muted);
  }
</style>
