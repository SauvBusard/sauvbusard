<script lang="ts">
  import BookOpenIcon from '@lucide/svelte/icons/book-open';
  import CheckIcon from '@lucide/svelte/icons/check';
  import PlayIcon from '@lucide/svelte/icons/play';
  import MessageSquareWarningIcon from '@lucide/svelte/icons/message-square-warning';
  import RotateCcwIcon from '@lucide/svelte/icons/rotate-ccw';
  import { navigate } from '../../app/router.svelte';
  import { feedbackEnabled, openFeedback } from '../feedback/bus.svelte';
  import { FB } from '../feedback/testids';
  import { gradeAtLeast } from '../../lib/session/grades';
  import { session } from '../../lib/session/index.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import ConfirmDialog from '../../lib/ui/ConfirmDialog.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import Kbd from '../../lib/ui/Kbd.svelte';
  import type { ChapterId } from './catalog';
  import { stepsFor, type ChapterDef, type Env } from './chapters';
  import Checklist from './Checklist.svelte';
  import { progress, showDock } from './checklist';
  import { chapterStatus, type ChapterStatus } from './state';
  import { onboarding, update } from './store.svelte';
  import { TOUR } from './testids';

  let {
    open = $bindable(false),
    chapters,
    env,
    fresh,
    onplay,
    onall,
    onreset,
  }: {
    open?: boolean;
    chapters: ChapterDef[];
    env: Env;
    fresh: ChapterId[];
    onplay: (id: ChapterId) => void;
    onall: () => void;
    onreset: () => void;
  } = $props();

  let confirmReset = $state(false);

  const facts = $derived({ totpEnabled: session.me?.totp_enabled === true, sql: gradeAtLeast(session.me, 'data_manager') });
  const prog = $derived(progress(onboarding.data, facts));
  const approved = $derived(session.me?.status === 'active' && !session.gate);
  const checklistHere = $derived(approved && !prog.complete && !showDock(onboarding.data, facts, onboarding.auto, approved));

  const LABEL: Record<ChapterStatus, string> = { new: 'À découvrir', progress: 'En cours', done: 'Terminé' };

  function statusOf(id: ChapterId): ChapterStatus {
    return chapterStatus(onboarding.data, id);
  }

  function stepCount(c: ChapterDef): number {
    return stepsFor(c, env).length;
  }

  function play(id: ChapterId) {
    open = false;
    onplay(id);
  }
</script>

<Dialog bind:open title="Aide et tutoriels" description="Des visites guidées sur les vraies pages, à rejouer quand vous voulez." width={640} testid={TOUR.dialog}>
  <ol class="chapters">
    {#each chapters as c, i (c.id)}
      <li class="chapter" data-status={statusOf(c.id)} data-testid={TOUR.chapter(c.id)}>
        <span class="num" aria-hidden="true">
          {#if statusOf(c.id) === 'done'}<CheckIcon size={14} strokeWidth={2.5} />{:else}{i + 1}{/if}
        </span>
        <span class="body">
          <span class="title">
            <c.icon size={16} strokeWidth={1.75} aria-hidden="true" />
            <strong>{c.title}</strong>
            {#if fresh.includes(c.id)}<span class="fresh">Nouveau</span>{/if}
            {#if c.practice}<span class="tag">Exercice</span>{/if}
          </span>
          <span class="summary">{c.summary}</span>
          <span class="meta">
            <span class="state" data-testid={TOUR.chapterState(c.id)} data-state={statusOf(c.id)}>
              {LABEL[statusOf(c.id)]}{#if statusOf(c.id) === 'progress' && !c.practice} · étape {(onboarding.data.chapters[c.id]?.step ?? 0) + 1} sur {stepCount(c)}{/if}
            </span>
            <span class="muted">· {stepCount(c)} étapes</span>
          </span>
        </span>
        <Button size="sm" variant={statusOf(c.id) === 'progress' ? 'primary' : 'secondary'} icon={statusOf(c.id) === 'done' ? RotateCcwIcon : PlayIcon} onclick={() => play(c.id)} testid={TOUR.chapterPlay(c.id)}>
          {statusOf(c.id) === 'done' ? 'Rejouer' : statusOf(c.id) === 'progress' && !c.practice ? 'Reprendre' : 'Commencer'}
        </Button>
      </li>
    {/each}
  </ol>
  {#if checklistHere}
    <section class="first" aria-label="Premiers pas"><Checklist compact onaction={() => (open = false)} /></section>
  {/if}
  {#if feedbackEnabled()}
    <div class="feedback">
      <span>Un problème, une idée, une question ?</span>
      <Button
        size="sm"
        icon={MessageSquareWarningIcon}
        onclick={() => {
          open = false;
          openFeedback();
        }}
        testid={FB.open}>Signaler un problème ou donner un avis</Button
      >
    </div>
  {/if}
  <p class="keys">Cette fenêtre s’ouvre avec <Kbd keys="h" /> ; pendant une visite, <Kbd keys="ArrowLeft" /> <Kbd keys="ArrowRight" /> naviguent et <Kbd keys="Escape" /> quitte.</p>
  {#snippet footer()}
    <Button variant="quiet" onclick={() => (confirmReset = true)} testid={TOUR.reset}>Réinitialiser</Button>
    <span class="grow"></span>
    <Button
      icon={BookOpenIcon}
      onclick={() => {
        open = false;
        navigate('/glossaire');
      }}
      testid={TOUR.glossary}>Glossaire</Button
    >
    <Button
      onclick={() => {
        open = false;
        onall();
      }}
      testid={TOUR.replayAll}>Tout rejouer</Button
    >
    <Button variant="primary" onclick={() => (open = false)}>Fermer</Button>
  {/snippet}
</Dialog>

<ConfirmDialog
  bind:open={confirmReset}
  title="Réinitialiser les tutoriels ?"
  message="Les chapitres repassent à « À découvrir », les premiers pas sont remis à zéro et l’accueil s’affichera de nouveau."
  confirmLabel="Réinitialiser"
  cancelLabel="Annuler"
  onconfirm={() => {
    open = false;
    onreset();
  }}
  testid={TOUR.resetConfirm}
/>

<style>
  .chapters {
    display: grid;
    margin: 0;
    padding: 0;
    list-style: none;
    border-top: 1px solid var(--border);
  }
  .chapter {
    display: grid;
    grid-template-columns: 28px 1fr auto;
    gap: var(--space-3);
    align-items: center;
    padding: var(--space-3) 0;
    border-bottom: 1px solid var(--border);
  }
  .num {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    width: 28px;
    height: 28px;
    border: 1px solid var(--control-border);
    border-radius: 50%;
    color: var(--text-muted);
    font: 600 0.8125rem/1 var(--font-sans);
    font-variant-numeric: tabular-nums;
    align-self: start;
  }
  [data-status='done'] .num {
    border-color: var(--primary-fill);
    background: var(--primary-fill);
    color: var(--on-primary);
  }
  [data-status='progress'] .num {
    border: 2px solid var(--accent);
    color: var(--text);
  }
  .body {
    display: grid;
    gap: 2px;
    min-width: 0;
  }
  .title {
    display: flex;
    align-items: center;
    gap: var(--space-2);
  }
  .title :global(svg) {
    color: var(--primary);
    flex: none;
  }
  .title strong {
    font: 600 0.875rem/1.25rem var(--font-sans);
  }
  .fresh,
  .tag {
    height: 18px;
    padding: 0 6px;
    border-radius: var(--radius-pill);
    font: 600 0.6875rem/18px var(--font-sans);
  }
  .fresh {
    background: var(--accent);
    color: var(--on-accent);
  }
  .tag {
    border: 1px solid var(--border);
    color: var(--text-muted);
  }
  .summary {
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .meta {
    display: flex;
    gap: var(--space-1);
    font: var(--text-xs);
  }
  .state {
    font-weight: 600;
    color: var(--text-muted);
  }
  .state[data-state='progress'] {
    color: var(--warning);
  }
  .state[data-state='done'] {
    color: var(--primary);
  }
  .muted {
    color: var(--text-muted);
  }
  .first {
    margin-top: var(--space-4);
    padding: var(--space-3) var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface-muted);
  }
  .feedback {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-2);
    margin-top: var(--space-4);
    padding: var(--space-3) var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
  }
  .keys {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-1);
    margin: var(--space-4) 0 0;
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .grow {
    flex: 1;
  }
</style>
