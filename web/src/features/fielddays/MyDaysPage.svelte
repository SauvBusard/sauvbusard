<script lang="ts">
  import DownloadIcon from '@lucide/svelte/icons/download';
  import FootprintsIcon from '@lucide/svelte/icons/footprints';
  import PlusIcon from '@lucide/svelte/icons/plus';
  import { onMount } from 'svelte';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatDate } from '../../lib/ui/format';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { loadSectors, sectorName } from '../../lib/table/sectors.svelte';
  import { downloadCsv, listFieldDays, type FieldDay, type FieldDayPage } from './api';
  import FieldDayForm from './FieldDayForm.svelte';
  import { dayCount, hoursLabel, MODE_LABELS, seasonLine } from './logic';
  import { TID } from './testids';

  let page = $state<FieldDayPage | null>(null);
  let failed = $state(false);
  let exporting = $state(false);
  let formOpen = $state(false);
  let editing = $state<FieldDay | null>(null);

  async function load() {
    try {
      page = await listFieldDays({ mine: true });
      failed = false;
    } catch {
      failed = true;
    }
  }

  onMount(() => {
    void load();
    void loadSectors();
  });

  function add() {
    editing = null;
    formOpen = true;
  }

  function edit(day: FieldDay) {
    editing = day;
    formOpen = true;
  }

  async function exportCsv() {
    exporting = true;
    try {
      await downloadCsv({ mine: true }, ['mes-journees']);
    } catch {
      toast('Export impossible. Réessayez.', { tone: 'error' });
    } finally {
      exporting = false;
    }
  }
</script>

<section class="days" data-testid={TID.list.screen}>
  <PageHead title="Mes journées de terrain" lead="Les kilomètres et le temps que vous passez sur le terrain alimentent le bilan de l’association. Saisie à la main : aucune trace GPS n’est enregistrée.">
    {#snippet actions()}
      <Button icon={DownloadIcon} loading={exporting} disabled={!page || page.items.length === 0} onclick={exportCsv} testid={TID.list.exportCsv}>Exporter en CSV</Button>
      <Button variant="primary" icon={PlusIcon} onclick={add} testid={TID.list.add}>Ajouter une journée</Button>
    {/snippet}
  </PageHead>

  {#if failed && !page}
    <ErrorState message="Vos journées n’ont pas pu être chargées." onretry={load} testid={TID.list.error} />
  {:else if !page}
    <Skeleton variant="rows" rows={4} />
  {:else if page.items.length === 0}
    <EmptyState title="Aucune journée de terrain." text="Ajoutez votre première journée avec le bouton ci-dessus." icon={FootprintsIcon} testid={TID.list.empty} />
  {:else}
    <ul class="seasons">
      {#each page.seasons as s (s.year)}
        <li data-testid={TID.season(s.year)}>{seasonLine(s.year, s)}</li>
      {/each}
    </ul>
    <table>
      <thead>
        <tr><th scope="col">Date</th><th scope="col" class="num">Kilomètres</th><th scope="col" class="num">Heures</th><th scope="col">Moyen</th><th scope="col">Secteur</th><th scope="col">Motif</th></tr>
      </thead>
      <tbody>
        {#each page.items as d (d.id)}
          <tr data-testid={TID.row(d.day)}>
            <th scope="row"><button type="button" class="link" onclick={() => edit(d)}>{formatDate(d.day)}</button></th>
            <td class="num tnum">{dayCount(d)}</td>
            <td class="num tnum">{d.duration_min === null || d.duration_min === undefined ? '–' : hoursLabel(d.duration_min)}</td>
            <td>{MODE_LABELS[d.mode]}</td>
            <td>{sectorName(d.sector_id, 'Aucun')}</td>
            <td class="notes">{d.notes || '–'}</td>
          </tr>
        {/each}
      </tbody>
    </table>
  {/if}
</section>

<FieldDayForm bind:open={formOpen} record={editing} onchanged={load} />

<style>
  .days {
    display: grid;
    gap: var(--space-4);
    max-width: 980px;
  }
  .seasons {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
    margin: 0;
    padding: 0;
    list-style: none;
  }
  .seasons li {
    padding: var(--space-2) var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    background: var(--surface);
    font-weight: 600;
  }
  table {
    width: 100%;
    border-collapse: collapse;
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
  }
  th,
  td {
    padding: var(--space-2) var(--space-3);
    border-bottom: 1px solid var(--border);
    text-align: start;
    font: var(--text-md);
  }
  thead th {
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .num {
    text-align: end;
  }
  .notes {
    max-width: 28ch;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .link {
    padding: 0;
    border: 0;
    background: none;
    color: var(--primary);
    font: inherit;
    font-weight: 600;
    cursor: pointer;
    text-decoration: underline;
  }
</style>
