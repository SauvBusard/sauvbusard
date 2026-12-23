<script lang="ts">
  import { formatDate } from '../lib/ui/format';
  import type { Component } from 'svelte';
  import BookOpenIcon from '@lucide/svelte/icons/book-open';
  import CircleDotIcon from '@lucide/svelte/icons/circle-dot';
  import CopyIcon from '@lucide/svelte/icons/copy';
  import DiamondIcon from '@lucide/svelte/icons/diamond';
  import DownloadIcon from '@lucide/svelte/icons/download';
  import HexagonIcon from '@lucide/svelte/icons/hexagon';
  import ImagePlusIcon from '@lucide/svelte/icons/image-plus';
  import KeyboardIcon from '@lucide/svelte/icons/keyboard';
  import PlusIcon from '@lucide/svelte/icons/plus';
  import RefreshCwIcon from '@lucide/svelte/icons/refresh-cw';
  import SunMoonIcon from '@lucide/svelte/icons/sun-moon';
  import UserIcon from '@lucide/svelte/icons/user';
  import HistoryIcon from '@lucide/svelte/icons/clock';
  import CircleQuestionMarkIcon from '@lucide/svelte/icons/circle-question-mark';
  import GraduationCapIcon from '@lucide/svelte/icons/graduation-cap';
  import { openTutorial, startTutorial } from '../features/onboarding/bus.svelte';
  import MessageSquareWarningIcon from '@lucide/svelte/icons/message-square-warning';
  import { feedbackEnabled, openFeedback } from '../features/feedback/bus.svelte';
  import { chaptersFor, viewerOf } from '../features/onboarding/catalog';
  import { api, search, type SearchHit } from '../lib/api';
  import { isAdmin, problemMessage, session } from '../lib/session/index.svelte';
  import CommandPalette, { type PaletteGroup, type PaletteItem } from '../lib/ui/CommandPalette.svelte';
  import { toast } from '../lib/ui/toasts.svelte';
  import { fuzzyFilter } from './fuzzy';
  import type { NavContext } from './nav';
  import { canSee } from './nav';
  import { openPanel } from './panel';
  import { toggleTheme } from './prefs.svelte';
  import { navigate } from './router.svelte';
  import { ROUTES } from './routes';
  import { SHELL } from './testids';
  import type { PanelKind } from './types';

  let { open = $bindable(false), ctx, onshortcuts }: { open?: boolean; ctx: NavContext; onshortcuts: () => void } = $props();

  let query = $state('');
  let hits = $state<SearchHit[]>([]);
  let loading = $state(false);
  let timer: ReturnType<typeof setTimeout> | null = null;
  let controller: AbortController | null = null;

  const canSearch = $derived(session.status === 'authenticated' && !session.gate);
  const KIND_ICON: Record<SearchHit['kind'], Component> = { observation: CircleDotIcon, nest: DiamondIcon, user: UserIcon, sector: HexagonIcon };
  const humanDates = (text: string) => text.replace(/\b\d{4}-\d{2}-\d{2}\b/g, (d) => formatDate(d));

  const KIND_LABEL: Record<SearchHit['kind'], string> = { observation: 'Observation', nest: 'Nid', user: 'Utilisateur', sector: 'Secteur' };

  $effect(() => {
    if (!open) {
      query = '';
      hits = [];
    }
  });

  $effect(() => {
    const q = query.trim();
    if (timer) clearTimeout(timer);
    controller?.abort();
    if (!canSearch || q.length < 2) {
      hits = [];
      loading = false;
      return;
    }
    loading = true;
    timer = setTimeout(async () => {
      controller = new AbortController();
      try {
        hits = (await search(q, controller.signal)).items;
      } catch (e) {
        if (!(e instanceof DOMException && e.name === 'AbortError')) hits = [];
      } finally {
        loading = false;
      }
    }, 200);
  });

  function recents(): { kind: PanelKind; id: string; label: string }[] {
    try {
      return JSON.parse(localStorage.getItem('sb.u.recent') ?? '[]').slice(0, 10);
    } catch {
      return [];
    }
  }

  function openHit(hit: SearchHit, mode: 'open' | 'panel') {
    if (hit.kind === 'sector') {
      navigate(`/nids?secteur=${encodeURIComponent(hit.id)}`);
      return;
    }
    const kind = hit.kind as PanelKind;
    if (mode === 'open') {
      const base = { observation: '/observations/', nest: '/nids/', user: '/utilisateurs/', media: '/medias?media=' }[kind];
      if (kind === 'observation' || kind === 'nest') {
        if (!['/carte', '/observations', '/nids'].includes(ctx.path)) navigate(kind === 'nest' ? '/nids' : '/carte');
        openPanel({ kind, id: hit.id });
      } else navigate(`${base}${hit.id}`);
    } else openPanel({ kind, id: hit.id });
  }

  const destinations = $derived(
    ROUTES.filter((r) => r.nav && canSee(r, ctx)).map((r) => ({
      label: `${r.nav!.group === 'admin' ? 'Administration › ' : r.nav!.group === 'analysis' ? 'Analyse › ' : ''}${r.nav!.label ?? (r.title as string)}`,
      path: r.path,
      icon: r.nav!.icon,
      shortcut: r.nav!.goKey ? `g ${r.nav!.goKey}` : undefined,
    })),
  );

  function copyLink() {
    void navigator.clipboard?.writeText(window.location.href).then(
      () => toast('Lien de la vue copié.', { tone: 'success' }),
      () => toast('Impossible de copier le lien.', { tone: 'error' }),
    );
  }

  function refreshSnapshot() {
    void api('/admin/snapshot/refresh', { method: 'POST' }).then(
      () => toast('Actualisation des données lancée.', { tone: 'success' }),
      (e) => toast(problemMessage(e), { tone: 'error' }),
    );
  }

  const actions = $derived(
    [
      canSearch && { id: 'new_observation', label: 'Nouvelle observation', icon: PlusIcon, shortcut: 'n', run: () => navigate('/observations/nouvelle') },
      canSearch && { id: 'new_nest', label: 'Nouveau nid', icon: PlusIcon, run: () => navigate('/nids/nouveau') },
      canSearch && { id: 'import_photos', label: 'Importer des photos', icon: ImagePlusIcon, run: () => navigate('/medias?importer=1') },
      canSearch && { id: 'export_csv', label: 'Exporter la vue en CSV', icon: DownloadIcon, run: () => window.dispatchEvent(new CustomEvent('sb:export-csv')) },
      canSearch && isAdmin() && { id: 'refresh_snapshot', label: 'Actualiser les données', icon: RefreshCwIcon, run: refreshSnapshot },
      { id: 'copy_link', label: 'Copier le lien de la vue', icon: CopyIcon, run: copyLink },
      { id: 'toggle_theme', label: 'Basculer le thème', icon: SunMoonIcon, run: toggleTheme },
      { id: 'shortcuts', label: 'Afficher les raccourcis', icon: KeyboardIcon, shortcut: '?', run: onshortcuts },
      session.me && { id: 'help', label: 'Aide et tutoriels', icon: CircleQuestionMarkIcon, shortcut: 'h', run: openTutorial },
      session.me && { id: 'glossary', label: 'Glossaire', icon: BookOpenIcon, run: () => navigate('/glossaire') },
      session.me && feedbackEnabled() && { id: 'feedback', label: 'Signaler un problème ou donner un avis', icon: MessageSquareWarningIcon, run: openFeedback },
      ...chaptersFor(viewerOf(session.me, !!session.gate)).map((c) => ({ id: `tour_${c.id}`, label: `Tutoriel : ${c.title}`, icon: GraduationCapIcon, run: () => startTutorial(c.id) })),
    ].filter(Boolean) as { id: string; label: string; icon: Component; shortcut?: string; run: () => void }[],
  );

  const groups = $derived.by<PaletteGroup[]>(() => {
    const q = query.trim();
    let n = 0;
    const nav: PaletteItem[] = fuzzyFilter(q, destinations, (d) => d.label).map((d) => ({
      id: `nav:${d.path}`,
      label: d.label,
      icon: d.icon,
      shortcut: d.shortcut,
      testid: SHELL.paletteItem(n++),
      onselect: () => navigate(d.path),
    }));
    const results: PaletteItem[] = hits.map((hit, i) => ({
      id: `hit:${hit.kind}:${hit.id}`,
      label: `${KIND_LABEL[hit.kind]} · ${hit.label}`,
      hint: hit.sublabel ? humanDates(hit.sublabel) : undefined,
      icon: KIND_ICON[hit.kind],
      testid: SHELL.paletteResult(i),
      onselect: (mode) => openHit(hit, mode),
    }));
    const acts: PaletteItem[] = fuzzyFilter(q, actions, (a) => a.label).map((a) => ({
      id: `act:${a.id}`,
      label: a.label,
      icon: a.icon,
      shortcut: a.shortcut,
      testid: SHELL.paletteAction(a.id),
      onselect: () => a.run(),
    }));
    const recent: PaletteItem[] = q
      ? []
      : (canSearch ? recents() : []).map((r) => ({
          id: `recent:${r.kind}:${r.id}`,
          label: r.label,
          icon: HistoryIcon,
          onselect: (mode) => openHit({ kind: r.kind as SearchHit['kind'], id: r.id, label: r.label, sublabel: null }, mode),
        }));
    return [
      { id: 'results', label: 'Résultats', items: results },
      { id: 'nav', label: 'Aller à', items: q ? nav : nav.slice(0, 8) },
      { id: 'actions', label: 'Actions', items: acts },
      { id: 'recent', label: 'Récents', items: recent },
    ];
  });

  const status = $derived(
    loading ? 'Recherche…' : `${groups.reduce((s, g) => s + g.items.length, 0)} résultat${groups.reduce((s, g) => s + g.items.length, 0) > 1 ? 's' : ''}`,
  );
</script>

<CommandPalette bind:open bind:query {groups} {loading} {status} />
