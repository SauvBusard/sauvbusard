<script lang="ts">
  import FlagIcon from '@lucide/svelte/icons/flag';
  import DataTable from '../../lib/table/DataTable.svelte';
  import type { ColumnDef } from '../../lib/table/types';
  import Badge from '../../lib/ui/Badge.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatDate } from '../../lib/ui/format';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { col, createGrid, gridHeight } from './kit/grid.svelte';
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
  const columns: ColumnDef<Report>[] = [
    col('target', 'Cible', 150, (r) => TARGET_LABELS[r.target_type] ?? r.target_type),
    col('reason', 'Motif', 200, (r) => REASON_LABELS[r.reason] ?? r.reason),
    col('comment', 'Commentaire', 360, (r) => r.comment),
    col('sent', 'Envoyé le', 110, (r) => r.created_at, { text: (r) => formatDate(r.created_at) }),
    col('state', 'État', 130, (r) => statusOf(r).label, { rich: true }),
  ];
  const grid = createGrid(() => columns);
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
    <DataTable
      rows={grid.sorted(s.items)}
      {columns}
      visible={grid.visible}
      rowId={(r) => r.id}
      density={grid.density}
      sort={grid.sort}
      onsort={grid.setSort}
      ondensity={grid.setDensity}
      onvisible={grid.setVisible}
      defaultVisible={grid.defaults}
      label="Mes signalements"
      noun={['signalement', 'signalements']}
      height={gridHeight(s.items.length, grid.density, 12)}
      testids={{ row: (id) => TID.reports.row(id) }}
    >
      {#snippet cell(report)}
        <Badge tone={statusOf(report).tone} testid={TID.reports.status(report.id)}>{statusOf(report).label}</Badge>
      {/snippet}
    </DataTable>
    {#if s.cursor}
      <div class="more"><Button size="sm" loading={s.loading} onclick={() => reports.more()} testid={TID.reports.more}>Afficher plus</Button></div>
    {/if}
  {/if}
</AccountLayout>

<style>
  .more {
    display: flex;
    justify-content: center;
  }
</style>
