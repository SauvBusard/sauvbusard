<script lang="ts">
  import { untrack } from 'svelte';
  import ArrowLeftIcon from '@lucide/svelte/icons/arrow-left';
  import FlagIcon from '@lucide/svelte/icons/flag';
  import ShieldCheckIcon from '@lucide/svelte/icons/shield-check';
  import { ApiError } from '../../lib/api';
  import { invalidate, useQuery } from '../../lib/data';
  import { manager } from '../../lib/session/index.svelte';
  import DataTable from '../../lib/table/DataTable.svelte';
  import type { ColumnDef } from '../../lib/table/types';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatInt } from '../../lib/ui/format';
  import Kbd from '../../lib/ui/Kbd.svelte';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import Select from '../../lib/ui/Select.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { adminMessage } from '../admin/api';
  import TypeIcon from '../trash/TypeIcon.svelte';
  import { afterRemoval, moveActive } from '../admin/approvalsNav';
  import Confirm from '../admin/Confirm.svelte';
  import '../admin/admin.css';
  import { col, createGrid, gridHeight } from '../account/kit/grid.svelte';
  import { listReportGroups, resolveReports, type ReportPage } from './api';
  import ReportDetail from './ReportDetail.svelte';
  import {
    ageHours,
    ageLabel,
    availability,
    decisionTitle,
    dominantReason,
    doneMessage,
    effectText,
    filterGroups,
    groupKey,
    isLate,
    reasonSummary,
    reportCount,
    REASONS,
    TARGET_LABEL,
    targetText,
    triageAction,
    type Decision,
    type ReportGroup,
    type ReportReason,
    type ReportStatus,
  } from './logic';
  import { TID } from './testids';

  let status = $state<ReportStatus>('open');
  let reasonFilter = $state('');
  let typeFilter = $state('');

  const query = useQuery(
    () => `admin/reports?status=${status}`,
    (signal) => listReportGroups(status, signal),
  );

  let loaded = $state(false);
  let loadedStatus = $state<ReportStatus | null>(null);
  let all = $state<ReportGroup[]>([]);
  let cursor = $state<string | null>(null);
  let loadingMore = $state(false);
  let active = $state<string | null>(null);
  let detailOpen = $state(false);
  let width = $state(window.innerWidth);
  let table = $state<{ focusRow(id: string): void }>();

  let reason = $state<ReportReason>('inappropriate');
  let note = $state('');
  let pending = $state<Decision | null>(null);
  let confirmOpen = $state(false);
  let confirm = $state<ReturnType<typeof Confirm>>();
  let busy = $state(false);
  let failure = $state<string | null>(null);
  let now = $state(Date.now());

  const narrow = $derived(width < 768);
  const rows = $derived(filterGroups(all, { reason: reasonFilter, type: typeFilter }));
  const ids = $derived(rows.map(groupKey));
  const current = $derived(rows.find((g) => groupKey(g) === active) ?? null);
  const filtered = $derived(rows.length !== all.length);

  const columns: ColumnDef<ReportGroup>[] = [
    col('age', 'Âge', 64, (g) => ageHours(g.first_reported_at, now), { rich: true, text: (g) => ageLabel(ageHours(g.first_reported_at, now)) }),
    col('target', 'Cible', 220, (g) => targetText(g), { rich: true }),
    col('author', 'Auteur', 120, (g) => g.target_author_pseudonym, { defaultVisible: false }),
    col('count', 'Signalements', 170, (g) => reportCount(g), { rich: true, text: (g) => `${reportCount(g)} · ${reasonSummary(g)}` }),
  ];
  const grid = createGrid<ReportGroup>(() => columns);
  const visible = $derived(narrow ? ['age', 'target', 'count'] : grid.visible);

  $effect(() => {
    const data = query.data;
    if (!data) return;
    untrack(() => {
      all = data.items;
      cursor = data.next_cursor;
      loaded = true;
      loadedStatus = status;
      if (active === null || !all.some((g) => groupKey(g) === active)) active = rows[0] ? groupKey(rows[0]) : null;
    });
  });

  $effect(() => {
    void ids;
    untrack(() => {
      if (active !== null && !ids.includes(active)) active = ids[0] ?? null;
      if (active === null && ids.length) active = ids[0]!;
    });
  });

  $effect(() => {
    const g = current;
    untrack(() => {
      reason = g ? dominantReason(g) : 'inappropriate';
      note = '';
      failure = null;
    });
  });

  $effect(() => {
    const timer = setInterval(() => (now = Date.now()), 60_000);
    return () => clearInterval(timer);
  });

  async function loadMore() {
    if (!cursor || loadingMore) return;
    loadingMore = true;
    try {
      const page: ReportPage = await listReportGroups(status, undefined, cursor);
      all = [...all, ...page.items];
      cursor = page.next_cursor;
    } catch (e) {
      toast(adminMessage(e), { tone: 'error' });
    } finally {
      loadingMore = false;
    }
  }

  function setStatus(next: string) {
    if (next === status) return;
    loaded = false;
    all = [];
    active = null;
    detailOpen = false;
    status = next as ReportStatus;
  }

  function ask(decision: Decision) {
    if (!current || busy || status !== 'open') return;
    if (!availability(current)[decision]) return;
    pending = decision;
    failure = null;
    confirmOpen = true;
  }

  async function submit() {
    const group = current;
    const decision = pending;
    if (!group || !decision) return;
    busy = true;
    failure = null;
    try {
      await resolveReports(group, decision, reason, note);
      const key = groupKey(group);
      const next = afterRemoval(ids, [key], key);
      all = all.filter((g) => groupKey(g) !== key);
      active = next;
      detailOpen = narrow && next !== null;
      confirm?.close();
      toast(doneMessage(decision, group), { tone: 'success' });
      if (next && table) table.focusRow(next);
      void manager.reloadMe();
      void invalidate('admin');
    } catch (e) {
      failure = e instanceof ApiError && e.status === 404 ? 'Ce groupe a déjà été traité par un autre administrateur.' : adminMessage(e);
    } finally {
      busy = false;
    }
  }

  function onkeydown(event: KeyboardEvent) {
    if (event.defaultPrevented || confirmOpen || document.querySelector('dialog[open]')) return;
    const target = event.target as HTMLElement | null;
    if (target?.closest('input, textarea, select, [contenteditable]')) return;
    const action = triageAction(event);
    if (!action) return;
    if (action === 'next' || action === 'previous') {
      event.preventDefault();
      active = moveActive(ids, active, action);
      if (active) table?.focusRow(active);
      return;
    }
    if (!current) return;
    event.preventDefault();
    ask(action);
  }

  const forbidden = $derived(query.error instanceof ApiError && query.error.status === 403);
  const errorText = $derived(forbidden ? (query.error as ApiError).code === 'mfa_enrolment_required' ? 'La double authentification est requise pour modérer.' : 'Accès réservé aux administrateurs.' : adminMessage(query.error));
  const showLoading = $derived(!loaded || loadedStatus !== status);

  function open(id: string) {
    active = id;
    if (narrow) detailOpen = true;
  }
</script>

<svelte:window {onkeydown} bind:innerWidth={width} />

<section class="adm-page" data-testid={TID.screen}>
  <PageHead title="Signalements" count={loaded ? all.length : null}>
    Une cible par ligne, la plus ancienne d’abord. <Kbd keys="j" /> <Kbd keys="k" /> pour naviguer, <Kbd keys="d" /> sans suite, <Kbd keys="t" /> corbeille, <Kbd keys="s" /> suspendre, <Kbd keys="b" /> corbeille et suspendre. Un contenu est mis en retrait dès 3 signalements.
  </PageHead>

  <div class="adm-toolbar">
    <div class="sel"><Select label="État" value={status} onchange={(e) => setStatus(e.currentTarget.value)} options={[{ value: 'open', label: 'Ouverts' }, { value: 'dismissed', label: 'Sans suite' }, { value: 'actioned', label: 'Mesure prise' }]} testid={TID.filter.status} /></div>
    <div class="sel"><Select label="Motif" bind:value={reasonFilter} placeholder="Tous les motifs" options={REASONS.map((r) => ({ value: r.code, label: r.label }))} testid={TID.filter.reason} /></div>
    <div class="sel"><Select label="Cible" bind:value={typeFilter} placeholder="Toutes les cibles" options={Object.entries(TARGET_LABEL).map(([value, label]) => ({ value, label }))} testid={TID.filter.type} /></div>
  </div>

  {#if query.error && showLoading}
    <ErrorState title={forbidden ? 'Accès refusé' : undefined} message={errorText} onretry={forbidden ? undefined : () => query.refresh()} testid={TID.error} />
  {:else if showLoading}
    <Skeleton variant="rows" rows={6} />
  {:else if !all.length}
    <EmptyState
      icon={ShieldCheckIcon}
      title={status === 'open' ? 'Aucun signalement à traiter' : 'Aucun signalement dans cet état'}
      text={status === 'open' ? 'Tout est à jour. Les nouveaux signalements apparaîtront ici.' : 'Les décisions prises apparaîtront ici.'}
      testid={TID.empty}
    />
  {:else if !rows.length}
    <EmptyState icon={FlagIcon} title="Aucun résultat" text="Aucune cible ne correspond à ces filtres." testid={TID.empty} />
  {:else}
    <div class={['split', { narrow }]}>
      {#if !narrow || !detailOpen}
        <div class="list" data-testid={TID.list}>
          <DataTable
            bind:this={table}
            {rows}
            {columns}
            {visible}
            rowId={groupKey}
            bind:activeId={active}
            onopen={(r) => open(r.id)}
            density={grid.density}
            sort={grid.sort}
            onsort={grid.setSort}
            ondensity={grid.setDensity}
            onvisible={grid.setVisible}
            defaultVisible={grid.defaults}
            label="Cibles signalées"
            noun={['cible', 'cibles']}
            height={gridHeight(rows.length, grid.density, 14)}
            rowLabel={(g) => `${TARGET_LABEL[g.target_type]} ${g.target_label}`}
            testids={{ row: (id) => { const g = rows.find((x) => groupKey(x) === id); return g ? TID.group(g.target_type, g.target_id) : id; } }}
          >
            {#snippet cell(g, c)}
              {#if c.key === 'age'}
                <span class={['tnum', { 'adm-warn': status === 'open' && isLate(ageHours(g.first_reported_at, now)) }]} data-testid={TID.age(g.target_type, g.target_id)}>{ageLabel(ageHours(g.first_reported_at, now))}{status === 'open' && isLate(ageHours(g.first_reported_at, now)) ? ' ⚠' : ''}</span>
              {:else if c.key === 'target'}
                <span class="target"><TypeIcon type={g.target_type} /><span class="txt">{targetText(g)}</span></span>
              {:else}
                <span class="count"><strong class="tnum">{formatInt(reportCount(g))}</strong> · {reasonSummary(g)}</span>
              {/if}
            {/snippet}
          </DataTable>
          {#if cursor}
            <div class="more"><Button size="sm" loading={loadingMore} onclick={loadMore} testid={TID.more}>Afficher plus</Button></div>
          {/if}
          {#if filtered}<p class="hint">{formatInt(rows.length)} sur {formatInt(all.length)} cibles chargées.</p>{/if}
        </div>
      {/if}
      {#if !narrow || detailOpen}
        <div class="detail" data-testid={TID.detail}>
          {#if narrow}
            <Button variant="quiet" icon={ArrowLeftIcon} onclick={() => (detailOpen = false)} testid={TID.back}>Retour à la liste</Button>
          {/if}
          {#if current}
            <ReportDetail
              group={current}
              {now}
              {busy}
              bind:reason
              bind:note
              onask={ask}
            />
          {:else}
            <EmptyState inset title="Aucune cible sélectionnée" text="Choisissez une ligne dans la liste." icon={FlagIcon} testid={TID.placeholder} />
          {/if}
        </div>
      {/if}
    </div>
  {/if}
</section>

<Confirm
  bind:this={confirm}
  bind:open={confirmOpen}
  title={pending && current ? decisionTitle(pending) : ''}
  consequence={pending && current ? effectText(pending, current, reason) : ''}
  confirmLabel={pending ? decisionTitle(pending) : 'Confirmer'}
  danger={pending !== 'dismiss'}
  {busy}
  error={failure}
  onconfirm={submit}
/>

<style>
  .split {
    display: grid;
    grid-template-columns: minmax(460px, 5fr) minmax(0, 7fr);
    gap: var(--space-4);
    align-items: start;
  }
  .split.narrow {
    grid-template-columns: minmax(0, 1fr);
  }
  .list {
    display: grid;
    gap: var(--space-2);
    min-width: 0;
  }
  .detail {
    display: grid;
    gap: var(--space-3);
    min-width: 0;
  }
  .more {
    display: flex;
    justify-content: center;
  }
  .hint {
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .target {
    display: inline-flex;
    align-items: center;
    gap: var(--space-2);
    min-width: 0;
  }
  .target :global(svg) {
    flex: none;
    color: var(--text-muted);
  }
  .count {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
</style>
