<script lang="ts">
  import CopyIcon from '@lucide/svelte/icons/copy';
  import DownloadIcon from '@lucide/svelte/icons/download';
  import BookOpenIcon from '@lucide/svelte/icons/book-open';
  import Button from '../../lib/ui/Button.svelte';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { formatBytes, formatInt } from '../../lib/ui/format';
  import SnapshotBadge from '../../lib/opendata/SnapshotBadge.svelte';
  import { DICTIONARY, OTHER_FILES } from '../../lib/opendata/dictionary';
  import { snapshot } from '../../lib/opendata/snapshot.svelte';
  import { TID } from './testids';

  const manifest = $derived(snapshot.manifest);
  const url = (file: string) => new URL(file, snapshot.baseUrl).toString();
  const describe = (file: string) => DICTIONARY.find((d) => d.file === file)?.title ?? OTHER_FILES.find((o) => o.file === file)?.description ?? '';

  function copy(text: string) {
    void navigator.clipboard?.writeText(text).then(
      () => toast('Empreinte copiée.', { tone: 'success' }),
      () => toast('Impossible de copier.', { tone: 'error' }),
    );
  }
</script>

<section class="page" data-testid={TID.data.screen}>
  <header>
    <div class="titles">
      <h1 tabindex="-1">Données ouvertes</h1>
      <p class="lead">Le snapshot public est mis à jour chaque jour. Les mêmes fichiers alimentent l’analyse et l’atelier SQL.</p>
    </div>
    <SnapshotBadge testid="data.snapshot_date" />
  </header>

  <div class="cols">
    <section class="card">
      <div class="head">
        <h2>Téléchargements</h2>
        <Button size="sm" icon={BookOpenIcon} href="/donnees/dictionnaire" testid="data.dictionary_link">Dictionnaire des colonnes</Button>
      </div>
      <div class="scroll">
        <table>
          <thead>
            <tr><th scope="col">Fichier</th><th scope="col">Contenu</th><th scope="col" class="num">Lignes</th><th scope="col" class="num">Taille</th><th scope="col">SHA-256</th></tr>
          </thead>
          <tbody>
            <tr>
              <td><a data-testid={TID.data.download('manifest.json')} href={url('manifest.json')} download><DownloadIcon size={14} strokeWidth={1.75} aria-hidden="true" />manifest.json</a></td>
              <td class="muted">{describe('manifest.json')}</td>
              <td class="num">–</td><td class="num">–</td><td></td>
            </tr>
            {#each manifest?.files ?? [] as f (f.name)}
              <tr>
                <td><a data-testid={TID.data.download(f.name)} href={url(f.name)} download><DownloadIcon size={14} strokeWidth={1.75} aria-hidden="true" />{f.name}</a></td>
                <td class="muted desc">{describe(f.name)}</td>
                <td class="num">{formatInt(f.rows)}</td>
                <td class="num">{formatBytes(f.bytes)}</td>
                <td class="hash">
                  <code title={f.sha256}>{f.sha256.slice(0, 8)}…</code>
                  <IconButton size="sm" icon={CopyIcon} label={`Copier l’empreinte de ${f.name}`} onclick={() => copy(f.sha256)} />
                </td>
              </tr>
            {/each}
          </tbody>
        </table>
      </div>
    </section>

    <aside class="side">
      <section class="card">
        <h2>Licence</h2>
        <p>
          <a href="https://opendatacommons.org/licenses/odbl/1-0/" rel="noreferrer">Open Database License 1.0</a>. Attribution : « {manifest?.attribution ?? 'Contributeurs SauvBusard'} ».
        </p>
      </section>
      <section class="card">
        <h2>Règles de publication</h2>
        <ul>
          <li>Aucune donnée personnelle : ni pseudonyme, ni nom, ni contact, ni note libre.</li>
          <li>Positions sensibles floutées au centre d’une maille de {formatInt((manifest?.blur_grid_m ?? 5000) / 1000)} km, les autres arrondies à environ 1 km.</li>
          <li>Dates seulement, sans heure.</li>
          <li>Aucun média publié, seulement le nombre de photos.</li>
        </ul>
      </section>
    </aside>
  </div>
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
    color: var(--text-muted);
  }
  .cols {
    display: grid;
    grid-template-columns: minmax(0, 1fr) 300px;
    gap: var(--space-4);
    align-items: start;
  }
  .card {
    display: grid;
    gap: var(--space-3);
    padding: var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
    min-width: 0;
  }
  .head {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-3);
  }
  .side {
    display: grid;
    gap: var(--space-4);
  }
  ul {
    margin: 0;
    padding-left: var(--space-4);
    display: grid;
    gap: var(--space-2);
    font: var(--text-sm);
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
    white-space: nowrap;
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
  .num {
    text-align: right;
    font-variant-numeric: tabular-nums;
  }
  td a {
    display: inline-flex;
    align-items: center;
    gap: var(--space-2);
    font-family: var(--font-mono);
    font-size: 0.92em;
  }
  .desc {
    white-space: normal;
    min-width: 200px;
  }
  td a :global(svg) {
    flex: none;
  }
  .hash {
    display: flex;
    align-items: center;
    gap: var(--space-1);
    height: var(--row-h);
  }
  @media (max-width: 1279px) {
    .cols {
      grid-template-columns: minmax(0, 1fr);
    }
  }
</style>
