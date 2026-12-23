<script lang="ts" module>
  import { registerParam } from '../../lib/url/core';

  registerParam('membre', { kind: 'id' });
  registerParam('objet', { kind: 'enum', values: ['observation', 'nest', 'nest_visit', 'nest_chick', 'field_day', 'photo', 'video'] });
</script>

<script lang="ts">
  import HistoryIcon from '@lucide/svelte/icons/history';
  import { useQuery } from '../../lib/data';
  import Button from '../../lib/ui/Button.svelte';
  import DateField from '../../lib/ui/DateField.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import Select from '../../lib/ui/Select.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { readParams, setParams } from '../../lib/url';
  import { adminVersions, ENTITY_TYPE_LABEL, type VersionedType, type VersionFeedItem } from '../history/api';
  import { actorLabel, historyReadFailure, viaLabel, whenLabel } from '../history/format';
  import RevertDialog from '../history/RevertDialog.svelte';
  import { TID as HISTORY_TID } from '../history/testids';
  import type { RevertTarget } from '../history/types';
  import Banner from '../../lib/ui/Banner.svelte';
  import { getUsers } from './api';
  import BulkRevertDialog from './BulkRevertDialog.svelte';
  import { TID } from './testids';
  import './admin.css';

  const initial = readParams();
  let actor = $state(initial.get('membre') ?? '');
  let entity = $state(initial.get('objet') ?? '');
  let from = $state(initial.get('du') ?? '');
  let to = $state(initial.get('au') ?? '');
  let items = $state<VersionFeedItem[]>([]);
  let cursor = $state<string | null>(null);
  let loading = $state(false);
  let error = $state<string | null>(null);
  let notice = $state<string | null>(null);
  let revertOpen = $state(false);
  let revertTarget = $state<RevertTarget | null>(null);
  let bulkOpen = $state(false);

  const users = useQuery(
    () => 'admin/users-all',
    (s) => getUsers({ limit: 500, sort: 'pseudonym' }, s),
  );
  const members = $derived((users.data?.items ?? []).map((u) => ({ value: u.id, label: u.pseudonym })).sort((a, b) => a.label.localeCompare(b.label, 'fr')));
  const entityOptions = (Object.keys(ENTITY_TYPE_LABEL) as VersionedType[]).map((value) => ({ value, label: ENTITY_TYPE_LABEL[value] }));

  let seq = 0;

  async function load(more: boolean) {
    const mine = ++seq;
    loading = true;
    error = null;
    try {
      const page = await adminVersions({ actor_id: actor || undefined, entity_type: entity || undefined, from: from || undefined, to: to || undefined, cursor: more ? cursor : null });
      if (mine !== seq) return;
      items = more ? [...items, ...page.items] : page.items;
      cursor = page.next_cursor;
    } catch (e) {
      if (mine === seq) error = historyReadFailure(e);
    } finally {
      if (mine === seq) loading = false;
    }
  }

  $effect(() => {
    void [actor, entity, from, to];
    void load(false);
  });

  $effect(() => {
    setParams({ membre: actor || null, objet: entity || null, du: from || null, au: to || null }, 'replace');
  });

  function reset() {
    actor = '';
    entity = '';
    from = '';
    to = '';
  }

  function revert(item: VersionFeedItem) {
    revertTarget = { type: item.entity_type, id: item.entity_id, version: item.version - 1, current: item.current_version, label: item.entity_label };
    revertOpen = true;
  }

  function onstale(message: string) {
    notice = message;
    void load(false);
  }

  function reload() {
    notice = null;
    void load(false);
  }
</script>

<section class="adm-page" data-testid={TID.versions.screen}>
  <PageHead title="Dernières modifications" lead="Toutes les modifications des observations, nids, visites, poussins et médias, la plus récente d’abord. Rien n’est écrasé : un retour arrière ajoute une version.">
    {#snippet actions()}
      <Button icon={HistoryIcon} onclick={() => (bulkOpen = true)} testid={TID.versions.bulk}>Annuler les modifications d’un membre</Button>
    {/snippet}
  </PageHead>

  <div class="adm-toolbar">
    <div class="sel"><Select label="Membre" bind:value={actor} options={members} placeholder="Tous" testid={TID.versions.filterActor} /></div>
    <div class="sel"><Select label="Type" bind:value={entity} options={entityOptions} placeholder="Tous" testid={TID.versions.filterEntity} /></div>
    <DateField label="Du" bind:value={from} testid={TID.versions.filterFrom} />
    <DateField label="Au" bind:value={to} testid={TID.versions.filterTo} />
    {#if actor || entity || from || to}<Button variant="quiet" onclick={reset}>Effacer les filtres</Button>{/if}
  </div>

  {#if notice}<Banner tone="warning" testid={HISTORY_TID.error} ondismiss={() => (notice = null)}>{notice}</Banner>{/if}

  {#if error && !items.length}
    <ErrorState title="Modifications indisponibles" message={error} onretry={() => load(false)} testid={TID.versions.error} />
  {:else if loading && !items.length}
    <Skeleton variant="rows" rows={8} />
  {:else if !items.length}
    <EmptyState title="Aucune modification" text="Aucune version ne correspond à ces filtres." testid={TID.versions.empty} />
  {:else}
    <div class="scroll">
      <table>
        <thead>
          <tr>
            <th scope="col">Date</th>
            <th scope="col">Élément</th>
            <th scope="col">Modification</th>
            <th scope="col">Auteur</th>
            <th scope="col">Canal</th>
            <th scope="col"><span class="sr-only">Action</span></th>
          </tr>
        </thead>
        <tbody>
          {#each items as item (`${item.entity_id}:${item.version}`)}
            <tr data-testid={TID.versions.row(item.entity_id, item.version)}>
              <td class="tnum nowrap">{whenLabel(item.created_at)}</td>
              <td>
                <span class="strong">{item.entity_label}</span>
                <span class="muted">{ENTITY_TYPE_LABEL[item.entity_type]}</span>
              </td>
              <td>
                <span class="strong">{item.label}</span>
                {#if item.summary}<span class="summary">{item.summary}</span>{/if}
                {#if item.reason}<span class="muted">Motif : {item.reason}</span>{/if}
              </td>
              <td>{actorLabel(item)}</td>
              <td class="nowrap">{viaLabel(item.via)}</td>
              <td>
                <Button
                  size="sm"
                  disabled={item.version <= 1 || item.kind === 'initial'}
                  onclick={() => revert(item)}
                  testid={TID.versions.revert(item.entity_id, item.version)}>Revenir à la version précédente</Button
                >
              </td>
            </tr>
          {/each}
        </tbody>
      </table>
    </div>
    <div class="adm-foot">
      <span>{cursor ? 'La liste continue.' : ''}</span>
      {#if error}<span class="adm-danger" role="alert">{error}</span>{/if}
      {#if cursor}<Button size="sm" {loading} onclick={() => load(true)} testid={TID.versions.more}>Charger plus</Button>{/if}
    </div>
  {/if}
</section>

<RevertDialog bind:open={revertOpen} target={revertTarget} onreverted={reload} {onstale} />
<BulkRevertDialog bind:open={bulkOpen} {members} initialMember={actor} ondone={reload} />

<style>
  .scroll {
    overflow-x: auto;
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  table {
    width: 100%;
    border-collapse: collapse;
    font: var(--text-md);
  }
  th,
  td {
    padding: var(--space-2) var(--space-3);
    border-bottom: 1px solid var(--border);
    text-align: left;
    vertical-align: top;
  }
  thead th {
    font: var(--text-xs);
    font-weight: 600;
    color: var(--text-muted);
    text-transform: uppercase;
    letter-spacing: 0.04em;
  }
  td > span {
    display: block;
  }
  .nowrap {
    white-space: nowrap;
  }
  .strong {
    font-weight: 600;
  }
  .summary {
    overflow-wrap: anywhere;
  }
  .muted {
    color: var(--text-muted);
    font: var(--text-sm);
  }
</style>
