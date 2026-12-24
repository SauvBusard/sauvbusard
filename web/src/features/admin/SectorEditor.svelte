<script lang="ts">
  import ArrowLeftIcon from '@lucide/svelte/icons/arrow-left';
  import CrosshairIcon from '@lucide/svelte/icons/crosshair';
  import MapIcon from '@lucide/svelte/icons/map';
  import MapPinnedIcon from '@lucide/svelte/icons/map-pinned';
  import PentagonIcon from '@lucide/svelte/icons/pentagon';
  import PlusIcon from '@lucide/svelte/icons/plus';
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import Undo2Icon from '@lucide/svelte/icons/undo-2';
  import XIcon from '@lucide/svelte/icons/x';
  import { untrack } from 'svelte';
  import { resolvedTheme } from '../../app/prefs.svelte';
  import { invalidate } from '../../lib/data';
  import type { Basemap } from '../../lib/map/types';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import { formatInt, formatNumber } from '../../lib/ui/format';
  import TextField from '../../lib/ui/TextField.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { adminMessage, createZoneSector, getDepartements, previewZone, putZoneSector, searchCommunes, type CommuneItem, type DepartementItem, type SectorFeature, type ZonePreview } from './api';
  import EditorMap from './EditorMap.svelte';
  import { TID } from './testids';
  import {
    activeShape,
    addPoint,
    canClose,
    closeShape,
    emptyDraft,
    fromSector,
    insertPoint,
    isEmpty,
    matchesText,
    movePoint,
    openShapes,
    pointLabel,
    removePoint,
    removeShape,
    startShape,
    toSource,
    type Draft,
    type Pt,
    type Shape,
  } from './zone';

  let {
    sectors,
    editing = null,
    onclose,
  }: {
    sectors: SectorFeature[];
    editing?: SectorFeature | null;
    onclose: () => void;
  } = $props();

  const T = TID.sectors.editor;
  const MODES = [
    { value: 'draw', label: 'Dessiner sur la carte', icon: PentagonIcon },
    { value: 'dep', label: 'Choisir des départements', icon: MapIcon },
    { value: 'com', label: 'Choisir des communes', icon: MapPinnedIcon },
  ];

  const start = untrack(() => editing);
  let name = $state(start?.properties.name ?? '');
  let draft = $state<Draft>(start ? fromSector(start.properties.source, start.geometry) : emptyDraft());
  let past = $state<Shape[][]>([]);
  let mode = $state('draw');
  let drawing = $state(false);
  let basemap = $state<Basemap>('plan');
  let fitKey = $state(1);
  let map = $state<ReturnType<typeof EditorMap>>();

  const others = $derived(sectors.filter((s) => s.id !== editing?.id).map((s) => ({ id: s.id, name: s.properties.name, geometry: s.geometry })));
  const source = $derived(toSource(draft));
  const open = $derived(openShapes(draft));

  function mutate(next: Shape[]) {
    past = [...past.slice(-49), $state.snapshot(draft.shapes) as Shape[]];
    draft.shapes = next;
  }

  function onDraw(pt: Pt) {
    mutate(addPoint(draft.shapes, pt));
  }
  function startDrawing() {
    drawing = !drawing;
    if (drawing) mutate(startShape(draft.shapes));
  }
  function close() {
    if (!canClose(draft.shapes)) return;
    mutate(closeShape(draft.shapes));
    drawing = false;
  }
  function undo() {
    const last = past[past.length - 1];
    if (!last) return;
    draft.shapes = last;
    past = past.slice(0, -1);
    if (activeShape(last) < 0) drawing = false;
  }
  function clearShapes() {
    if (!draft.shapes.length) return;
    mutate([]);
    drawing = false;
  }
  function addAtCenter() {
    const c = map?.center();
    if (!c) return;
    if (activeShape(draft.shapes) < 0) mutate(startShape(draft.shapes));
    drawing = true;
    onDraw(c);
  }

  let departements = $state<DepartementItem[]>([]);
  let depError = $state<string | null>(null);
  let depFilter = $state('');
  const depShown = $derived(departements.filter((d) => !depFilter.trim() || matchesText(`${d.code} ${d.name}`, depFilter)));
  const depChosen = $derived(new Set(draft.departements.map((d) => d.code)));

  $effect(() => {
    const ctl = new AbortController();
    getDepartements(ctl.signal)
      .then((r) => (departements = r.items))
      .catch((e) => {
        if (!ctl.signal.aborted) depError = adminMessage(e);
      });
    return () => ctl.abort();
  });

  function toggleDepartement(d: { code: string; name: string }, on: boolean) {
    draft.departements = on ? [...draft.departements.filter((x) => x.code !== d.code), { code: d.code, name: d.name }] : draft.departements.filter((x) => x.code !== d.code);
  }

  let communeQuery = $state('');
  let communeResults = $state<CommuneItem[]>([]);
  let communeBusy = $state(false);
  let communeError = $state<string | null>(null);
  const communeChosen = $derived(new Set(draft.communes.map((c) => c.code)));

  $effect(() => {
    const q = communeQuery.trim();
    communeError = null;
    if (q.length < 2) {
      communeResults = [];
      communeBusy = false;
      return;
    }
    communeBusy = true;
    const ctl = new AbortController();
    const timer = setTimeout(() => {
      searchCommunes(q, ctl.signal)
        .then((r) => {
          communeResults = r.items;
          communeBusy = false;
        })
        .catch((e) => {
          if (ctl.signal.aborted) return;
          communeResults = [];
          communeError = adminMessage(e);
          communeBusy = false;
        });
    }, 300);
    return () => {
      clearTimeout(timer);
      ctl.abort();
    };
  });

  function toggleCommune(c: CommuneItem) {
    draft.communes = communeChosen.has(c.code) ? draft.communes.filter((x) => x.code !== c.code) : [...draft.communes, { code: c.code, name: c.name }];
  }

  let preview = $state<ZonePreview | null>(null);
  let previewError = $state<string | null>(null);
  let previewBusy = $state(false);
  let retry = $state(0);

  $effect(() => {
    const src = source;
    const sid = editing?.id ?? null;
    void retry;
    previewError = null;
    if (isEmpty(src)) {
      preview = null;
      previewBusy = false;
      return;
    }
    previewBusy = true;
    const ctl = new AbortController();
    const timer = setTimeout(() => {
      previewZone(src, sid, ctl.signal)
        .then((r) => {
          preview = r;
          previewBusy = false;
          if (fitPending) {
            fitPending = false;
            fitKey += 1;
          }
        })
        .catch((e) => {
          if (ctl.signal.aborted) return;
          preview = null;
          previewError = adminMessage(e);
          previewBusy = false;
        });
    }, 350);
    return () => {
      clearTimeout(timer);
      ctl.abort();
    };
  });

  let fitPending = $state(false);
  let lastPicked = '';
  $effect(() => {
    const key = JSON.stringify([draft.departements, draft.communes, draft.imported ? 1 : 0]);
    if (key !== lastPicked) {
      lastPicked = key;
      fitPending = true;
    }
  });

  let saving = $state(false);
  let saveError = $state<string | null>(null);

  const blocker = $derived(
    !name.trim()
      ? 'Donnez un nom au secteur.'
      : isEmpty(source)
        ? 'Définissez la zone : dessinez-la, ou choisissez des départements ou des communes.'
        : open > 0
          ? 'Une forme dessinée n’est pas fermée : fermez-la ou supprimez-la.'
          : null,
  );

  async function save() {
    if (blocker) return;
    saving = true;
    saveError = null;
    try {
      if (editing) await putZoneSector(editing.id, name.trim(), source);
      else await createZoneSector(name.trim(), source);
      await invalidate('admin');
      toast(editing ? 'Zone du secteur enregistrée.' : 'Secteur créé.', { tone: 'success' });
      onclose();
    } catch (e) {
      saveError = adminMessage(e);
    } finally {
      saving = false;
    }
  }

  const km = (n: number) => `${formatNumber(n, n < 10 ? 2 : 1)} km²`;
  const plural = (n: number, one: string, many: string) => `${formatInt(n)} ${n > 1 ? many : one}`;
</script>

<section class="editor" data-testid={T.screen} aria-label={editing ? `Modifier la zone de ${editing.properties.name}` : 'Nouveau secteur'}>
  <header class="head">
    <Button variant="quiet" icon={ArrowLeftIcon} onclick={onclose} testid={T.back}>Retour aux secteurs</Button>
    <h2>{editing ? `Zone de « ${editing.properties.name} »` : 'Nouveau secteur'}</h2>
  </header>

  <div class="grid">
    <div class="side">
      <TextField label="Nom du secteur" bind:value={name} maxlength={128} required testid={T.name} placeholder="Par exemple : Meuse nord" />

      <div class="how">
        <h3>Comment définir la zone&nbsp;?</h3>
        <p class="muted">Vous pouvez combiner les trois façons dans le même secteur.</p>
        <div class="modes" role="radiogroup" aria-label="Façon de définir la zone" data-testid={T.mode}>
          {#each MODES as m (m.value)}
            <label class={['mode', { on: mode === m.value }]}>
              <input type="radio" name="zone-mode" value={m.value} bind:group={mode} data-testid="{T.mode}.{m.value}" />
              <m.icon size={22} strokeWidth={1.75} aria-hidden="true" />
              <span>{m.label}</span>
            </label>
          {/each}
        </div>

            {#if mode === 'draw'}
              <div class="pane">
                <ol class="steps">
                  <li>Cliquez sur <strong>Dessiner une forme</strong>, puis cliquez sur la carte pour poser les points.</li>
                  <li>Terminez en cliquant sur le <strong>premier point</strong> (en plein) ou sur <strong>Fermer la forme</strong>.</li>
                  <li>Glissez un point pour le déplacer ; cliquez sur un <strong>+</strong> pour ajouter un point sur un côté ; Suppr retire le point choisi.</li>
                </ol>
                <div class="tools">
                  <Button variant={drawing ? 'primary' : 'secondary'} icon={PentagonIcon} aria-pressed={drawing} onclick={startDrawing} testid={T.draw}>
                    {drawing ? 'Dessin en cours…' : 'Dessiner une forme'}
                  </Button>
                  <Button disabled={!canClose(draft.shapes)} onclick={close} testid={T.close}>Fermer la forme</Button>
                  <Button icon={CrosshairIcon} onclick={addAtCenter} testid={T.centerPoint}>Ajouter un point au centre de la carte</Button>
                  <Button icon={Undo2Icon} disabled={past.length === 0} onclick={undo} testid={T.undo}>Annuler</Button>
                  <Button icon={Trash2Icon} disabled={draft.shapes.length === 0} onclick={clearShapes} testid={T.clear}>Tout effacer</Button>
                </div>
                {#if draft.shapes.length}
                  <details class="points" data-testid={T.points}>
                    <summary>Liste des points ({plural(draft.shapes.length, 'forme', 'formes')})</summary>
                    {#each draft.shapes as shape, si (si)}
                      <div class="shape">
                        <div class="shape-head">
                          <strong>Forme {si + 1}</strong>
                          <span class="muted">{shape.closed ? 'fermée' : 'en cours'} · {plural(shape.points.length, 'point', 'points')}</span>
                          <Button size="sm" variant="quiet" icon={Trash2Icon} onclick={() => mutate(removeShape(draft.shapes, si))} testid={T.removeShape(si)}>Supprimer la forme</Button>
                        </div>
                        <ol>
                          {#each shape.points as pt, pi (pi)}
                            <li>
                              <span class="mono">{pointLabel(pt)}</span>
                              <Button size="sm" variant="quiet" aria-label="Retirer le point {pi + 1} de la forme {si + 1}" onclick={() => mutate(removePoint(draft.shapes, si, pi))} testid={T.removePoint(si, pi)}>Retirer</Button>
                            </li>
                          {/each}
                        </ol>
                      </div>
                    {/each}
                  </details>
                {/if}
              </div>
            {:else if mode === 'dep'}
              <div class="pane">
                <TextField label="Chercher un département (nom ou numéro)" bind:value={depFilter} testid={T.departementSearch} placeholder="Meuse, 55…" />
                {#if depError}<Banner tone="error">{depError}</Banner>{/if}
                <ul class="picklist" aria-label="Départements">
                  {#each depShown as d (d.code)}
                    <li>
                      <label>
                        <input type="checkbox" checked={depChosen.has(d.code)} onchange={(e) => toggleDepartement(d, e.currentTarget.checked)} data-testid={T.departement(d.code)} />
                        <span class="code mono">{d.code}</span>
                        <span>{d.name}</span>
                      </label>
                    </li>
                  {:else}
                    <li class="muted pad">Aucun département ne correspond.</li>
                  {/each}
                </ul>
              </div>
            {:else}
              <div class="pane">
                <TextField label="Chercher une commune (nom ou code postal)" bind:value={communeQuery} testid={T.communeSearch} placeholder="Nancy, 55000…" />
                {#if communeError}<Banner tone="error" testid={T.communeError}>{communeError}</Banner>{/if}
                {#if communeQuery.trim().length >= 2 && !communeError}
                  <ul class="picklist" aria-label="Communes trouvées" aria-busy={communeBusy}>
                    {#each communeResults as c (c.code)}
                      <li class="result" data-testid={T.communeResult(c.code)}>
                        <span class="grow">
                          <strong>{c.name}</strong>
                          <span class="muted">{c.postal_codes.join(', ')}{c.departement_name ? ` · ${c.departement_name}` : ''}</span>
                        </span>
                        <Button size="sm" variant={communeChosen.has(c.code) ? 'secondary' : 'primary'} icon={communeChosen.has(c.code) ? XIcon : PlusIcon} onclick={() => toggleCommune(c)} testid={T.communeAdd(c.code)}>
                          {communeChosen.has(c.code) ? 'Retirer' : 'Ajouter'}
                        </Button>
                      </li>
                    {:else}
                      <li class="muted pad">{communeBusy ? 'Recherche…' : 'Aucune commune trouvée.'}</li>
                    {/each}
                  </ul>
                {/if}
                <p class="muted small">Contours officiels des communes (IGN, via geo.api.gouv.fr). Ajoutez plusieurs communes : le secteur est leur réunion.</p>
              </div>
            {/if}
      </div>

      <div class="composition" data-testid={T.composition}>
        <h3>Zone du secteur</h3>
        {#if isEmpty(source) && draft.shapes.length === 0}
          <p class="muted">Rien pour l’instant.</p>
        {:else}
          <ul class="chips">
            {#if draft.shapes.length}
              <li data-testid={T.chip('drawn', 'all')}>
                <span class="chip">{plural(draft.shapes.length, 'forme dessinée', 'formes dessinées')}{open ? ` (dont ${open} non fermée${open > 1 ? 's' : ''})` : ''}</span>
                <button type="button" class="x" aria-label="Retirer les formes dessinées" onclick={clearShapes} data-testid="{T.chip('drawn', 'all')}.remove"><XIcon size={14} aria-hidden="true" /></button>
              </li>
            {/if}
            {#each draft.departements as d (d.code)}
              <li data-testid={T.chip('dep', d.code)}>
                <span class="chip">Département {d.name} ({d.code})</span>
                <button type="button" class="x" aria-label="Retirer le département {d.name}" onclick={() => toggleDepartement(d, false)} data-testid="{T.chip('dep', d.code)}.remove"><XIcon size={14} aria-hidden="true" /></button>
              </li>
            {/each}
            {#each draft.communes as c (c.code)}
              <li data-testid={T.chip('com', c.code)}>
                <span class="chip">{c.name}</span>
                <button type="button" class="x" aria-label="Retirer la commune {c.name}" onclick={() => (draft.communes = draft.communes.filter((x) => x.code !== c.code))} data-testid="{T.chip('com', c.code)}.remove"><XIcon size={14} aria-hidden="true" /></button>
              </li>
            {/each}
            {#if draft.imported}
              <li data-testid={T.chip('imported', 'all')}>
                <span class="chip">Zone importée (GeoJSON)</span>
                <button type="button" class="x" aria-label="Retirer la zone importée" onclick={() => (draft.imported = null)} data-testid="{T.chip('imported', 'all')}.remove"><XIcon size={14} aria-hidden="true" /></button>
              </li>
            {/if}
          </ul>
        {/if}
      </div>
    </div>

    <div class="main">
      <div class="map-bar">
        <div class="seg" role="group" aria-label="Fond de carte">
          <button type="button" aria-pressed={basemap === 'plan'} onclick={() => (basemap = 'plan')} data-testid={T.basemap('plan')}>Plan</button>
          <button type="button" aria-pressed={basemap === 'ortho'} onclick={() => (basemap = 'ortho')} data-testid={T.basemap('ortho')}>Photo aérienne</button>
        </div>
        <ul class="legend" data-basemap={basemap} data-theme={resolvedTheme()} aria-label="Légende">
          <li><span class="sw zone"></span>Zone du secteur</li>
          <li><span class="sw draw"></span>Forme en cours de dessin</li>
          <li><span class="sw other"></span>Autres secteurs</li>
        </ul>
      </div>
      <div class="mapbox">
        <EditorMap
          bind:this={map}
          {others}
          zone={preview?.geometry ?? null}
          shapes={draft.shapes}
          {drawing}
          {basemap}
          {fitKey}
          ondraw={onDraw}
          onmove={(si, pi, pt) => mutate(movePoint(draft.shapes, si, pi, pt))}
          oninsert={(si, after, pt) => mutate(insertPoint(draft.shapes, si, after, pt))}
          onremove={(si, pi) => mutate(removePoint(draft.shapes, si, pi))}
          onclose={close}
          testid={T.map}
        />
      </div>

      <div class="summary" data-testid={T.summary} aria-live="polite" aria-busy={previewBusy}>
        {#if previewError}
          <Banner tone="error" testid={T.error}>
            {previewError}
            {#snippet action()}<Button size="sm" onclick={() => retry++} testid={T.retry}>Réessayer</Button>{/snippet}
          </Banner>
        {:else if !preview}
          <p class="muted">{previewBusy ? 'Calcul de la zone…' : 'La superficie, les nids et les observations concernés s’afficheront ici dès que la zone sera définie.'}</p>
        {:else}
          <dl class="facts">
            <div><dt>Superficie</dt><dd data-testid={T.area}>{km(preview.area_km2)}</dd></div>
            <div><dt>Nids rattachés</dt><dd data-testid={T.nests}>{formatInt(preview.nest_count)}</dd></div>
            <div><dt>Observations rattachées</dt><dd data-testid={T.observations}>{formatInt(preview.observation_count)}</dd></div>
          </dl>
          {#each preview.overlaps as o (o.id)}
            <Banner tone="warning" testid={T.overlap(o.id)}>
              {#if o.other_wins}
                Cette zone chevauche le secteur <strong>« {o.name} »</strong> sur {km(o.area_km2)}. Dans cette partie ({plural(o.nest_count, 'nid', 'nids')}, {plural(o.observation_count, 'observation', 'observations')}), c’est « {o.name} » qui garde ses nids et ses observations, car il a été créé en premier.
              {:else}
                Cette zone chevauche le secteur <strong>« {o.name} »</strong> sur {km(o.area_km2)}. Ce secteur-ci ayant été créé avant, il prendra les {plural(o.nest_count, 'nid', 'nids')} et les {plural(o.observation_count, 'observation', 'observations')} de cette partie.
              {/if}
            </Banner>
          {:else}
            <p class="ok" data-testid={T.noOverlap}>Aucun chevauchement avec les autres secteurs.</p>
          {/each}
          {#if preview.overlaps.length}<p class="muted small">Règle : quand deux secteurs se chevauchent, le plus ancien garde les nids et les observations de la partie commune.</p>{/if}
        {/if}
      </div>

      {#if saveError}<Banner tone="error">{saveError}</Banner>{/if}
      <div class="actions">
        {#if blocker}<span class="muted small" role="status">{blocker}</span>{/if}
        <Button onclick={onclose} disabled={saving} testid={T.cancel}>Annuler</Button>
        <Button variant="primary" disabled={!!blocker || previewBusy || !!previewError} loading={saving} onclick={save} testid={T.save}>{editing ? 'Enregistrer la zone' : 'Créer le secteur'}</Button>
      </div>
      <p class="muted small">L’enregistrement recalcule le secteur de toutes les observations et de tous les nids.</p>
    </div>
  </div>
</section>

<style>
  .editor {
    display: grid;
    gap: var(--space-4);
  }
  .head {
    display: flex;
    align-items: center;
    gap: var(--space-3);
    flex-wrap: wrap;
  }
  .head h2 {
    font: var(--text-lg);
    margin: 0;
  }
  .grid {
    display: grid;
    grid-template-columns: minmax(320px, 410px) minmax(0, 1fr);
    gap: var(--space-5);
    align-items: start;
  }
  @media (max-width: 1000px) {
    .grid {
      grid-template-columns: 1fr;
    }
  }
  .side,
  .main {
    display: grid;
    grid-template-columns: minmax(0, 1fr);
    gap: var(--space-4);
    min-width: 0;
  }
  h3 {
    font: var(--text-md);
    font-weight: 600;
    margin: 0;
  }
  .how {
    display: grid;
    gap: var(--space-2);
  }
  .how p {
    margin: 0;
  }
  .modes {
    display: grid;
    grid-template-columns: repeat(3, minmax(0, 1fr));
    gap: var(--space-2);
  }
  .mode {
    position: relative;
    display: grid;
    justify-items: center;
    align-content: start;
    gap: var(--space-1);
    padding: var(--space-3) var(--space-2);
    border: 1px solid var(--control-border, var(--border));
    border-radius: var(--radius-card);
    background: var(--surface);
    text-align: center;
    font: var(--text-sm);
    font-weight: 500;
    cursor: pointer;
  }
  .mode input {
    position: absolute;
    inset: 0;
    opacity: 0;
    margin: 0;
    cursor: pointer;
  }
  .mode:hover {
    background: var(--surface-muted);
  }
  .mode.on {
    border-color: var(--primary);
    background: color-mix(in srgb, var(--primary) 10%, var(--surface));
    box-shadow: inset 0 0 0 1px var(--primary);
    color: var(--primary);
  }
  .mode:has(input:focus-visible) {
    outline: 2px solid var(--focus);
    outline-offset: 2px;
  }
  .pane {
    display: grid;
    gap: var(--space-3);
    padding-top: var(--space-3);
  }
  .steps {
    margin: 0;
    padding-left: 1.25rem;
    display: grid;
    gap: var(--space-1);
    font: var(--text-sm);
    color: var(--text-muted);
  }
  .tools {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
  }
  .points {
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    padding: var(--space-2) var(--space-3);
    max-height: 260px;
    overflow: auto;
  }
  .points summary {
    cursor: pointer;
    font-weight: 600;
  }
  .shape {
    margin-top: var(--space-2);
  }
  .shape-head {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    flex-wrap: wrap;
  }
  .shape ol {
    margin: var(--space-1) 0 0;
    padding-left: 1.25rem;
    display: grid;
    gap: 2px;
  }
  .shape li {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-2);
  }
  .picklist {
    list-style: none;
    margin: 0;
    padding: 0;
    max-height: 280px;
    overflow: auto;
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  .picklist li + li {
    border-top: 1px solid var(--border);
  }
  .picklist label {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    padding: var(--space-2) var(--space-3);
    cursor: pointer;
  }
  .picklist label:hover {
    background: var(--surface-muted);
  }
  .picklist input {
    width: 18px;
    height: 18px;
  }
  .code {
    min-width: 2.5ch;
    color: var(--text-muted);
  }
  .result {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    padding: var(--space-2) var(--space-3);
  }
  .result .grow {
    display: grid;
    flex: 1;
    min-width: 0;
  }
  .pad {
    padding: var(--space-3);
  }
  .small {
    font: var(--text-sm);
    margin: 0;
  }
  .composition {
    display: grid;
    gap: var(--space-2);
    padding: var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  .composition p {
    margin: 0;
  }
  .chips {
    list-style: none;
    margin: 0;
    padding: 0;
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
  }
  .chips li {
    display: inline-flex;
    align-items: center;
    border: 1px solid var(--border-strong, var(--border));
    border-radius: 999px;
    background: var(--surface-muted);
    font: var(--text-sm);
  }
  .chip {
    padding: 3px 4px 3px 10px;
  }
  .x {
    display: inline-grid;
    place-items: center;
    width: 24px;
    height: 24px;
    margin-right: 2px;
    border: 0;
    border-radius: 50%;
    background: transparent;
    color: var(--text-muted);
    cursor: pointer;
  }
  .x:hover {
    background: var(--border);
    color: var(--text);
  }
  .map-bar {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-3);
  }
  .seg {
    display: inline-flex;
    border: 1px solid var(--border);
    border-radius: var(--radius-control, 8px);
    overflow: hidden;
  }
  .seg button {
    padding: 6px 12px;
    border: 0;
    background: var(--surface);
    color: var(--text);
    font: var(--text-sm);
    cursor: pointer;
  }
  .seg button + button {
    border-left: 1px solid var(--border);
  }
  .seg button[aria-pressed='true'] {
    background: var(--primary);
    color: var(--on-primary, #fff);
  }
  .legend {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-3);
    list-style: none;
    margin: 0;
    padding: 0;
    font: var(--text-sm);
    color: var(--text-muted);
  }
  .legend li {
    display: inline-flex;
    align-items: center;
    gap: 6px;
  }
  .sw {
    width: 22px;
    height: 12px;
    border-radius: 3px;
    border: 2.5px solid;
  }
  .sw.zone {
    border-color: #0e5a2b;
    background: color-mix(in srgb, #14803c 30%, transparent);
  }
  .sw.draw {
    border-color: #b4410d;
    background: color-mix(in srgb, #b4410d 14%, transparent);
  }
  .sw.other {
    border: 2px dashed #2f5c8f;
    background: color-mix(in srgb, #2f5c8f 12%, transparent);
  }
  .legend[data-theme='dark'] .sw.zone {
    border-color: #6fcfa6;
    background: color-mix(in srgb, #6fcfa6 30%, transparent);
  }
  .legend[data-basemap='ortho'] .sw.zone {
    border-color: #ffd166;
    background: color-mix(in srgb, #ffd166 30%, #0f1a21);
  }
  .legend[data-basemap='ortho'] :is(.draw, .other) {
    border-color: #fff;
    background: color-mix(in srgb, #fff 14%, #0f1a21);
  }
  .mapbox {
    height: clamp(420px, 58vh, 640px);
  }
  .summary {
    display: grid;
    gap: var(--space-2);
    padding: var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  .summary p {
    margin: 0;
  }
  .facts {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2) var(--space-6);
    margin: 0;
  }
  .facts dt {
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .facts dd {
    margin: 0;
    font: var(--text-lg);
    font-weight: 600;
  }
  .ok {
    color: var(--success-text, var(--text));
  }
  .actions {
    display: flex;
    align-items: center;
    justify-content: flex-end;
    gap: var(--space-3);
    flex-wrap: wrap;
  }
  .actions .muted {
    margin-right: auto;
  }
</style>
