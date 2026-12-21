<script lang="ts">
  import { onMount } from 'svelte';
  import ClipboardPasteIcon from '@lucide/svelte/icons/clipboard-paste';
  import CircleHelpIcon from '@lucide/svelte/icons/circle-help';
  import DownloadIcon from '@lucide/svelte/icons/download';
  import MapPinIcon from '@lucide/svelte/icons/map-pin';
  import TableIcon from '@lucide/svelte/icons/table-2';
  import { navigate } from '../../app/router.svelte';
  import { ApiError, api } from '../../lib/api';
  import { invalidate } from '../../lib/data';
  import { downloadText } from '../../lib/export/download';
  import { problemMessage } from '../../lib/session/problem';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import ConfirmDialog from '../../lib/ui/ConfirmDialog.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { loadFullReference, type FullReference } from './refdata';
  import HelpDialog from './series/HelpDialog.svelte';
  import MappingDialog from './series/MappingDialog.svelte';
  import PasteDialog from './series/PasteDialog.svelte';
  import PlaceDialog from './series/PlaceDialog.svelte';
  import SeriesGrid from './series/SeriesGrid.svelte';
  import {
    applyFix,
    applyResults,
    buildOperations,
    chunk,
    importRows,
    isBlank,
    newRow,
    parseTsv,
    planImport,
    pluralize,
    proposeFixes,
    rowsWithoutPosition,
    summarize,
    templateCsv,
    validateRow,
    type BatchResult,
    type ImportPlan,
    type SeriesRow,
  } from './series/series';
  import { TID } from './testids';

  let reference = $state<FullReference | null>(null);
  let loadError = $state<string | null>(null);
  let rows = $state<SeriesRow[]>([]);
  let saving = $state(false);
  let saveError = $state<string | null>(null);
  let createdCount = $state(0);
  let pasteOpen = $state(false);
  let helpOpen = $state(false);
  let mappingOpen = $state(false);
  let placeOpen = $state(false);
  let leaveOpen = $state(false);
  let pendingTable = $state<string[][]>([]);
  let pendingPlan = $state<ImportPlan | null>(null);
  let grid = $state<ReturnType<typeof SeriesGrid>>();

  async function load() {
    loadError = null;
    try {
      reference = await loadFullReference();
    } catch (e) {
      loadError = problemMessage(e);
    }
  }
  onMount(() => void load());

  const validations = $derived(reference ? rows.map((r) => validateRow(r, reference!)) : []);
  const summary = $derived(summarize(rows, validations));
  const fixes = $derived(reference ? proposeFixes(rows, reference) : []);
  const unplaced = $derived(rowsWithoutPosition(rows));
  const dirty = $derived(rows.some((r) => !isBlank(r)));
  const validRows = $derived(rows.filter((r, i) => validations[i]?.record && !Object.values(r.serverErrors).some(Boolean) && !r.rowError));

  function addRows(imported: SeriesRow[]) {
    rows = [...rows.filter((r) => !isBlank(r)), ...imported];
    toast(`${pluralize(imported.length, 'ligne importée', 'lignes importées')}`);
  }

  function processText(text: string) {
    if (!reference) return;
    const table = parseTsv(text);
    const plan = planImport(table);
    if (!plan || (plan.hasHeader && !plan.data.length)) {
      toast('Aucune ligne à importer.', { tone: 'error' });
      return;
    }
    if (plan.complete) addRows(importRows(plan, reference));
    else {
      pendingTable = table;
      pendingPlan = plan;
      mappingOpen = true;
    }
  }

  function applyMapping(plan: ImportPlan) {
    if (!reference) return;
    const imported = importRows(plan, reference);
    if (!imported.length) toast('Aucune ligne à importer.', { tone: 'error' });
    else addRows(imported);
  }

  function onpaste(event: ClipboardEvent) {
    if (!reference || saving) return;
    const target = event.target as HTMLElement | null;
    if (target?.closest('dialog')) return;
    const text = event.clipboardData?.getData('text/plain') ?? '';
    if (!/[\t\n]/.test(text.replace(/\r?\n$/, ''))) return;
    event.preventDefault();
    processText(text);
  }

  $effect(() => {
    document.addEventListener('paste', onpaste);
    return () => document.removeEventListener('paste', onpaste);
  });

  $effect(() => {
    if (!dirty) return;
    const guard = (event: BeforeUnloadEvent) => {
      event.preventDefault();
      event.returnValue = '';
    };
    window.addEventListener('beforeunload', guard);
    return () => window.removeEventListener('beforeunload', guard);
  });

  function addEmpty() {
    rows = [...rows, newRow()];
  }

  function place(index: number, point: { lat: number; lon: number }) {
    rows[index]!.cells.lat = String(point.lat);
    rows[index]!.cells.lon = String(point.lon);
  }

  async function save() {
    if (!reference || saving || !validRows.length) return;
    saving = true;
    saveError = null;
    createdCount = 0;
    try {
      const records = validRows.map((r) => validateRow(r, reference!).record!);
      for (const part of chunk(records)) {
        const response = await api<{ results: BatchResult[] }>('/batch', { method: 'POST', body: { operations: buildOperations(part) } });
        const out = applyResults(rows, response.results);
        rows = out.rows;
        createdCount += out.created;
      }
    } catch (e) {
      saveError =
        e instanceof ApiError && e.code === 'rate_limited'
          ? 'Trop d’envois : 30 par minute au plus. Patientez puis réessayez.'
          : e instanceof ApiError && e.code === 'network'
            ? 'Connexion impossible au serveur. Les lignes restantes sont conservées.'
            : problemMessage(e);
    } finally {
      saving = false;
    }
    if (createdCount) {
      toast(`${pluralize(createdCount, 'observation enregistrée', 'observations enregistrées')}`, { tone: 'success' });
      void invalidate('observations');
    }
    if (!saveError && !rows.some((r) => !isBlank(r))) navigate('/observations');
  }

  function cancel() {
    if (dirty) leaveOpen = true;
    else navigate('/observations');
  }

  const summaryText = $derived.by(() => {
    if (!summary.total) return 'Aucune ligne';
    const base = `${pluralize(summary.total, 'ligne', 'lignes')} · ${pluralize(summary.valid, 'valide', 'valides')} · ${summary.invalid} en erreur`;
    if (!summary.messages.length) return base;
    const shown = summary.messages.slice(0, 3).join(' ; ');
    return `${base} : ${shown}${summary.messages.length > 3 ? ' …' : ''}`;
  });
</script>

<div class="page" data-testid={TID.series.screen}>
  <div class="head">
    <h1>Saisie en série</h1>
    <div class="actions">
      <Button icon={ClipboardPasteIcon} onclick={() => (pasteOpen = true)} disabled={!reference} testid={TID.series.pasteOpen}>Coller depuis un tableur</Button>
      <Button icon={DownloadIcon} onclick={() => downloadText(templateCsv(), 'modele-saisie-serie.csv')} testid={TID.series.template}>Modèle CSV</Button>
      <Button variant="quiet" icon={CircleHelpIcon} onclick={() => (helpOpen = true)} testid={TID.series.help}>Aide</Button>
    </div>
  </div>

  {#if loadError}
    <ErrorState title="Référentiel indisponible" message={loadError} onretry={load} />
  {:else if !reference}
    <Skeleton variant="rows" rows={6} label="Chargement du référentiel" />
  {:else}
    {#each fixes as fix, i (fix.field + fix.from)}
      <Banner tone="info">
        {fix.field === 'species' ? 'Espèce' : fix.field === 'sex' ? 'Sexe/âge' : 'Marquage'} « {fix.from} » ({pluralize(fix.rows, 'ligne', 'lignes')}) : remplacer par <strong>{fix.toLabel}</strong> pour toutes les lignes ?
        {#snippet action()}
          <Button size="sm" onclick={() => (rows = applyFix(rows, fix))} testid={i === 0 ? TID.series.fix : `${TID.series.fix}.${i}`}>{fix.from} → {fix.toLabel}</Button>
        {/snippet}
      </Banner>
    {/each}

    {#if saveError}<Banner tone="error" testid={TID.series.error}>{saveError}</Banner>{/if}

    {#if !rows.length}
      <div class="empty">
        <EmptyState
          icon={TableIcon}
          align="center"
          title="Collez des observations depuis votre tableur"
          text="Copiez une plage de cellules (date, heure, position, espèce…) puis collez-la sur cette page, ou saisissez les lignes une à une."
          testid={TID.series.empty}
        >
          {#snippet action()}
            <div class="buttons">
              <Button variant="primary" icon={ClipboardPasteIcon} onclick={() => (pasteOpen = true)}>Coller depuis un tableur</Button>
              <Button onclick={addEmpty}>Ajouter une ligne</Button>
            </div>
          {/snippet}
        </EmptyState>
      </div>
    {:else}
      <SeriesGrid bind:this={grid} bind:rows {validations} reference={reference} onremove={(i) => (rows = rows.filter((_, k) => k !== i))} onadd={addEmpty} />
    {/if}

    <div class="foot">
      <p class="summary" title={summary.messages.join(' ; ')} aria-live="polite" data-testid={TID.series.summary}>{summaryText}</p>
      <div class="buttons">
        {#if unplaced.length}
          <Button icon={MapPinIcon} onclick={() => (placeOpen = true)} testid={TID.series.mapPlace}>Placer sur la carte ({unplaced.length})</Button>
        {/if}
        <Button variant="secondary" onclick={cancel} testid={TID.series.cancel}>Annuler</Button>
        <Button variant="primary" loading={saving} disabled={!validRows.length} onclick={save} testid={TID.series.save}>
          Enregistrer {pluralize(validRows.length, 'observation valide', 'observations valides')}
        </Button>
      </div>
    </div>
  {/if}
</div>

<PasteDialog bind:open={pasteOpen} onimport={processText} />
<HelpDialog bind:open={helpOpen} />
<MappingDialog bind:open={mappingOpen} table={pendingTable} plan={pendingPlan} onapply={applyMapping} />
<PlaceDialog bind:open={placeOpen} {rows} targets={unplaced} onplace={place} />
<ConfirmDialog
  bind:open={leaveOpen}
  title="Abandonner la saisie ?"
  message="Les lignes non enregistrées seront perdues."
  confirmLabel="Abandonner"
  cancelLabel="Continuer la saisie"
  danger
  onconfirm={() => navigate('/observations')}
/>

<style>
  .page {
    display: flex;
    flex-direction: column;
    gap: var(--space-3);
    padding: var(--space-4) var(--gutter);
    min-width: 0;
  }
  .head {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-4);
    flex-wrap: wrap;
  }
  h1 {
    margin: 0;
    font: var(--title-md);
  }
  .actions,
  .buttons {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    flex-wrap: wrap;
  }
  .empty {
    border: 1px dashed var(--control-border);
    border-radius: var(--radius-card);
    padding: var(--space-8) var(--space-4);
    background: var(--surface);
  }
  .foot {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-4);
  }
  .foot .buttons {
    flex: none;
    flex-wrap: nowrap;
  }
  .summary {
    margin: 0;
    flex: 1 1 0;
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    font: var(--text-sm);
    color: var(--text-muted);
  }
</style>
