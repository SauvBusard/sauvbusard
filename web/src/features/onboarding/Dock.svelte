<script lang="ts">
  import ListChecksIcon from '@lucide/svelte/icons/list-checks';
  import { gradeAtLeast } from '../../lib/session/grades';
  import { session } from '../../lib/session/index.svelte';
  import Popover from '../../lib/ui/Popover.svelte';
  import Tooltip from '../../lib/ui/Tooltip.svelte';
  import Checklist from './Checklist.svelte';
  import { progress, showDock } from './checklist';
  import { onboarding } from './store.svelte';
  import { TOUR } from './testids';

  let { rail }: { rail: boolean } = $props();
  let open = $state(false);

  const facts = $derived({ totpEnabled: session.me?.totp_enabled === true, sql: gradeAtLeast(session.me, 'data_manager') });
  const prog = $derived(progress(onboarding.data, facts));
  const visible = $derived(showDock(onboarding.data, facts, onboarding.auto, session.me?.status === 'active' && !session.gate));
  const R = 9;
  const C = 2 * Math.PI * R;
  const label = $derived(`Premiers pas : ${prog.done} sur ${prog.total}`);
</script>

{#snippet ring()}
  <svg class="ring" width="24" height="24" viewBox="0 0 24 24" aria-hidden="true">
    <circle cx="12" cy="12" r={R} class="track" />
    <circle cx="12" cy="12" r={R} class="value" stroke-dasharray="{(C * prog.done) / prog.total} {C}" />
  </svg>
{/snippet}

{#if visible}
  <div class={['dock', { rail }]}>
    <Popover bind:open side="right" label="Premiers pas" testid={TOUR.dockPanel}>
      {#snippet trigger({ toggle, expanded, controls })}
        {#if rail}
          <Tooltip text={label} placement="right">
            <button type="button" class="btn rail" aria-label={label} aria-expanded={expanded} aria-controls={controls} onclick={toggle} data-testid={TOUR.dock}>
              {@render ring()}
              <span class="n tnum">{prog.done}</span>
            </button>
          </Tooltip>
        {:else}
          <button type="button" class="btn" aria-expanded={expanded} aria-controls={controls} onclick={toggle} data-testid={TOUR.dock}>
            <span class="icon">{@render ring()}<ListChecksIcon size={12} strokeWidth={2} aria-hidden="true" /></span>
            <span class="txt">
              <strong>Premiers pas</strong>
              <span class="tnum">{prog.done} sur {prog.total}</span>
            </span>
          </button>
        {/if}
      {/snippet}
      {#snippet children({ close })}
        <Checklist onaction={close} />
      {/snippet}
    </Popover>
  </div>
{/if}

<style>
  .dock {
    padding: 0 var(--space-2) var(--space-1);
  }
  .dock :global(.popover-root) {
    display: flex;
    width: 100%;
  }
  .dock.rail :global(.popover-root) {
    justify-content: center;
  }
  .btn {
    display: flex;
    align-items: center;
    gap: var(--space-3);
    width: 100%;
    height: 44px;
    padding: 0 var(--space-2);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
    color: var(--text);
    text-align: left;
    cursor: pointer;
  }
  .btn:hover {
    background: var(--hover);
  }
  .btn.rail {
    position: relative;
    justify-content: center;
    width: 40px;
    height: 40px;
    padding: 0;
  }
  .icon {
    position: relative;
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 24px;
    height: 24px;
  }
  .icon :global(svg:not(.ring)) {
    position: absolute;
    color: var(--primary);
  }
  .ring {
    transform: rotate(-90deg);
  }
  .track {
    fill: none;
    stroke: var(--border);
    stroke-width: 2.5;
  }
  .value {
    fill: none;
    stroke: var(--primary);
    stroke-width: 2.5;
    stroke-linecap: round;
  }
  .n {
    position: absolute;
    font: 600 0.625rem/1 var(--font-sans);
  }
  .txt {
    display: grid;
    min-width: 0;
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .txt strong {
    color: var(--text);
    font: 600 0.8125rem/1.125rem var(--font-sans);
  }
</style>
