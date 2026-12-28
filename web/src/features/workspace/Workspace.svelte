<script lang="ts">
  import CrosshairIcon from '@lucide/svelte/icons/crosshair';
  import DownloadIcon from '@lucide/svelte/icons/image-down';
  import LayersIcon from '@lucide/svelte/icons/layers';
  import ListIcon from '@lucide/svelte/icons/list';
  import MapIcon from '@lucide/svelte/icons/map';
  import MinusIcon from '@lucide/svelte/icons/minus';
  import PlusIcon from '@lucide/svelte/icons/plus';
  import RefreshCwIcon from '@lucide/svelte/icons/refresh-cw';
  import ColumnsIcon from '@lucide/svelte/icons/columns-2';
  import RowsIcon from '@lucide/svelte/icons/rows-2';
  import ScrollTextIcon from '@lucide/svelte/icons/scroll-text';
  import XIcon from '@lucide/svelte/icons/x';
  import { onMount, tick, untrack } from 'svelte';
  import { openPanel, panel } from '../../app/panel';
  import { layout } from '../../app/layout.svelte';
  import { href, router } from '../../app/router.svelte';
  import { isTypingTarget } from '../../lib/ui/keys';
  import { invalidate, queryKey, useQuery } from '../../lib/data';
  import { MapLegend, MapView, parseView, formatView, POINT_BUDGET, inBounds } from '../../lib/map';
  import type { Basemap, MapLayerId, MapView as View } from '../../lib/map/types';
  import { viewerOf } from '../../lib/table/access';
  import ActionBar from '../../lib/table/ActionBar.svelte';
  import NationalExport from '../../lib/export/NationalExport.svelte';
  import FilterBar from '../../lib/table/FilterBar.svelte';
  import type { BulkRow } from '../../lib/table/bulk';
  import { exportFileName } from '../../lib/export/filename';
  import { exportFilterParts, filtersToApiQuery } from '../../lib/table/filters';
  import { filterRows } from '../../lib/table/model';
  import { fullReference, loadFullReference } from '../../lib/table/reference.svelte';
  import SavedViewMenu from '../../lib/table/SavedViewMenu.svelte';
  import { setParams } from '../../lib/url';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import Popover from '../../lib/ui/Popover.svelte';
  import SplitPane from '../../lib/ui/SplitPane.svelte';
  import Tabs from '../../lib/ui/Tabs.svelte';
  import { formatDate, formatInt } from '../../lib/ui/format';
  import { session } from '../../lib/session/index.svelte';
  import NestList from '../nests/NestList.svelte';
  import { nestColumns } from '../nests/columns';
  import type { NestRow } from '../nests/types';
  import { buildObservationColumns } from '../observations/columns';
  import ObservationList from '../observations/ObservationList.svelte';
  import type { ObsRow } from '../observations/types';
  import { loadNests, loadObservations, loadSectors, type Loaded } from './load';
  import { describeFilters, listEntity, nestEntity, nestLabel, observationEntity, observationLabel, parseKey, rowKey, type Kind } from './model';
  import { clearSelection, selection, setHover, setSelection, toggleSelection } from './selection';
  import { TID } from './testids';

  let { mode }: { mode: 'map' | 'observations' | 'nests' } = $props();

  const DEFAULT_RATIO = $derived(mode === 'map' ? 0.5 : 0.4);

  const params = $derived(new URLSearchParams(router.search));
  const kind = $derived<Kind>(mode === 'observations' ? 'observation' : mode === 'nests' ? 'nest' : params.get('liste') === 'nids' ? 'nest' : 'observation');
  const basemap = $derived<Basemap>(params.get('fond') === 'ortho' ? 'ortho' : 'plan');
  const defaultLayers = $derived<MapLayerId[]>(mode === 'observations' ? ['obs'] : mode === 'nests' ? ['nids'] : ['obs', 'nids']);
  const layerIds = $derived.by<MapLayerId[]>(() => {
    const text = params.get('couches');
    if (!text) return defaultLayers;
    const allowed = ['obs', 'nids', 'secteurs', 'densite'];
    return text.split(',').filter((c): c is MapLayerId => allowed.includes(c));
  });
  const layers = $derived(new Set<MapLayerId>(layerIds));
  const boundsFilter = $derived(params.get('emprise') === '1');
  const PANEL_MAP_MAX = 0.35;
  const partage = $derived(params.get('partage'));
  const split = $derived<{ mode: 'both' | 'map' | 'table'; ratio: number }>(
    partage === 'carte' ? { mode: 'map', ratio: DEFAULT_RATIO } : partage === 'tableau' ? { mode: 'table', ratio: DEFAULT_RATIO } : { mode: 'both', ratio: Math.min(0.8, Math.max(0.2, Number(partage) || DEFAULT_RATIO)) },
  );

  const needObs = $derived(mode !== 'nests');
  const needNests = $derived(mode !== 'observations');
  const text = $derived(params.get('q') ?? '');
  const viewer = $derived(viewerOf(session.me));
  const obsColumns = buildObservationColumns(() => viewer);
  const nestCols = nestColumns(() => viewer);

  const obsQuery = useQuery<Loaded<ObsRow>>(
    () => (needObs ? queryKey('observations', { ...filtersToApiQuery('observations', params), scope: 'map' }) : null),
    (signal) => loadObservations(filtersToApiQuery('observations', params), signal),
    { keepPrevious: true },
  );
  const nestQuery = useQuery<Loaded<NestRow>>(
    () => (needNests ? queryKey('nests', { ...filtersToApiQuery('nests', params), scope: 'map' }) : null),
    (signal) => loadNests(filtersToApiQuery('nests', params), signal),
    { keepPrevious: true },
  );
  const sectorQuery = useQuery(
    () => 'sectors:workspace',
    (signal) => loadSectors(signal),
  );

  let bounds = $state<[number, number, number, number] | null>(null);
  const obsRows = $derived(filterRows(obsQuery.data?.rows ?? [], obsColumns, obsColumns.map((c) => c.key), text));
  const nestRows = $derived(filterRows(nestQuery.data?.rows ?? [], nestCols, nestCols.map((c) => c.key), text));
  const entities = $derived([...obsRows.map(observationEntity), ...nestRows.map(nestEntity)]);
  const rowByKey = $derived(new Map<string, { kind: Kind; id: string }>(entities.map((e) => [e.key, { kind: e.kind, id: e.id }])));
  const activeCount = $derived(kind === 'observation' ? obsRows.length : nestRows.length);
  const loading = $derived((needObs && obsQuery.loading && !obsQuery.data) || (needNests && nestQuery.loading && !nestQuery.data));
  const failure = $derived((needObs && !obsQuery.data && obsQuery.error) || (needNests && !nestQuery.data && nestQuery.error) || null);
  const truncated = $derived(!!(obsQuery.data?.truncated || nestQuery.data?.truncated));
  const settled = $derived(!loading && !obsQuery.placeholder && !nestQuery.placeholder && !obsQuery.loading && !nestQuery.loading);
  const noun = $derived(kind === 'nest' ? ['nid', 'nids'] : ['observation', 'observations']);

  const openKey = $derived(panel.target ? rowKey(panel.target.kind === 'nest' ? 'nest' : 'observation', panel.target.id) : null);
  const selectedKeys = $derived(openKey && !selection.ids.includes(openKey) ? [...selection.ids, openKey] : selection.ids);
  const selectedRows = $derived(
    kind === 'observation'
      ? selection.ids.map((k) => (k.startsWith('o:') ? obsRows.find((r) => r.id === k.slice(2)) : undefined)).filter((r): r is ObsRow => !!r)
      : selection.ids.map((k) => (k.startsWith('n:') ? nestRows.find((r) => r.id === k.slice(2)) : undefined)).filter((r): r is NestRow => !!r),
  );
  const barRows = $derived(selectedRows.map((r) => ({ ...r })) as unknown as BulkRow[]);

  let initialView = $state<View | null>(null);
  let fitRequest = $state<{ n: number; keys: string[] | null } | null>(null);
  let fitN = 0;
  let revealRequest = $state<{ kind: Kind; id: string } | null>(null);
  let hoverSource: 'map' | 'table' = 'table';
  let tableRows = $state<{ id: string }[]>([]);
  let mapView = $state<ReturnType<typeof MapView>>();
  let obsList = $state<ReturnType<typeof ObservationList>>();
  let nestList = $state<ReturnType<typeof NestList>>();
  let bar = $state<ReturnType<typeof ActionBar>>();
  let layersOpen = $state(false);
  let legendOpen = $state(false);

  const activeList = $derived(kind === 'nest' ? nestList : obsList);
  const vertical = $derived(layout.compact);
  const kinds = $derived(mode === 'map' ? (['observations', 'nests'] as const) : ([listEntity(kind)] as const));

  function change(next: Record<string, string | null>, historyMode: 'push' | 'replace' = 'push') {
    setParams(next, historyMode);
  }

  function setKind(value: Kind) {
    if (value === kind || mode !== 'map') return;
    tableRows = [];
    change({ liste: value === 'nest' ? 'nids' : null, tri: null, cols: null });
  }

  function setLayer(id: MapLayerId, on: boolean) {
    const set = new Set(layerIds);
    if (on) set.add(id);
    else set.delete(id);
    const order: MapLayerId[] = ['obs', 'nids', 'secteurs', 'densite'];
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

  function tableClientFilter(row: { lat: number; lon: number }): boolean {
    return !boundsFilter || !bounds || inBounds(row, bounds);
  }

  function openRow(target: { kind: Kind; id: string }) {
    openPanel({ kind: target.kind, id: target.id });
  }

  function reveal(key: string) {
    const target = parseKey(key);
    if (target) revealRequest = target;
  }

  $effect(() => {
    const request = revealRequest;
    const list = request?.kind === 'nest' ? nestList : obsList;
    const present = tableRows.some((r) => r.id === request?.id);
    if (!request || !list || !present || request.kind !== kind) return;
    untrack(() => {
      void tick().then(() => list.reveal(request.id));
      revealRequest = null;
    });
  });

  function pick(keys: string[], additive: boolean) {
    if (keys.length === 0) {
      if (!additive) clearSelection();
      return;
    }
    const first = rowByKey.get(keys[0]!);
    if (!first) return;
    if (first.kind !== kind && mode === 'map') {
      clearSelection();
      change({ liste: first.kind === 'nest' ? 'nids' : null, tri: null, cols: null });
    }
    if (additive) {
      for (const k of keys) toggleSelection(k);
      reveal(keys[0]!);
      return;
    }
    reveal(keys[0]!);
    if (keys.length === 1) {
      clearSelection();
      openRow(first);
    } else setSelection(keys);
  }

  function box(keys: string[], additive: boolean) {
    setSelection(additive ? [...selection.ids, ...keys] : keys);
  }

  function hover(key: string | null, source: 'map' | 'table') {
    hoverSource = source;
    setHover(key);
  }

  function fit() {
    fitRequest = { n: ++fitN, keys: selectedKeys.length ? selectedKeys : null };
  }

  function onview(view: View) {
    change({ vue: formatView(view) }, 'replace');
  }

  function step(delta: number) {
    const list = activeList;
    if (!list || tableRows.length === 0) return;
    const current = list.active();
    const index = current ? tableRows.findIndex((r) => r.id === current) : -1;
    const next = tableRows[index < 0 ? (delta > 0 ? 0 : tableRows.length - 1) : Math.min(tableRows.length - 1, Math.max(0, index + delta))];
    if (!next) return;
    list.focusRow(next.id);
    if (panel.target) openRow({ kind, id: next.id });
  }

  function exportCsv() {
    activeList?.exportCsv();
  }

  async function exportPng() {
    if (!entities.length) return;
    await mapView?.exportPng(
      {
        title: 'SauvBusard : carte',
        filters: describeFilters([...kinds], params),
        count: `${formatInt(entities.length)} éléments`,
        date: formatDate(new Date()),
      },
      exportFileName('carte', exportFilterParts(listEntity(kind), params), 'png'),
    );
  }

  function labelFor(key: string): string {
    const target = parseKey(key);
    if (!target) return '';
    if (target.kind === 'observation') {
      const row = obsRows.find((r) => r.id === target.id);
      return row ? observationLabel(row) : '';
    }
    const row = nestRows.find((r) => r.id === target.id);
    return row ? nestLabel(row) : '';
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
      case 'j':
        if (!tableVisible) return;
        step(1);
        break;
      case 'k':
        if (!tableVisible) return;
        step(-1);
        break;
      case 'Enter': {
        const id = activeList?.active();
        if (!id || !tableVisible || (e.target as HTMLElement).closest('button, a, [role="menuitem"], [role="grid"]')) return;
        openRow({ kind, id });
        break;
      }
      case 'Delete':
        if (selectedRows.length) bar?.requestTrash();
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

  onMount(() => {
    initialView = parseView(params.get('vue'));
    const sel = params.get('sel');
    setSelection(sel ? sel.split(',') : []);
    void loadFullReference();
    window.addEventListener('keydown', onkeycapture, true);
    window.addEventListener('popstate', onpopstate);
    window.addEventListener('sb:export-csv', exportCsv);
    return () => {
      window.removeEventListener('keydown', onkeycapture, true);
      window.removeEventListener('popstate', onpopstate);
      window.removeEventListener('sb:export-csv', exportCsv);
      setHover(null);
    };
  });

  $effect(() => {
    const ids = selection.ids;
    untrack(() => setParams({ sel: ids.length > 0 && ids.length <= 50 ? ids.join(',') : null }, 'replace'));
  });

  $effect(() => {
    const key = selection.hoverId;
    if (key && hoverSource === 'map' && split.mode !== 'map') reveal(key);
  });

  $effect(() => {
    const visible = new Set(entities.map((e) => e.key));
    const ready = settled;
    untrack(() => {
      if (!ready || (!obsQuery.data && !nestQuery.data)) return;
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
    const key = rowKey(t.kind === 'nest' ? 'nest' : 'observation', t.id);
    if (rowByKey.has(key)) {
      untrack(() => {
        reveal(key);
      });
    }
  });

  const other = $derived.by(() => {
    if (kind === 'nest') return obsQuery.data ? { count: obsRows.length, noun: ['observation', 'observations'] } : null;
    return nestQuery.data ? { count: nestRows.length, noun: ['nid', 'nids'] } : null;
  });
  const tabs = [
    { value: 'observations', label: 'Observations' },
    { value: 'nests', label: 'Nids' },
  ];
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
  <div class="filters">
    <SavedViewMenu kind={listEntity(kind)} />
    <FilterBar kind={listEntity(kind)} kinds={[...kinds]} noun={kind === 'nest' ? ['nid', 'nids'] : ['observation', 'observations']} />
  </div>

  <div class="subbar">
    {#if !failure}
      <span class="count" data-testid={TID.count} aria-live="polite">
        {#if loading}Chargement…{:else}<strong>{formatInt(tableRows.length)}</strong> {tableRows.length > 1 ? noun[1] : noun[0]}{#if tableRows.length !== activeCount}<span class="of">&nbsp;sur {formatInt(activeCount)}</span>{/if}{#if mode === 'map' && other !== null}<span class="of">&nbsp;·&nbsp;{formatInt(other.count)} {other.count > 1 ? other.noun[1] : other.noun[0]}</span>{/if}{/if}
      </span>
    {/if}
    {#if split.mode !== 'table'}
      <Checkbox label="Filtrer le tableau à l’emprise de la carte" checked={boundsFilter} onchange={(e) => change({ emprise: e.currentTarget.checked ? '1' : null })} testid={TID.boundsFilter} />
    {/if}
    {#if selection.ids.length > 50}<span class="hint">Sélection trop longue pour l’adresse : elle n’est pas partagée.</span>{/if}
    <span class="grow"></span>
    {#if mode === 'nests'}<NationalExport />{/if}
    <div class="mode" role="group" aria-label="Disposition" data-testid={TID.splitMode}>
      <IconButton icon={MapIcon} label="Carte seule" shortcut="m" size="sm" pressed={split.mode === 'map'} onclick={() => setSplit({ mode: 'map' }, 'push')} testid={TID.splitModeOption('map')} />
      <IconButton icon={vertical ? RowsIcon : ColumnsIcon} label="Carte et tableau" size="sm" pressed={split.mode === 'both'} onclick={() => setSplit({ mode: 'both', ratio: split.ratio }, 'push')} testid={TID.splitModeOption('both')} />
      <IconButton icon={ListIcon} label="Tableau seul" shortcut="t" size="sm" pressed={split.mode === 'table'} onclick={() => setSplit({ mode: 'table' }, 'push')} testid={TID.splitModeOption('table')} />
    </div>
    <Button variant="primary" size="sm" icon={PlusIcon} href={href(mode === 'nests' ? '/nids/nouveau' : '/observations/nouvelle')} testid={TID.create}>{mode === 'nests' ? 'Nouveau nid' : 'Nouvelle observation'}</Button>
  </div>

  {#if selectedRows.length > 0}
    <ActionBar bind:this={bar} kind={listEntity(kind)} rows={barRows} onexport={exportCsv} onclear={clearSelection} />
  {/if}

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
        ratio={split.mode === 'map' ? 1 : split.mode === 'table' ? 0 : panel.target ? Math.min(split.ratio, PANEL_MAP_MAX) : split.ratio}
        min={split.mode === 'both' ? 0.2 : 0}
        max={split.mode === 'both' ? (panel.target ? PANEL_MAP_MAX : 0.8) : 1}
        orientation={vertical ? 'vertical' : 'horizontal'}
        label="Redimensionner la carte et le tableau"
        onchange={(r) => setSplit({ mode: 'both', ratio: r }, 'replace')}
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
              <Popover bind:open={layersOpen} label="Couches" width={264}>
                {#snippet trigger({ toggle, expanded, controls })}
                  <Button size="sm" icon={LayersIcon} onclick={toggle} aria-expanded={expanded} aria-controls={controls} testid={TID.layers}>Couches</Button>
                {/snippet}
                {#snippet children()}
                  <div class="layers">
                    <div class="fond" role="group" aria-label="Fond de carte">
                      <span class="sect">Fond</span>
                      <div class="seg">
                        <button type="button" aria-pressed={basemap === 'plan'} onclick={() => change({ fond: null })} data-testid={TID.basemap.plan}>Plan</button>
                        <button type="button" aria-pressed={basemap === 'ortho'} onclick={() => change({ fond: 'ortho' })} data-testid={TID.basemap.ortho}>Ortho</button>
                      </div>
                    </div>
                    <hr />
                    <span class="sect">Couches</span>
                    {#if needObs}<Checkbox label="Observations" checked={layers.has('obs')} onchange={(e) => setLayer('obs', e.currentTarget.checked)} testid={TID.layer('obs')} />{/if}
                    {#if needNests}<Checkbox label="Nids" checked={layers.has('nids')} onchange={(e) => setLayer('nids', e.currentTarget.checked)} testid={TID.layer('nids')} />{/if}
                    <Checkbox label="Secteurs" checked={layers.has('secteurs')} onchange={(e) => setLayer('secteurs', e.currentTarget.checked)} testid={TID.layer('secteurs')} />
                    <Checkbox label="Carte de chaleur" checked={layers.has('densite')} onchange={(e) => setLayer('densite', e.currentTarget.checked)} testid={TID.layer('densite')} />
                  </div>
                {/snippet}
              </Popover>
              <Popover bind:open={legendOpen} label="Légende" width={300}>
                {#snippet trigger({ toggle, expanded, controls })}
                  <Button size="sm" icon={ScrollTextIcon} onclick={toggle} aria-expanded={expanded} aria-controls={controls} testid={TID.legendToggle}>Légende</Button>
                {/snippet}
                {#snippet children({ close })}
                  <div class="legend-head">
                    <h2>Légende</h2>
                    <IconButton icon={XIcon} label="Fermer la légende" size="sm" tooltip={false} onclick={close} testid={TID.legendClose} />
                  </div>
                  <MapLegend {layers} testid={TID.legend} />
                {/snippet}
              </Popover>
            </div>
            <div class="tools tr">
              <div class="zoom">
                <IconButton icon={PlusIcon} label="Zoom avant" shortcut="+" size="sm" tooltip="left" onclick={() => mapView?.zoomIn()} testid={TID.zoomIn} />
                <IconButton icon={MinusIcon} label="Zoom arrière" shortcut="-" size="sm" tooltip="left" onclick={() => mapView?.zoomOut()} testid={TID.zoomOut} />
                <IconButton icon={CrosshairIcon} label="Cadrer sur la sélection" shortcut="f" size="sm" tooltip="left" onclick={fit} testid={TID.fit} />
                <IconButton icon={RefreshCwIcon} label="Actualiser la carte" size="sm" tooltip="left" disabled={obsQuery.loading || nestQuery.loading} onclick={() => void Promise.all([invalidate('observations'), invalidate('nests'), sectorQuery.refresh()])} testid={TID.refresh} />
                <IconButton icon={DownloadIcon} label="Exporter PNG" size="sm" tooltip="left" onclick={exportPng} testid={TID.exportPng} />
              </div>
            </div>
          </div>
        {/snippet}
        {#snippet second()}
          <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
          <section class="pane table" inert={split.mode === 'map'} aria-label="Tableau" data-testid={TID.table} onpointermove={() => (hoverSource = 'table')}>
            {#if mode === 'map'}
              <Tabs tabs={tabs} bind:value={tabValue} label="Entité" testid="ws.tab" />
            {/if}
            <div class="grid-wrap">
              {#if kind === 'nest'}
                <NestList bind:this={nestList} embedded actions={false} emptyTestid={TID.empty} clientFilter={tableClientFilter} onrows={(rows) => (tableRows = rows)} />
              {:else}
                <ObservationList bind:this={obsList} embedded actions={false} emptyTestid={TID.empty} clientFilter={tableClientFilter} onrows={(rows) => (tableRows = rows)} />
              {/if}
            </div>
          </section>
        {/snippet}
      </SplitPane>
    </div>
  {/if}
</div>

<style>
  .ws {
    display: flex;
    flex-direction: column;
    height: 100%;
    min-height: 0;
    min-width: 0;
    background: var(--canvas);
  }
  .filters {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    padding: var(--space-2) var(--space-3);
    border-bottom: 1px solid var(--border);
    background: var(--surface-muted);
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
  .sect {
    font: var(--text-sm);
    font-weight: 600;
    color: var(--text-muted);
  }
  .fond {
    display: grid;
    gap: var(--space-1);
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
  .legend-head {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-2);
    padding: 0 0 0 var(--space-2);
    border-bottom: 1px solid var(--border);
  }
  .legend-head h2 {
    margin: 0;
    font: var(--text-sm);
    font-weight: 600;
    color: var(--text);
  }
</style>
