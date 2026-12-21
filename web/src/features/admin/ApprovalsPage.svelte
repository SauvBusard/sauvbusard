<script lang="ts">
  import { untrack } from 'svelte';
  import CheckIcon from '@lucide/svelte/icons/check';
  import UserCheckIcon from '@lucide/svelte/icons/user-check';
  import XIcon from '@lucide/svelte/icons/x';
  import { href } from '../../app/router.svelte';
  import { useQuery } from '../../lib/data';
  import { manager } from '../../lib/session/index.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import DataTable from '../../lib/table/DataTable.svelte';
  import type { ColumnDef } from '../../lib/table/types';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatDate, formatInt } from '../../lib/ui/format';
  import Kbd from '../../lib/ui/Kbd.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import TextArea from '../../lib/ui/TextArea.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { adminMessage, ageDays, bulkUsers, getUsers, setStatus, type AdminUser } from './api';
  import { afterRemoval, moveActive, queueAction } from './approvalsNav';
  import Confirm from './Confirm.svelte';
  import { aliasChecks, col, createGrid, gridHeight, stopActivation } from './grid.svelte';
  import { TID } from './testids';
  import './admin.css';

  const STALE_DAYS = 14;

  const query = useQuery(
    () => 'admin/users?status=pending',
    (signal) => getUsers({ status: 'pending', sort: 'created_at', limit: 200 }, signal),
  );

  let rows = $state<AdminUser[]>([]);
  let loaded = $state(false);
  let active = $state<string | null>(null);
  let selected = $state<Set<string>>(new Set());
  let busy = $state(false);
  let rejectOpen = $state(false);
  let rejectIds = $state<string[]>([]);
  let reason = $state('');
  let rejectError = $state<string | null>(null);
  let confirm = $state<ReturnType<typeof Confirm>>();
  let table = $state<{ focusRow(id: string): void }>();
  let width = $state(window.innerWidth);

  const columns: ColumnDef<AdminUser>[] = [
    col('pseudonym', 'Pseudonyme', 170, (u) => u.pseudonym, { rich: true }),
    col('created', 'Inscrit le', 110, (u) => u.created_at, { text: (u) => formatDate(u.created_at) }),
    col('wait', 'Attente', 100, (u) => ageDays(u.created_at), { align: 'end', rich: true, text: (u) => `${formatInt(ageDays(u.created_at))} j` }),
    col('note', 'Note de présentation', 420, (u) => u.registration_note, { text: (u) => u.registration_note || '—' }),
    col('actions', 'Actions', 230, () => null, { rich: true, text: () => '' }),
  ];
  const grid = createGrid(() => columns);
  const visible = $derived(width < 768 ? ['pseudonym', 'actions'] : grid.visible);

  $effect(() => {
    const data = query.data;
    if (!data) return;
    untrack(() => {
      rows = data.items;
      loaded = true;
      const ids = new Set(data.items.map((u) => u.id));
      selected = new Set([...selected].filter((id) => ids.has(id)));
      if (active === null || !ids.has(active)) active = data.items[0]?.id ?? null;
    });
  });

  const ids = $derived(rows.map((u) => u.id));
  const allSelected = $derived(rows.length > 0 && selected.size === rows.length);

  function focusRow(id: string | null) {
    if (id) table?.focusRow(id);
  }

  async function removed(done: string[]) {
    const next = afterRemoval(ids, done, active);
    const gone = new Set(done);
    rows = rows.filter((u) => !gone.has(u.id));
    selected = new Set([...selected].filter((id) => !gone.has(id)));
    active = next;
    focusRow(next);
    void manager.reloadMe();
  }

  async function approve(targets: string[]) {
    if (!targets.length || busy) return;
    busy = true;
    try {
      if (targets.length === 1) {
        await setStatus(targets[0]!, 'active');
        await removed(targets);
      } else {
        const res = await bulkUsers('approve', targets);
        const ok = res.results.filter((r) => r.ok).map((r) => r.user_id);
        await removed(ok);
        const failed = res.results.length - ok.length;
        toast(failed ? `${formatInt(ok.length)} compte(s) validé(s), ${formatInt(failed)} en échec.` : `${formatInt(ok.length)} comptes validés.`, { tone: failed ? 'error' : 'success' });
      }
    } catch (e) {
      toast(adminMessage(e), { tone: 'error' });
    } finally {
      busy = false;
    }
  }

  function askReject(targets: string[]) {
    if (!targets.length) return;
    rejectIds = targets;
    reason = '';
    rejectError = null;
    rejectOpen = true;
  }

  async function reject() {
    busy = true;
    rejectError = null;
    try {
      if (rejectIds.length === 1) {
        await setStatus(rejectIds[0]!, 'rejected', reason.trim());
        await removed(rejectIds);
      } else {
        const res = await bulkUsers('reject', rejectIds, reason.trim());
        const ok = res.results.filter((r) => r.ok).map((r) => r.user_id);
        await removed(ok);
        if (ok.length < res.results.length) toast(`${formatInt(res.results.length - ok.length)} refus en échec.`, { tone: 'error' });
      }
      confirm?.close();
    } catch (e) {
      rejectError = adminMessage(e);
    } finally {
      busy = false;
    }
  }

  function toggle(id: string) {
    const next = new Set(selected);
    if (next.has(id)) next.delete(id);
    else next.add(id);
    selected = next;
  }

  function toggleAll() {
    selected = allSelected ? new Set() : new Set(ids);
  }

  function select(next: string[]) {
    selected = new Set(next);
  }

  function onkeydown(event: KeyboardEvent) {
    if (event.defaultPrevented || rejectOpen || document.querySelector('dialog[open]')) return;
    const target = event.target as HTMLElement | null;
    if (target?.closest('input, textarea, select, [contenteditable]')) return;
    const action = queueAction(event);
    if (!action) return;
    if (action === 'next' || action === 'previous') {
      event.preventDefault();
      active = moveActive(ids, active, action);
      focusRow(active);
      return;
    }
    if (!active) return;
    event.preventDefault();
    if (action === 'approve') void approve([active]);
    else if (action === 'reject') askReject([active]);
    else toggle(active);
  }

  const stale = (u: AdminUser) => ageDays(u.created_at) > STALE_DAYS;

</script>

<svelte:window {onkeydown} bind:innerWidth={width} />

<section class="adm-page" data-testid={TID.approvals.screen}>
  <div class="adm-head">
    <div>
      <h1>Comptes à valider{#if loaded}&nbsp;<span class="count tnum">({formatInt(rows.length)})</span>{/if}</h1>
      <p class="sub">Vérifiez la note de présentation avant de valider. <Kbd keys="j" /> <Kbd keys="k" /> pour naviguer, <Kbd keys="a" /> valide, <Kbd keys="r" /> refuse, <Kbd keys="x" /> sélectionne.</p>
    </div>
    {#if rows.length}
      <div class="adm-actions">
        <Button variant="secondary" size="sm" onclick={toggleAll} testid={TID.approvals.selectAll}>{allSelected ? 'Tout désélectionner' : 'Tout sélectionner'}</Button>
        <Button variant="primary" size="sm" icon={CheckIcon} disabled={!selected.size || busy} onclick={() => approve([...selected])} testid={TID.approvals.bulkApprove}>Valider la sélection{selected.size ? ` (${formatInt(selected.size)})` : ''}</Button>
        <Button variant="secondary" size="sm" icon={XIcon} disabled={!selected.size || busy} onclick={() => askReject([...selected])} testid={TID.approvals.bulkReject}>Refuser la sélection</Button>
      </div>
    {/if}
  </div>

  {#if query.error && !loaded}
    <ErrorState message={adminMessage(query.error)} onretry={() => query.refresh()} />
  {:else if !loaded}
    <Skeleton variant="rows" rows={5} />
  {:else if !rows.length}
    <EmptyState icon={UserCheckIcon} title="Aucun compte en attente" text="Les nouvelles inscriptions apparaîtront ici dès qu’elles seront envoyées." testid={TID.approvals.empty} />
  {:else}
    <div class="grid" {@attach aliasChecks((id) => TID.approvals.select(id), undefined)}>
      <DataTable
        bind:this={table}
        {rows}
        {columns}
        {visible}
        rowId={(u) => u.id}
        selectable
        selected={[...selected]}
        onselect={select}
        bind:activeId={active}
        density={grid.density}
        sort={grid.sort}
        onsort={grid.setSort}
        ondensity={grid.setDensity}
        onvisible={grid.setVisible}
        defaultVisible={grid.defaults}
        label="Comptes en attente de validation"
        noun={['compte', 'comptes']}
        height={gridHeight(rows.length, grid.density, 12)}
        rowLabel={(u) => u.pseudonym}
        testids={{ row: (id) => TID.approvals.row(id) }}
      >
        {#snippet cell(u, c)}
          {#if c.key === 'pseudonym'}
            <a href={href(`/admin/utilisateurs/${u.id}`)} class="name">{u.pseudonym}</a>
          {:else if c.key === 'wait'}
            <span class={{ 'adm-warn': stale(u) }}>{formatInt(ageDays(u.created_at))} j{stale(u) ? ' ⚠' : ''}</span>
          {:else}
            <span class="buttons" role="presentation" onkeydown={stopActivation}>
              <Button size="sm" variant="primary" disabled={busy} onclick={() => approve([u.id])} testid={TID.approvals.approve(u.id)}>Valider <Kbd keys="a" /></Button>
              <Button size="sm" variant="secondary" disabled={busy} onclick={() => askReject([u.id])} testid={TID.approvals.reject(u.id)}>Refuser <Kbd keys="r" /></Button>
            </span>
          {/if}
        {/snippet}
      </DataTable>
    </div>
  {/if}
</section>

<Confirm
  bind:this={confirm}
  bind:open={rejectOpen}
  title={rejectIds.length > 1 ? `Refuser ${formatInt(rejectIds.length)} comptes` : 'Refuser ce compte'}
  consequence={rejectIds.length > 1
    ? `${formatInt(rejectIds.length)} inscriptions seront refusées. Les personnes ne pourront pas se connecter et verront le motif indiqué.`
    : `${rows.find((u) => u.id === rejectIds[0])?.pseudonym ?? 'Ce compte'} ne pourra pas se connecter et verra le motif indiqué.`}
  confirmLabel="Refuser"
  danger
  {busy}
  error={rejectError}
  onconfirm={reject}
>
  <TextArea label="Motif (facultatif)" bind:value={reason} maxlength={280} rows={3} testid={TID.approvals.reason} data-autofocus />
</Confirm>

<style>
  h1 .count {
    font-weight: 400;
    color: var(--text-muted);
  }
  .name {
    color: var(--text);
    font-weight: 600;
    text-decoration: none;
  }
  .name:hover {
    text-decoration: underline;
  }
  .buttons {
    display: inline-flex;
    gap: var(--space-2);
  }
  .buttons :global(.kbd) {
    margin-left: var(--space-1);
  }
</style>
