<script lang="ts">
  import { NOTHING_TO_EXPORT } from '../export/filename';
  import type { Snippet } from 'svelte';
  import DownloadIcon from '@lucide/svelte/icons/download';
  import ImageIcon from '@lucide/svelte/icons/image';
  import EmptyState from './EmptyState.svelte';
  import IconButton from './IconButton.svelte';
  import RadioGroup from './RadioGroup.svelte';

  let {
    title,
    subtitle,
    view = $bindable('chart'),
    empty = false,
    busy = false,
    insufficient = false,
    insufficientText = 'Chaque groupe compte trop peu de nids terminés (moins de 5) pour conclure. Le détail reste disponible dans le tableau.',
    badge,
    emptyTitle = 'Aucune donnée',
    emptyText = 'Aucune donnée ne correspond aux filtres choisis.',
    onexportpng,
    onexportcsv,
    chart,
    table,
    testid,
  }: {
    title: string;
    subtitle?: string;
    view?: 'chart' | 'table';
    empty?: boolean;
    busy?: boolean;
    insufficient?: boolean;
    insufficientText?: string;
    badge?: string;
    emptyTitle?: string;
    emptyText?: string;
    onexportpng?: () => void;
    onexportcsv?: () => void;
    chart: Snippet;
    table?: Snippet;
    testid?: string;
  } = $props();
</script>

<section class="card" data-testid={testid}>
  <header>
    <div class="titles">
      <h3>{title}</h3>
      {#if badge}<p class="scope-badge" data-testid={testid ? `${testid}.badge` : undefined}>{badge}</p>{/if}
      {#if subtitle}<p class="subtitle tnum">{subtitle}</p>{/if}
    </div>
    <div class="tools">
      {#if table && !empty}
        <RadioGroup
          label="Affichage"
          hideLabel
          size="sm"
          bind:value={view}
          options={[
            { value: 'chart', label: 'Graphe' },
            { value: 'table', label: 'Tableau' },
          ]}
          testid={testid ? `${testid}.toggle` : undefined}
        />
      {/if}
      {#if onexportpng}
        <IconButton size="sm" icon={ImageIcon} label={empty ? `Exporter en PNG : ${NOTHING_TO_EXPORT}` : 'Exporter en PNG'} onclick={onexportpng} disabled={empty || busy} testid={testid ? `${testid}.export_png` : undefined} />
      {/if}
      {#if onexportcsv}
        <IconButton size="sm" icon={DownloadIcon} label={empty ? `Exporter en CSV : ${NOTHING_TO_EXPORT}` : 'Exporter en CSV'} onclick={onexportcsv} disabled={empty || busy} testid={testid ? `${testid}.export_csv` : undefined} />
      {/if}
    </div>
  </header>
  <div class="body">
    {#if empty}
      <EmptyState title={emptyTitle} text={emptyText} align="center" />
    {:else if view === 'table' && table}
      {@render table()}
    {:else if insufficient}
      <EmptyState title="Trop peu de données pour conclure" text={insufficientText} align="center" />
    {:else}
      {@render chart()}
    {/if}
  </div>
</section>

<style>
  .card {
    display: grid;
    gap: var(--space-3);
    padding: var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
    min-width: 0;
  }
  header {
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: var(--space-3);
  }
  .titles {
    min-width: 0;
  }
  h3 {
    margin: 0;
    font: var(--title-sm);
  }
  .subtitle {
    margin: 2px 0 0;
    font: var(--text-xs);
    color: var(--text-muted);
    text-wrap: pretty;
  }
  .scope-badge {
    display: inline-block;
    margin: var(--space-1) 0 0;
    padding: 0 var(--space-2);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .tools {
    display: flex;
    flex: none;
    align-items: center;
    gap: var(--space-1);
  }
  .body {
    min-width: 0;
  }
</style>
