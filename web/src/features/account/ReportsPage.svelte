<script lang="ts">
  import FlagIcon from '@lucide/svelte/icons/flag';
  import Badge from '../../lib/ui/Badge.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatDate } from '../../lib/ui/format';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import AccountLayout from './AccountLayout.svelte';
  import { REASON_LABELS, REPORT_STATUS_LABELS, TARGET_LABELS, type ReportReason } from './labels';
  import { createPaged } from './paged.svelte';
  import { TID } from './testids';

  interface Report {
    id: string;
    target_type: string;
    target_id: string;
    reason: ReportReason;
    comment: string | null;
    status: 'open' | 'dismissed' | 'actioned';
    created_at: string;
    resolved_at: string | null;
  }

  const reports = createPaged<Report>('/me/reports');
  $effect(() => {
    void reports.reload();
  });
  const s = reports.state;
  const statusOf = (r: Report) => REPORT_STATUS_LABELS[r.status] ?? { label: r.status, tone: 'neutral' as const };
</script>

<AccountLayout title="Mes signalements" lead="Les contenus que vous avez signalés et leur état. La mesure prise n’est pas détaillée." wide>
  {#if s.error && !s.loaded}
    <ErrorState message="Vos signalements n’ont pas pu être chargés." onretry={() => reports.reload()} />
  {:else if !s.loaded}
    <Skeleton variant="rows" rows={4} />
  {:else if s.items.length === 0}
    <EmptyState title="Aucun signalement" text="Vous n’avez signalé aucun contenu." icon={FlagIcon} testid={TID.reports.empty} />
  {:else}
    <div class="table">
      <table>
        <thead>
          <tr><th>Cible</th><th>Motif</th><th>Commentaire</th><th class="date">Envoyé le</th><th class="state">État</th></tr>
        </thead>
        <tbody>
          {#each s.items as report (report.id)}
            <tr data-testid={TID.reports.row(report.id)}>
              <td>{TARGET_LABELS[report.target_type] ?? report.target_type}</td>
              <td>{REASON_LABELS[report.reason] ?? report.reason}</td>
              <td class="comment" title={report.comment ?? undefined}>{report.comment ?? '—'}</td>
              <td class="date tnum">{formatDate(report.created_at)}</td>
              <td class="state"><Badge tone={statusOf(report).tone} testid={TID.reports.status(report.id)}>{statusOf(report).label}</Badge></td>
            </tr>
          {/each}
        </tbody>
      </table>
    </div>
    {#if s.cursor}
      <div class="more"><Button variant="secondary" loading={s.loading} onclick={() => reports.more()} testid={TID.reports.more}>Afficher plus</Button></div>
    {/if}
  {/if}
</AccountLayout>

<style>
  .table {
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
    overflow: hidden;
  }
  table {
    width: 100%;
    border-collapse: collapse;
  }
  th {
    height: var(--head-h);
    padding: 0 var(--row-pad);
    border-bottom: 1px solid var(--border);
    background: var(--surface-muted);
    color: var(--text-muted);
    font: var(--text-xs);
    letter-spacing: 0.04em;
    text-align: left;
    text-transform: uppercase;
  }
  td {
    height: var(--row-h);
    padding: 0 var(--row-pad);
    border-bottom: 1px solid var(--border);
    font-size: var(--row-font);
    white-space: nowrap;
  }
  tbody tr:last-child td {
    border-bottom: 0;
  }
  .comment {
    max-width: 0;
    width: 40%;
    overflow: hidden;
    color: var(--text-muted);
    text-overflow: ellipsis;
  }
  .date,
  .state {
    width: 1%;
  }
  .more {
    display: flex;
    justify-content: center;
  }
</style>
