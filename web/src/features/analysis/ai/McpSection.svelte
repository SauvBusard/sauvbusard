<script lang="ts">
  import CopyIcon from '@lucide/svelte/icons/copy';
  import KeyRoundIcon from '@lucide/svelte/icons/key-round';
  import { href } from '../../../app/router.svelte';
  import Banner from '../../../lib/ui/Banner.svelte';
  import Button from '../../../lib/ui/Button.svelte';
  import Tabs from '../../../lib/ui/Tabs.svelte';
  import { toast } from '../../../lib/ui/toasts.svelte';
  import { MCP_RELEASE, MCP_RELEASED, MCP_SETUPS } from './mcp';
  import { TID } from './testids';

  let client = $state(MCP_SETUPS[0]?.id ?? '');
  const tabs = MCP_SETUPS.map((s) => ({ value: s.id, label: s.name }));

  async function copy(text: string) {
    try {
      await navigator.clipboard.writeText(text);
      toast('Configuration copiée. Remplacez sbp_COLLEZ_ICI_VOTRE_JETON par votre jeton.', { tone: 'success' });
    } catch {
      toast('Impossible de copier : autorisez le presse-papiers.', { tone: 'error' });
    }
  }
</script>

{#snippet setupView(i: number)}
  <div class="setup" data-testid={TID.mcpSetup(i)} data-client={MCP_SETUPS[i]!.id}>
    <div class="head">
      <p class="muted path">{MCP_SETUPS[i]!.path}</p>
      <Button size="sm" icon={CopyIcon} testid={TID.mcpCopy(i)} onclick={() => copy(MCP_SETUPS[i]!.config)}>Copier la configuration</Button>
    </div>
    <pre><code>{MCP_SETUPS[i]!.config}</code></pre>
  </div>
{/snippet}

{#if MCP_SETUPS.length}
  <section class="card" data-testid={TID.mcp} aria-labelledby="mcp">
    <h2 id="mcp">Serveur MCP</h2>
    <p class="muted">
      Le serveur <code>sauvbusard-mcp</code> tourne sur votre ordinateur : votre assistant (Claude, Codex, Mistral Vibe) y lit le guide et exécute ses requêtes
      DuckDB en lecture seule sur le snapshot, téléchargé avec votre jeton d’accès personnel, coordonnées exactes comprises. Avec un jeton autorisé à modifier,
      il gère aussi vos observations, nids, visites et poussins : il vous montre chaque modification « avant → après » et n’écrit qu’après votre accord.
      Les résultats lus par l’assistant, positions comprises, partent chez son fournisseur d’IA, sous votre responsabilité : n’en demandez pas plus que nécessaire.
    </p>
    {#if !MCP_RELEASED}
      <Banner tone="info" testid={TID.mcpPending}>
        Disponible à la première publication : la version <code>{MCP_RELEASE}</code> n’est pas encore publiée, les configurations ci-dessous ne fonctionneront
        qu’à sa sortie. D’ici là, le serveur se lance depuis un clone du dépôt (<code>mcp/README.md</code>).
      </Banner>
    {/if}
    <ol class="how">
      <li>
        <span>
          Créez un jeton dans <strong>Compte &gt; Sécurité &gt; Jetons d’accès</strong> (révocable, lecture seule par défaut ; cochez « Autoriser la modification
          de mes données (MCP) » pour que l’assistant puisse modifier vos données).
        </span>
        <Button size="sm" icon={KeyRoundIcon} href={href('/compte/securite')} testid={TID.mcpToken}>Créer un jeton</Button>
      </li>
      <li><span>Copiez la configuration de votre outil et remplacez <code>sbp_COLLEZ_ICI_VOTRE_JETON</code> par ce jeton, sans la partager.</span></li>
    </ol>
    <Tabs {tabs} bind:value={client} label="Outil d’IA" testid={TID.mcpTabs}>
      {#snippet panel(id)}
        {@render setupView(MCP_SETUPS.findIndex((s) => s.id === id))}
      {/snippet}
    </Tabs>
  </section>
{/if}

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
  .how {
    display: grid;
    gap: var(--space-2);
    margin: 0;
    padding-left: var(--space-6);
    list-style: decimal;
  }
  .how li :global(a) {
    margin-left: var(--space-2);
    vertical-align: middle;
  }
  .setup {
    display: grid;
    gap: var(--space-2);
    min-width: 0;
  }
  .head {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-3);
  }
  .path {
    font: var(--text-xs);
    overflow-wrap: anywhere;
  }
  pre {
    margin: 0;
    padding: var(--space-3);
    overflow: auto;
    border-radius: var(--radius-control, 6px);
    background: var(--surface-muted);
    font-size: 12.5px;
    line-height: 1.5;
    white-space: pre-wrap;
    overflow-wrap: anywhere;
  }
</style>
