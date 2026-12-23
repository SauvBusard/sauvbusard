<script lang="ts">
  import CheckIcon from '@lucide/svelte/icons/check';
  import ChevronRightIcon from '@lucide/svelte/icons/chevron-right';
  import { navigate } from '../../app/router.svelte';
  import { gradeAtLeast } from '../../lib/session/grades';
  import { session } from '../../lib/session/index.svelte';
  import Kbd from '../../lib/ui/Kbd.svelte';
  import ProgressBar from '../../lib/ui/ProgressBar.svelte';
  import { openTutorial, startTutorial } from './bus.svelte';
  import { doneTasks, progress, tasksFor, type TaskDef } from './checklist';
  import type { TaskId } from './state';
  import { onboarding, update } from './store.svelte';
  import { TOUR } from './testids';

  let { compact = false, onaction }: { compact?: boolean; onaction?: () => void } = $props();

  const facts = $derived({ totpEnabled: session.me?.totp_enabled === true, sql: gradeAtLeast(session.me, 'data_manager') });
  const done = $derived(doneTasks(onboarding.data, facts));
  const prog = $derived(progress(onboarding.data, facts));

  const ACTIONS: Partial<Record<TaskId, { label: string; run: () => void }>> = {
    basics: { label: 'Commencer', run: () => startTutorial('basics') },
    record: { label: 'S’entraîner', run: () => startTutorial('entry') },
    sql: { label: 'Ouvrir', run: () => navigate('/sql') },
    mfa: { label: 'Activer', run: () => navigate('/compte/securite') },
    panel: { label: 'Carte', run: () => navigate('/carte') },
  };

  function run(task: TaskDef) {
    onaction?.();
    ACTIONS[task.id]?.run();
  }
</script>

<div class={['checklist', { compact }]}>
  <div class="head">
    <strong>Premiers pas</strong>
    <span class="tnum muted">{prog.done} sur {prog.total}</span>
  </div>
  <ProgressBar label="Premiers pas" value={prog.done} max={prog.total} />
  <ul>
    {#each tasksFor(facts) as task (task.id)}
      <li class={{ ok: done.has(task.id) }} data-testid={TOUR.task(task.id)} data-done={done.has(task.id)}>
        <span class="mark" aria-hidden="true">{#if done.has(task.id)}<CheckIcon size={12} strokeWidth={2.5} />{/if}</span>
        <span class="text">
          <span class="label">{task.label}<span class="sr-only">{done.has(task.id) ? ' : fait' : ' : à faire'}</span></span>
          {#if !done.has(task.id) && !compact}<span class="hint">{task.hint}{#if task.keys} <Kbd keys={task.keys} />{/if}</span>{/if}
        </span>
        {#if !done.has(task.id) && ACTIONS[task.id]}
          <button type="button" class="go" onclick={() => run(task)}>{ACTIONS[task.id]?.label}<ChevronRightIcon size={14} strokeWidth={1.75} aria-hidden="true" /></button>
        {/if}
      </li>
    {/each}
  </ul>
  {#if !compact}
    <div class="foot">
      <button type="button" class="link" onclick={() => update((d) => ({ ...d, dismissed: true }))} data-testid={TOUR.dockHide}>Masquer</button>
      <button
        type="button"
        class="link"
        onclick={() => {
          onaction?.();
          openTutorial();
        }}>Tous les tutoriels</button
      >
    </div>
  {/if}
</div>

<style>
  .checklist {
    display: grid;
    gap: var(--space-2);
    width: 320px;
    padding: var(--space-3);
  }
  .checklist.compact {
    width: auto;
    padding: 0;
  }
  .head {
    display: flex;
    align-items: baseline;
    justify-content: space-between;
    gap: var(--space-2);
  }
  .head strong {
    font: var(--title-sm);
  }
  .muted {
    color: var(--text-muted);
    font: var(--text-sm);
  }
  ul {
    display: grid;
    gap: 2px;
    margin: var(--space-1) 0 0;
    padding: 0;
    list-style: none;
  }
  li {
    display: grid;
    grid-template-columns: 18px 1fr auto;
    gap: var(--space-2);
    align-items: start;
    padding: var(--space-1) 0;
  }
  .mark {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 18px;
    height: 18px;
    margin-top: 1px;
    border: 1.5px solid var(--control-border);
    border-radius: 50%;
  }
  .ok .mark {
    border-color: var(--primary-fill);
    background: var(--primary-fill);
    color: var(--on-primary);
  }
  .text {
    display: grid;
    gap: 2px;
    min-width: 0;
  }
  .label {
    font: var(--text-md);
  }
  .ok .label {
    color: var(--text-muted);
    text-decoration: line-through;
    text-decoration-color: color-mix(in srgb, var(--text-muted) 60%, transparent);
  }
  .hint {
    display: inline-flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-1);
    color: var(--text-muted);
    font: var(--text-xs);
  }
  .go {
    display: inline-flex;
    align-items: center;
    gap: 2px;
    height: 24px;
    padding: 0 var(--space-1) 0 var(--space-2);
    border: 0;
    border-radius: var(--radius-control);
    background: none;
    color: var(--primary);
    font: 500 0.8125rem/1 var(--font-sans);
    cursor: pointer;
  }
  .go:hover {
    background: var(--hover);
  }
  .foot {
    display: flex;
    justify-content: space-between;
    padding-top: var(--space-2);
    border-top: 1px solid var(--border);
  }
  .link {
    padding: 0;
    border: 0;
    background: none;
    color: var(--text-muted);
    font: var(--text-sm);
    cursor: pointer;
  }
  .link:hover {
    color: var(--text);
    text-decoration: underline;
  }
</style>
