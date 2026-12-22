<script lang="ts">
  import CopyIcon from '@lucide/svelte/icons/copy';
  import Button from '../../../lib/ui/Button.svelte';
  import { toast } from '../../../lib/ui/toasts.svelte';
  import { MCP_SETUPS } from './mcp';
  import { TID } from './testids';

  async function copy(text: string) {
    try {
      await navigator.clipboard.writeText(text);
      toast('Configuration copiée.', { tone: 'success' });
    } catch {
      toast('Impossible de copier.', { tone: 'error' });
    }
  }
</script>

{#if MCP_SETUPS.length}
  <section class="card" data-testid={TID.mcp}>
    <h2>Serveur MCP</h2>
    <p class="muted">Branchez votre assistant directement sur le guide et les données avec un serveur MCP en lecture seule.</p>
    {#each MCP_SETUPS as setup, i (setup.name)}
      <div class="setup" data-testid={TID.mcpSetup(i)}>
        <div class="head">
          <h3>{setup.name}</h3>
          <Button size="sm" icon={CopyIcon} testid={TID.mcpCopy(i)} onclick={() => copy(setup.config)}>Copier la configuration</Button>
        </div>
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
  }
  .head {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-3);
  }
  pre {
    margin: 0;
    padding: var(--space-3);
    overflow: auto;
    border-radius: var(--radius-control, 6px);
    background: var(--surface-muted);
    font-size: 12.5px;
  }
</style>
