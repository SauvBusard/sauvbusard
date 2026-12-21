<script lang="ts">
  import { snapshot } from '../../lib/opendata/snapshot.svelte';
  import { DICTIONARY, OTHER_FILES } from '../../lib/opendata/dictionary';
  import { TID } from './testids';

  const manifest = $derived(snapshot.manifest);
  const url = (file: string) => new URL(file, snapshot.baseUrl).toString();
  const size = (bytes: number) => (bytes > 1_000_000 ? `${(bytes / 1_000_000).toFixed(1)} Mo` : `${Math.max(1, Math.round(bytes / 1000))} ko`);
</script>

<h1 data-testid={TID.data.screen}>Données ouvertes</h1>
<p class="lead">
  Le snapshot public est mis à jour automatiquement. Licence
  <a href="https://opendatacommons.org/licenses/odbl/1-0/" rel="noreferrer">ODbL 1.0</a>, attribution « {manifest?.attribution ?? 'Contributeurs SauvBusard'} ».
  Les positions sensibles sont floutées sur une maille de {manifest?.blur_grid_m ?? 5000} m, les autres arrondies à environ 1 km ; aucune donnée personnelle n'est publiée.
</p>

<section class="card">
  <h2>Téléchargements</h2>
  <div class="scroll">
    <table class="data">
      <thead><tr><th>Fichier</th><th>Lignes</th><th>Taille</th><th>SHA-256</th></tr></thead>
      <tbody>
        <tr>
          <td><a data-testid={TID.data.download('manifest.json')} href={url('manifest.json')} download>manifest.json</a></td>
          <td class="num">-</td><td></td><td></td>
        </tr>
        {#each manifest?.files ?? [] as f (f.name)}
          <tr>
            <td><a data-testid={TID.data.download(f.name)} href={url(f.name)} download>{f.name}</a></td>
            <td class="num">{f.rows}</td>
            <td class="num">{size(f.bytes)}</td>
            <td><code title={f.sha256}>{f.sha256.slice(0, 12)}…</code></td>
          </tr>
        {/each}
      </tbody>
    </table>
  </div>
  <ul class="muted">
    {#each OTHER_FILES as o (o.file)}<li><strong>{o.file}</strong> : {o.description}</li>{/each}
  </ul>
</section>

<section class="card" data-testid={TID.data.dictionary}>
  <h2>Dictionnaire des colonnes</h2>
  <p class="muted">
    Au chargement, le site crée les tables <code>observations</code>, <code>nests</code>, <code>nest_visits</code>, <code>chicks</code>, <code>departements</code>,
    <code>species</code> et <code>codes</code> (nom du fichier sans extension), interrogeables dans la page SQL.
  </p>
  {#each DICTIONARY as d (d.file)}
    <details>
      <summary><strong>{d.file}</strong> - {d.title}</summary>
      <div class="scroll">
        <table class="data">
          <thead><tr><th>Colonne</th><th>Type</th><th>Description</th></tr></thead>
          <tbody>
            {#each d.columns as [name, type, desc] (name)}
              <tr><td><code>{name}</code></td><td>{type}</td><td style:white-space="normal">{desc}</td></tr>
            {/each}
          </tbody>
        </table>
      </div>
    </details>
  {/each}
</section>
