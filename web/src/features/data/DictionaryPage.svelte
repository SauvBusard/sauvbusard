<script lang="ts">
  import CopyIcon from '@lucide/svelte/icons/copy';
  import SearchIcon from '@lucide/svelte/icons/search';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import SnapshotBadge from '../../lib/opendata/SnapshotBadge.svelte';
  import { DICTIONARY } from '../../lib/opendata/dictionary';
  import { TID } from './testids';

  let search = $state('');

  const norm = (s: string) => s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();
  const sections = $derived.by(() => {
    const q = norm(search.trim());
    return DICTIONARY.map((d) => ({ ...d, columns: q ? d.columns.filter(([n, t, desc]) => norm(`${n} ${t} ${desc}`).includes(q)) : d.columns })).filter((d) => d.columns.length > 0);
  });

  function copy(name: string) {
    void navigator.clipboard?.writeText(name).then(
      () => toast(`« ${name} » copié.`, { tone: 'success' }),
      () => toast('Impossible de copier.', { tone: 'error' }),
    );
  }
</script>

<section class="page" data-testid={TID.data.dictionary}>
  <header>
    <div class="titles">
      <h1 tabindex="-1">Dictionnaire des colonnes</h1>
      <p class="lead">Au chargement, le site crée une table par fichier CSV, nommée comme le fichier sans extension. Elles sont interrogeables dans l’atelier SQL.</p>
    </div>
    <SnapshotBadge testid="data.snapshot_date" />
  </header>

  <div class="search">
    <TextField label="Rechercher une colonne" bind:value={search} icon={SearchIcon} placeholder="habitat, date, marque…" type="search" testid="data.dictionary.search" />
  </div>

  {#each sections as d (d.file)}
    <section class="card" data-testid={`data.dictionary.${d.file}`}>
      <h2><code>{d.file}</code> <span class="muted">{d.title}</span></h2>
      <div class="scroll">
        <table>
          <thead><tr><th scope="col">Colonne</th><th scope="col">Type</th><th scope="col">Description</th></tr></thead>
          <tbody>
            {#each d.columns as [name, type, desc] (name)}
              <tr>
                <td class="name"><span class="nm"><code>{name}</code><IconButton size="sm" icon={CopyIcon} label={`Copier le nom ${name}`} onclick={() => copy(name)} /></span></td>
                <td class="type">{type}</td>
                <td>{desc}</td>
              </tr>
            {/each}
          </tbody>
        </table>
      </div>
    </section>
  {:else}
    <EmptyState title="Aucune colonne ne correspond" text="Essayez un autre mot, par exemple « date » ou « habitat »." />
  {/each}
</section>

<style>
  .page {
    display: grid;
    gap: var(--space-4);
    min-width: 0;
  }
  header {
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: var(--space-4);
  }
  .titles {
    display: grid;
    gap: var(--space-1);
  }
  .lead {
    max-width: 80ch;
    color: var(--text-muted);
  }
  .search {
    max-width: 360px;
  }
  .card {
    display: grid;
    gap: var(--space-3);
    padding: var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  .scroll {
    overflow: auto;
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
  }
  table {
    width: 100%;
    border-collapse: separate;
    border-spacing: 0;
    font-size: var(--row-font);
  }
  th,
  td {
    height: var(--row-h);
    padding: 0 var(--row-pad);
    border-bottom: 1px solid var(--border);
    text-align: left;
  }
  th {
    height: var(--head-h);
    background: var(--surface-muted);
    color: var(--text-muted);
    font-weight: 600;
  }
  tbody tr:last-child td {
    border-bottom: 0;
  }
  table {
    table-layout: fixed;
  }
  .name {
    width: 280px;
  }
  .nm {
    display: flex;
    align-items: center;
    gap: var(--space-1);
  }
  .type {
    width: 110px;
    color: var(--text-muted);
    font-family: var(--font-mono);
    font-size: 0.92em;
  }
</style>
