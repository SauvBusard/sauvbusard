<script lang="ts">
  import { onMount, untrack } from 'svelte';
  import CheckIcon from '@lucide/svelte/icons/check';
  import CircleQuestionMarkIcon from '@lucide/svelte/icons/circle-question-mark';
  import EllipsisIcon from '@lucide/svelte/icons/ellipsis';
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
  import IconButton from '../../lib/ui/IconButton.svelte';
  import Popover from '../../lib/ui/Popover.svelte';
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
  import UserFiche from './UserFiche.svelte';
  import { col, createGrid, gridHeight } from '../account/kit/grid.svelte';
  import { TID } from './testids';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import './admin.css';

  const STALE_DAYS = 14;
  const MOTIFS = [
    { key: 'unreadable', label: 'Carte illisible' },
    { key: 'expired', label: 'Carte expirée' },
    { key: 'not_found', label: 'Adhésion non trouvée' },
  ];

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
  let recordId = $state<string | null>(null);
  let menu = $state<{ id: string; top: number; right: number } | null>(null);
  let menuEl = $state<HTMLElement>();
  let menuTrigger: HTMLElement | null = null;
  let gradesOpen = $state(false);

  onMount(() => void loadReference());
  const required = $derived(reference.value?.membership_card.required ?? false);
  const flagged = $derived(rows.filter((u) => rowErrors[u.id]));
  const menuTarget = $derived(menu ? rows.find((u) => u.id === menu!.id) : undefined);
  const viewerUser = $derived(rows.find((u) => u.id === viewerId) ?? null);

  const columns: ColumnDef<AdminUser>[] = [
    col('pseudonym', 'Pseudonyme', 140, (u) => u.pseudonym, { rich: true }),
    col('name', 'Prénom et nom', 160, (u) => fullName(u), { rich: true, text: (u) => fullName(u) ?? IDENTITY_MISSING }),
    col('email', 'E-mail', 200, (u) => u.email ?? null, { rich: true, defaultVisible: false, text: (u) => u.email ?? IDENTITY_MISSING }),
    col('created', 'Inscrit le', 96, (u) => u.created_at, { defaultVisible: false, text: (u) => formatDate(u.created_at) }),
    col('wait', 'Attente', 80, (u) => ageDays(u.created_at), { align: 'end', rich: true, text: (u) => `${formatInt(ageDays(u.created_at))} j` }),
    col('grade', 'Grade', 190, (u) => grades[u.id] ?? 'observer', { rich: true, text: (u) => GRADE_LABEL[grades[u.id] ?? 'observer'] }),
    col('card', 'Carte', 170, (u) => u.membership_card.state, { rich: true, text: (u) => u.membership_card.state }),
    col('note', 'Note de présentation', 140, (u) => u.registration_note, { text: (u) => u.registration_note || '–' }),
    col('actions', 'Actions', 150, () => null, { rich: true, text: () => '' }),
  ];
  const grid = createGrid(() => columns);
  const inline = $derived(width >= 1280);
  const visible = $derived(
    width < 768 || (recordId && inline)
      ? ['pseudonym', 'name', 'card', 'actions']
      : width < 1280
        ? grid.visible.filter((id) => id !== 'created' && id !== 'note' && id !== 'email')
        : grid.visible,
  );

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

  $effect(() => {
    if (active && recordId && recordId !== active) recordId = active;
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

  function openRecord(id: string, event: MouseEvent) {
    if (event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    active = id;
    recordId = id;
  }

  function closeRecord() {
    recordId = null;
    focusRow(active);
  }

  function recordChanged(user: AdminUser) {
    if (user.status !== 'pending') void removed([user.id]);
    else replace(user);
  }

  function openMenu(id: string, event: MouseEvent) {
    const el = event.currentTarget as HTMLElement;
    if (menu?.id === id) {
      closeMenu();
      return;
    }
    const r = el.getBoundingClientRect();
    menuTrigger = el;
    active = id;
    menu = { id, top: r.bottom + 4, right: window.innerWidth - r.right };
    queueMicrotask(() => menuEl?.querySelector<HTMLElement>('[role="menuitem"]')?.focus());
  }

  function closeMenu(restore = true) {
    menu = null;
    if (restore) menuTrigger?.focus();
  }

  function menuKey(event: KeyboardEvent) {
    const items = [...(menuEl?.querySelectorAll<HTMLElement>('[role="menuitem"]') ?? [])];
    const i = items.indexOf(document.activeElement as HTMLElement);
    if (event.key === 'ArrowDown') items[(i + 1) % items.length]?.focus();
    else if (event.key === 'ArrowUp') items[(i - 1 + items.length) % items.length]?.focus();
    else if (event.key === 'Escape') {
      event.stopPropagation();
      closeMenu();
    } else if (event.key === 'Tab') closeMenu(false);
    else return;
    event.preventDefault();
  }

  function pick(id: string, run: (id: string) => void) {
    closeMenu(false);
    run(id);
  }

  $effect(() => {
    if (!menu) return;
    const outside = (e: PointerEvent) => {
      const t = e.target as Node;
      if (!menuEl?.contains(t) && !menuTrigger?.contains(t)) closeMenu(false);
    };
    const id = menu.id;
    const follow = () => {
      const r = menuTrigger?.isConnected ? menuTrigger.getBoundingClientRect() : null;
      if (!r || r.bottom < 0 || r.top > window.innerHeight || r.right < 0 || r.left > window.innerWidth) closeMenu(false);
      else if (menu && (menu.top !== r.bottom + 4 || menu.right !== window.innerWidth - r.right)) menu = { id, top: r.bottom + 4, right: window.innerWidth - r.right };
    };
    document.addEventListener('pointerdown', outside, true);
    window.addEventListener('scroll', follow, true);
    window.addEventListener('resize', follow);
    return () => {
      document.removeEventListener('pointerdown', outside, true);
      window.removeEventListener('scroll', follow, true);
      window.removeEventListener('resize', follow);
    };
  });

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
    if (event.defaultPrevented || menu || rejectOpen || requestOpen || viewerOpen || document.querySelector('dialog[open]')) return;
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

<div class={['layout', { inline: inline && recordId }]}>
<section class="adm-page" data-testid={TID.approvals.screen}>
  <PageHead title="Comptes à valider" count={loaded ? rows.length : null}>
    Vérifiez la note de présentation avant de valider. <Kbd keys="j" /> <Kbd keys="k" /> pour naviguer, <Kbd keys="a" /> valide, <Kbd keys="r" /> refuse, <Kbd keys="x" /> sélectionne.
    {#snippet actions()}
      {#if rows.length}
        <Button onclick={toggleAll} testid={TID.approvals.selectAll}>{allSelected ? 'Tout désélectionner' : 'Tout sélectionner'}</Button>
        <Button icon={XIcon} disabled={!selected.size || busy} onclick={() => askReject([...selected])} testid={TID.approvals.bulkReject}>Refuser la sélection</Button>
        <Button variant={selected.size ? 'primary' : 'secondary'} icon={CheckIcon} disabled={!selected.size || busy} onclick={() => approve([...selected])} testid={TID.approvals.bulkApprove}>Valider la sélection{selected.size ? ` (${formatInt(selected.size)})` : ''}</Button>
      {/if}
    {/snippet}
  </PageHead>

  {#if loaded && (rows.length || filter !== 'all')}
    <div class="filters" role="group" aria-label="Filtrer par carte d’adhérent">
      <Button size="sm" aria-pressed={filter === 'all'} onclick={() => (filter = 'all')} testid={TID.approvals.filterAll}>Toutes</Button>
      <Button size="sm" aria-pressed={filter === 'to_verify'} onclick={() => (filter = 'to_verify')} testid={TID.approvals.filterToVerify}>Carte à vérifier</Button>
      <Button size="sm" aria-pressed={filter === 'missing'} onclick={() => (filter = 'missing')} testid={TID.approvals.filterMissing}>Carte manquante</Button>
      <Button size="sm" aria-pressed={filter === 'requested'} onclick={() => (filter = 'requested')} testid={TID.approvals.filterRequested}>Nouvelle carte demandée</Button>
      {#if rows.length}
        <span class="help">
          <Popover bind:open={gradesOpen} label="Grades" width={440} align="end" testid={TID.approvals.legend}>
            {#snippet trigger({ toggle, expanded, controls })}
              <IconButton icon={CircleQuestionMarkIcon} label="Grades : à quoi correspond chaque niveau ?" size="sm" aria-expanded={expanded} aria-controls={controls} onclick={toggle} testid={TID.approvals.gradesHelp} />
            {/snippet}
            <dl class="grades">
              {#each GRADES as g (g)}
                <div><dt>{GRADE_LABEL[g]}</dt><dd>{GRADE_DESCRIPTION[g]}</dd></div>
              {/each}
            </dl>
          </Popover>
        </span>
      {/if}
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
            <a href={href(`/admin/utilisateurs/${u.id}`)} class="name" onclick={(e) => openRecord(u.id, e)} data-testid={TID.approvals.open(u.id)}>{u.pseudonym}</a>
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
              {#if approvalBlocked(u, required)}
                <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
                <span class="why" tabindex="0" role="group" aria-label="Valider, indisponible" aria-describedby={TID.approvals.blockedReason(u.id)} title={APPROVE_BLOCKED}>
                  <Button size="sm" variant="secondary" disabled onclick={() => approve([u.id])} testid={TID.approvals.approve(u.id)}>Valider <Kbd keys="a" /></Button>
                  <span class="sr-only" id={TID.approvals.blockedReason(u.id)} data-testid={TID.approvals.blockedReason(u.id)}>{APPROVE_BLOCKED}</span>
                </span>
              {:else}
                <Button size="sm" variant={u.id === active && !selected.size ? 'primary' : 'secondary'} disabled={busy} onclick={() => approve([u.id])} testid={TID.approvals.approve(u.id)}>Valider <Kbd keys="a" /></Button>
              {/if}
              <IconButton
                icon={EllipsisIcon}
                size="sm"
                label="Autres actions pour {u.pseudonym}"
                aria-haspopup="menu"
                aria-expanded={menu?.id === u.id}
                disabled={busy}
                onclick={(e: MouseEvent) => openMenu(u.id, e)}
                testid={TID.approvals.more(u.id)}
              />
            </span>
          {/if}
        {/snippet}
      </DataTable>
    </div>
  {/if}
</section>

{#if recordId}
  <div class={['fiche', { inline }]} data-testid={TID.approvals.fiche}>
    {#key recordId}
      <UserFiche id={recordId} modal={!inline} onclose={closeRecord} onchange={recordChanged} onerased={(id) => void removed([id])} />
    {/key}
  </div>
{/if}
</div>

{#if menu}
  <div class="rowmenu" role="menu" aria-label="Autres actions" tabindex="-1" bind:this={menuEl} onkeydown={menuKey} style:top="{menu.top}px" style:right="{menu.right}px" data-testid={TID.approvals.menu}>
    {#if menuTarget?.membership_card.file_stored}
      <button type="button" role="menuitem" tabindex="-1" onclick={() => pick(menuTarget.id, openViewer)} data-testid={TID.approvals.viewCard(menuTarget.id)}><span>Voir la carte</span><Kbd keys="c" /></button>
    {/if}
    {#if menuTarget}
      <button type="button" role="menuitem" tabindex="-1" onclick={() => pick(menuTarget.id, (id) => askReject([id]))} data-testid={TID.approvals.reject(menuTarget.id)}><span>Refuser</span><Kbd keys="r" /></button>
    {/if}
  </div>
{/if}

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
  <div class="motifs" role="group" aria-label="Motifs courants">
    {#each MOTIFS as m (m.key)}
      <Button size="sm" onclick={() => (reason = m.label)} testid={TID.approvals.motif(m.key)}>{m.label}</Button>
    {/each}
  </div>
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
  .layout {
    display: block;
  }
  .layout.inline {
    display: grid;
    grid-template-columns: minmax(0, 1fr) auto;
    gap: var(--space-4);
    align-items: start;
  }
  .layout :global(.adm-page) {
    max-width: none;
  }
  .fiche.inline {
    position: sticky;
    top: calc(var(--topbar-height) + var(--space-4));
    height: calc(100vh - var(--topbar-height) - var(--space-8));
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    overflow: hidden;
  }
  .why {
    display: inline-flex;
    border-radius: var(--radius-control);
  }
  .help {
    margin-left: auto;
  }
  .filters :global(.btn[aria-pressed='true']) {
    background: var(--surface-selected);
    border-color: var(--primary);
    font-weight: 600;
  }
  .rowmenu {
    position: fixed;
    z-index: 50;
    min-width: 200px;
    padding: var(--space-1);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface-raised);
    box-shadow: var(--shadow-2);
  }
  .rowmenu button {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-3);
    width: 100%;
    height: var(--control-h);
    padding: 0 var(--space-2);
    border: 0;
    border-radius: var(--radius-control);
    background: transparent;
    color: var(--text);
    font: var(--text-md);
    text-align: left;
  }
  .rowmenu button:hover,
  .rowmenu button:focus-visible {
    background: var(--surface-muted);
    outline: none;
  }
  .rowmenu button:focus-visible {
    box-shadow: inset 0 0 0 2px var(--focus);
  }
  .motifs {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
    margin-bottom: var(--space-2);
  }
  .grades {
    display: grid;
    gap: var(--space-2);
    margin: 0;
    padding: var(--space-2);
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
