<script lang="ts">
  import CopyIcon from '@lucide/svelte/icons/copy';
  import KeyRoundIcon from '@lucide/svelte/icons/key-round';
  import { href } from '../../../app/router.svelte';
  import Banner from '../../../lib/ui/Banner.svelte';
  import Button from '../../../lib/ui/Button.svelte';
  import { toast } from '../../../lib/ui/toasts.svelte';
  import { MCP_RELEASE, MCP_RELEASED, MCP_SETUPS } from './mcp';
  import { TID } from './testids';

  async function copy(text: string) {
    try {
      await navigator.clipboard.writeText(text);
      toast('Configuration copiée. Remplacez sbp_COLLEZ_ICI_VOTRE_JETON par votre jeton.', { tone: 'success' });
    } catch {
      toast('Impossible de copier : autorisez le presse-papiers.', { tone: 'error' });
    }
  }
</script>

{#if MCP_SETUPS.length}
  <section class="card" data-testid={TID.mcp} aria-labelledby="mcp">
    <h2 id="mcp">Serveur MCP</h2>
    <p class="muted">
      Le serveur <code>sauvbusard-mcp</code> tourne sur votre ordinateur : votre assistant (Claude, Codex, Mistral Vibe) y lit le guide et exécute ses requêtes
      DuckDB en lecture seule sur le snapshot, téléchargé avec votre jeton d’accès personnel. Les résultats lus par l’assistant partent chez son fournisseur
      d’IA : ne demandez que des agrégats.
    </p>
    {#if !MCP_RELEASED}
      <Banner tone="info" testid={TID.mcpPending}>
        Disponible à la première publication : la version <code>{MCP_RELEASE}</code> n’est pas encore publiée, les configurations ci-dessous ne fonctionneront
        qu’à sa sortie. D’ici là, le serveur se lance depuis un clone du dépôt (<code>mcp/README.md</code>).
      </Banner>
    {/if}
    <ol class="how">
      <li>
        <span>Créez un jeton dans <strong>Compte &gt; Sécurité &gt; Jetons d’accès</strong> (lecture seule, révocable).</span>
        <Button size="sm" icon={KeyRoundIcon} href={href('/compte/securite')} testid={TID.mcpToken}>Créer un jeton</Button>
      </li>
      <li><span>Copiez la configuration de votre outil et remplacez <code>sbp_COLLEZ_ICI_VOTRE_JETON</code> par ce jeton, sans la partager.</span></li>
    </ol>
    {#each MCP_SETUPS as setup, i (setup.id)}
      <div class="setup" data-testid={TID.mcpSetup(i)} data-client={setup.id}>
        <div class="head">
          <h3>{setup.name}</h3>
          <Button size="sm" icon={CopyIcon} testid={TID.mcpCopy(i)} onclick={() => copy(setup.config)}>Copier la configuration</Button>
        </div>
        <p class="muted path">{setup.path}</p>
        <pre><code>{setup.config}</code></pre>
      </div>
    {/each}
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
    padding-left: var(--space-4);
  }
  .how li {
    display: flex;
    align-items: center;
    gap: var(--space-3);
    flex-wrap: wrap;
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
  h3 {
    font: var(--text-md);
    font-weight: 600;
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
  }
</style>
