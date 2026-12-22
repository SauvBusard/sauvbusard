<script lang="ts">
  import ArrowLeftIcon from '@lucide/svelte/icons/arrow-left';
  import FlaskConicalIcon from '@lucide/svelte/icons/flask-conical';
  import XIcon from '@lucide/svelte/icons/x';
  import Button from '../../lib/ui/Button.svelte';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import Kbd from '../../lib/ui/Kbd.svelte';
  import { cutoutPath } from './geometry';
  import type { TourRuntime } from './runtime.svelte';
  import { TOUR } from './testids';

  let { runtime }: { runtime: TourRuntime } = $props();

  const id = $props.id();
  let popover = $state<HTMLElement>();
  let width = $state(0);
  let height = $state(0);

  const chapter = $derived(runtime.chapter);
  const step = $derived(runtime.step);
  const total = $derived(runtime.steps.length);
  const last = $derived(runtime.index >= total - 1);
  const place = $derived(runtime.placement);
  const hole = $derived(runtime.hole);
  const Icon = $derived(chapter?.icon);

  $effect(() => {
    runtime.popover = popover ?? null;
  });

  $effect(() => {
    if (width && height && (width !== runtime.popSize.w || height !== runtime.popSize.h)) runtime.popSize = { w: width, h: height };
  });
</script>

{#if chapter && step && !runtime.hidden}
  <div class="tour" data-testid={TOUR.overlay} data-chapter={chapter.id} data-step={step.id} data-phase={runtime.phase}>
    <svg class="backdrop" width={runtime.view.w} height={runtime.view.h} aria-hidden="true" onclick={() => popover?.querySelector<HTMLElement>('h2')?.focus()}>
      <path d={cutoutPath(runtime.view, runtime.phase === 'shown' ? hole : null, runtime.radius)} fill-rule="evenodd" />
    </svg>
    {#if hole && runtime.phase === 'shown'}
      <div
        class="ring"
        data-testid={TOUR.ring}
        style:left="{hole.x}px"
        style:top="{hole.y}px"
        style:width="{hole.w}px"
        style:height="{hole.h}px"
        style:border-radius="{runtime.radius}px"
      ></div>
    {/if}
    <div
      bind:this={popover}
      bind:clientWidth={width}
      bind:clientHeight={height}
      class={['pop', place?.side ?? 'center', { measuring: !place }]}
      role="dialog"
      aria-modal="false"
      aria-labelledby="{id}-title"
      aria-describedby="{id}-body"
      data-testid={TOUR.popover}
      data-side={place?.side}
      style:transform={place ? `translate(${place.x}px, ${place.y}px)` : undefined}
      style:--arrow={place?.arrow != null ? `${place.arrow}px` : undefined}
    >
      {#if place?.arrow != null}<span class="arrow" aria-hidden="true"></span>{/if}
      <header>
        <span class="eyebrow">
          {#if Icon}<Icon size={14} strokeWidth={1.75} aria-hidden="true" />{/if}
          <span>{chapter.title}</span>
        </span>
        {#if chapter.practice}
          <span class="practice" data-testid={TOUR.practiceTag}><FlaskConicalIcon size={12} strokeWidth={2} aria-hidden="true" />Exercice</span>
        {/if}
        <IconButton icon={XIcon} label="Quitter la visite" shortcut="Escape" size="sm" tooltip="left" onclick={() => runtime.close()} testid={TOUR.close} />
      </header>
      <h2 id="{id}-title" tabindex="-1">{step.title}</h2>
      <p id="{id}-body" class="body">{step.body}</p>
      {#if step.hint || step.keys}
        <p class="hint">
          {#if step.hint}<span>{step.hint}</span>{/if}
          {#if step.keys}<Kbd keys={step.keys} />{/if}
        </p>
      {/if}
      {#if runtime.notice}<p class="notice" role="status" data-testid={TOUR.notice}>{runtime.notice}</p>{/if}
      <footer>
        <span class="count" data-testid={TOUR.count}>
          <span class="dots" aria-hidden="true">
            {#each runtime.steps as s, i (s.id)}<i class={{ done: i < runtime.index, now: i === runtime.index }}></i>{/each}
          </span>
          <span class="sr-only">Étape </span>{runtime.index + 1}<span aria-hidden="true">/</span><span class="sr-only"> sur </span>{total}
        </span>
        {#if runtime.index > 0}
          <Button size="sm" variant="quiet" icon={ArrowLeftIcon} onclick={() => runtime.prev()} testid={TOUR.prev}>Précédent</Button>
        {/if}
        <Button size="sm" variant="primary" onclick={() => runtime.advanceFromButton()} testid={TOUR.next}>{last ? 'Terminer' : 'Suivant'}</Button>
      </footer>
    </div>
  </div>
{/if}

<style>
  .tour {
    position: fixed;
    inset: 0;
    z-index: 900;
    pointer-events: none;
  }
  .backdrop {
    position: absolute;
    inset: 0;
  }
  .backdrop path {
    fill: var(--tour-scrim, rgb(15 26 33 / 0.42));
    pointer-events: visiblePainted;
  }
  :global(:root[data-theme='dark']) .backdrop path {
    fill: rgb(3 8 11 / 0.62);
  }
  .ring {
    position: absolute;
    box-sizing: border-box;
    border: 2px solid var(--accent);
    box-shadow: 0 0 0 1px rgb(15 26 33 / 0.35);
    pointer-events: none;
  }
  .pop {
    position: absolute;
    top: 0;
    left: 0;
    width: min(360px, calc(100vw - 24px));
    max-height: calc(100vh - 24px);
    overflow: visible;
    display: grid;
    gap: var(--space-2);
    padding: var(--space-3) var(--space-4) var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface-raised);
    color: var(--text);
    box-shadow: var(--shadow-3);
    pointer-events: auto;
    transition: transform var(--dur-panel) var(--ease);
  }
  .pop.measuring {
    visibility: hidden;
    transition: none;
  }
  .pop.center {
    transition: none;
  }
  .arrow {
    position: absolute;
    width: 12px;
    height: 12px;
    background: var(--surface-raised);
    border: 1px solid var(--border);
    transform: rotate(45deg);
  }
  .bottom .arrow {
    top: -7px;
    left: calc(var(--arrow) - 6px);
    border-right: 0;
    border-bottom: 0;
  }
  .top .arrow {
    bottom: -7px;
    left: calc(var(--arrow) - 6px);
    border-left: 0;
    border-top: 0;
  }
  .right .arrow {
    left: -7px;
    top: calc(var(--arrow) - 6px);
    border-right: 0;
    border-top: 0;
  }
  .left .arrow {
    right: -7px;
    top: calc(var(--arrow) - 6px);
    border-left: 0;
    border-bottom: 0;
  }
  header {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    min-height: 28px;
    margin-right: calc(-1 * var(--space-2));
  }
  .eyebrow {
    flex: 1;
    min-width: 0;
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
    color: var(--text-muted);
    font: 600 0.6875rem/1rem var(--font-sans);
    letter-spacing: 0.06em;
    text-transform: uppercase;
  }
  .eyebrow span {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .eyebrow :global(svg) {
    flex: none;
    color: var(--primary);
  }
  .practice {
    display: inline-flex;
    align-items: center;
    gap: 4px;
    height: 20px;
    padding: 0 var(--space-2);
    border-radius: var(--radius-pill);
    background: var(--accent);
    color: var(--on-accent);
    font: 600 0.6875rem/20px var(--font-sans);
  }
  h2 {
    font: var(--title-sm);
    outline-offset: 2px;
  }
  h2:focus {
    outline: none;
  }
  h2:focus-visible {
    outline: 2px solid var(--focus);
    border-radius: 2px;
  }
  .body {
    margin: 0;
    color: var(--text);
    font: var(--text-md);
  }
  .hint {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-2);
    margin: 0;
    padding: var(--space-2) var(--space-3);
    border-radius: var(--radius-control);
    background: var(--surface-muted);
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .notice {
    margin: 0;
    padding: var(--space-2) var(--space-3);
    border-radius: var(--radius-control);
    background: var(--warning-surface);
    color: var(--warning-text);
    font: var(--text-sm);
  }
  footer {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    margin-top: var(--space-1);
  }
  .count {
    flex: 1;
    display: inline-flex;
    align-items: center;
    gap: var(--space-2);
    color: var(--text-muted);
    font: var(--text-xs);
    font-variant-numeric: tabular-nums;
  }
  .dots {
    display: inline-flex;
    gap: 4px;
  }
  .dots i {
    width: 6px;
    height: 6px;
    border-radius: 50%;
    background: var(--border);
  }
  .dots i.done {
    background: var(--primary);
  }
  .dots i.now {
    width: 16px;
    border-radius: var(--radius-pill);
    background: var(--primary);
  }
</style>
