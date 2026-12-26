<script lang="ts">
  import { onMount, untrack } from 'svelte';
  import CheckIcon from '@lucide/svelte/icons/check';
  import UserCheckIcon from '@lucide/svelte/icons/user-check';
  import XIcon from '@lucide/svelte/icons/x';
  import { prefs } from '../../app/prefs.svelte';
  import { loadReference, reference } from '../../app/reference.svelte';
  import { href } from '../../app/router.svelte';
  import { useQuery } from '../../lib/data';
  import { ApiError, manager, session } from '../../lib/session/index.svelte';
  import { GRADE_DESCRIPTION } from '../../lib/session/grade-texts';
  import { GRADES, GRADE_LABEL } from '../../lib/session/grades';
  import type { Role } from '../../lib/session/types';
  import Banner from '../../lib/ui/Banner.svelte';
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
  import { adminMessage, ageDays, bulkUsers, fullName, getUsers, IDENTITY_MISSING, REJECT_REASON_HELP, rejectReasonReady, setStatus, verifyMembershipCard, type AdminUser, type BulkResponse } from './api';
  import { afterRemoval, moveActive, queueAction } from './approvalsNav';
  import CardBadge from './CardBadge.svelte';
  import CardRequestDialog from './CardRequestDialog.svelte';
  import CardViewer from './CardViewer.svelte';
  import GradeSelect from './GradeSelect.svelte';
  import { APPROVE_BLOCKED, approvalBlocked, cardFilterState, type CardFilter } from './cards';
  import Confirm from './Confirm.svelte';
  import { col, createGrid, gridHeight } from '../account/kit/grid.svelte';
  import { TID } from './testids';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import './admin.css';

  const STALE_DAYS = 14;

  let filter = $state<CardFilter>('all');

  const query = useQuery(
    () => `admin/users?status=pending&membership_card=${cardFilterState(filter) ?? ''}`,
    (signal) => getUsers({ status: 'pending', membership_card: cardFilterState(filter), sort: 'created_at', limit: 200 }, signal),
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
  let grades = $state<Record<string, Role>>({});
  let rowErrors = $state<Record<string, string>>({});
  let viewerOpen = $state(false);
  let viewerId = $state<string | null>(null);
  let requestOpen = $state(false);
  let requestUser = $state<AdminUser | null>(null);

  onMount(() => void loadReference());
  const required = $derived(reference.value?.membership_card.required ?? false);
  const flagged = $derived(rows.filter((u) => rowErrors[u.id]));
  const viewerUser = $derived(rows.find((u) => u.id === viewerId) ?? null);

  const columns: ColumnDef<AdminUser>[] = [
    col('pseudonym', 'Pseudonyme', 140, (u) => u.pseudonym, { rich: true }),
    col('name', 'Prénom et nom', 160, (u) => fullName(u), { rich: true, text: (u) => fullName(u) ?? IDENTITY_MISSING }),
    col('email', 'E-mail', 200, (u) => u.email ?? null, { rich: true, text: (u) => u.email ?? IDENTITY_MISSING }),
    col('created', 'Inscrit le', 96, (u) => u.created_at, { text: (u) => formatDate(u.created_at) }),
    col('wait', 'Attente', 80, (u) => ageDays(u.created_at), { align: 'end', rich: true, text: (u) => `${formatInt(ageDays(u.created_at))} j` }),
    col('grade', 'Grade', 200, (u) => grades[u.id] ?? 'observer', { rich: true, text: (u) => GRADE_LABEL[grades[u.id] ?? 'observer'] }),
    col('card', 'Carte', 170, (u) => u.membership_card.state, { rich: true, text: (u) => u.membership_card.state }),
    col('note', 'Note de présentation', 140, (u) => u.registration_note, { text: (u) => u.registration_note || '–' }),
    col('actions', 'Actions', 330, () => null, { rich: true, text: () => '' }),
  ];
  const grid = createGrid(() => columns);
  const visible = $derived(width < 768 ? ['pseudonym', 'name', 'card', 'actions'] : width < 1280 ? grid.visible.filter((id) => id !== 'created' && id !== 'note' && id !== 'email') : grid.visible);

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
  const allSelected = $derived(rows.length > 0 && rows.every((u) => selected.has(u.id)));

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

  const gradeOf = (id: string): Role => grades[id] ?? 'observer';

  function blockedMessage(id: string): string | null {
    const user = rows.find((u) => u.id === id);
    return user && approvalBlocked(user, required) ? APPROVE_BLOCKED : null;
  }

  function dismissError(id: string) {
    const { [id]: _gone, ...rest } = rowErrors;
    rowErrors = rest;
  }

  function flagMissing(id: string) {
    rowErrors = { ...rowErrors, [id]: APPROVE_BLOCKED };
  }

  async function approve(targets: string[]) {
    if (!targets.length || busy) return;
    if (targets.length === 1 && blockedMessage(targets[0]!)) {
      flagMissing(targets[0]!);
      toast(APPROVE_BLOCKED, { tone: 'error' });
      return;
    }
    busy = true;
    try {
      if (targets.length === 1) {
        await setStatus(targets[0]!, 'active', undefined, gradeOf(targets[0]!));
        await removed(targets);
      } else {
        const results: BulkResponse['results'] = [];
        for (const role of GRADES) {
          const group = targets.filter((id) => gradeOf(id) === role);
          if (group.length) results.push(...(await bulkUsers('approve', group, undefined, role)).results);
        }
        const res = { results };
        const ok = res.results.filter((r) => r.ok).map((r) => r.user_id);
        const missing = res.results.filter((r) => !r.ok && r.error?.code === 'membership_card_missing').map((r) => r.user_id);
        for (const id of missing) flagMissing(id);
        await removed(ok);
        const failed = res.results.length - ok.length;
        const detail = missing.length ? ` ${APPROVE_BLOCKED}` : '';
        toast(failed ? `${formatInt(ok.length)} compte(s) validé(s), ${formatInt(failed)} en échec.${detail}` : `${formatInt(ok.length)} comptes validés.`, { tone: failed ? 'error' : 'success' });
      }
    } catch (e) {
      if (e instanceof ApiError && e.code === 'membership_card_missing') flagMissing(targets[0]!);
      toast(adminMessage(e), { tone: 'error' });
    } finally {
      busy = false;
    }
  }

  function openViewer(id: string | null) {
    const user = rows.find((u) => u.id === id);
    if (!user?.membership_card.file_stored) return;
    viewerId = user.id;
    viewerOpen = true;
  }

  function viewerApprove() {
    const id = viewerId;
    viewerOpen = false;
    if (id) void approve([id]);
  }

  function viewerReject() {
    const id = viewerId;
    viewerOpen = false;
    if (id) askReject([id]);
  }

  function viewerRequest() {
    requestUser = viewerUser;
    viewerOpen = false;
    requestOpen = true;
  }

  async function viewerVerify() {
    const id = viewerId;
    viewerOpen = false;
    if (!id) return;
    busy = true;
    try {
      replace(await verifyMembershipCard(id));
      toast('Carte marquée comme vérifiée.', { tone: 'success' });
    } catch (e) {
      toast(adminMessage(e), { tone: 'error' });
    } finally {
      busy = false;
    }
  }

  function replace(user: AdminUser) {
    rows = rows.map((u) => (u.id === user.id ? user : u));
    const { [user.id]: _gone, ...rest } = rowErrors;
    rowErrors = rest;
  }

  function requested(user: AdminUser) {
    replace(user);
    toast('Nouvelle carte demandée.', { tone: 'success' });
    focusRow(user.id);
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
    if (event.defaultPrevented || rejectOpen || requestOpen || viewerOpen || document.querySelector('dialog[open]')) return;
    const target = event.target as HTMLElement | null;
    if (target?.closest('input, textarea, select, [contenteditable]')) return;
    const action = queueAction(event);
    if (!action || (action === 'view' && !prefs.shortcuts)) return;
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
    else if (action === 'view') openViewer(active);
    else toggle(active);
  }

  const stale = (u: AdminUser) => ageDays(u.created_at) > STALE_DAYS;

</script>

<svelte:window {onkeydown} bind:innerWidth={width} />

<section class="adm-page" data-testid={TID.approvals.screen}>
  <PageHead title="Comptes à valider" count={loaded ? rows.length : null}>
    Vérifiez la note de présentation avant de valider. <Kbd keys="j" /> <Kbd keys="k" /> pour naviguer, <Kbd keys="a" /> valide, <Kbd keys="r" /> refuse, <Kbd keys="x" /> sélectionne.
    {#snippet actions()}
      {#if rows.length}
        <Button onclick={toggleAll} testid={TID.approvals.selectAll}>{allSelected ? 'Tout désélectionner' : 'Tout sélectionner'}</Button>
        <Button icon={XIcon} disabled={!selected.size || busy} onclick={() => askReject([...selected])} testid={TID.approvals.bulkReject}>Refuser la sélection</Button>
        <Button variant="primary" icon={CheckIcon} disabled={!selected.size || busy} onclick={() => approve([...selected])} testid={TID.approvals.bulkApprove}>Valider la sélection{selected.size ? ` (${formatInt(selected.size)})` : ''}</Button>
      {/if}
    {/snippet}
  </PageHead>

  {#if rows.length}
    <dl class="grades" data-testid={TID.approvals.legend}>
      {#each GRADES as g (g)}
        <div><dt>{GRADE_LABEL[g]}</dt><dd>{GRADE_DESCRIPTION[g]}</dd></div>
      {/each}
    </dl>
  {/if}

  {#if loaded && (rows.length || filter !== 'all')}
    <div class="filters" role="group" aria-label="Filtrer par carte d’adhérent">
      <Button size="sm" variant={filter === 'all' ? 'primary' : 'secondary'} aria-pressed={filter === 'all'} onclick={() => (filter = 'all')} testid={TID.approvals.filterAll}>Toutes</Button>
      <Button size="sm" variant={filter === 'to_verify' ? 'primary' : 'secondary'} aria-pressed={filter === 'to_verify'} onclick={() => (filter = 'to_verify')} testid={TID.approvals.filterToVerify}>Carte à vérifier</Button>
      <Button size="sm" variant={filter === 'missing' ? 'primary' : 'secondary'} aria-pressed={filter === 'missing'} onclick={() => (filter = 'missing')} testid={TID.approvals.filterMissing}>Carte manquante</Button>
      <Button size="sm" variant={filter === 'requested' ? 'primary' : 'secondary'} aria-pressed={filter === 'requested'} onclick={() => (filter = 'requested')} testid={TID.approvals.filterRequested}>Nouvelle carte demandée</Button>
    </div>
  {/if}

  {#each flagged as u (u.id)}
    <Banner tone="error" testid={TID.approvals.rowError(u.id)} ondismiss={() => dismissError(u.id)}>{u.pseudonym} : {rowErrors[u.id]}</Banner>
  {/each}

  {#if query.error && !loaded}
    <ErrorState message={adminMessage(query.error)} onretry={() => query.refresh()} />
  {:else if !loaded}
    <Skeleton variant="rows" rows={5} />
  {:else if !rows.length && filter === 'all'}
    <EmptyState icon={UserCheckIcon} title="Aucun compte en attente" text="Les nouvelles inscriptions apparaîtront ici dès qu’elles seront envoyées." testid={TID.approvals.empty} />
  {:else if !rows.length}
    <EmptyState icon={UserCheckIcon} title="Aucun compte ne correspond" text="Aucun compte en attente n’a cette carte d’adhérent." />
  {:else}
    <div class="grid">
      <DataTable
        bind:this={table}
        rows={rows}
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
        testids={{ row: (id) => TID.approvals.row(id), check: (id) => TID.approvals.select(id) }}
      >
        {#snippet cell(u, c)}
          {#if c.key === 'pseudonym'}
            <a href={href(`/admin/utilisateurs/${u.id}`)} class="name">{u.pseudonym}</a>
            {#if u.resubmitted_at}<span class="resubmitted" data-testid={TID.approvals.resubmitted(u.id)}>Demande renvoyée</span>{/if}
          {:else if c.key === 'name'}
            <span class={{ missing: !fullName(u) }} data-testid={TID.approvals.name(u.id)}>{fullName(u) ?? IDENTITY_MISSING}</span>
          {:else if c.key === 'email'}
            <span class={{ missing: !u.email }} data-testid={TID.approvals.email(u.id)}>{u.email ?? IDENTITY_MISSING}</span>
          {:else if c.key === 'wait'}
            <span class={{ 'adm-warn': stale(u) }}>{formatInt(ageDays(u.created_at))} j{stale(u) ? ' ⚠' : ''}</span>
          {:else if c.key === 'grade'}
            <GradeSelect bind:value={() => gradeOf(u.id), (v) => (grades = { ...grades, [u.id]: v })} label="Grade de {u.pseudonym}" hideLabel describe={false} disabled={busy} testid={TID.approvals.grade(u.id)} />
          {:else if c.key === 'card'}
            <CardBadge card={u.membership_card} testid={TID.approvals.card(u.id)} />
          {:else}
            <span class="buttons">
              {#if u.membership_card.file_stored}
                <Button size="sm" disabled={busy} onclick={() => openViewer(u.id)} testid={TID.approvals.viewCard(u.id)}>Voir la carte <Kbd keys="c" /></Button>
              {/if}
              <span title={approvalBlocked(u, required) ? APPROVE_BLOCKED : undefined}>
                <Button size="sm" variant="primary" disabled={busy || approvalBlocked(u, required)} onclick={() => approve([u.id])} testid={TID.approvals.approve(u.id)}>Valider <Kbd keys="a" /></Button>
              </span>
              <Button size="sm" variant="secondary" disabled={busy} onclick={() => askReject([u.id])} testid={TID.approvals.reject(u.id)}>Refuser <Kbd keys="r" /></Button>
            </span>
          {/if}
        {/snippet}
      </DataTable>
    </div>
  {/if}
</section>

{#if viewerUser}
  <CardViewer
    bind:open={viewerOpen}
    user={viewerUser}
    {required}
    {busy}
    selfId={session.me?.id ?? null}
    onapprove={viewerApprove}
    onverify={viewerVerify}
    onrequest={viewerRequest}
    onreject={viewerReject}
    onclose={() => focusRow(active)}
  />
{/if}
<CardRequestDialog bind:open={requestOpen} user={requestUser} onrequested={requested} />

<Confirm
  bind:this={confirm}
  bind:open={rejectOpen}
  title={rejectIds.length > 1 ? `Refuser ${formatInt(rejectIds.length)} demandes` : `Refuser la demande de @${rows.find((u) => u.id === rejectIds[0])?.pseudonym ?? ''}`}
  consequence={rejectIds.length > 1
    ? `${formatInt(rejectIds.length)} inscriptions seront refusées.`
    : 'Cette inscription sera refusée.'}
  confirmLabel="Refuser"
  danger
  disabled={!rejectReasonReady(reason)}
  {busy}
  error={rejectError}
  onconfirm={reject}
>
  <TextArea label="Motif (envoyé à la personne)" required help={REJECT_REASON_HELP} bind:value={reason} maxlength={280} rows={3} testid={TID.approvals.reason} data-autofocus />
</Confirm>

<style>
  .name {
    color: var(--text);
    font-weight: 600;
    text-decoration: none;
  }
  .name:hover {
    text-decoration: underline;
  }
  .resubmitted {
    margin-left: var(--space-2);
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .missing {
    color: var(--text-muted);
  }
  .buttons {
    display: inline-flex;
    gap: var(--space-2);
  }
  .grades {
    display: grid;
    gap: var(--space-1);
    margin: 0;
    font: var(--text-sm);
  }
  .grades div {
    display: flex;
    gap: var(--space-2);
  }
  .grades dt {
    min-width: 11rem;
    font-weight: 600;
  }
  .grades dd {
    margin: 0;
    color: var(--text-muted);
  }
  .filters {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
  }
  .buttons :global(.kbd) {
    margin-left: var(--space-1);
  }
</style>
