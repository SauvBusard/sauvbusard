<script lang="ts">
  import DownloadIcon from '@lucide/svelte/icons/download';
  import LockIcon from '@lucide/svelte/icons/lock';
  import { onMount } from 'svelte';
  import { ApiError } from '../../lib/api';
  import { session } from '../../lib/session/index.svelte';
  import { loadSectors, sectorName } from '../../lib/table/sectors.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatDate, formatInt } from '../../lib/ui/format';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import Select from '../../lib/ui/Select.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { downloadCsv, listFieldDays, statsFieldDays, type FieldDay, type FieldDayPage, type StatsFieldDays } from './api';
  import FieldDayForm from './FieldDayForm.svelte';
  import { canSeeEffort } from './access';
  import { dayCount, effortTitle, hoursLabel, MODE_LABELS, rowTotals, yearsFrom } from './logic';
  import { fieldDayMessage } from './messages';
  import { TID } from './testids';

  const allowed = $derived(canSeeEffort(session.me));
  const current = new Date().getFullYear();

  let year = $state('');
  let stats = $state<StatsFieldDays | null>(null);
  let days = $state<FieldDayPage | null>(null);
  let known = $state<number[]>([current]);
  let error = $state<string | null>(null);
  let exporting = $state(false);
  let formOpen = $state(false);
  let editing = $state<FieldDay | null>(null);

  const yearNumber = $derived(year ? Number(year) : null);
  const yearOptions = $derived([{ value: '', label: 'Toutes les saisons' }, ...known.map((y) => ({ value: String(y), label: String(y) }))]);

  async function load() {
    if (!allowed) return;
    try {
      const [s, d] = await Promise.all([statsFieldDays({ year: yearNumber }), listFieldDays({ year: yearNumber })]);
      stats = s;
      days = d;
      known = yearsFrom(current, [...known.map((y) => ({ year: y })), ...s.rows, ...d.seasons]);
      error = null;
    } catch (e) {
      error = e instanceof ApiError && e.status === 403 && e.code !== 'mfa_enrolment_required' ? 'Cette page est réservée aux responsables de secteur, aux manageurs de données et aux administrateurs.' : fieldDayMessage(e);
    }
  }

  onMount(() => void loadSectors());

  $effect(() => {
    void year;
    void load();
  });

  function edit(day: FieldDay) {
    editing = day;
    formOpen = true;
  }

  async function exportCsv() {
    exporting = true;
    try {
      await downloadCsv({ year: yearNumber }, year ? [year] : ['toutes-saisons']);
    } catch {
      toast('Export impossible. Réessayez.', { tone: 'error' });
    } finally {
      exporting = false;
    }
  }

  const columns = ['Journées', 'Kilomètres', 'Heures', 'Journées de 8 h', 'Bénévoles', 'Salariés', 'Journées bénévoles', 'Journées salariés'];
</script>

{#if !allowed}
  <EmptyState heading icon={LockIcon} title="Accès réservé" text="L’effort de terrain est visible des responsables de secteur, des manageurs de données et des administrateurs." />
{:else}
  <section class="effort" data-testid={TID.effort.screen}>
    <PageHead title={effortTitle} lead="Journées, kilomètres et heures par saison et par secteur. Les kilomètres des passagers de covoiturage ne sont pas comptés.">
      {#snippet actions()}
        <Select label="Saison" hideLabel bind:value={year} options={yearOptions} testid={TID.effort.year} />
        <Button icon={DownloadIcon} loading={exporting} onclick={exportCsv} testid={TID.effort.exportCsv}>Exporter en CSV</Button>
      {/snippet}
    </PageHead>

    {#if error && !stats}
      <ErrorState message={error} onretry={load} testid={TID.effort.error} />
    {:else if !stats || !days}
      <Skeleton variant="rows" rows={5} />
    {:else}
      <div class="scroll">
        <table>
          <thead>
            <tr><th scope="col">Saison</th><th scope="col">Secteur</th>{#each columns as c (c)}<th scope="col" class="num">{c}</th>{/each}</tr>
          </thead>
          <tbody>
            {#each stats.rows as row (`${row.year}.${row.sector_id}`)}
              <tr data-testid={TID.effort.row(row.year ?? 0, row.sector_id)}>
                <th scope="row" class="tnum">{row.year}</th>
                <td>{row.sector_id ? (row.sector_name ?? sectorName(row.sector_id)) : 'Sans secteur'}</td>
                {#each rowTotals(row) as cell, i (i)}<td class="num tnum">{cell}</td>{/each}
              </tr>
            {:else}
              <tr><td colspan={columns.length + 2} data-testid={TID.effort.empty}>Aucune journée de terrain pour cette saison.</td></tr>
            {/each}
          </tbody>
          <tfoot>
            <tr data-testid={TID.effort.totals}>
              <th scope="row" colspan="2">Total</th>
              {#each rowTotals(stats.totals) as cell, i (i)}<td class="num tnum">{cell}</td>{/each}
            </tr>
          </tfoot>
        </table>
      </div>

      <h2>Journées visibles ({formatInt(days.items.length)})</h2>
      {#if days.items.length === 0}
        <p class="muted">Aucune journée à afficher.</p>
      {:else}
        <div class="scroll">
          <table>
            <thead>
              <tr><th scope="col">Date</th><th scope="col">Membre</th><th scope="col">Statut</th><th scope="col">Secteur</th><th scope="col">Moyen</th><th scope="col" class="num">Kilomètres</th><th scope="col" class="num">Heures</th><th scope="col">Motif</th></tr>
            </thead>
            <tbody>
              {#each days.items as d (d.id)}
                <tr data-testid={TID.row(d.id)}>
                  <th scope="row"><button type="button" class="link" onclick={() => edit(d)}>{formatDate(d.day)}</button></th>
                  <td>{d.author_pseudonym ?? 'compte effacé'}</td>
                  <td>{d.staff ? 'Salarié(e)' : 'Bénévole'}</td>
                  <td>{sectorName(d.sector_id, 'Aucun')}</td>
                  <td>{MODE_LABELS[d.mode]}</td>
                  <td class="num tnum">{dayCount(d)}</td>
                  <td class="num tnum">{d.duration_min === null || d.duration_min === undefined ? '–' : hoursLabel(d.duration_min)}</td>
                  <td class="notes">{d.notes || '–'}</td>
                </tr>
              {/each}
            </tbody>
          </table>
        </div>
      {/if}
    {/if}
  </section>
  <FieldDayForm bind:open={formOpen} record={editing} onchanged={load} />
{/if}

<style>
  .effort {
    display: grid;
    gap: var(--space-4);
  }
  h2 {
    font: var(--title-sm);
  }
  .scroll {
    overflow-x: auto;
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  table {
    width: 100%;
    border-collapse: collapse;
  }
  th,
  td {
    padding: var(--space-2) var(--space-3);
    border-bottom: 1px solid var(--border);
    text-align: start;
    font: var(--text-md);
    white-space: nowrap;
  }
  thead th {
    color: var(--text-muted);
    font: var(--text-sm);
  }
  tfoot th,
  tfoot td {
    font-weight: 600;
    background: var(--surface-muted);
    border-bottom: 0;
  }
  .num {
    text-align: end;
  }
  .notes {
    max-width: 28ch;
    overflow: hidden;
    text-overflow: ellipsis;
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
