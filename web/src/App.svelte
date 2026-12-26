<script lang="ts">
  import { onMount, tick, type Component } from 'svelte';
  import { focusLostWithPage, whenHeading } from './app/focus';
  import { documentTitle, safeNext } from './app/match';
  import { layout } from './app/layout.svelte';
  import type { NavContext } from './app/nav';
  import { goTargets, requiredGrade } from './app/nav';
  import Forbidden from './app/Forbidden.svelte';
  import NotFound from './app/NotFound.svelte';
  import Palette from './app/Palette.svelte';
  import { closePanel, panel, syncPanelFromUrl } from './app/panel';
  import { applyPrefs, prefs } from './app/prefs.svelte';
  import { href, installRouter, navigate, router } from './app/router.svelte';
  import { ROUTES } from './app/routes';
  import RouteView from './app/RouteView.svelte';
  import Shell from './app/Shell.svelte';
  import ShortcutsDialog from './app/ShortcutsDialog.svelte';
  import StateScreen from './app/StateScreen.svelte';
  import type { Crumb, RouteDef } from './app/types';
  import ConsentGate from './features/auth/gates/ConsentGate.svelte';
  import DeletionGate from './features/auth/gates/DeletionGate.svelte';
  import MfaRequiredGate from './features/auth/gates/MfaRequiredGate.svelte';
  import NarrowGate from './features/auth/gates/NarrowGate.svelte';
  import TermsGate from './features/auth/gates/TermsGate.svelte';
  import { manager, session } from './lib/session/index.svelte';
  import { gradeAtLeast } from './lib/session/grades';
  import { matchPath, compile } from './app/match';
  import { isTypingTarget, matchesCombo } from './lib/ui/keys';
  import Toaster from './lib/ui/Toaster.svelte';
  import BookmarkIcon from '@lucide/svelte/icons/bookmark';
  import { api } from './lib/api';
  import { useQuery } from './lib/data';
  import { loadViews, pinnedViews, viewHref } from './lib/table/views.svelte';
  import { crumbFor } from './app/pagemeta.svelte';
  import { openTutorial } from './features/onboarding/bus.svelte';

  applyPrefs();

  let paletteOpen = $state(false);
  let shortcutsOpen = $state(false);
  let narrowContinue = $state(false);
  let shell = $state<ReturnType<typeof Shell>>();
  let announce = $state('');
  let firstRender = true;
  let Onboarding = $state<Component | null>(null);

  $effect(() => {
    if (session.status === 'authenticated' && !Onboarding) void import('./features/onboarding/Host.svelte').then((m) => (Onboarding = m.default));
  });

  const match = $derived(router.match);
  const def = $derived<RouteDef | null>(match?.def ?? null);
  const params = $derived(match?.params ?? {});
  const baseCrumbs = $derived<Crumb[]>(def ? (typeof def.crumbs === 'function' ? def.crumbs(params) : def.crumbs) : []);
  const crumbs = $derived.by<Crumb[]>(() => {
    const tail = crumbFor(router.path);
    if (!tail || baseCrumbs.length === 0) return baseCrumbs;
    return [...baseCrumbs.slice(0, -1), { ...baseCrumbs[baseCrumbs.length - 1]!, label: tail }];
  });
  const member = $derived(session.status === 'authenticated' && !session.gate);
  const trash = useQuery(
    () => (member ? 'trash:me' : null),
    (signal) => api<{ items: unknown[]; next_cursor?: string | null }>('/me/trash', { query: { limit: 100 }, signal }),
  );
  $effect(() => {
    if (member && session.me?.id) void loadViews();
  });
  const title = $derived(def ? (typeof def.title === 'function' ? def.title(params) : def.title) : 'Introuvable');
  const ctx = $derived<NavContext>({
    me: session.me,
    blocked: !!session.gate,
    path: router.path,
    search: router.search,
    href,
    counts: {
      approvals: session.me?.pending_approvals ?? null,
      reports: session.me?.open_reports ?? null,
      trash: trash.data ? trash.data.items.length : null,
    },
    views: pinnedViews().map((v) => ({ id: v.id, label: v.name, target: viewHref(v), icon: BookmarkIcon })),
  });

  type View =
    | { kind: 'wait' }
    | { kind: 'redirect'; to: string }
    | { kind: 'bare' }
    | { kind: 'home' }
    | { kind: 'gate'; gate: 'consent' | 'terms' | 'deletion' }
    | { kind: 'shell'; content: 'page' | 'pending' | 'rejected' | 'mfa' | 'forbidden' | 'grade' | 'narrow' | 'notfound' | 'wait' };

  const view = $derived.by<View>(() => {
    if (!def || !match) return { kind: 'shell', content: 'notfound' };
    if (def.redirect) return { kind: 'redirect', to: typeof def.redirect === 'function' ? def.redirect(params, new URLSearchParams(router.search)) : def.redirect };
    const authed = session.status === 'authenticated';
    if (def.layout === 'home') {
      if (authed && !session.gate) return { kind: 'redirect', to: '/carte' };
      return session.status === 'unknown' ? { kind: 'wait' } : { kind: 'home' };
    }
    if (def.layout === 'bare') {
      if (authed && router.path === '/connexion') {
        return { kind: 'redirect', to: safeNext(new URLSearchParams(router.search).get('suite')) };
      }
      return { kind: 'bare' };
    }
    if (def.access !== 'public') {
      if (session.status === 'unknown') return { kind: 'shell', content: 'wait' };
      if (!authed) {
        const reason = session.signedOutReason === 'expired' ? '&raison=expiree' : session.signedOutReason === 'grade_refused' ? '&raison=grade' : '';
        return { kind: 'redirect', to: `/connexion?suite=${encodeURIComponent(`${router.path}${router.search}`)}${reason}` };
      }
      const gate = session.gate;
      if (gate === 'consent' || gate === 'terms' || gate === 'deletion') return { kind: 'gate', gate };
      if ((gate === 'pending' || gate === 'rejected') && !def.allowWhenBlocked) return { kind: 'shell', content: gate };
      if (!gradeAtLeast(session.me, requiredGrade(def))) return { kind: 'shell', content: requiredGrade(def) === 'admin' ? 'forbidden' : 'grade' };
      if (def.access === 'admin' && !session.me!.mfa_session) return { kind: 'shell', content: 'mfa' };
    }
    if (layout.phone && !def.narrowOk && !narrowContinue) return { kind: 'shell', content: 'narrow' };
    return { kind: 'shell', content: 'page' };
  });

  $effect(() => {
    if (view.kind === 'redirect') navigate(view.to, { replace: true });
  });

  $effect(() => {
    void router.path;
    narrowContinue = false;
    syncPanelFromUrl();
  });

  $effect(() => {
    void router.search;
    syncPanelFromUrl();
  });

  $effect(() => {
    document.title = documentTitle(title, crumbs);
  });

  let cancelHeading: (() => void) | null = null;

  const mainHeading = () => document.querySelector<HTMLElement>('main h1, #contenu h1');

  async function onPageReady() {
    if (firstRender) {
      firstRender = false;
      return;
    }
    cancelHeading?.();
    const path = router.path;
    const before = document.activeElement;
    announce = title;
    await tick();
    const wait = whenHeading<HTMLElement>({
      find: mainHeading,
      watch: (notify) => {
        const observer = new MutationObserver(notify);
        observer.observe(document.body, { childList: true, subtree: true });
        return () => observer.disconnect();
      },
      later: (fn, ms) => {
        const t = setTimeout(fn, ms);
        return () => clearTimeout(t);
      },
    });
    cancelHeading = wait.cancel;
    const h1 = await wait.promise;
    if (!h1 || path !== router.path) return;
    const region = h1.closest('main, #contenu');
    if (!focusLostWithPage(document.activeElement, document.body, (node) => node === before && !!region?.contains(node))) return;
    if (!h1.hasAttribute('tabindex')) h1.setAttribute('tabindex', '-1');
    h1.focus({ preventScroll: true });
  }

  $effect(() => {
    if (view.kind === 'bare' || view.kind === 'gate' || view.kind === 'home') void onPageReady();
  });

  const NEW_FROM: Record<string, string> = { '/carte': '/observations/nouvelle', '/observations': '/observations/nouvelle', '/nids': '/nids/nouveau' };

  const compiled = compile(ROUTES);

  function canOpen(path: string): boolean {
    const target = matchPath(compiled, path)?.def;
    return !!target && gradeAtLeast(session.me, requiredGrade(target));
  }

  let pendingG = false;
  let gTimer: ReturnType<typeof setTimeout> | null = null;

  function onkeydown(e: KeyboardEvent) {
    if (matchesCombo(e, 'Mod+K')) {
      e.preventDefault();
      paletteOpen = !paletteOpen;
      return;
    }
    if (e.defaultPrevented || e.ctrlKey || e.metaKey || e.altKey) return;
    if (document.querySelector('dialog[open]')) return;
    if (e.key === 'Escape') {
      if (panel.target) {
        e.preventDefault();
        closePanel();
      }
      return;
    }
    if (!prefs.shortcuts || isTypingTarget(e.target)) return;
    if (pendingG) {
      pendingG = false;
      if (gTimer) clearTimeout(gTimer);
      const target = goTargets(ROUTES, ctx).get(e.key.toLowerCase());
      if (target) {
        e.preventDefault();
        navigate(target);
      }
      return;
    }
    if (e.key === 'g') {
      pendingG = true;
      gTimer = setTimeout(() => (pendingG = false), 1500);
    } else if (e.key === '?') {
      e.preventDefault();
      shortcutsOpen = true;
    } else if (e.key === 'h' && session.me && view.kind === 'shell') {
      e.preventDefault();
      openTutorial();
    } else if (e.key === '[' && view.kind === 'shell') {
      e.preventDefault();
      shell?.toggleSidebar();
    } else if (e.key === 'n' && member && view.kind === 'shell' && NEW_FROM[router.path] && canOpen(NEW_FROM[router.path]!)) {
      e.preventDefault();
      navigate(NEW_FROM[router.path]!);
    }
  }

  onMount(() => {
    const uninstall = installRouter();
    void manager.resume();
    const onVisible = () => {
      if (document.visibilityState === 'visible' && session.status === 'authenticated') void manager.reloadMe();
    };
    document.addEventListener('visibilitychange', onVisible);
    return () => {
      uninstall();
      document.removeEventListener('visibilitychange', onVisible);
    };
  });
</script>

<svelte:window {onkeydown} />

{#if view.kind === 'bare' && match}
  <RouteView {match} padded={false} />
{:else if view.kind === 'home' && match}
  <RouteView {match} padded={false} />
{:else if view.kind === 'gate'}
  {#if view.gate === 'consent'}<ConsentGate />{:else if view.gate === 'terms'}<TermsGate />{:else}<DeletionGate />{/if}
{:else if view.kind === 'shell'}
  <Shell bind:this={shell} {ctx} {crumbs} onpalette={() => (paletteOpen = true)} onshortcuts={() => (shortcutsOpen = true)}>
    {#if view.content === 'page' && match}
      <RouteView {match} onready={onPageReady} />
    {:else if view.content === 'pending'}
      <StateScreen>{#await import('./features/auth/gates/PendingGate.svelte') then { default: PendingGate }}<PendingGate />{/await}</StateScreen>
    {:else if view.content === 'rejected'}
      <StateScreen>{#await import('./features/auth/gates/RejectedGate.svelte') then { default: RejectedGate }}<RejectedGate />{/await}</StateScreen>
    {:else if view.content === 'mfa'}
      <StateScreen><MfaRequiredGate /></StateScreen>
    {:else if view.content === 'forbidden'}
      <StateScreen><Forbidden /></StateScreen>
    {:else if view.content === 'grade' && def && session.me}
      <StateScreen>{#await import('./app/GradeInsufficient.svelte') then { default: GradeInsufficient }}<GradeInsufficient required={requiredGrade(def)} current={session.me.role} />{/await}</StateScreen>
    {:else if view.content === 'narrow'}
      <StateScreen><NarrowGate oncontinue={() => (narrowContinue = true)} /></StateScreen>
    {:else if view.content === 'notfound'}
      <StateScreen><NotFound /></StateScreen>
    {/if}
  </Shell>
{/if}

<Palette bind:open={paletteOpen} {ctx} onshortcuts={() => (shortcutsOpen = true)} />
<ShortcutsDialog bind:open={shortcutsOpen} />
<Toaster />
{#if Onboarding && session.status === 'authenticated'}<Onboarding />{/if}
<div class="sr-only" role="status" aria-live="polite">{announce}</div>
