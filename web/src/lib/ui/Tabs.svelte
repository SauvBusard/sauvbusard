<script lang="ts">
  import type { Snippet } from 'svelte';
  import { formatInt } from './format';

  let {
    tabs,
    value = $bindable(''),
    label,
    panel,
    testid,
  }: {
    tabs: { value: string; label: string; count?: number; testid?: string }[];
    value?: string;
    label?: string;
    panel?: Snippet<[string]>;
    testid?: string;
  } = $props();

  const id = $props.id();

  function select(next: string, list: HTMLElement) {
    value = next;
    list.querySelector<HTMLElement>(`[data-value="${CSS.escape(next)}"]`)?.focus();
  }

  function onkeydown(event: KeyboardEvent & { currentTarget: HTMLElement }) {
    const index = tabs.findIndex((t) => t.value === value);
    let next = -1;
    if (event.key === 'ArrowRight') next = (index + 1) % tabs.length;
    else if (event.key === 'ArrowLeft') next = (index - 1 + tabs.length) % tabs.length;
    else if (event.key === 'Home') next = 0;
    else if (event.key === 'End') next = tabs.length - 1;
    const target = tabs[next];
    if (!target) return;
    event.preventDefault();
    select(target.value, event.currentTarget);
  }

  const current = $derived(tabs.some((t) => t.value === value) ? value : tabs[0]?.value);
</script>

<div class="tabs" data-testid={testid}>
  <div class="list" role="tablist" aria-label={label} tabindex="-1" {onkeydown}>
    {#each tabs as tab (tab.value)}
      <button
        type="button"
        role="tab"
        id="{id}-tab-{tab.value}"
        data-value={tab.value}
        aria-selected={tab.value === current}
        aria-controls="{id}-panel-{tab.value}"
        tabindex={tab.value === current ? 0 : -1}
        class={['tab', { selected: tab.value === current }]}
        data-testid={tab.testid ?? (testid ? `${testid}.${tab.value}` : undefined)}
        onclick={() => (value = tab.value)}
      >
        {tab.label}
        {#if tab.count !== undefined}<span class="count tnum">{formatInt(tab.count)}</span>{/if}
      </button>
    {/each}
  </div>
  {#if panel && current}
    <div class="panel" role="tabpanel" id="{id}-panel-{current}" aria-labelledby="{id}-tab-{current}" tabindex="0">
      {@render panel(current)}
    </div>
  {/if}
</div>

<style>
  .list {
    display: flex;
    gap: var(--space-1);
    border-bottom: 1px solid var(--border);
  }
  .tab {
    display: inline-flex;
    align-items: center;
    gap: var(--space-2);
    height: 36px;
    padding: 0 var(--space-3);
    margin-bottom: -1px;
    border: 0;
    border-bottom: 2px solid transparent;
    background: transparent;
    color: var(--text-muted);
    font: var(--text-md);
    font-weight: 500;
    white-space: nowrap;
    transition: color var(--dur-fast) var(--ease);
  }
  .tab:hover {
    color: var(--text);
    background: var(--hover);
  }
  .selected {
    color: var(--text);
    border-bottom-color: var(--primary);
  }
  .tab:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: -2px;
  }
  .count {
    padding: 0 6px;
    border-radius: var(--radius-pill);
    background: var(--surface-muted);
    color: var(--text-muted);
    font: var(--text-xs);
    box-shadow: inset 0 0 0 1px var(--border);
  }
  .panel {
    padding-top: var(--space-4);
  }
  .panel:focus-visible {
    outline-offset: 0;
  }
</style>
