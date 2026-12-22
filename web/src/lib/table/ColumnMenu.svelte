<script lang="ts" generics="R">
  import ColumnsIcon from '@lucide/svelte/icons/columns-3';
  import ChevronUpIcon from '@lucide/svelte/icons/chevron-up';
  import ChevronDownIcon from '@lucide/svelte/icons/chevron-down';
  import GripIcon from '@lucide/svelte/icons/grip-vertical';
  import Button from '../ui/Button.svelte';
  import Popover from '../ui/Popover.svelte';
  import { GRID } from './testids';
  import type { ColumnDef } from './types';

  let {
    columns,
    visible,
    defaultVisible,
    onvisible,
    autoHidden = [],
    onshowall,
  }: {
    columns: ColumnDef<R>[];
    visible: string[];
    defaultVisible: string[];
    onvisible: (next: string[]) => void;
    autoHidden?: string[];
    onshowall?: () => void;
  } = $props();

  const ordered = $derived([...visible.map((k) => columns.find((c) => c.key === k)).filter((c): c is ColumnDef<R> => !!c), ...columns.filter((c) => !visible.includes(c.key))]);
  let dragKey = $state<string | null>(null);

  function toggle(key: string) {
    if (visible.includes(key)) {
      if (visible.length > 1) onvisible(visible.filter((k) => k !== key));
    } else onvisible([...visible, key]);
  }

  function move(key: string, delta: number) {
    const i = visible.indexOf(key);
    const j = i + delta;
    if (i < 0 || j < 0 || j >= visible.length) return;
    const next = [...visible];
    next.splice(j, 0, next.splice(i, 1)[0]!);
    onvisible(next);
    queueMicrotask(() => document.querySelector<HTMLElement>(`[data-col-handle="${CSS.escape(key)}"]`)?.focus());
  }

  function drop(target: string) {
    if (!dragKey || dragKey === target || !visible.includes(dragKey) || !visible.includes(target)) return;
    const next = visible.filter((k) => k !== dragKey);
    next.splice(next.indexOf(target) + (visible.indexOf(dragKey) < visible.indexOf(target) ? 1 : 0), 0, dragKey);
    onvisible(next);
  }

  function handleKey(e: KeyboardEvent, key: string) {
    if (e.altKey && e.key === 'ArrowUp') {
      e.preventDefault();
      move(key, -1);
    } else if (e.altKey && e.key === 'ArrowDown') {
      e.preventDefault();
      move(key, 1);
    }
  }

  const isOn = (key: string) => visible.includes(key);
</script>

<Popover label="Colonnes" width={280} align="start" side="top">
  {#snippet trigger({ toggle: tog, expanded, controls })}
    <Button size="sm" variant="quiet" icon={ColumnsIcon} onclick={tog} aria-expanded={expanded} aria-controls={controls} aria-haspopup="dialog" testid={GRID.columns}>Colonnes</Button>
  {/snippet}
  {#snippet children()}
    <ul class="list" role="list">
      {#each ordered as col (col.key)}
        <li
          class={{ dragging: dragKey === col.key }}
          draggable={isOn(col.key)}
          ondragstart={() => (dragKey = col.key)}
          ondragover={(e) => isOn(col.key) && e.preventDefault()}
          ondrop={() => drop(col.key)}
          ondragend={() => (dragKey = null)}
        >
          <span class={['grip', { off: !isOn(col.key) }]}><GripIcon size={14} aria-hidden="true" /></span>
          <label>
            <input type="checkbox" checked={isOn(col.key)} onchange={() => toggle(col.key)} data-testid={GRID.columnOption(col.key)} />
            <span>{col.label}</span>{#if autoHidden.includes(col.key)}<span class="auto">masquée, faute de place</span>{/if}
          </label>
          {#if isOn(col.key)}
            <span class="moves">
              <button type="button" data-col-handle={col.key} aria-label={`Monter la colonne ${col.label}`} onclick={() => move(col.key, -1)} onkeydown={(e) => handleKey(e, col.key)}><ChevronUpIcon size={14} aria-hidden="true" /></button>
              <button type="button" aria-label={`Descendre la colonne ${col.label}`} onclick={() => move(col.key, 1)} onkeydown={(e) => handleKey(e, col.key)}><ChevronDownIcon size={14} aria-hidden="true" /></button>
            </span>
          {/if}
        </li>
      {/each}
    </ul>
    <div class="foot">
      {#if autoHidden.length}
        <Button size="sm" variant="quiet" onclick={onshowall} testid={GRID.columnsShowAll}>Tout afficher ({autoHidden.length} masquée{autoHidden.length > 1 ? 's' : ''})</Button>
      {/if}
      <Button size="sm" variant="quiet" onclick={() => onvisible(defaultVisible)} testid={GRID.columnsReset}>Réinitialiser</Button>
    </div>
  {/snippet}
</Popover>

<style>
  .list {
    list-style: none;
    margin: 0;
    padding: 0;
    max-height: 320px;
    overflow: auto;
  }
  li {
    display: flex;
    align-items: center;
    gap: var(--space-1);
    padding: 0 var(--space-1);
    min-height: 28px;
    border-radius: var(--radius-control);
  }
  li:hover {
    background: var(--hover);
  }
  li.dragging {
    opacity: 0.5;
  }
  label {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    flex: 1;
    font: var(--text-sm);
    cursor: pointer;
  }
  .auto {
    color: var(--text-muted);
    font: var(--text-xs);
    margin-left: auto;
  }
  .grip {
    color: var(--text-muted);
    cursor: grab;
    display: inline-flex;
  }
  .grip.off {
    visibility: hidden;
  }
  .moves {
    display: inline-flex;
  }
  .moves button {
    display: inline-flex;
    padding: 2px;
    border: 0;
    background: none;
    color: var(--text-muted);
    border-radius: var(--radius-control);
    cursor: pointer;
  }
  .moves button:hover {
    background: var(--pressed);
    color: var(--text);
  }
  .foot {
    border-top: 1px solid var(--border);
    margin-top: var(--space-1);
    padding-top: var(--space-1);
  }
</style>
