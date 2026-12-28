<script lang="ts" module>
  import type { Component } from 'svelte';

  export interface SidebarItem {
    label: string;
    href: string;
    icon: Component;
    testid: string;
    active: boolean;
    count?: number | null;
    countLabel?: string;
    countTestid?: string;
    shortcut?: string;
    tone?: 'accent' | 'neutral';
  }

  export interface SidebarGroup {
    id: string;
    label: string;
    testid?: string;
    defaultCollapsed?: boolean;
    items: SidebarItem[];
  }

  const STORAGE_KEY = 'sb.u.sidebar.groups';

  function readCollapsed(): Record<string, boolean> {
    try {
      const raw = JSON.parse(localStorage.getItem(STORAGE_KEY) ?? '{}');
      return raw && typeof raw === 'object' && !Array.isArray(raw) ? raw : {};
    } catch {
      return {};
    }
  }
</script>

<script lang="ts">
  import type { Snippet } from 'svelte';
  import PanelLeftCloseIcon from '@lucide/svelte/icons/panel-left-close';
  import PanelLeftOpenIcon from '@lucide/svelte/icons/panel-left-open';
  import ChevronDownIcon from '@lucide/svelte/icons/chevron-down';
  import IconButton from './IconButton.svelte';
  import Tooltip from './Tooltip.svelte';

  let {
    groups,
    footerItems = [],
    collapsed = false,
    overlay = false,
    brandHref,
    logoSrc,
    ontoggle,
    footer,
    testid = 'sidebar',
  }: {
    groups: SidebarGroup[];
    footerItems?: SidebarItem[];
    collapsed?: boolean;
    overlay?: boolean;
    brandHref: string;
    logoSrc: string;
    ontoggle: () => void;
    footer?: Snippet<[{ collapsed: boolean }]>;
    testid?: string;
  } = $props();

  const rail = $derived(collapsed && !overlay);
  let choices = $state<Record<string, boolean>>(readCollapsed());
  let scroller = $state<HTMLElement>();

  function isCollapsed(group: SidebarGroup): boolean {
    return !rail && (choices[group.id] ?? group.defaultCollapsed ?? false);
  }

  function toggleGroup(group: SidebarGroup) {
    choices = { ...choices, [group.id]: !isCollapsed(group) };
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(choices));
    } catch {
      return;
    }
  }

  const activeHref = $derived(groups.flatMap((g) => g.items).find((i) => i.active)?.href);

  $effect(() => {
    if (!activeHref || !scroller) return;
    scroller.querySelector<HTMLElement>('.item.active')?.scrollIntoView?.({ block: 'nearest' });
  });
</script>

{#snippet entry(item: SidebarItem)}
  {#snippet link()}
    <a class={['item', { active: item.active }]} href={item.href} aria-current={item.active ? 'page' : undefined} data-testid={item.testid}>
      <item.icon size={18} strokeWidth={1.75} aria-hidden="true" />
      <span class="label">{item.label}</span>
      {#if item.count}
        <span class={['count', 'tnum', item.tone === 'neutral' && 'neutral']} data-testid={item.countTestid} aria-label={item.countLabel}>{item.count > 99 ? '99+' : item.count}</span>
      {/if}
    </a>
  {/snippet}
  <li>
    {#if rail}
      <Tooltip text={item.count ? `${item.label} (${item.count})` : item.label} shortcut={item.shortcut} placement="right">{@render link()}</Tooltip>
    {:else}
      {@render link()}
    {/if}
  </li>
{/snippet}

<nav class={['sidebar', { rail, overlay }]} aria-label="Navigation principale" data-testid={rail ? `${testid}.rail` : testid}>
  <div class="brand">
    <a class="logo" href={brandHref} aria-label="SauvBusard, accueil">
      <img src={logoSrc} alt="" width="24" height="24" />
      <span class="name">SauvBusard</span>
    </a>
    <IconButton
      icon={rail ? PanelLeftOpenIcon : PanelLeftCloseIcon}
      label={rail ? 'Déplier la barre latérale' : 'Replier la barre latérale'}
      shortcut="["
      size="sm"
      onclick={ontoggle}
      testid="sidebar.toggle"
      aria-expanded={!rail}
      tooltip={rail ? 'right' : 'bottom'}
    />
  </div>
  <div class="scroll" bind:this={scroller}>
    {#each groups as group (group.id)}
      <section class="group" data-testid={group.testid} aria-labelledby="sb-group-{group.id}">
        <h2 id="sb-group-{group.id}" class={{ 'sr-only': rail }}>
          {#if rail}
            {group.label}
          {:else}
          <button
            type="button"
            class="toggle"
            aria-expanded={!isCollapsed(group)}
            aria-controls="sb-list-{group.id}"
            data-testid={group.testid ? `${group.testid}.toggle` : undefined}
            onclick={() => toggleGroup(group)}
          >
            <span>{group.label}</span>
            <ChevronDownIcon class={['chev', { folded: isCollapsed(group) }]} size={14} strokeWidth={2} aria-hidden="true" />
          </button>
          {/if}
        </h2>
        <ul id="sb-list-{group.id}">
          {#each isCollapsed(group) ? group.items.filter((i) => i.active) : group.items as item (item.href)}
            {@render entry(item)}
          {/each}
        </ul>
      </section>
    {/each}
  </div>
  <div class="foot">
    {#if footerItems.length}
      <ul>
        {#each footerItems as item (item.href)}
          {@render entry(item)}
        {/each}
      </ul>
    {/if}
    {@render footer?.({ collapsed: rail })}
  </div>
</nav>

<style>
  .sidebar {
    display: flex;
    flex-direction: column;
    width: var(--sidebar-width);
    height: 100%;
    background: var(--surface-muted);
    border-right: 1px solid var(--border);
    transition: width var(--dur-panel) var(--ease);
  }
  .rail {
    width: var(--rail-width);
  }
  .overlay {
    position: fixed;
    top: 0;
    left: 0;
    bottom: 0;
    z-index: 45;
    box-shadow: var(--shadow-3);
  }
  .brand {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-2);
    height: var(--topbar-height);
    padding: 0 var(--space-2) 0 var(--space-4);
    border-bottom: 1px solid var(--border);
    flex: none;
  }
  .rail .brand {
    flex-direction: column;
    justify-content: center;
    height: auto;
    padding: var(--space-2) 0;
    gap: var(--space-1);
  }
  .logo {
    display: inline-flex;
    align-items: center;
    gap: var(--space-2);
    color: var(--text);
    font: var(--title-sm);
    text-decoration: none;
    letter-spacing: -0.01em;
    border-radius: var(--radius-control);
  }
  .logo img {
    border-radius: 50%;
  }
  .rail .name {
    display: none;
  }
  .scroll {
    position: relative;
    flex: 1;
    min-height: 0;
    overflow-y: auto;
    overflow-x: hidden;
    padding: var(--space-2) 0;
    background:
      linear-gradient(var(--surface-muted), var(--surface-muted)) 0 0 / 100% 12px local no-repeat,
      linear-gradient(var(--surface-muted), var(--surface-muted)) 0 100% / 100% 12px local no-repeat,
      radial-gradient(farthest-side at 50% 0, color-mix(in srgb, var(--text) 22%, transparent), transparent) 0 0 / 100% 8px scroll no-repeat,
      radial-gradient(farthest-side at 50% 100%, color-mix(in srgb, var(--text) 22%, transparent), transparent) 0 100% / 100% 8px scroll no-repeat;
  }
  .group + .group {
    margin-top: var(--space-3);
  }
  .rail .group + .group {
    margin-top: var(--space-2);
    padding-top: var(--space-2);
    border-top: 1px solid var(--border);
  }
  h2 {
    margin: 0;
    font: 600 0.875rem/1rem var(--font-sans);
    letter-spacing: 0.06em;
    text-transform: uppercase;
    color: var(--text-muted);
  }
  .toggle {
    display: flex;
    align-items: center;
    justify-content: space-between;
    width: 100%;
    padding: var(--space-1) var(--space-4);
    border: 0;
    background: none;
    color: inherit;
    font: inherit;
    letter-spacing: inherit;
    text-transform: inherit;
    cursor: pointer;
    border-radius: var(--radius-control);
  }
  .toggle:hover {
    color: var(--text);
  }
  .toggle :global(.chev) {
    transition: transform var(--dur-panel) var(--ease);
  }
  .toggle :global(.chev.folded) {
    transform: rotate(-90deg);
  }

  ul {
    margin: 0;
    padding: 0 var(--space-2);
    list-style: none;
    display: grid;
    gap: 1px;
  }
  .item {
    position: relative;
    display: flex;
    align-items: center;
    gap: var(--space-3);
    height: var(--control-h);
    padding: 0 var(--space-2);
    border-radius: var(--radius-control);
    color: var(--text);
    font: var(--text-md);
    text-decoration: none;
    white-space: nowrap;
  }
  .rail ul {
    padding: 0 var(--space-2);
  }
  .rail .item {
    justify-content: center;
    padding: 0;
    width: 40px;
  }
  .rail .label {
    display: none;
  }
  .item :global(svg) {
    flex: none;
    color: var(--text-muted);
  }
  .item:hover {
    background: var(--hover);
    text-decoration: none;
  }
  .item.active {
    background: var(--surface-selected);
    font-weight: 600;
  }
  .item.active :global(svg) {
    color: var(--primary);
  }
  .item.active::before {
    content: '';
    position: absolute;
    left: calc(-1 * var(--space-2));
    top: 4px;
    bottom: 4px;
    width: 3px;
    border-radius: 0 2px 2px 0;
    background: var(--primary);
  }
  .label {
    flex: 1;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .count {
    min-width: 20px;
    height: 18px;
    padding: 0 6px;
    border-radius: var(--radius-pill);
    background: var(--accent);
    color: var(--on-accent);
    font: 600 0.875rem/18px var(--font-sans);
    text-align: center;
  }
  .count.neutral {
    background: var(--surface-selected);
    color: var(--text-muted);
  }
  .rail .count {
    position: absolute;
    top: 1px;
    right: -2px;
    min-width: 16px;
    height: 16px;
    padding: 0 4px;
    line-height: 16px;
    font-size: 0.75rem;
    box-shadow: 0 0 0 2px var(--surface-muted);
  }
  .foot {
    flex: none;
    padding: var(--space-2) 0;
    border-top: 1px solid var(--border);
    display: grid;
    gap: var(--space-1);
  }
</style>
