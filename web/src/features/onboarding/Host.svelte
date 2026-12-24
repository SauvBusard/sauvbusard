<script lang="ts">
  import FlaskConicalIcon from '@lucide/svelte/icons/flask-conical';
  import { onMount, untrack } from 'svelte';
  import { config } from '../../app/config';
  import { layout } from '../../app/layout.svelte';
  import { panel } from '../../app/panel';
  import { navigate, router } from '../../app/router.svelte';
  import { gradeAtLeast } from '../../lib/session/grades';
  import { session } from '../../lib/session/index.svelte';
  import { hasLeavingWork } from '../../lib/session/unsaved';
  import { modals, toast } from '../../lib/ui/toasts.svelte';
  import { tutorial } from './bus.svelte';
  import { allowed, TUTORIAL_VERSION, viewerOf, type ChapterId } from './catalog';
  import { CHAPTERS, chapterDef, routeAt, stepsFor, type Env } from './chapters';
  import { doneTasks, progress } from './checklist';
  import Dock from './Dock.svelte';
  import { installNet } from './net';
  import { TourRuntime } from './runtime.svelte';
  import { acknowledge, finish, goto, markTask, newChapters, pause, reset, resumeStep, start, type TaskId } from './state';
  import { bindAccount, onboarding, syncFromStorage, update } from './store.svelte';
  import { routeMatches } from './targets';
  import { TOUR } from './testids';
  import Tour from './Tour.svelte';
  import TutorialDialog from './TutorialDialog.svelte';
  import Welcome from './Welcome.svelte';
  import { loadReference } from '../../app/reference.svelte';
  import { feedbackEnabled } from '../feedback/bus.svelte';
  import FeedbackDialog from '../feedback/FeedbackDialog.svelte';

  let dialogOpen = $state(false);
  let resumed = false;

  const viewer = $derived(viewerOf(session.me, !!session.gate));
  const env = $derived<Env | null>(viewer ? { viewer, compact: layout.compact } : null);
  const shell = $derived(session.status === 'authenticated' && (session.gate === null || session.gate === 'pending'));
  const chapters = $derived(env ? CHAPTERS.filter((c) => allowed(c, env.viewer)) : []);
  const fresh = $derived(newChapters(onboarding.data, chapters));
  const facts = $derived({ totpEnabled: session.me?.totp_enabled === true, sql: gradeAtLeast(session.me, 'data_manager') });
  const done = $derived(doneTasks(onboarding.data, facts));
  const tracking = $derived(onboarding.auto && !!viewer?.approved && !onboarding.data.dismissed && !progress(onboarding.data, facts).complete);

  const runtime = new TourRuntime({
    path: () => router.path,
    navigate: (to) => navigate(to),
    env: () => env ?? { viewer: { role: 'observer', approved: false }, compact: layout.compact },
    modalOpen: () => modals.stack.length > 0,
    unsavedWork: hasLeavingWork,
    persistStep: (chapter, step, origin, queue) => update((d) => (d.active?.chapter === chapter ? goto(d, step) : start(d, chapter, origin, queue, step))),
    persistPause: () => update(pause),
    persistFinish: () => {
      let next: ChapterId | null = null;
      update((d) => {
        const result = finish(d);
        next = result.next;
        return result.store;
      });
      return next;
    },
    notify: (message) => toast(message),
  });

  const welcome = $derived.by<'member' | 'pending' | 'news' | null>(() => {
    if (!shell || !onboarding.auto || !onboarding.key || layout.phone || runtime.running || modals.stack.length) return null;
    if (session.gate === 'pending') return onboarding.data.pendingWelcomed ? null : 'pending';
    if (!viewer?.approved) return null;
    if (!onboarding.data.welcomed) return 'member';
    return fresh.length ? 'news' : null;
  });

  const announce = $derived(runtime.chapter && runtime.step ? `${runtime.chapter.title}, étape ${runtime.index + 1} sur ${runtime.steps.length} : ${runtime.step.title}` : '');

  function play(id: ChapterId, queue: ChapterId[] = [], fromStart = false) {
    const def = chapters.find((c) => c.id === id);
    if (!def) {
      toast('Ce tutoriel n’est pas disponible pour votre compte.');
      return;
    }
    if (runtime.running) runtime.close();
    update((d) => (session.gate === 'pending' ? { ...d, pendingWelcomed: true } : acknowledge(d, TUTORIAL_VERSION)));
    runtime.start(id, { step: fromStart ? 0 : resumeStep(onboarding.data, id, def.practice === true), queue });
  }

  function playAll() {
    const ids = chapters.map((c) => c.id);
    if (ids[0]) play(ids[0], ids.slice(1), true);
  }

  function resetAll() {
    if (runtime.running) runtime.close();
    update(reset);
  }

  function later() {
    update((d) => (welcome === 'pending' ? { ...d, pendingWelcomed: true } : acknowledge(d, TUTORIAL_VERSION)));
  }

  function startFromWelcome() {
    if (welcome === 'pending') play('account');
    else if (welcome === 'news') play(fresh[0]!, fresh.slice(1));
    else play('basics');
  }

  $effect(() => {
    bindAccount(session.me?.id ?? null);
  });

  $effect(() => {
    tutorial.dock = Dock;
    return () => {
      tutorial.dock = null;
    };
  });

  $effect(() => {
    const requests = tutorial.requests;
    if (!requests.length || !env) return;
    untrack(() => {
      tutorial.requests = [];
      for (const r of requests) {
        if (r.kind === 'panel') {
          if (runtime.running) runtime.close();
          dialogOpen = true;
        } else play(r.id);
      }
    });
  });

  $effect(() => {
    if (resumed || !env || !onboarding.key || !shell) return;
    resumed = true;
    untrack(() => {
      const active = onboarding.data.active;
      if (!active) return;
      const def = chapterDef(active.chapter);
      const steps = stepsFor(def, env);
      const step = def.practice ? 0 : active.step;
      const at = routeAt(steps, step);
      if (allowed(def, env.viewer) && step < steps.length && (!at || routeMatches(at, router.path))) {
        runtime.start(active.chapter, { step, origin: active.origin, queue: active.queue });
      } else update(pause);
    });
  });

  $effect(() => {
    const path = router.path;
    untrack(() => runtime.onPath(path));
  });

  $effect(() => {
    const ids = modals.stack.map((el) => el.dataset.testid ?? '');
    untrack(() => runtime.onModals(ids));
  });

  function mark(task: TaskId) {
    if (!done.has(task)) update((d) => markTask(d, task));
  }

  $effect(() => {
    if (tracking && modals.stack.some((el) => el.dataset.testid === 'palette.dialog')) untrack(() => mark('palette'));
  });

  $effect(() => {
    if (tracking && panel.target) untrack(() => mark('panel'));
  });

  $effect(() => {
    if (!tracking || done.has('sql') || router.path !== '/sql') return;
    const seen = () => document.querySelector('[data-testid="sql.result.rowcount"]') !== null;
    if (seen()) {
      untrack(() => mark('sql'));
      return;
    }
    const observer = new MutationObserver(() => {
      if (seen()) {
        observer.disconnect();
        mark('sql');
      }
    });
    observer.observe(document.querySelector('main') ?? document.body, { childList: true, subtree: true });
    return () => observer.disconnect();
  });

  $effect(() => {
    if (!runtime.practice && !(tracking && !done.has('record'))) return;
    return installNet(config.apiUrl, { practice: () => runtime.practice, onCreated: () => mark('record') });
  });

  $effect(() => {
    if (!onboarding.auto || !viewer?.approved || onboarding.data.celebrated || !onboarding.data.welcomed) return;
    if (progress(onboarding.data, facts).complete) {
      untrack(() => {
        update((d) => ({ ...d, celebrated: true }));
        toast('Premiers pas terminés. Bonne saison de suivi !', { tone: 'success' });
      });
    }
  });

  onMount(() => {
    void loadReference();
    window.addEventListener('storage', syncFromStorage);
    return () => {
      window.removeEventListener('storage', syncFromStorage);
      if (runtime.running) runtime.close();
    };
  });
</script>

{#if welcome && session.me}
  <Welcome
    variant={welcome}
    name={session.me.display_name ?? session.me.pseudonym}
    fresh={chapters.filter((c) => fresh.includes(c.id))}
    onstart={startFromWelcome}
    onlater={later}
    onall={() => {
      later();
      dialogOpen = true;
    }}
  />
{/if}

<Tour {runtime} />

{#if runtime.practice}
  <div class="practice" role="status" data-testid={TOUR.practiceBanner}>
    <FlaskConicalIcon size={14} strokeWidth={2} aria-hidden="true" />
    <span><strong>Exercice</strong> · rien n’est envoyé</span>
  </div>
{/if}

{#if env}
  <TutorialDialog bind:open={dialogOpen} {chapters} {env} {fresh} onplay={(id) => play(id)} onall={playAll} onreset={resetAll} />
{/if}

{#if feedbackEnabled()}<FeedbackDialog />{/if}

<div class="sr-only" aria-live="polite" data-testid={TOUR.live}>{announce}</div>

<style>
  .practice {
    position: fixed;
    right: var(--space-6);
    bottom: var(--space-4);
    z-index: 905;
    display: inline-flex;
    align-items: center;
    gap: var(--space-2);
    height: 28px;
    padding: 0 var(--space-3);
    border-radius: var(--radius-pill);
    background: var(--accent);
    color: var(--on-accent);
    font: var(--text-sm);
    box-shadow: 0 0 0 2px var(--surface-raised);
    pointer-events: none;
  }
</style>
