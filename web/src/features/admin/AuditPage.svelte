<script lang="ts">
  import DownloadIcon from '@lucide/svelte/icons/download';
  import { href } from '../../app/router.svelte';
  import { useQuery } from '../../lib/data';
  import { toCsv } from '../../lib/export/csv';
  import { exportFileName } from '../../lib/export/filename';
  import { downloadText } from '../../lib/export/download';
  import DataTable from '../../lib/table/DataTable.svelte';
  import type { ColumnDef, OpenRequest } from '../../lib/table/types';
  import Button from '../../lib/ui/Button.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import DateField from '../../lib/ui/DateField.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import Select from '../../lib/ui/Select.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import Tabs from '../../lib/ui/Tabs.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { formatDate, formatDateTime } from '../../lib/ui/format';
  import { adminMessage, getAudit, getEvents, getSectors, getUsers, TARGET_LABEL, type AdminEvent, type AuditEntry } from './api';
  import { auditDetail, detailSummary } from './auditDetail';
  import { journalAction } from './cards';
  import { tabFromParams } from '../../lib/url/auditTarget';
  import { readParams, setParams } from '../../lib/url';
  import { fullReference, loadFullReference } from '../../lib/table/reference.svelte';
  import { col, createGrid, defaultActive, gridHeight } from '../account/kit/grid.svelte';
  import { TID } from './testids';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import './admin.css';

  const initial = readParams();
  let tab = $state(tabFromParams(initial) === 'telechargements' ? 'downloads' : 'events');
  let actor = $state('');
  let target = $state('');
  let from = $state('');
  let to = $state('');
  let events = $state<AdminEvent[]>([]);
  let downloads = $state<AuditEntry[]>([]);
  let cursor = $state<string | null>(null);
  let loading = $state(false);
  let error = $state<string | null>(null);
  let opened = $state<AdminEvent | null>(null);
  let detailOpen = $state(false);
  let activeEvent = $state<string | null>(null);

  defaultActive(
    () => events.map((e) => e.id),
    () => activeEvent,
    (id) => (activeEvent = id),
  );

  let seq = 0;

  const admins = useQuery(() => 'admin/users-admins', (s) => getUsers({ role: 'admin', limit: 100 }, s));
  const actorOptions = $derived((admins.data?.items ?? []).map((u) => ({ value: u.id, label: u.pseudonym })));
  const rows = $derived(tab === 'events' ? events : downloads);
  const sectorsQuery = useQuery(() => 'admin/sectors', (s) => getSectors(s));
  const sectorNames = $derived(Object.fromEntries((sectorsQuery.data?.features ?? []).map((f) => [f.id, f.properties.name])));
  void loadFullReference();
  const reasons = $derived(Object.fromEntries((fullReference.value?.report_reasons ?? []).map((r) => [r.code, r.label_fr])));
  const userNames = $derived(Object.fromEntries((admins.data?.items ?? []).map((u) => [u.id, u.pseudonym])));
  const linesOf = (e: AdminEvent) => auditDetail(e.detail, { sectors: sectorNames, reasons, users: userNames, action: e.action });

  const eventColumns: ColumnDef<AdminEvent>[] = [
    col('at', 'Date', 150, (e) => e.at, { text: (e) => formatDateTime(e.at) }),
    col('actor', 'Acteur', 140, (e) => e.actor_pseudonym),
    col('action', 'Action', 330, journalAction),
    col('target', 'Cible', 190, (e) => `${TARGET_LABEL[e.target_type] ?? e.target_type} ${e.target_id.slice(-8)}`, { rich: true }),
    col('detail', 'Détail', 460, (e) => detailSummary(linesOf(e)), { text: (e) => detailSummary(linesOf(e)) || '–' }),
  ];
  const downloadColumns: ColumnDef<AuditEntry>[] = [
    col('day', 'Jour', 110, (a) => a.day, { text: (a) => formatDate(a.day) }),
    col('first_at', 'Premier téléchargement', 180, (a) => a.first_at, { text: (a) => formatDateTime(a.first_at) }),
    col('actor', 'Membre', 150, (a) => a.actor_pseudonym),
    col('entity', 'Fichier', 300, (a) => a.entity_id, { mono: true }),
  ];
  const eventGrid = createGrid(() => eventColumns);
  const downloadGrid = createGrid(() => downloadColumns);
  const downloadKey = (a: AuditEntry) => `${a.actor_id}|${a.entity_type}|${a.entity_id}|${a.day}`;

  function openEvent(req: OpenRequest) {
    const found = events.find((e) => e.id === req.id);
    if (!found || !linesOf(found).length) return;
    opened = found;
    detailOpen = true;
  }

  function query(after: string | null): Record<string, string | number | null> {
    const q: Record<string, string | number | null> = { limit: 50, actor_id: actor || null, from: from || null, to: to || null, cursor: after };
    if (tab === 'events') q.target_id = target.trim() || null;
    return q;
  }

  async function load(more: boolean) {
    const mine = ++seq;
    loading = true;
    error = null;
    try {
      if (tab === 'events') {
        const page = await getEvents(query(more ? cursor : null));
        if (mine !== seq) return;
        events = more ? [...events, ...page.items] : page.items;
        cursor = page.next_cursor;
      } else {
        const page = await getAudit(query(more ? cursor : null));
        if (mine !== seq) return;
        downloads = more ? [...downloads, ...page.items] : page.items;
        cursor = page.next_cursor;
      }
    } catch (e) {
      if (mine === seq) error = adminMessage(e);
    } finally {
      if (mine === seq) loading = false;
    }
  }

  $effect(() => {
    void [tab, actor, from, to];
    void load(false);
  });

  $effect(() => {
    setParams({ journal: tab === 'downloads' ? 'telechargements' : null }, 'replace');
  });

  let targetTimer: ReturnType<typeof setTimeout> | undefined;
  function onTarget() {
    clearTimeout(targetTimer);
    targetTimer = setTimeout(() => load(false), 300);
  }

  function auditScope(): string[] {
    return [actor && `acteur ${actor}`, target && `cible ${target}`, from && `du ${from}`, to && `au ${to}`].filter((x): x is string => !!x);
  }

  function exportCsv() {
    if (tab === 'events') {
      const header = ['date', 'acteur', 'action', 'type_cible', 'cible', 'detail'];
      const body = events.map((e) => [e.at, e.actor_pseudonym, journalAction(e), TARGET_LABEL[e.target_type] ?? e.target_type, e.target_id, detailSummary(linesOf(e))]);
      downloadText(toCsv(header, body), exportFileName('journal-actions', auditScope(), 'csv'));
    } else {
      const header = ['jour', 'premier_telechargement', 'membre', 'fichier'];
      const body = downloads.map((a) => [a.day, a.first_at, a.actor_pseudonym, a.entity_id]);
      downloadText(toCsv(header, body), exportFileName('journal-telechargements', auditScope(), 'csv'));
    }
  }

  function reset() {
    actor = '';
    target = '';
    from = '';
    to = '';
  }

</script>

<section class="adm-page" data-testid={TID.audit.screen}>
  <PageHead title="Journal" lead="Actions d’administration et téléchargements de données (conservés 1 an).">
    {#snippet actions()}
      <Button icon={DownloadIcon} disabled={!rows.length} onclick={exportCsv} testid={TID.audit.exportCsv}>Exporter CSV</Button>
    {/snippet}
  </PageHead>

  <Tabs
    label="Journaux"
    bind:value={tab}
    tabs={[
      { value: 'events', label: 'Actions d’administration' },
      { value: 'downloads', label: 'Téléchargements' },
    ]}
    testid="admin.audit.tab"
  />

  <div class="adm-toolbar">
    <div class="sel"><Select label="Acteur" bind:value={actor} options={actorOptions} placeholder="Tous" testid={TID.audit.actor} /></div>
    {#if tab === 'events'}
      <div class="grow"><TextField label="Cible (identifiant)" bind:value={target} oninput={onTarget} autocomplete="off" mono testid={TID.audit.target} /></div>
    {/if}
    <DateField label="Du" bind:value={from} testid={TID.audit.from} />
    <DateField label="Au" bind:value={to} testid={TID.audit.to} />
    {#if actor || target || from || to}<Button variant="quiet" onclick={reset}>Effacer les filtres</Button>{/if}
  </div>

  {#if error && !rows.length}
    <ErrorState title="Journal indisponible" message={error} onretry={() => load(false)} />
  {:else if loading && !rows.length}
    <Skeleton variant="rows" rows={8} />
  {:else if !rows.length}
    <EmptyState title="Aucune entrée" text="Aucune ligne ne correspond à ces filtres sur la période." />
  {:else}
    {#if tab === 'events'}
      <DataTable
        rows={eventGrid.sorted(events)}
        columns={eventColumns}
        visible={eventGrid.visible}
        rowId={(e) => e.id}
        bind:activeId={activeEvent}
        density={eventGrid.density}
        sort={eventGrid.sort}
        onsort={eventGrid.setSort}
        ondensity={eventGrid.setDensity}
        onvisible={eventGrid.setVisible}
        defaultVisible={eventGrid.defaults}
        onopen={openEvent}
        label="Actions d’administration"
        noun={['action', 'actions']}
        height={gridHeight(events.length, eventGrid.density, 14)}
        rowLabel={(e) => `${e.actor_pseudonym} : ${journalAction(e)}`}
        testids={{ row: (_id, i) => TID.audit.row(i) }}
      >
        {#snippet cell(e)}
          <span class="target">
            <span class="muted">{TARGET_LABEL[e.target_type] ?? e.target_type}</span>
            {#if e.target_type === 'user'}<a class="mono idl" href={href(`/admin/utilisateurs/${e.target_id}`)}>{e.target_id.slice(-8)}</a>{:else}<span class="mono">{e.target_id.slice(-8)}</span>{/if}
          </span>
        {/snippet}
      </DataTable>
    {:else}
      <DataTable
        rows={downloadGrid.sorted(downloads)}
        columns={downloadColumns}
        visible={downloadGrid.visible}
        rowId={downloadKey}
        density={downloadGrid.density}
        sort={downloadGrid.sort}
        onsort={downloadGrid.setSort}
        ondensity={downloadGrid.setDensity}
        onvisible={downloadGrid.setVisible}
        defaultVisible={downloadGrid.defaults}
        label="Téléchargements de données"
        noun={['téléchargement', 'téléchargements']}
        height={gridHeight(downloads.length, downloadGrid.density, 14)}
        rowLabel={(a) => `${a.actor_pseudonym} : ${a.entity_id}`}
        testids={{ row: (_id, i) => TID.audit.row(i) }}
      />
    {/if}
    <div class="adm-foot">
      <span>{cursor ? 'La liste continue.' : ''}</span>
      {#if error}<span class="adm-danger" role="alert">{error}</span>{/if}
      {#if cursor}<Button size="sm" loading={loading} onclick={() => load(true)} testid={TID.audit.more}>Charger plus</Button>{/if}
    </div>
  {/if}
</section>

<Dialog bind:open={detailOpen} title={opened ? journalAction(opened) : 'Détail'} description={opened ? `${opened.actor_pseudonym}, ${formatDateTime(opened.at)}` : undefined} width={520} testid="admin.audit.detail">
  {#if opened}
    <dl class="lines">
      {#each linesOf(opened) as line (line.key)}
        <dt>{line.label}</dt>
        <dd>{line.value}</dd>
      {/each}
    </dl>
  {/if}
  {#snippet footer()}
    <Button onclick={() => (detailOpen = false)}>Fermer</Button>
  {/snippet}
</Dialog>

<style>
  .target {
    display: inline-flex;
    align-items: baseline;
    gap: var(--space-2);
  }
  .idl {
    color: var(--primary);
  }
  .lines {
    display: grid;
    grid-template-columns: max-content 1fr;
    gap: var(--space-1) var(--space-4);
    margin: 0;
    font: var(--text-md);
  }
  .lines dt {
    color: var(--text-muted);
  }
  .lines dd {
    margin: 0;
    min-width: 0;
    overflow-wrap: anywhere;
  }
</style>
