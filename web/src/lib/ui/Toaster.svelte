<script lang="ts">
  import XIcon from '@lucide/svelte/icons/x';
  import CircleCheckIcon from '@lucide/svelte/icons/circle-check';
  import CircleAlertIcon from '@lucide/svelte/icons/circle-alert';
  import IconButton from './IconButton.svelte';
  import { dismissToast, modals, toasts, type Toast } from './toasts.svelte';

  const timers = new Map<number, { left: number; start: number; handle: ReturnType<typeof setTimeout> | null }>();

  function arm(t: Toast) {
    if (timers.has(t.id)) return;
    const entry = { left: t.duration, start: Date.now(), handle: null as ReturnType<typeof setTimeout> | null };
    entry.handle = setTimeout(() => dismissToast(t.id), entry.left);
    timers.set(t.id, entry);
  }
  function pause(id: number) {
    const e = timers.get(id);
    if (!e?.handle) return;
    clearTimeout(e.handle);
    e.handle = null;
    e.left -= Date.now() - e.start;
  }
  function resume(id: number) {
    const e = timers.get(id);
    if (!e || e.handle) return;
    e.start = Date.now();
    e.handle = setTimeout(() => dismissToast(id), Math.max(1500, e.left));
  }

  $effect(() => {
    for (const t of toasts.items) arm(t);
    for (const id of [...timers.keys()]) if (!toasts.items.some((t) => t.id === id)) timers.delete(id);
  });

  let host = $state<HTMLDivElement>();
  let home: HTMLElement | null = null;

  $effect(() => {
    if (!host) return;
    home ??= host.parentElement;
    const target = modals.stack.at(-1) ?? home;
    if (target && host.parentElement !== target) target.appendChild(host);
  });

  async function undo(t: Toast) {
    dismissToast(t.id);
    await t.undo?.();
  }
</script>

<div class="host" bind:this={host}>
<div class="region" aria-live="polite" aria-relevant="additions">
  {#each toasts.items.filter((t) => t.tone !== 'error') as t (t.id)}
    {@render item(t)}
  {/each}
</div>
<div class="region errors" role="alert" aria-live="assertive">
  {#each toasts.items.filter((t) => t.tone === 'error') as t (t.id)}
    {@render item(t)}
  {/each}
</div>
</div>

{#snippet item(t: Toast)}
  <div
    class={['toast', t.tone]}
    data-testid="toast"
    role="status"
    onpointerenter={() => pause(t.id)}
    onpointerleave={() => resume(t.id)}
    onfocusin={() => pause(t.id)}
    onfocusout={() => resume(t.id)}
  >
    {#if t.tone === 'success'}<CircleCheckIcon size={16} strokeWidth={1.75} aria-hidden="true" />{/if}
    {#if t.tone === 'error'}<CircleAlertIcon size={16} strokeWidth={1.75} aria-hidden="true" />{/if}
    <span class="msg">{t.message}</span>
    {#if t.undo}<button class="undo" type="button" data-testid="toast.undo" onclick={() => undo(t)}>Annuler</button>{/if}
    <IconButton icon={XIcon} label="Fermer" size="sm" tooltip={false} onclick={() => dismissToast(t.id)} />
  </div>
{/snippet}

<style>
  .host {
    display: contents;
  }
  .region {
    position: fixed;
    left: var(--space-4);
    bottom: var(--space-4);
    z-index: 80;
    display: flex;
    flex-direction: column;
    gap: var(--space-2);
    pointer-events: none;
  }
  .errors {
    bottom: calc(var(--space-4) + 0px);
  }
  .region:not(:empty) + .errors:not(:empty) {
    bottom: auto;
  }
  .toast {
    pointer-events: auto;
    display: flex;
    align-items: center;
    gap: var(--space-2);
    min-width: 320px;
    max-width: 480px;
    min-height: 40px;
    padding: var(--space-1) var(--space-1) var(--space-1) var(--space-3);
    border-radius: var(--radius-card);
    background: var(--text);
    color: var(--canvas);
    box-shadow: var(--shadow-3);
    font: var(--text-md);
    animation: rise var(--dur-panel) var(--ease);
  }
  .toast.error {
    background: var(--danger);
    color: var(--on-danger);
  }
  .toast.success :global(svg:first-child) {
    color: var(--accent);
  }
  .msg {
    flex: 1;
  }
  .undo {
    height: var(--control-h-sm);
    padding: 0 var(--space-2);
    border: 0;
    border-radius: var(--radius-control);
    background: transparent;
    color: var(--accent);
    font-weight: 600;
  }
  .undo:hover {
    background: color-mix(in srgb, var(--canvas) 12%, transparent);
  }
  .toast :global(.icon-btn) {
    color: inherit;
    opacity: 0.8;
  }
  .toast :global(.icon-btn:hover) {
    background: color-mix(in srgb, var(--canvas) 12%, transparent);
    color: inherit;
  }
  @keyframes rise {
    from {
      opacity: 0;
      transform: translateY(6px);
    }
  }
</style>
