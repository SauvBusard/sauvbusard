<script lang="ts">
  import { query } from '../../lib/opendata/duckdb';
  import DataTable from './components/DataTable.svelte';
  import { tagSearchSql } from '../../lib/opendata/queries';
  import { codeLabel, snapshot } from '../../lib/opendata/snapshot.svelte';
  import { TID } from './testids';
  import type { Cell } from '../../lib/export/csv';

  let input = $state('');
  let searched = $state('');
  let columns = $state<string[]>([]);
  let rows = $state<Cell[][]>([]);
  let error = $state('');
  let busy = $state(false);

  async function search(event: SubmitEvent) {
    event.preventDefault();
    const code = input.trim();
    if (!code) return;
    busy = true;
    error = '';
    try {
      const res = await query(tagSearchSql(code));
      columns = res.columns;
      rows = res.rows.map((r) => [r[0] ?? null, r[1] ?? null, r[2] == null ? null : codeLabel('species', String(r[2])), r[3] == null ? null : depLabel(String(r[3]))]);
      searched = code.toUpperCase();
    } catch (e) {
      error = e instanceof Error ? e.message : String(e);
    } finally {
      busy = false;
    }
  }

  function depLabel(code: string): string {
    return snapshot.catalog?.departements.find((d) => d.value === code)?.label ?? code;
  }

  const display = $derived(['Date', 'Source', 'Espèce', 'Département']);
  const dates = $derived(rows.map((r) => String(r[0])).sort());
  const deps = $derived([...new Set(rows.map((r) => r[3]).filter((x): x is string => typeof x === 'string'))]);
</script>

<h1>Marques et bagues</h1>
<p class="lead">Retrouvez l'historique d'une marque alaire ou d'une bague : observations et nids où elle figure.</p>

<form class="card row" onsubmit={search}>
  <label class="field">Code de marque ou numéro de bague
    <input type="search" data-testid={TID.tags.search} bind:value={input} placeholder="R12" autocomplete="off" />
  </label>
  <button class="primary" type="submit" data-testid={TID.tags.submit} disabled={busy}>Rechercher</button>
</form>

{#if error}<p class="error" role="alert">{error}</p>{/if}

{#if searched}
  {#if rows.length === 0}
    <p class="muted" data-testid={TID.tags.empty}>Aucune donnée pour {searched}.</p>
  {:else}
    <p>
      <span class="badge">{rows.length} contact(s)</span>
      Du {dates[0]} au {dates[dates.length - 1]} · {deps.join(', ')}
    </p>
    <div data-testid={TID.tags.result}>
      <DataTable title={`Historique de ${searched}`} columns={display} {rows} testid="tags.table" filename={`sauvbusard-marque-${searched}`} />
    </div>
  {/if}
{/if}
