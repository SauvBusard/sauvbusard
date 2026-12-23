<script lang="ts">
  import BookmarkIcon from '@lucide/svelte/icons/bookmark';
  import FileUpIcon from '@lucide/svelte/icons/file-up';
  import LinkIcon from '@lucide/svelte/icons/link';
  import PlayIcon from '@lucide/svelte/icons/play';
  import SaveIcon from '@lucide/svelte/icons/save';
  import SparklesIcon from '@lucide/svelte/icons/sparkles';
  import SquareIcon from '@lucide/svelte/icons/square';
  import ChevronDownIcon from '@lucide/svelte/icons/chevron-down';
  import { onMount } from 'svelte';
  import { SQL_ROW_LIMIT } from '../../app/config';
  import { api } from '../../lib/api';
  import { toCsv, type Cell } from '../../lib/export/csv';
  import { exportNotice } from '../../lib/opendata/notice';
  import { downloadBlob, downloadText } from '../../lib/export/download';
  import { exportDisabledReason, exportFileName } from '../../lib/export/filename';
  import { decodeQuery, encodeQuery } from '../../lib/export/share';
  import { cancelQuery, readableError } from '../../lib/opendata/duckdb';
  import { palette, LIGHT } from '../../lib/opendata/plot.svelte';
  import { snapshot } from '../../lib/opendata/snapshot.svelte';
  import {
    buildCompletionSchema,
    errorPosition,
    exportParquet,
    introspect,
    loadLocalCsv,
    LOCAL_TABLE,
    runLimited,
    type TableInfo,
  } from '../../lib/opendata/sqlTools';
  import { session } from '../../lib/session/index.svelte';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import ConfirmDialog from '../../lib/ui/ConfirmDialog.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import { formatDate, formatInt } from '../../lib/ui/format';
  import Menu, { type MenuItem } from '../../lib/ui/Menu.svelte';
  import Tabs from '../../lib/ui/Tabs.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { categories, chartOptions, colorRange, composePng, defaultAxes, type ChartKind } from './chart';
  import ChartPanel from './ChartPanel.svelte';
  import CodeEditor from './CodeEditor.svelte';
  import { describeColumn } from './describe';
  import { SQL_EXAMPLES } from './examples';
  import {
    loadHistory,
    loadLocalSaved,
    pushHistory,
    saveHistory,
    saveLocalSaved,
    uuidv7,
    withoutSaved,
    withSaved,
    type HistoryEntry,
    type SavedQuery,
  } from './history';
  import SchemaTree from './SchemaTree.svelte';
  import { SQL_AI } from '../analysis/ai/testids';
  import { TID } from './testids';
  import VirtualTable from './VirtualTable.svelte';

  const DEFAULT_SQL = 'SELECT * FROM observations LIMIT 100;';

  let editor = $state<import('./editor').EditorHandle | null>(null);
  let doc = $state(DEFAULT_SQL);
  let tables = $state<TableInfo[]>([]);
  let running = $state(false);
  let cancelled = false;
  let error = $state('');
  let errorWhere = $state('');
  let failedSql = $state('');
  let columns = $state<string[]>([]);
  let rows = $state<Cell[][]>([]);
  let truncated = $state(false);
  let hasResult = $state(false);
  let elapsed = $state(0);
  let ranSql = $state('');
  let tab = $state('result');
  let kind = $state<ChartKind>('bar');
  let xCol = $state('');
  let yCol = $state('');
  let colorCol = $state('');
  let history = $state<HistoryEntry[]>([]);
  let saved = $state<SavedQuery[]>([]);
  let localLoaded = $state(false);
  let manageOpen = $state(false);
  let pendingDelete = $state<SavedQuery | null>(null);
  let deleteOpen = $state(false);
  let deleting = $state(false);
  let saveOpen = $state(false);
  let saveName = $state('');
  let saving = $state(false);
  let fileInput: HTMLInputElement | undefined = $state();
  let shareLink = $state('');
  let token = 0;
  let root: HTMLElement | undefined = $state();

  const connected = $derived(session.status === 'authenticated');
  const generated = $derived(snapshot.manifest ? formatDate(snapshot.manifest.generated_at) : '');
  const schema = $derived(buildCompletionSchema(tables, describeColumn));
  const exampleItems = $derived<MenuItem[]>(
    SQL_EXAMPLES.map((ex, i) => ({ id: `ex${i}`, label: ex.title, testid: TID.sql.example(i), onselect: () => load(ex.sql) })),
  );
  const savedItems = $derived<MenuItem[]>(
    saved.length
      ? saved.map((q, i) => ({ id: q.id, label: q.local ? `${q.name} (ce navigateur)` : q.name, testid: TID.sql.savedRow(i), onselect: () => load(q.sql) }))
      : [{ id: 'none', label: 'Aucune requête enregistrée', disabled: true, onselect: () => {} }],
  );
  const savedMenu = $derived<MenuItem[]>(
    saved.length ? [...savedItems, { id: 'manage', label: 'Gérer mes requêtes…', separatorBefore: true, testid: TID.sql.manage, onselect: () => (manageOpen = true) }] : savedItems,
  );
  const tabs = $derived([
    { value: 'result', label: 'Résultat' },
    { value: 'chart', label: 'Graphe' },
    { value: 'history', label: 'Historique', count: history.length },
  ]);

  onMount(() => {
    const shared = decodeQuery(window.location.hash);
    if (shared !== null) doc = shared;
    history = loadHistory();
    void refreshSchema();
    void refreshSaved();
  });

  $effect(() => {
    void connected;
    void refreshSaved();
  });

  async function refreshSchema() {
    try {
      tables = await introspect();
    } catch {
      tables = [];
    }
  }

  async function refreshSaved() {
    const local = loadLocalSaved();
    if (!connected) {
      saved = local;
      return;
    }
    try {
      const remote = await api<{ id: string; name: string; state: string }[]>('/me/views', { query: { kind: 'sql' } });
      saved = [...remote.map((v) => ({ id: v.id, name: v.name, sql: v.state, local: false })), ...local];
    } catch {
      saved = local;
    }
  }

  function load(sql: string) {
    doc = sql;
    editor?.setValue(sql);
    setTimeout(() => editor?.focus(), 0);
  }

  async function run(selectionOnly = false) {
    if (running) return;
    const text = (selectionOnly ? editor?.selection() : '') || editor?.value() || doc;
    if (!text.trim()) return;
    const mine = ++token;
    running = true;
    cancelled = false;
    error = '';
    errorWhere = '';
    failedSql = '';
    editor?.clearError();
    const started = performance.now();
    try {
      const res = await runLimited(text);
      if (mine !== token) return;
      columns = res.columns;
      rows = res.rows;
      truncated = res.truncated;
      hasResult = true;
      ranSql = text;
      elapsed = Math.round(performance.now() - started);
      const axes = defaultAxes(res.columns, res.rows);
      xCol = axes.x;
      yCol = axes.y;
      colorCol = '';
      history = pushHistory(history, { sql: text, at: new Date().toISOString(), ms: elapsed, rows: res.rows.length });
      saveHistory(history);
      if (text.includes(LOCAL_TABLE) || /create\s+(or\s+replace\s+)?table/i.test(text)) void refreshSchema();
    } catch (e) {
      if (mine !== token) return;
      if (cancelled) {
        error = 'Requête annulée.';
      } else {
        const message = readableError(e);
        error = message.split('\nLINE')[0] ?? message;
        failedSql = text;
        const pos = errorPosition(message, text);
        if (pos) {
          errorWhere = `ligne ${pos.line}, colonne ${pos.column}`;
          if (!selectionOnly) editor?.markError(pos.offset, pos.offset + pos.length, error);
        }
      }
    } finally {
      if (mine === token) running = false;
    }
  }

  async function copyForAssistant() {
    try {
      const [{ loadAiGuide }, { errorPrompt }] = await Promise.all([import('../analysis/ai/data'), import('../analysis/ai/prompt')]);
      const { guide } = await loadAiGuide();
      await navigator.clipboard.writeText(errorPrompt(guide, snapshot.manifest?.generated_at ?? null, failedSql, error));
      toast('Guide, requête et erreur copiés pour votre assistant.', { tone: 'success' });
    } catch {
      toast('Impossible de copier pour l’assistant.', { tone: 'error' });
    }
  }

  async function cancel() {
    cancelled = true;
    await cancelQuery().catch(() => undefined);
  }

  async function share() {
    const sql = editor?.value() ?? doc;
    shareLink = `${window.location.origin}${window.location.pathname}${encodeQuery(sql)}`;
    window.history.replaceState(window.history.state, '', `${window.location.pathname}${window.location.search}${encodeQuery(sql)}`);
    try {
      await navigator.clipboard.writeText(shareLink);
      toast('Lien de partage copié.', { tone: 'success' });
    } catch {
      toast('Lien de partage dans la barre d’adresse.', { tone: 'neutral' });
    }
  }

  function sqlScope(): string[] {
    const from = /\bfrom\s+([a-z_]+)/i.exec(ranSql ?? '');
    return from ? [from[1]!] : [];
  }

  function exportCsv() {
    exportNotice();
    downloadText(toCsv(columns, rows), exportFileName('requete', sqlScope(), 'csv'));
  }

  async function exportParquetFile() {
    try {
      exportNotice();
      const bytes = await exportParquet(ranSql);
      downloadBlob(new Blob([bytes as BlobPart], { type: 'application/vnd.apache.parquet' }), exportFileName('requete', sqlScope(), 'parquet'));
    } catch (e) {
      toast(`Export Parquet impossible : ${readableError(e)}`, { tone: 'error' });
    }
  }

  async function exportPng() {
    try {
      const Plot = await import('@observablehq/plot');
      const spec = { kind, columns, rows, x: xCol, y: yCol, color: colorCol };
      const options = chartOptions(Plot, spec, LIGHT, 1100, 480);
      if (!options) {
        toast('Aucun graphe à exporter : choisissez les axes dans l’onglet Graphe.', { tone: 'error' });
        return;
      }
      exportNotice();
      const node = Plot.plot(options);
      const svg = node instanceof SVGSVGElement ? node : node.querySelector('svg');
      if (!svg) return;
      const cats = categories(spec);
      const range = colorRange(cats, LIGHT);
      const blob = await composePng(
        svg,
        {
          title: kind === 'hist' ? `Histogramme de ${xCol}` : `${yCol} selon ${xCol}`,
          subtitle: `Requête personnalisée · n = ${formatInt(rows.length)}${truncated ? ' (tronqué)' : ''}`,
          footer: `Données du ${generated} · Usage réservé à la conservation, ne pas diffuser`,
          legend: cats.map((label, i) => ({ label, color: range[i]! })),
        },
        LIGHT,
      );
      downloadBlob(blob, exportFileName('requete', sqlScope(), 'png'));
    } catch (e) {
      toast(`Export PNG impossible : ${readableError(e)}`, { tone: 'error' });
    }
  }

  async function onfile(event: Event & { currentTarget: HTMLInputElement }) {
    const file = event.currentTarget.files?.[0];
    event.currentTarget.value = '';
    if (!file) return;
    try {
      const n = await loadLocalCsv(file);
      localLoaded = true;
      await refreshSchema();
      toast(`Table ${LOCAL_TABLE} créée (${formatInt(n)} lignes).`, { tone: 'success' });
    } catch (e) {
      toast(`Fichier illisible : ${readableError(e)}`, { tone: 'error' });
    }
  }

  function openSave() {
    saveName = '';
    saveOpen = true;
  }

  async function confirmSave() {
    const name = saveName.trim();
    const sql = editor?.value() ?? doc;
    if (!name || !sql.trim()) return;
    saving = true;
    try {
      const id = uuidv7();
      if (connected) {
        await api(`/me/views/${id}`, { method: 'PUT', body: { kind: 'sql', name, state: sql, pinned: false } });
      } else {
        saveLocalSaved([{ id, name, sql, local: true }, ...loadLocalSaved()]);
      }
      await refreshSaved();
      saveOpen = false;
      toast('Requête enregistrée.', { tone: 'success' });
    } catch (e) {
      toast(`Enregistrement impossible : ${readableError(e)}`, { tone: 'error' });
    } finally {
      saving = false;
    }
  }

  async function putSaved(query: SavedQuery) {
    if (query.local) saveLocalSaved(withSaved(loadLocalSaved(), query));
    else await api(`/me/views/${query.id}`, { method: 'PUT', body: { kind: 'sql', name: query.name, state: query.sql, pinned: false } });
    await refreshSaved();
  }

  async function confirmDelete() {
    const query = pendingDelete;
    if (!query) return;
    deleting = true;
    try {
      if (query.local) saveLocalSaved(withoutSaved(loadLocalSaved(), query.id));
      else await api(`/me/views/${query.id}`, { method: 'DELETE' });
      await refreshSaved();
      deleteOpen = false;
      toast(`Requête « ${query.name} » supprimée.`, {
        tone: 'success',
        undo: async () => {
          try {
            await putSaved(query);
          } catch (e) {
            toast(`Restauration impossible : ${readableError(e)}`, { tone: 'error' });
          }
        },
      });
    } catch (e) {
      toast(`Suppression impossible : ${readableError(e)}`, { tone: 'error' });
    } finally {
      deleting = false;
    }
  }

  function reload(entry: HistoryEntry) {
    load(entry.sql);
    tab = 'result';
  }

  function onkeydown(event: KeyboardEvent) {
    if (event.defaultPrevented || !root?.contains(event.target as Node) || !(event.ctrlKey || event.metaKey) || event.key !== 'Enter') return;
    event.preventDefault();
    void run(event.shiftKey);
  }

  const rowLabel = $derived(`${formatInt(rows.length)} ${rows.length > 1 ? 'lignes' : 'ligne'}`);
</script>

<svelte:window onkeydown={onkeydown} />

<section class="sql" data-testid={TID.sql.screen} bind:this={root}>
  <header class="top">
    <div class="titles">
      <h1 tabindex="-1">Atelier SQL</h1>
      <p class="meta tnum" data-testid={TID.sql.snapshotDate}>Données du {generated} · Réservées aux membres · DuckDB dans votre navigateur</p>
    </div>
    <div class="actions">
      <Menu label="Exemples de requêtes" items={exampleItems} align="end" testid="sql.examples.list">
        {#snippet trigger({ props })}
          <Button size="sm" iconEnd={ChevronDownIcon} testid={TID.sql.examples} {...props}>Exemples</Button>
        {/snippet}
      </Menu>
      <Menu label="Mes requêtes" items={savedMenu} align="end" testid="sql.saved.list">
        {#snippet trigger({ props })}
          <Button size="sm" icon={BookmarkIcon} iconEnd={ChevronDownIcon} testid={TID.sql.saved} {...props}>Mes requêtes</Button>
        {/snippet}
      </Menu>
      <Button size="sm" icon={SparklesIcon} href="/analyse/aide-ia" testid={SQL_AI.help} title="Aide IA pour écrire des requêtes (g puis i)">Aide IA</Button>
      <Button size="sm" icon={FileUpIcon} testid={TID.sql.loadFile} onclick={() => fileInput?.click()}>Charger un fichier CSV</Button>
      <input
        bind:this={fileInput}
        class="sr-only"
        type="file"
        accept=".csv,.tsv,text/csv"
        tabindex="-1"
        aria-hidden="true"
        data-testid={`${TID.sql.loadFile}.input`}
        onchange={onfile}
      />
    </div>
  </header>

  <div class="bench">
    <aside class="side"><SchemaTree {tables} oninsert={(t) => editor?.insert(t)} /></aside>

    <div class="main">
      <div class="editor-wrap">
        <CodeEditor value={doc} {schema} bind:handle={editor} onchange={(v) => (doc = v)} onrun={run} testid={TID.sql.editor} />
      </div>

      <div class="toolbar">
        <Button variant="primary" size="sm" icon={PlayIcon} testid={TID.sql.run} disabled={running} onclick={() => run(false)}>
          Exécuter <span class="hint">Ctrl+⏎</span>
        </Button>
        {#if running}
          <Button size="sm" icon={SquareIcon} testid={TID.sql.cancel} onclick={cancel}>Annuler</Button>
          <span class="status" role="status">Exécution en cours…</span>
        {/if}
        <Button size="sm" icon={SaveIcon} testid={TID.sql.save} onclick={openSave}>Enregistrer…</Button>
        <Button size="sm" icon={LinkIcon} testid={TID.sql.share} data-href={shareLink} onclick={share}>Partager</Button>
        <span class="spacer"></span>
        {#if hasResult && !running}
          <span class="stats tnum">{elapsed} ms · {rowLabel}</span>
        {/if}
      </div>

      {#if error}
        <div class="alert" role="alert" data-testid={TID.sql.error} data-position={errorWhere}>
          <strong>Erreur</strong> <span>{error}</span>
          {#if errorWhere}<span class="where">({errorWhere})</span>{/if}
          {#if failedSql}
            <div class="ai-row">
              <Button size="sm" icon={SparklesIcon} testid={SQL_AI.copyError} onclick={copyForAssistant}>Copier pour mon assistant</Button>
              <span class="ai-note">Seuls le guide, la requête et ce message sont copiés, jamais de résultat ni de position de nid.</span>
            </div>
          {/if}
        </div>
      {/if}
      {#if localLoaded}
        <Banner tone="warning" testid={TID.sql.localBanner}>
          Données privées chargées dans cet onglet : ne partagez pas de capture. Le fichier reste dans la mémoire de l'onglet, le lien de partage ne le contient pas.
        </Banner>
      {/if}

      <div class="results">
        <div class="results-head">
          <Tabs {tabs} bind:value={tab} label="Affichage du résultat" testid={TID.sql.tabs} />
          <div class="exports">
            <Button size="sm" variant="quiet" testid={TID.sql.exportCsv} disabled={!hasResult} title={exportDisabledReason(hasResult ? 1 : 0) ?? undefined} onclick={exportCsv}>CSV</Button>
            <Button size="sm" variant="quiet" testid={TID.sql.exportParquet} disabled={!hasResult} title={exportDisabledReason(hasResult ? 1 : 0) ?? undefined} onclick={exportParquetFile}>Parquet</Button>
            <Button size="sm" variant="quiet" testid={TID.sql.exportPng} disabled={!hasResult} title={exportDisabledReason(hasResult ? 1 : 0) ?? undefined} onclick={exportPng}>PNG</Button>
          </div>
        </div>
        <div class="results-body">
          {#if tab === 'history'}
            {#if history.length === 0}
              <EmptyState inset title="Aucune requête dans l'historique" text="Les 50 dernières requêtes exécutées dans ce navigateur apparaissent ici." testid={TID.sql.historyEmpty} />
            {:else}
              <ol class="history">
                {#each history as entry, i (entry.at + i)}
                  <li>
                    <button type="button" data-testid={TID.sql.historyRow(i)} onclick={() => reload(entry)}>
                      <code>{entry.sql.replace(/\s+/g, ' ').trim()}</code>
                      <span class="tnum">{new Date(entry.at).toLocaleString('fr-FR', { dateStyle: 'short', timeStyle: 'short', timeZone: 'Europe/Paris' })} · {entry.ms} ms · {formatInt(entry.rows)} lignes</span>
                    </button>
                  </li>
                {/each}
              </ol>
            {/if}
          {:else if !hasResult}
            <EmptyState inset title="Aucun résultat" text="Écrivez une requête puis exécutez-la avec Ctrl+Entrée." />
          {:else if tab === 'chart'}
            <ChartPanel {columns} {rows} bind:kind bind:x={xCol} bind:y={yCol} bind:color={colorCol} />
          {:else}
            <div class="table-wrap">
              <div class="count-row">
                <span class="tnum" data-testid={TID.sql.rowcount}>{rowLabel}</span>
                {#if truncated}
                  <span class="tnum trunc" data-testid={TID.sql.truncated}>{formatInt(SQL_ROW_LIMIT)} premières lignes affichées</span>
                {/if}
              </div>
              <div class="grid"><VirtualTable {columns} {rows} testid={TID.sql.resultTable} /></div>
            </div>
          {/if}
        </div>
      </div>
    </div>
  </div>
</section>

<Dialog bind:open={manageOpen} title="Mes requêtes" width={520} testid={TID.sql.manageDialog}>
  {#if saved.length === 0}
    <p class="muted note">Aucune requête enregistrée.</p>
  {:else}
    <ul class="saved-list">
      {#each saved as q, i (q.id)}
        <li>
          <span class="saved-name">{q.name}{q.local ? ' (ce navigateur)' : ''}</span>
          <Button
            size="sm"
            variant="quiet"
            onclick={() => {
              pendingDelete = q;
              deleteOpen = true;
            }}
            aria-label={`Supprimer la requête ${q.name}`}
            testid={TID.sql.savedDelete(i)}>Supprimer</Button
          >
        </li>
      {/each}
    </ul>
  {/if}
</Dialog>

<ConfirmDialog
  bind:open={deleteOpen}
  title="Supprimer la requête ?"
  message={`« ${pendingDelete?.name ?? ''} » sera supprimée. Vous pourrez annuler juste après.`}
  confirmLabel="Supprimer"
  danger
  busy={deleting}
  onconfirm={confirmDelete}
  testid={TID.sql.savedDeleteConfirm}
/>

<Dialog bind:open={saveOpen} title="Enregistrer la requête" width={420} busy={saving} testid="sql.save.dialog">
  <TextField label="Nom de la requête" bind:value={saveName} required testid={TID.views.name} maxlength={80} onkeydown={(e) => e.key === 'Enter' && confirmSave()} />
  <p class="muted note">{connected ? 'La requête est enregistrée dans votre compte.' : 'Hors connexion, la requête reste dans ce navigateur.'}</p>
  {#snippet footer()}
    <Button size="sm" onclick={() => (saveOpen = false)}>Annuler</Button>
    <Button size="sm" variant="primary" loading={saving} disabled={!saveName.trim()} testid={TID.views.confirm} onclick={confirmSave}>Enregistrer</Button>
  {/snippet}
</Dialog>

<style>
  .saved-list {
    list-style: none;
    margin: 0;
    padding: 0;
    display: grid;
  }
  .saved-list li {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-3);
    padding: var(--space-1) 0;
    border-bottom: 1px solid var(--border);
  }
  .saved-name {
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .sql {
    display: grid;
    grid-template-rows: auto minmax(0, 1fr);
    gap: var(--space-4);
    height: calc(100dvh - var(--topbar-height) - 72px);
    min-height: 560px;
  }
  .top {
    display: flex;
    align-items: flex-end;
    justify-content: space-between;
    gap: var(--space-4);
    flex-wrap: wrap;
  }
  .meta {
    margin-top: 2px;
    font: var(--text-sm);
    color: var(--text-muted);
  }
  .actions {
    display: flex;
    gap: var(--space-2);
    flex-wrap: wrap;
  }
  .bench {
    display: grid;
    grid-template-columns: 248px minmax(0, 1fr);
    gap: var(--space-4);
    min-height: 0;
  }
  .side {
    min-height: 0;
  }
  .main {
    display: flex;
    flex-direction: column;
    gap: var(--space-3);
    min-width: 0;
    min-height: 0;
  }
  .editor-wrap {
    flex: none;
    height: 190px;
    min-height: 120px;
    max-height: 60vh;
    resize: vertical;
    overflow: hidden;
    border: 1px solid var(--control-border);
    border-radius: var(--radius-card);
  }
  .toolbar {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    flex-wrap: wrap;
  }
  .hint {
    margin-left: var(--space-1);
    opacity: 0.8;
    font: var(--text-xs);
  }
  .spacer {
    flex: 1;
  }
  .status,
  .stats {
    font: var(--text-sm);
    color: var(--text-muted);
  }
  .alert {
    padding: var(--space-2) var(--space-3);
    border: 1px solid var(--danger);
    border-radius: var(--radius-card);
    background: var(--danger-surface);
    color: var(--danger);
    font: var(--text-sm);
    white-space: pre-wrap;
  }
  .where {
    opacity: 0.85;
  }
  .ai-row {
    display: flex;
    align-items: center;
    gap: var(--space-3);
    margin-top: var(--space-2);
  }
  .ai-note {
    font: var(--text-xs);
    opacity: 0.85;
  }
  .results {
    display: flex;
    flex: 1;
    flex-direction: column;
    min-height: 200px;
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
    overflow: hidden;
  }
  .results-head {
    display: flex;
    align-items: flex-end;
    justify-content: space-between;
    gap: var(--space-3);
    padding: 0 var(--space-3);
    border-bottom: 1px solid var(--border);
    background: var(--surface-muted);
  }
  .results-head :global(.list) {
    border-bottom: 0;
  }
  .exports {
    display: flex;
    gap: var(--space-1);
    align-items: center;
    height: 36px;
  }
  .results-body {
    flex: 1;
    min-height: 0;
    overflow: auto;
  }
  .table-wrap {
    display: flex;
    flex-direction: column;
    height: 100%;
  }
  .count-row {
    display: flex;
    gap: var(--space-4);
    padding: var(--space-1) var(--space-3);
    border-bottom: 1px solid var(--border);
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .trunc {
    color: var(--warning);
    font-weight: 600;
  }
  .grid {
    flex: 1;
    min-height: 0;
  }
  .history {
    margin: 0;
    padding: 0;
    list-style: none;
  }
  .history button {
    display: grid;
    gap: 2px;
    width: 100%;
    padding: var(--space-2) var(--space-4);
    border: 0;
    border-bottom: 1px solid var(--border);
    background: transparent;
    text-align: left;
  }
  .history button:hover {
    background: var(--surface-muted);
  }
  .history code {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    font-size: 12px;
  }
  .history span {
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .note {
    margin-top: var(--space-2);
    font: var(--text-xs);
  }
  @media (max-width: 1099px) {
    .bench {
      grid-template-columns: 200px minmax(0, 1fr);
    }
  }
</style>
