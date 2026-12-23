<script lang="ts">
  import { href } from '../../app/router.svelte';
  import { useQuery } from '../../lib/data';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatDateTime } from '../../lib/ui/format';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { FEEDBACK_CATEGORY_LABEL, FEEDBACK_SURFACE_LABEL, adminMessage, getFeedback } from './api';
  import { TID } from './testids';
  import './admin.css';

  const list = useQuery(
    () => 'admin/feedback',
    (signal) => getFeedback(signal),
  );
</script>

<section class="adm-page" data-testid={TID.feedback.screen}>
  <PageHead title="Retours" lead="Tickets envoyés depuis l’app et le site (dépôt GitHub privé). Le ticket ne nomme pas l’auteur : il n’apparaît qu’ici." />
  {#if list.error}
    <ErrorState title="Retours indisponibles" message={adminMessage(list.error)} onretry={() => list.refresh()} />
  {:else if list.data}
    {#if list.data.items.length}
      <div class="adm-card">
        <table>
          <thead>
            <tr><th>Date</th><th>Ticket</th><th>Catégorie</th><th>Origine</th><th>Auteur</th></tr>
          </thead>
          <tbody>
            {#each list.data.items as r (r.id)}
              <tr data-testid={TID.feedback.row(r.reference)}>
                <td class="tnum">{formatDateTime(r.created_at)}</td>
                <td class="tnum"><a href={r.url} target="_blank" rel="noopener noreferrer" data-external>n° {r.reference}</a></td>
                <td>{FEEDBACK_CATEGORY_LABEL[r.category] ?? r.category}</td>
                <td>{FEEDBACK_SURFACE_LABEL[r.surface] ?? r.surface}</td>
                <td><a href={href(`/admin/utilisateurs/${r.account.id}`)}>{r.account.pseudonym}</a></td>
              </tr>
            {/each}
          </tbody>
        </table>
      </div>
    {:else}
      <div data-testid={TID.feedback.empty}><EmptyState title="Aucun retour" text="Aucun retour n’a encore été envoyé." /></div>
    {/if}
  {:else}
    <Skeleton variant="rows" rows={6} />
  {/if}
</section>

<style>
  table {
    width: 100%;
    border-collapse: collapse;
  }
  th,
  td {
    padding: var(--space-2) var(--space-3);
    border-bottom: 1px solid var(--border);
    text-align: start;
    font: var(--text-sm);
  }
  th {
    color: var(--text-muted);
    font-weight: 600;
  }
  tbody tr:last-child td {
    border-bottom: 0;
  }
</style>
