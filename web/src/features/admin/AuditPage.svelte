<script lang="ts">
  import ChevronRightIcon from '@lucide/svelte/icons/chevron-right';
  import DownloadIcon from '@lucide/svelte/icons/download';
  import { href } from '../../app/router.svelte';
  import { useQuery } from '../../lib/data';
  import Button from '../../lib/ui/Button.svelte';
  import DateField from '../../lib/ui/DateField.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import Select from '../../lib/ui/Select.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import Tabs from '../../lib/ui/Tabs.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { formatDate, formatDateTime } from '../../lib/ui/format';
  import { adminMessage, ENTITY_LABEL, EVENT_SHORT, getAudit, getEvents, getUsers, TARGET_LABEL, type AdminEvent, type AuditEntry } from './api';
  import { downloadCsv, toCsv } from './csv';
  import { TID } from './testids';
  import './admin.css';

  let tab = $state('events');
  let actor = $state('');
  let target = $state('');
  let from = $state('');
  let to = $state('');
  let events = $state<AdminEvent[]>([]);
  let access = $state<AuditEntry[]>([]);
  let cursor = $state<string | null>(null);
  let loading = $state(false);
  let error = $state<string | null>(null);
  let open = $state<string | null>(null);
  let seq = 0;

  const admins = useQuery(() => 'admin/users-admins', (s) => getUsers({ role: 'admin', limit: 100 }, s));
  const actorOptions = $derived((admins.data?.items ?? []).map((u) => ({ value: u.id, label: u.pseudonym })));
  const rows = $derived(tab === 'events' ? events : access);
  const SECRET = /password|secret|token/i;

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
        access = more ? [...access, ...page.items] : page.items;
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
    open = null;
    void load(false);
  });

  let targetTimer: ReturnType<typeof setTimeout> | undefined;
  function onTarget() {
    clearTimeout(targetTimer);
    targetTimer = setTimeout(() => load(false), 300);
  }

  function clean(value: unknown): unknown {
    if (Array.isArray(value)) return value.map(clean);
    if (value && typeof value === 'object') return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, SECRET.test(k) ? '•••' : clean(v)]));
    return value;
  }

  const detail = (e: AdminEvent) => JSON.stringify(clean(e.detail), null, 2);
  const summary = (e: AdminEvent) => {
    const keys = Object.entries(e.detail ?? {});
    return keys.length ? keys.map(([k, v]) => `${k} : ${typeof v === 'object' ? JSON.stringify(v) : v}`).join(' · ') : '';
  };

  function exportCsv() {
    const stamp = new Date().toISOString().slice(0, 10);
    if (tab === 'events') {
      downloadCsv(`journal-actions-${stamp}.csv`, toCsv(['date', 'acteur', 'action', 'type_cible', 'cible', 'detail'], events.map((e) => [e.at, e.actor_pseudonym, e.action, e.target_type, e.target_id, JSON.stringify(clean(e.detail))])));
    } else {
      downloadCsv(`journal-acces-${stamp}.csv`, toCsv(['jour', 'premier_acces', 'acteur', 'type', 'entite'], access.map((a) => [a.day, a.first_at, a.actor_pseudonym, a.entity_type, a.entity_id])));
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
  <header class="adm-head">
    <div>
      <h1 tabindex="-1">Journal</h1>
      <p class="sub">Actions d’administration (conservées 1 an) et accès aux positions exactes.</p>
    </div>
    <div class="adm-actions">
      <Button icon={DownloadIcon} disabled={!rows.length} onclick={exportCsv} testid={TID.audit.exportCsv}>Exporter CSV</Button>
    </div>
  </header>

  <Tabs
    label="Journaux"
    bind:value={tab}
    tabs={[
      { value: 'events', label: 'Actions d’administration' },
      { value: 'access', label: 'Accès exacts' },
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
    <div class="adm-table-wrap">
      {#if tab === 'events'}
        <table class="adm-table">
          <thead><tr><th class="check"></th><th>Date</th><th>Acteur</th><th>Action</th><th>Cible</th><th>Détail</th></tr></thead>
          <tbody>
            {#each events as e, i (e.id)}
              <tr data-testid={TID.audit.row(i)} data-action={e.action}>
                <td class="check">
                  <button type="button" class="chev" aria-expanded={open === e.id} aria-label="Détail de l’action {i + 1}" onclick={() => (open = open === e.id ? null : e.id)}>
                    <ChevronRightIcon size={14} class={open === e.id ? 'rot' : ''} aria-hidden="true" />
                  </button>
                </td>
                <td class="tnum">{formatDateTime(e.at)}</td>
                <td><b>{e.actor_pseudonym}</b></td>
                <td>{EVENT_SHORT[e.action] ?? e.action}</td>
                <td>
                  <span class="muted">{TARGET_LABEL[e.target_type] ?? e.target_type}</span>
                  {#if e.target_type === 'user'}<a class="mono idl" href={href(`/admin/utilisateurs/${e.target_id}`)}>{e.target_id.slice(-8)}</a>{:else}<span class="mono">{e.target_id.slice(-8)}</span>{/if}
                </td>
                <td class="wide muted" title={summary(e)}>{summary(e)}</td>
              </tr>
              {#if open === e.id}
                <tr class="det"><td></td><td colspan="5"><pre>{detail(e)}</pre></td></tr>
              {/if}
            {/each}
          </tbody>
        </table>
      {:else}
        <table class="adm-table">
          <thead><tr><th>Jour</th><th>Premier accès</th><th>Acteur</th><th>Type</th><th>Entité</th></tr></thead>
          <tbody>
            {#each access as a, i (a.actor_id + a.entity_type + a.entity_id + a.day)}
              <tr data-testid={TID.audit.row(i)}>
                <td class="tnum">{formatDate(a.day)}</td>
                <td class="tnum">{formatDateTime(a.first_at)}</td>
                <td><b>{a.actor_pseudonym}</b></td>
                <td>{ENTITY_LABEL[a.entity_type] ?? a.entity_type}</td>
                <td class="wide mono" title={a.entity_id}>{a.entity_id}</td>
              </tr>
            {/each}
          </tbody>
        </table>
      {/if}
    </div>
    <div class="adm-foot">
      <span class="tnum">{rows.length} ligne{rows.length > 1 ? 's' : ''} chargée{rows.length > 1 ? 's' : ''}</span>
      {#if error}<span class="adm-danger" role="alert">{error}</span>{/if}
      {#if cursor}<Button size="sm" loading={loading} onclick={() => load(true)} testid={TID.audit.more}>Charger plus</Button>{/if}
    </div>
  {/if}
</section>

<style>
  .chev {
    all: unset;
    display: inline-grid;
    place-items: center;
    width: 24px;
    height: 24px;
    cursor: pointer;
    border-radius: var(--radius-control);
    color: var(--text-muted);
  }
  .chev:hover {
    background: var(--hover);
  }
  .chev:focus-visible {
    outline: 2px solid var(--focus);
  }
  .chev :global(.rot) {
    transform: rotate(90deg);
  }
  .idl {
    color: var(--primary);
  }
  .det td {
    height: auto;
    padding: var(--space-2) var(--row-pad) var(--space-3);
    white-space: normal;
    max-width: none;
    background: var(--surface-muted);
  }
  pre {
    margin: 0;
    font: var(--text-sm);
    font-family: var(--font-mono);
    white-space: pre-wrap;
  }
</style>
