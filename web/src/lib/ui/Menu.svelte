<script lang="ts" module>
  import type { Component } from 'svelte';

  export interface MenuItem {
    id: string;
    label: string;
    icon?: Component;
    shortcut?: string;
    danger?: boolean;
    disabled?: boolean;
    checked?: boolean;
    separatorBefore?: boolean;
    testid?: string;
    onselect: () => void;
  }
</script>

<script lang="ts">
  import type { Snippet } from 'svelte';
  import CheckIcon from '@lucide/svelte/icons/check';
  import Kbd from './Kbd.svelte';

  let {
    items,
    label,
    align = 'end',
    side = 'bottom',
    trigger,
    header,
    testid,
  }: {
    items: MenuItem[];
    label: string;
    align?: 'start' | 'end';
    side?: 'bottom' | 'top' | 'right';
    trigger: Snippet<[{ props: Record<string, unknown> }]>;
    header?: Snippet;
    testid?: string;
  } = $props();

  const id = $props.id();
  let open = $state(false);
  let root = $state<HTMLElement>();
  let list = $state<HTMLElement>();

  function entries(): HTMLElement[] {
    return [...(list?.querySelectorAll<HTMLElement>('[role="menuitem"]:not([aria-disabled="true"]), [role="menuitemcheckbox"]:not([aria-disabled="true"])') ?? [])];
  }
  function focusAt(i: number) {
    const all = entries();
    if (!all.length) return;
    all[(i + all.length) % all.length]!.focus();
  }
  function openMenu(focus: 'first' | 'last' = 'first') {
    open = true;
    queueMicrotask(() => focusAt(focus === 'first' ? 0 : -1));
  }
  function close(restore = true) {
    open = false;
    if (restore) root?.querySelector<HTMLElement>('[aria-haspopup]')?.focus();
  }
  function select(item: MenuItem) {
    if (item.disabled) return;
    close();
    item.onselect();
  }
  function onkeydown(e: KeyboardEvent) {
    const all = entries();
    const i = all.indexOf(document.activeElement as HTMLElement);
    if (e.key === 'ArrowDown') focusAt(i + 1);
    else if (e.key === 'ArrowUp') focusAt(i - 1);
    else if (e.key === 'Home') focusAt(0);
    else if (e.key === 'End') focusAt(-1);
    else if (e.key === 'Escape') {
      e.stopPropagation();
      close();
    } else if (e.key === 'Tab') close(false);
    else if (e.key.length === 1) {
      const next = all.findIndex((el, j) => j > i && el.textContent?.trim().toLowerCase().startsWith(e.key.toLowerCase()));
      if (next >= 0) focusAt(next);
      else return;
    } else return;
    e.preventDefault();
  }

  $effect(() => {
    if (!open) return;
    const onDown = (e: PointerEvent) => {
      if (root && !root.contains(e.target as Node)) close(false);
    };
    document.addEventListener('pointerdown', onDown, true);
    return () => document.removeEventListener('pointerdown', onDown, true);
  });

  const triggerProps = $derived({
    'aria-haspopup': 'menu',
    'aria-expanded': open,
    'aria-controls': id,
    onclick: () => (open ? close(false) : openMenu()),
    onkeydown: (e: KeyboardEvent) => {
      if (e.key === 'ArrowDown') {
        e.preventDefault();
        openMenu('first');
      } else if (e.key === 'ArrowUp') {
        e.preventDefault();
        openMenu('last');
      }
    },
  });
</script>

<div class="menu-root" bind:this={root}>
  {@render trigger({ props: triggerProps })}
  {#if open}
    <div class={['menu', align, side]} {id} role="menu" aria-label={label} tabindex="-1" bind:this={list} {onkeydown} data-testid={testid}>
      {#if header}<div class="header" role="none">{@render header()}</div>{/if}
      {#each items as item (item.id)}
        {#if item.separatorBefore}<div class="sep" role="separator"></div>{/if}
        <button
          type="button"
          class={['item', { danger: item.danger }]}
          role={item.checked === undefined ? 'menuitem' : 'menuitemcheckbox'}
          aria-checked={item.checked}
          aria-disabled={item.disabled || undefined}
          tabindex="-1"
          data-testid={item.testid}
          onclick={() => select(item)}
        >
          <span class="ic">
            {#if item.checked}<CheckIcon size={16} strokeWidth={1.75} aria-hidden="true" />{:else if item.icon}<item.icon
                size={16}
                strokeWidth={1.75}
                aria-hidden="true"
              />{/if}
          </span>
          <span class="lbl">{item.label}</span>
          {#if item.shortcut}<Kbd keys={item.shortcut} />{/if}
        </button>
      {/each}
    </div>
  {/if}
</div>

<style>
  .menu-root {
    position: relative;
    display: inline-flex;
  }
  .menu {
    position: absolute;
    z-index: 50;
    min-width: 220px;
    padding: var(--space-1);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface-raised);
    box-shadow: var(--shadow-2);
    animation: pop var(--dur-panel) var(--ease);
  }
  .bottom {
    top: calc(100% + 4px);
  }
  .top {
    bottom: calc(100% + 4px);
  }
  .right {
    left: calc(100% + 4px);
    bottom: 0;
  }
  .bottom.end,
  .top.end {
    right: 0;
  }
  .bottom.start,
  .top.start {
    left: 0;
  }
  .header {
    padding: var(--space-2) var(--space-2) var(--space-2);
    border-bottom: 1px solid var(--border);
    margin-bottom: var(--space-1);
  }
  .item {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    width: 100%;
    height: var(--control-h);
    padding: 0 var(--space-2);
    border: 0;
    border-radius: var(--radius-control);
    background: transparent;
    color: var(--text);
    font: var(--text-md);
    text-align: left;
  }
  .item:hover,
  .item:focus-visible {
    background: var(--surface-muted);
    outline: none;
  }
  .item:focus-visible {
    box-shadow: inset 0 0 0 2px var(--focus);
  }
  .item[aria-disabled='true'] {
    color: var(--text-disabled);
    cursor: not-allowed;
  }
  .ic {
    display: inline-flex;
    width: 16px;
    color: var(--text-muted);
  }
  .danger,
  .danger .ic {
    color: var(--danger);
  }
  .lbl {
    flex: 1;
  }
  .sep {
    height: 1px;
    margin: var(--space-1) calc(-1 * var(--space-1));
    background: var(--border);
  }
  @keyframes pop {
    from {
      opacity: 0;
      transform: translateY(-2px);
    }
  }
</style>
