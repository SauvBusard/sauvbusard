<script lang="ts">
  import CrosshairIcon from '@lucide/svelte/icons/crosshair';
  import DownloadIcon from '@lucide/svelte/icons/image-down';
  import LayersIcon from '@lucide/svelte/icons/layers';
  import ListIcon from '@lucide/svelte/icons/list';
  import MapIcon from '@lucide/svelte/icons/map';
  import MinusIcon from '@lucide/svelte/icons/minus';
  import PlusIcon from '@lucide/svelte/icons/plus';
  import ColumnsIcon from '@lucide/svelte/icons/columns-2';
  import RowsIcon from '@lucide/svelte/icons/rows-2';
  import ScrollTextIcon from '@lucide/svelte/icons/scroll-text';
  import { onMount, untrack } from 'svelte';
  import { openPanel, panel } from '../../app/panel';
  import { prefs } from '../../app/prefs.svelte';
  import { layout } from '../../app/layout.svelte';
  import { router } from '../../app/router.svelte';
  import { isTypingTarget } from '../../lib/ui/keys';
  import { mutate, useQuery } from '../../lib/data';
  import { toCsv } from '../../lib/export/csv';
  import { downloadText } from '../../lib/export/download';
  import { MapLegend, MapView, parseView, formatView, POINT_BUDGET } from '../../lib/map';
  import { NEST_STATUS_NAMES, SPECIES_NAMES } from '../../lib/map/labels';
  import type { Basemap, MapLayerId, MapView as View } from '../../lib/map/types';
  import { setParams } from '../../lib/url';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import ConfirmDialog from '../../lib/ui/ConfirmDialog.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import Popover from '../../lib/ui/Popover.svelte';
  import SplitPane from '../../lib/ui/SplitPane.svelte';
  import Tabs from '../../lib/ui/Tabs.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { formatDate, formatInt } from '../../lib/ui/format';
  import { session } from '../../lib/session/index.svelte';
  import ActionBar from './ActionBar.svelte';
  import { columnsFor, csvName, csvRows, defaultSort, formatSort, nextSort, parseSort, sortRows } from './columns';
  import FilterBar from './FilterBar.svelte';
  import { applyFilters, describeFilters, filterParams, isEmpty, parseFilters, type Filters } from './filters';
  import { loadAll, loadSectors, type Loaded } from './load';
  import { rowLabel, toEntity, type Actor, type Kind, type WsRow } from './model';
  import { clearSelection, selection, setHover, setSelection, toggleSelection } from './selection';
  import { TID } from './testids';
  import TransitionDialog from './TransitionDialog.svelte';
  import WorkspaceTable from './WorkspaceTable.svelte';

  let { mode }: { mode: 'map' | 'observations' | 'nests' } = $props();

  const DEFAULT_RATIO = $derived(mode === 'map' ? 0.5 : 0.4);
  const ROW_HEIGHT = { compact: 28, standard: 32, comfortable: 40 } as const;

  const params = $derived(new URLSearchParams(router.search));
  const filters = $derived(parseFilters(params));
  const kind = $derived<Kind>(mode === 'observations' ? 'observation' : mode === 'nests' ? 'nest' : params.get('liste') === 'nids' ? 'nest' : 'observation');
  const basemap = $derived<Basemap>(params.get('fond') === 'ortho' ? 'ortho' : 'plan');
  const defaultLayers = $derived<MapLayerId[]>(mode === 'observations' ? ['obs', 'mailles'] : mode === 'nests' ? ['nids', 'mailles'] : ['obs', 'nids', 'mailles']);
  const layerIds = $derived.by<MapLayerId[]>(() => {
    const text = params.get('couches');
    if (!text) return defaultLayers;
    const allowed = ['obs', 'nids', 'secteurs', 'mailles', 'densite'];
    return text.split(',').filter((c): c is MapLayerId => allowed.includes(c));
  });
  const layers = $derived(new Set<MapLayerId>(layerIds));
  const boundsFilter = $derived(params.get('emprise') === '1');
  const partage = $derived(params.get('partage'));
  const split = $derived<{ mode: 'both' | 'map' | 'table'; ratio: number }>(
    partage === 'carte' ? { mode: 'map', ratio: DEFAULT_RATIO } : partage === 'tableau' ? { mode: 'table', ratio: DEFAULT_RATIO } : { mode: 'both', ratio: Math.min(0.8, Math.max(0.2, Number(partage) || DEFAULT_RATIO)) },
  );
  const columns = $derived(columnsFor(kind));
  const sort = $derived.by(() => {
    const parsed = parseSort(params.get('tri'), columns);
    return parsed.length ? parsed : defaultSort(kind);
  });

  const needObs = $derived(mode !== 'nests');
  const needNests = $derived(mode !== 'observations');
  const obsQuery = useQuery<Loaded>(
    () => (needObs ? 'observations:workspace' : null),
    (signal) => loadAll('observation', signal),
  );
  const nestQuery = useQuery<Loaded>(
    () => (needNests ? 'nests:workspace' : null),
    (signal) => loadAll('nest', signal),
  );
  const sectorQuery = useQuery(
    () => 'sectors:workspace',
    (signal) => loadSectors(signal),
  );

  const sectors = $derived((sectorQuery.data?.features ?? []).filter((f) => f.id && f.properties?.name).map((f) => ({ id: String(f.id), name: f.properties.name as string })));
  const sectorName = (id: string) => sectors.find((s) => s.id === id)?.name ?? 'Secteur';
  const me = $derived(session.me);
  const who = $derived<Actor>({ id: me?.id ?? '', role: me?.role ?? 'observer', sectors: me?.coordinator_sector_ids ?? [] });

  let bounds = $state<[number, number, number, number] | null>(null);
  const ctx = $derived({ userId: me?.id ?? null, bounds: null as [number, number, number, number] | null });
  const obsRows = $derived(obsQuery.data?.rows ?? []);
  const nestRows = $derived(nestQuery.data?.rows ?? []);
  const mapRows = $derived([...applyFilters(obsRows, filters, ctx), ...applyFilters(nestRows, filters, ctx)]);
  const entities = $derived(mapRows.map(toEntity));
  const activeRows = $derived(kind === 'observation' ? obsRows : nestRows);
  const filtered = $derived(applyFilters(activeRows, filters, { ...ctx, bounds: boundsFilter ? bounds : null }));
  const tableRows = $derived(sortRows(filtered, sort, columns));
  const rowByKey = $derived(new Map([...obsRows, ...nestRows].map((r) => [r.key, r])));
  const seasons = $derived([...new Set(activeRows.map((r) => r.year).filter(Boolean))].sort((a, b) => b - a).map(String));
  const activeQuery = $derived(kind === 'observation' ? obsQuery : nestQuery);
  const loading = $derived((needObs && obsQuery.loading && !obsQuery.data) || (needNests && nestQuery.loading && !nestQuery.data));
  const failure = $derived((needObs && !obsQuery.data && obsQuery.error) || (needNests && !nestQuery.data && nestQuery.error) || null);
  const truncated = $derived(!!(obsQuery.data?.truncated || nestQuery.data?.truncated));
  const noun = $derived(kind === 'nest' ? ['nid', 'nids'] : ['observation', 'observations']);

  const selectedKeys = $derived(selection.ids);
  const selectedSet = $derived(new Set(selection.ids));
  const selectedRows = $derived(selection.ids.map((k) => rowByKey.get(k)).filter((r): r is WsRow => !!r && r.kind === kind));

  let initialView = $state<View | null>(null);
  let fitRequest = $state<{ n: number; keys: string[] | null } | null>(null);
  let fitN = 0;
  let scrollRequest = $state<{ key: string; n: number } | null>(null);
  let scrollN = 0;
  let hoverSource: 'map' | 'table' = 'table';
  let cursorKey = $state<string | null>(null);
  let lastChecked: string | null = null;
  let textInput = $state<HTMLInputElement>();
  let mapView = $state<ReturnType<typeof MapView>>();
  let layersOpen = $state(false);
  let legendOpen = $state(false);
  let trashOpen = $state(false);
  let transitionOpen = $state(false);
  let transitionOptions = $state<string[]>([]);

  const rowHeight = $derived(ROW_HEIGHT[prefs.density]);
  const vertical = $derived(layout.compact);

  function change(next: Record<string, string | null>, mode: 'push' | 'replace' = 'push') {
    setParams(next, mode);
  }

  function setFilters(next: Filters) {
    change(filterParams(next));
  }

  function setKind(value: Kind) {
    if (value === kind || mode !== 'map') return;
    clearSelection();
    change({ liste: value === 'nest' ? 'nids' : null, tri: null });
  }

  function setLayer(id: MapLayerId, on: boolean) {
    const set = new Set(layerIds);
    if (on) set.add(id);
    else set.delete(id);
    const order: MapLayerId[] = ['obs', 'nids', 'secteurs', 'mailles', 'densite'];
    const list = order.filter((x) => set.has(x));
    const same = list.join(',') === defaultLayers.join(',');
    change({ couches: same ? null : list.length ? list.join(',') : 'none' });
  }

  function setSplit(next: { mode: 'both' | 'map' | 'table'; ratio?: number }, historyMode: 'push' | 'replace' = 'replace') {
    const value = next.mode === 'map' ? 'carte' : next.mode === 'table' ? 'tableau' : next.ratio !== undefined && next.ratio !== DEFAULT_RATIO ? String(next.ratio) : null;
    change({ partage: value }, historyMode);
  }

  function toggleMode(target: 'map' | 'table') {
    setSplit({ mode: split.mode === target ? 'both' : target, ratio: split.ratio });
  }

  function onsort(id: string, additive: boolean) {
    const next = nextSort(sort, id, additive);
    const def = formatSort(defaultSort(kind));
    const text = formatSort(next);
    change({ tri: text === def ? null : text ?? 'none' });
  }

  function scrollToRow(key: string) {
    scrollRequest = { key, n: ++scrollN };
  }

  function openRow(row: WsRow) {
    openPanel({ kind: row.kind, id: row.id });
  }

  function pick(keys: string[], additive: boolean) {
    if (keys.length === 0) {
      if (!additive) clearSelection();
      return;
    }
    const first = rowByKey.get(keys[0]!);
    if (!first) return;
    if (first.kind !== kind && mode === 'map') {
      clearSelection();
      change({ liste: first.kind === 'nest' ? 'nids' : null, tri: null });
    }
    if (additive) {
      for (const k of keys) toggleSelection(k);
      cursorKey = keys[0]!;
      scrollToRow(keys[0]!);
      return;
    }
    setSelection(keys);
    cursorKey = keys[0]!;
    scrollToRow(keys[0]!);
    if (keys.length === 1) openRow(first);
  }

  function rowClick(row: WsRow, ctrl: boolean) {
    cursorKey = row.key;
    if (ctrl) {
      toggleSelection(row.key);
      return;
    }
    setSelection([row.key]);
    openRow(row);
  }

  function check(row: WsRow, shift: boolean) {
    cursorKey = row.key;
    if (shift && lastChecked) {
      const a = tableRows.findIndex((r) => r.key === lastChecked);
      const b = tableRows.findIndex((r) => r.key === row.key);
      if (a >= 0 && b >= 0) {
        const [from, to] = a < b ? [a, b] : [b, a];
        setSelection([...selection.ids, ...tableRows.slice(from, to + 1).map((r) => r.key)]);
        return;
      }
    }
    toggleSelection(row.key);
    lastChecked = row.key;
  }

  function checkAll(checked: boolean) {
    const keys = new Set(tableRows.map((r) => r.key));
    setSelection(checked ? [...new Set([...selection.ids, ...keys])] : selection.ids.filter((k) => !keys.has(k)));
  }

  function box(keys: string[], additive: boolean) {
    setSelection(additive ? [...selection.ids, ...keys] : keys);
  }

  function hover(key: string | null, source: 'map' | 'table') {
    hoverSource = source;
    setHover(key);
  }

  function fit() {
    fitRequest = { n: ++fitN, keys: selectedRows.length ? selectedRows.map((r) => r.key) : null };
  }

  function onview(view: View) {
    change({ vue: formatView(view) }, 'replace');
  }

  function step(delta: number) {
    if (tableRows.length === 0) return;
    const index = cursorKey ? tableRows.findIndex((r) => r.key === cursorKey) : -1;
    const next = tableRows[Math.min(tableRows.length - 1, Math.max(0, index + delta))];
    if (!next) return;
    cursorKey = next.key;
    scrollToRow(next.key);
    if (panel.target) {
      setSelection([next.key]);
      openRow(next);
    }
  }

  function exportCsv() {
    const rows = selectedRows.length ? tableRows.filter((r) => selectedSet.has(r.key)) : tableRows;
    const { header, body } = csvRows(rows, columns);
    downloadText(toCsv(header, body), csvName(kind));
  }

  async function trash() {
    const rows = selectedRows;
    const type = kind;
    const ops = rows.map((r) => ({ op: 'delete' as const, type, id: r.id, if_match: r.updatedAt }));
    try {
      const results = await mutate(ops, { label: 'Mise à la corbeille' });
      const done = results.filter((r) => r.status === 'applied');
      const failed = results.length - done.length;
      clearSelection();
      if (failed) toast(`${failed} élément${failed > 1 ? 's' : ''} n’a pas pu être mis à la corbeille.`, { tone: 'error' });
      if (done.length) {
        toast(`${done.length} élément${done.length > 1 ? 's' : ''} mis à la corbeille.`, {
          tone: 'success',
          undo: async () => {
            await mutate(done.map((r) => ({ op: 'restore' as const, type, id: r.id })));
          },
        });
      }
    } catch {
      toast('La mise à la corbeille a échoué. Réessayez.', { tone: 'error' });
    }
  }

  function editField() {
    window.dispatchEvent(new CustomEvent('sb:batch-edit', { detail: { kind, ids: selectedRows.map((r) => r.id) } }));
  }

  async function exportPng() {
    const day = new Intl.DateTimeFormat('fr-CA', { timeZone: 'Europe/Paris' }).format(new Date());
    const description = describeFilters(filters, { species: SPECIES_NAMES, status: NEST_STATUS_NAMES, sector: sectorName });
    await mapView?.exportPng(
      { title: 'SauvBusard : carte', filters: description, count: `${formatInt(mapRows.length)} éléments`, date: formatDate(new Date()) },
      `sauvbusard-carte-${day}.png`,
    );
  }

  function labelFor(key: string): string {
    const row = rowByKey.get(key);
    return row ? rowLabel(row) : '';
  }

  let escapeHadPanel = false;

  function onkeycapture(e: KeyboardEvent) {
    if (e.key === 'Escape') escapeHadPanel = !!panel.target || !!document.querySelector('dialog[open]');
  }

  function onkey(e: KeyboardEvent) {
    if (e.key === 'Escape') {
      if (!escapeHadPanel && !panel.target && selection.ids.length && !isTypingTarget(e.target)) clearSelection();
      return;
    }
    if (e.defaultPrevented || e.ctrlKey || e.metaKey || e.altKey || isTypingTarget(e.target) || document.querySelector('dialog[open]')) return;
    const tableVisible = split.mode !== 'map';
    switch (e.key) {
      case 'f':
        fit();
        break;
      case 'm':
        toggleMode('map');
        break;
      case 't':
        toggleMode('table');
        break;
      case '/':
        textInput?.focus();
        break;
      case 'j':
        if (!tableVisible) return;
        step(1);
        break;
      case 'k':
        if (!tableVisible) return;
        step(-1);
        break;
      case '.':
        if (!panel.target || !tableVisible) return;
        step(1);
        break;
      case ',':
        if (!panel.target || !tableVisible) return;
        step(-1);
        break;
      case 'Enter': {
        const row = cursorKey ? rowByKey.get(cursorKey) : null;
        if (!row || !tableVisible || (e.target as HTMLElement).closest('button, a, [role="menuitem"]')) return;
        setSelection([row.key]);
        openRow(row);
        break;
      }
      case 'x':
        if (cursorKey) toggleSelection(cursorKey);
        break;
      case 'Delete':
        if (selectedRows.length && selectedRows.every((r) => who.role === 'admin' || r.authorId === who.id || who.role === 'coordinator')) trashOpen = true;
        break;
      default:
        return;
    }
    e.preventDefault();
  }

  function onpopstate() {
    const sel = new URLSearchParams(window.location.search).get('sel');
    setSelection(sel ? sel.split(',') : []);
  }

  function onexportevent() {
    exportCsv();
  }

  onMount(() => {
    initialView = parseView(params.get('vue'));
    const sel = params.get('sel');
    setSelection(sel ? sel.split(',') : []);
    window.addEventListener('keydown', onkeycapture, true);
    window.addEventListener('popstate', onpopstate);
    window.addEventListener('sb:export-csv', onexportevent);
    return () => {
      window.removeEventListener('keydown', onkeycapture, true);
      window.removeEventListener('popstate', onpopstate);
      window.removeEventListener('sb:export-csv', onexportevent);
      setHover(null);
    };
  });

  $effect(() => {
    const ids = selection.ids;
    untrack(() => setParams({ sel: ids.length > 0 && ids.length <= 50 ? ids.join(',') : null }, 'replace'));
  });

  $effect(() => {
    const key = selection.hoverId;
    if (key && hoverSource === 'map' && split.mode !== 'map') scrollToRow(key);
  });

  $effect(() => {
    const visible = new Set(mapRows.map((r) => r.key));
    untrack(() => {
      if (!obsQuery.data && !nestQuery.data) return;
      const kept = selection.ids.filter((k) => visible.has(k));
      if (kept.length !== selection.ids.length) setSelection(kept);
    });
  });

  let adopted = false;
  $effect(() => {
    if (adopted || rowByKey.size === 0) return;
    adopted = true;
    const t = panel.target;
    if (!t) return;
    const key = `${t.kind === 'nest' ? 'n' : 'o'}:${t.id}`;
    if (rowByKey.has(key)) {
      untrack(() => {
        if (selection.ids.length === 0) setSelection([key]);
        cursorKey = key;
        scrollToRow(key);
      });
    }
  });

  const tabs = $derived([
    { value: 'observations', label: 'Observations', count: obsQuery.data ? filtered.length && kind === 'observation' ? filtered.length : applyFilters(obsRows, filters, ctx).length : undefined },
    { value: 'nests', label: 'Nids', count: nestQuery.data ? kind === 'nest' ? filtered.length : applyFilters(nestRows, filters, ctx).length : undefined },
  ]);
  let tabValue = $state('observations');
  $effect(() => {
    tabValue = kind === 'nest' ? 'nests' : 'observations';
  });
  $effect(() => {
    const next: Kind = tabValue === 'nests' ? 'nest' : 'observation';
    if (next !== untrack(() => kind)) setKind(next);
  });
</script>

<svelte:window onkeydown={onkey} />

<div class="ws" data-testid="ws">
  <h1 class="sr-only">{mode === 'map' ? 'Carte' : mode === 'observations' ? 'Observations' : 'Nids'}</h1>
  <FilterBar {filters} {seasons} {sectors} showStatus={kind === 'nest' || mode === 'map'} onchange={setFilters} bind:textInput />

  <div class="subbar">
    {#if !failure}
      <span class="count" data-testid={TID.count} aria-live="polite">
        {#if loading}Chargement…{:else}<strong>{formatInt(tableRows.length)}</strong> {tableRows.length > 1 ? noun[1] : noun[0]}{#if tableRows.length !== activeRows.length}<span class="of">&nbsp;sur {formatInt(activeRows.length)}</span>{/if}{/if}
      </span>
    {/if}
    {#if selectedRows.length > 0}
      <span class="sep" aria-hidden="true"></span>
      <ActionBar
        rows={selectedRows}
        {kind}
        {who}
        onclear={clearSelection}
        onexport={exportCsv}
        ontrash={() => (trashOpen = true)}
        ontransition={(options) => {
          transitionOptions = options;
          transitionOpen = true;
        }}
        onedit={editField}
      />
    {/if}
    {#if selection.ids.length > 50}<span class="hint">Sélection trop longue pour l’adresse : elle n’est pas partagée.</span>{/if}
    <span class="grow"></span>
    <div class="mode" role="group" aria-label="Disposition" data-testid={TID.splitMode}>
      <IconButton icon={MapIcon} label="Carte seule" shortcut="m" size="sm" pressed={split.mode === 'map'} onclick={() => setSplit({ mode: 'map' }, 'push')} testid={TID.splitModeOption('map')} />
      <IconButton icon={vertical ? RowsIcon : ColumnsIcon} label="Carte et tableau" size="sm" pressed={split.mode === 'both'} onclick={() => setSplit({ mode: 'both', ratio: split.ratio }, 'push')} testid={TID.splitModeOption('both')} />
      <IconButton icon={ListIcon} label="Tableau seul" shortcut="t" size="sm" pressed={split.mode === 'table'} onclick={() => setSplit({ mode: 'table' }, 'push')} testid={TID.splitModeOption('table')} />
    </div>
  </div>

  {#if failure}
    <div class="state">
      <ErrorState title="Impossible de charger les données" message="Vérifiez votre connexion puis réessayez." onretry={() => void Promise.all([obsQuery.refresh(), nestQuery.refresh()])} testid={TID.error} />
    </div>
  {:else}
    {#if truncated}
      <Banner tone="warning">Seuls les {formatInt(POINT_BUDGET)} premiers éléments sont affichés. Affinez les filtres pour voir le reste.</Banner>
    {/if}
    <div class="body">
      <SplitPane
        ratio={split.mode === 'map' ? 1 : split.mode === 'table' ? 0 : split.ratio}
        min={split.mode === 'both' ? 0.2 : 0}
        max={split.mode === 'both' ? 0.8 : 1}
        orientation={vertical ? 'vertical' : 'horizontal'}
        label="Redimensionner la carte et le tableau"
        onchange={(r, final) => setSplit({ mode: 'both', ratio: r }, final ? 'replace' : 'replace')}
        testid={TID.split}
      >
        {#snippet first()}
          <div class="pane" inert={split.mode === 'table'}>
            <MapView
              bind:this={mapView}
              {entities}
              sectors={sectorQuery.data as never}
              {basemap}
              {layers}
              {selectedKeys}
              hoverKey={selection.hoverId}
              gridM={5000}
              pickKind={kind}
              view={initialView ?? parseView(params.get('vue'))}
              fit={fitRequest}
              {loading}
              {labelFor}
              {onview}
              onpick={pick}
              onhover={(k) => hover(k, 'map')}
              onbox={box}
              onbounds={(b) => (bounds = b)}
              testid={TID.map}
            />
            <div class="tools tl">
              <div class="seg" role="group" aria-label="Fond de carte">
                <button type="button" aria-pressed={basemap === 'plan'} onclick={() => change({ fond: null })} data-testid={TID.basemap.plan}>Plan</button>
                <button type="button" aria-pressed={basemap === 'ortho'} onclick={() => change({ fond: 'ortho' })} data-testid={TID.basemap.ortho}>Ortho</button>
              </div>
              <Popover bind:open={layersOpen} label="Couches" width={264}>
                {#snippet trigger({ toggle, expanded, controls })}
                  <Button size="sm" icon={LayersIcon} onclick={toggle} aria-expanded={expanded} aria-controls={controls} testid={TID.layers}>Couches</Button>
                {/snippet}
                {#snippet children()}
                  <div class="layers">
                    {#if needObs}<Checkbox label="Observations" checked={layers.has('obs')} onchange={(e) => setLayer('obs', e.currentTarget.checked)} testid={TID.layer('obs')} />{/if}
                    {#if needNests}<Checkbox label="Nids" checked={layers.has('nids')} onchange={(e) => setLayer('nids', e.currentTarget.checked)} testid={TID.layer('nids')} />{/if}
                    <Checkbox label="Positions floutées (mailles de 5 km)" checked={layers.has('mailles')} onchange={(e) => setLayer('mailles', e.currentTarget.checked)} testid={TID.layer('mailles')} />
                    <Checkbox label="Secteurs" checked={layers.has('secteurs')} onchange={(e) => setLayer('secteurs', e.currentTarget.checked)} testid={TID.layer('secteurs')} />
                    <Checkbox label="Densité" checked={layers.has('densite')} onchange={(e) => setLayer('densite', e.currentTarget.checked)} testid={TID.layer('densite')} />
                    <hr />
                    <Checkbox label="Filtrer le tableau à l’emprise de la carte" checked={boundsFilter} onchange={(e) => change({ emprise: e.currentTarget.checked ? '1' : null })} testid={TID.boundsFilter} />
                  </div>
                {/snippet}
              </Popover>
              <Popover bind:open={legendOpen} label="Légende" width={300}>
                {#snippet trigger({ toggle, expanded, controls })}
                  <Button size="sm" icon={ScrollTextIcon} onclick={toggle} aria-expanded={expanded} aria-controls={controls} testid={TID.legendToggle}>Légende</Button>
                {/snippet}
                {#snippet children()}
                  <MapLegend {layers} testid={TID.legend} />
                {/snippet}
              </Popover>
            </div>
            <div class="tools tr">
              <div class="zoom">
                <IconButton icon={PlusIcon} label="Zoom avant" shortcut="+" size="sm" tooltip="left" onclick={() => mapView?.zoomIn()} testid={TID.zoomIn} />
                <IconButton icon={MinusIcon} label="Zoom arrière" shortcut="-" size="sm" tooltip="left" onclick={() => mapView?.zoomOut()} testid={TID.zoomOut} />
                <IconButton icon={CrosshairIcon} label="Cadrer sur la sélection" shortcut="f" size="sm" tooltip="left" onclick={fit} testid={TID.fit} />
                <IconButton icon={DownloadIcon} label="Exporter PNG" size="sm" tooltip="left" onclick={exportPng} testid={TID.exportPng} />
              </div>
            </div>
          </div>
        {/snippet}
        {#snippet second()}
          <section class="pane table" inert={split.mode === 'map'} aria-label="Tableau" data-testid={TID.table}>
            {#if mode === 'map'}
              <Tabs tabs={tabs} bind:value={tabValue} label="Entité" testid="ws.tab" />
            {/if}
            {#if !loading && activeRows.length === 0 && !activeQuery.error}
              <EmptyState title={kind === 'nest' ? 'Aucun nid enregistré' : 'Aucune observation enregistrée'} text="Les éléments saisis apparaîtront ici et sur la carte." testid={TID.empty} />
            {:else if !loading && tableRows.length === 0}
              <EmptyState title={kind === 'nest' ? 'Aucun nid ne correspond aux filtres' : 'Aucune observation ne correspond aux filtres'} testid={TID.empty}>
                {#snippet action()}
                  <Button size="sm" onclick={() => setFilters({ species: [], status: [], season: '', sector: '', q: '', mine: false })}>Effacer les filtres</Button>
                {/snippet}
              </EmptyState>
            {:else}
              <div class="grid-wrap">
                <WorkspaceTable
                  rows={tableRows}
                  {columns}
                  {sort}
                  selected={selectedSet}
                  {cursorKey}
                  hoverKey={selection.hoverId}
                  {rowHeight}
                  scrollTo={scrollRequest}
                  {loading}
                  label={kind === 'nest' ? 'Nids' : 'Observations'}
                  {onsort}
                  onrow={rowClick}
                  oncheck={check}
                  oncheckall={checkAll}
                  onhover={(k) => hover(k, 'table')}
                />
              </div>
            {/if}
          </section>
        {/snippet}
      </SplitPane>
    </div>
  {/if}
</div>

<ConfirmDialog
  bind:open={trashOpen}
  title="Mettre à la corbeille"
  message={`${selectedRows.length} élément${selectedRows.length > 1 ? 's' : ''} ${selectedRows.length > 1 ? 'seront déplacés' : 'sera déplacé'} dans la corbeille. Vous pourrez les restaurer.`}
  confirmLabel="Mettre à la corbeille"
  danger
  onconfirm={trash}
/>
<TransitionDialog bind:open={transitionOpen} rows={selectedRows} options={transitionOptions} />

<style>
  .ws {
    display: flex;
    flex-direction: column;
    height: calc(100dvh - var(--topbar-height));
    margin: calc(-1 * var(--space-6)) calc(-1 * var(--gutter)) calc(-1 * var(--space-12));
    min-width: 0;
    background: var(--canvas);
  }
  .subbar {
    display: flex;
    align-items: center;
    gap: var(--space-3);
    flex-wrap: wrap;
    row-gap: var(--space-1);
    min-height: 40px;
    padding: 4px var(--space-3);
    border-bottom: 1px solid var(--border);
    background: var(--surface);
  }
  .count {
    font: var(--text-md);
    color: var(--text);
    white-space: nowrap;
  }
  .count .of {
    color: var(--text-muted);
  }
  .sep {
    width: 1px;
    height: 16px;
    background: var(--border);
  }
  .hint {
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .grow {
    flex: 1;
  }
  .mode {
    display: inline-flex;
    gap: 2px;
    padding: 2px;
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    background: var(--surface-muted);
  }
  .body {
    flex: 1;
    min-height: 0;
  }
  .pane {
    position: relative;
    width: 100%;
    height: 100%;
    min-width: 0;
    min-height: 0;
  }
  .table {
    display: flex;
    flex-direction: column;
    background: var(--surface);
  }
  .grid-wrap {
    flex: 1;
    min-height: 0;
  }
  .state {
    padding: var(--space-8) var(--gutter);
  }
  .tools {
    position: absolute;
    z-index: 3;
    display: flex;
    gap: var(--space-2);
    align-items: flex-start;
  }
  .tl {
    top: var(--space-3);
    left: var(--space-3);
    flex-wrap: wrap;
    max-width: calc(100% - 64px);
  }
  .tr {
    top: var(--space-3);
    right: var(--space-3);
    flex-direction: column;
    align-items: flex-end;
  }
  .zoom {
    display: grid;
    gap: 2px;
    padding: 2px;
    border: 1px solid var(--control-border);
    border-radius: var(--radius-control);
    background: var(--surface);
    box-shadow: var(--shadow-1);
  }
  .seg {
    display: inline-flex;
    height: var(--control-h-sm);
    border: 1px solid var(--control-border);
    border-radius: var(--radius-control);
    background: var(--surface);
    box-shadow: var(--shadow-1);
    overflow: hidden;
  }
  .seg button {
    padding: 0 var(--space-3);
    border: 0;
    background: transparent;
    color: var(--text);
    font: var(--text-sm);
    font-weight: 500;
    cursor: pointer;
  }
  .seg button + button {
    border-left: 1px solid var(--control-border);
  }
  .seg button[aria-pressed='true'] {
    background: var(--primary-fill);
    color: var(--on-primary);
  }
  .seg button:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: -2px;
  }
  .layers {
    display: grid;
    gap: var(--space-2);
    padding: var(--space-2);
  }
  .layers hr {
    width: 100%;
    margin: 0;
    border: 0;
    border-top: 1px solid var(--border);
  }
  .tools :global(.btn.secondary) {
    box-shadow: var(--shadow-1);
  }
</style>
