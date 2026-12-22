<script lang="ts">
  import ClipboardCopyIcon from '@lucide/svelte/icons/clipboard-copy';
  import CopyIcon from '@lucide/svelte/icons/copy';
  import PlayIcon from '@lucide/svelte/icons/play';
  import ShieldAlertIcon from '@lucide/svelte/icons/shield-alert';
  import TerminalIcon from '@lucide/svelte/icons/terminal';
  import { config } from '../../../app/config';
  import SnapshotBadge from '../../../lib/opendata/SnapshotBadge.svelte';
  import { snapshot } from '../../../lib/opendata/snapshot.svelte';
  import Banner from '../../../lib/ui/Banner.svelte';
  import Button from '../../../lib/ui/Button.svelte';
  import ErrorState from '../../../lib/ui/ErrorState.svelte';
  import Skeleton from '../../../lib/ui/Skeleton.svelte';
  import TextArea from '../../../lib/ui/TextArea.svelte';
  import { toast } from '../../../lib/ui/toasts.svelte';
  import { AI_FILES, loadAiGuide, type AiGuideData } from './data';
  import Inline from './Inline.svelte';
  import McpSection from './McpSection.svelte';
  import { AI_NOTICE, contextPrompt, openInSqlHref } from './prompt';
  import { TID } from './testids';

  let data = $state<AiGuideData | null>(null);
  let failed = $state(false);
  let question = $state('');
  let loading = $state(true);

  const snapshotDate = $derived(snapshot.manifest?.generated_at ?? null);
  const origin = typeof window === 'undefined' ? '' : window.location.origin;
  const links = [
    { file: AI_FILES.index, label: '/llms.txt', text: 'Index court pour agents (convention llms.txt)' },
    { file: AI_FILES.guide, label: '/llms-full.txt', text: 'Guide complet en markdown, autonome' },
    { file: AI_FILES.schema, label: '/ai/schema.json', text: 'Tables, colonnes, vocabulaires et exemples en JSON' },
  ];

  function load() {
    loading = true;
    failed = false;
    loadAiGuide()
      .then((d) => (data = d))
      .catch(() => (failed = true))
      .finally(() => (loading = false));
  }
  load();

  async function copy(text: string, message: string) {
    try {
      await navigator.clipboard.writeText(text);
      toast(message, { tone: 'success' });
    } catch {
      toast('Impossible de copier : autorisez le presse-papiers.', { tone: 'error' });
    }
  }

  const copyGuide = () => data && copy(data.guide, 'Guide copié. Collez-le dans votre assistant.');
  const copyContext = () => data && copy(contextPrompt(data.guide, snapshotDate, question), 'Contexte et question copiés.');
</script>

<section class="page" data-testid={TID.screen}>
  <header>
    <div class="titles">
      <h1 tabindex="-1">Aide IA pour vos requêtes SQL</h1>
      <p class="lead">Un assistant IA écrit de meilleures requêtes DuckDB quand il connaît les tables, les codes et les règles du suivi des busards. Le guide ci-dessous les lui donne en un collage.</p>
    </div>
    <SnapshotBadge testid={TID.snapshotDate} />
  </header>

  <Banner tone="warning" testid={TID.privacy}>{AI_NOTICE} Ces données sont réservées à la conservation des busards : ne cherchez jamais à localiser un nid.</Banner>

  {#if failed}
    <ErrorState title="Guide indisponible" message="Le guide n’a pas pu être chargé. Vérifiez votre connexion puis réessayez." onretry={load} testid={TID.error} />
  {:else}
    <ol class="steps">
      <li class="card">
        <span class="num" aria-hidden="true">1</span>
        <h2>Donnez le guide à votre assistant</h2>
        <p class="muted">Copiez le guide puis collez-le au début d’une conversation avec l’assistant de votre choix.</p>
        <div class="actions">
          <Button variant="primary" icon={CopyIcon} disabled={!data} loading={loading} testid={TID.copyGuide} onclick={copyGuide}>Copier le guide pour mon assistant</Button>
        </div>
      </li>
      <li class="card">
        <span class="num" aria-hidden="true">2</span>
        <h2>Posez votre question</h2>
        <TextArea label="Votre question, en français" bind:value={question} rows={3} placeholder="Quel est le taux de succès par culture en 2025 ?" testid={TID.question} />
        <div class="actions">
          <Button icon={ClipboardCopyIcon} disabled={!data} testid={TID.copyContext} onclick={copyContext}>Copier le contexte + ma question</Button>
        </div>
        <p class="notice"><ShieldAlertIcon size={14} strokeWidth={1.75} aria-hidden="true" />{AI_NOTICE}</p>
      </li>
      <li class="card">
        <span class="num" aria-hidden="true">3</span>
        <h2>Exécutez la requête ici</h2>
        <p class="muted">Collez le SQL proposé dans l’atelier : DuckDB s’exécute dans votre navigateur. En cas d’erreur, « Copier pour mon assistant » renvoie la requête et le message à l’assistant.</p>
        <div class="actions">
          <Button icon={TerminalIcon} href="/sql" testid={TID.openSql}>Ouvrir l’atelier SQL</Button>
        </div>
      </li>
    </ol>

    <section class="card wide" aria-labelledby="files">
      <h2 id="files">Fichiers pour les agents</h2>
      <ul class="links">
        {#each links as link (link.file)}
          <li>
            <a href={config.publicUrl(link.file)} data-testid={TID.link(link.file)} target="_blank" rel="noreferrer"><code>{origin}{config.publicUrl(link.file)}</code></a>
            <span class="muted">{link.text}</span>
          </li>
        {/each}
      </ul>
      <p class="muted">Ces fichiers sont publics mais ne contiennent que de la documentation : aucune donnée de suivi.</p>
    </section>

    <McpSection />

    <section class="wide" data-testid={TID.schema} aria-labelledby="schema">
      <h2 id="schema">Tables et colonnes</h2>
      {#if loading}
        <Skeleton variant="rows" rows={6} />
      {:else if data}
        <div class="tables">
          {#each data.schema.tables as table, i (table.name)}
            <details class="card table" open={i < 2} data-testid={TID.table(table.name)}>
              <summary>
                <code class="tname">{table.name}</code>
                <span class="muted"><Inline text={table.description} /></span>
                <span class="count tnum">{table.columns.length} colonnes</span>
              </summary>
              <p class="grain muted"><strong>Une ligne par :</strong> <Inline text={table.grain.replace(/^une ligne par\s*/i, '')} /></p>
              <div class="scroll">
                <table>
                  <thead><tr><th scope="col">Colonne</th><th scope="col">Type</th><th scope="col">Null</th><th scope="col">Description</th></tr></thead>
                  <tbody>
                    {#each table.columns as col (col.name)}
                      <tr>
                        <td><code>{col.name}</code></td>
                        <td><code class="type">{col.type}</code></td>
                        <td class="muted">{col.nullable ? 'oui' : 'non'}</td>
                        <td>
                          <Inline text={col.description} />
                          {#if col.unit}<span class="muted"> ({col.unit})</span>{/if}
                          {#if col.vocabulary}<span class="muted"> Liste <code>{col.vocabulary}</code>.</span>{/if}
                          {#if col.values}<span class="muted"> Valeurs : {col.values.join(', ')}.</span>{/if}
                        </td>
                      </tr>
                    {/each}
                  </tbody>
                </table>
              </div>
            </details>
          {/each}
        </div>
      {/if}
    </section>

    <section class="wide" data-testid={TID.examples} aria-labelledby="examples">
      <h2 id="examples">Exemples de requêtes</h2>
      <p class="muted">Chaque exemple est exécuté automatiquement à chaque modification du guide. Aucune donnée n’est jointe : exécutez-les dans l’atelier.</p>
      {#if loading}
        <Skeleton variant="rows" rows={6} />
      {:else if data}
        <div class="examples">
          {#each data.schema.examples as ex (ex.id)}
            <article class="card example" data-testid={TID.example(ex.id)}>
              <header>
                <h3><span class="id">{ex.id}</span> {ex.title}</h3>
                <div class="actions">
                  <Button size="sm" icon={CopyIcon} testid={TID.exampleCopy(ex.id)} onclick={() => copy(ex.sql, 'Requête copiée.')}>Copier</Button>
                  <Button size="sm" variant="primary" icon={PlayIcon} href={openInSqlHref(ex.sql)} testid={TID.exampleOpen(ex.id)}>Ouvrir dans l’éditeur</Button>
                </div>
              </header>
              <p class="question"><Inline text={ex.question} /></p>
              <pre><code>{ex.sql}</code></pre>
              <p class="muted reading"><strong>Lecture :</strong> <Inline text={ex.reading} /></p>
            </article>
          {/each}
        </div>
      {/if}
    </section>
  {/if}
</section>

<style>
  .page {
    display: grid;
    gap: var(--space-4);
    min-width: 0;
    max-width: 1100px;
  }
  header:first-child {
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: var(--space-4);
  }
  .titles {
    display: grid;
    gap: var(--space-1);
    max-width: 760px;
  }
  .lead {
    color: var(--text-muted);
  }
  .steps {
    display: grid;
    grid-template-columns: repeat(3, minmax(0, 1fr));
    gap: var(--space-4);
    margin: 0;
    padding: 0;
    list-style: none;
    align-items: stretch;
  }
  .card {
    display: grid;
    gap: var(--space-3);
    align-content: start;
    padding: var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
    min-width: 0;
  }
  .num {
    display: inline-grid;
    place-items: center;
    width: 26px;
    height: 26px;
    border-radius: 50%;
    background: var(--accent);
    color: var(--on-accent);
    font: 600 0.8125rem/1 var(--font-sans);
  }
  .actions {
    display: flex;
    gap: var(--space-2);
    flex-wrap: wrap;
  }
  .notice {
    display: flex;
    gap: var(--space-2);
    align-items: flex-start;
    font: var(--text-xs);
    color: var(--text-muted);
  }
  .notice :global(svg) {
    flex: none;
    margin-top: 2px;
  }
  .wide {
    display: grid;
    gap: var(--space-3);
  }
  .links {
    display: grid;
    gap: var(--space-2);
    margin: 0;
    padding: 0;
    list-style: none;
  }
  .links li {
    display: flex;
    align-items: baseline;
    gap: var(--space-3);
    flex-wrap: wrap;
  }
  .tables,
  .examples {
    display: grid;
    gap: var(--space-3);
  }
  summary {
    display: flex;
    align-items: baseline;
    gap: var(--space-3);
    cursor: pointer;
  }
  .tname {
    font-weight: 600;
  }
  .count {
    margin-left: auto;
    font: var(--text-xs);
    color: var(--text-muted);
    white-space: nowrap;
  }
  .grain {
    font: var(--text-sm);
  }
  .scroll {
    overflow: auto;
    max-height: 420px;
  }
  table {
    width: 100%;
    border-collapse: collapse;
  }
  th {
    position: sticky;
    top: 0;
    padding: var(--space-1) var(--space-2);
    background: var(--surface-muted);
    text-align: left;
    font: 600 0.75rem/1.25rem var(--font-sans);
    color: var(--text-muted);
  }
  td {
    padding: var(--space-1) var(--space-2);
    border-bottom: 1px solid var(--border);
    vertical-align: top;
    font: var(--text-sm);
  }
  .type {
    color: var(--text-muted);
  }
  .example header {
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: var(--space-3);
  }
  .example h3 {
    font: var(--text-md);
    font-weight: 600;
  }
  .id {
    color: var(--text-muted);
    font-variant-numeric: tabular-nums;
    margin-right: var(--space-1);
  }
  .question {
    font-style: italic;
  }
  pre {
    margin: 0;
    padding: var(--space-3);
    overflow: auto;
    border-radius: var(--radius-control, 6px);
    background: var(--surface-muted);
    font-size: 12.5px;
    line-height: 1.5;
  }
  .reading {
    font: var(--text-sm);
  }
</style>
