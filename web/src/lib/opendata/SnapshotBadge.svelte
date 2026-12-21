<script lang="ts">
  import RefreshCwIcon from '@lucide/svelte/icons/refresh-cw';
  import Button from '../ui/Button.svelte';
  import { toast } from '../ui/toasts.svelte';
  import { formatDate } from '../ui/format';
  import { api } from '../api';
  import { isAdmin, problemMessage } from '../session/index.svelte';
  import { reloadSnapshot, snapshot } from './snapshot.svelte';
  import { initScope } from './scope.svelte';

  let { testid = 'analysis.snapshot_date' }: { testid?: string } = $props();

  let busy = $state(false);
  const generated = $derived(snapshot.manifest?.generated_at ?? null);

  async function refresh() {
    busy = true;
    try {
      await api('/admin/snapshot/refresh', { method: 'POST' });
      await reloadSnapshot();
      initScope();
      toast('Données actualisées.', { tone: 'success' });
    } catch (e) {
      toast(problemMessage(e), { tone: 'error' });
    } finally {
      busy = false;
    }
  }
</script>

<div class="badge">
  <span class="tnum" data-testid={testid}>Données du {formatDate(generated)}</span>
  <span class="sep" aria-hidden="true">·</span>
  <a href="https://opendatacommons.org/licenses/odbl/1-0/" rel="noreferrer">ODbL</a>
  {#if isAdmin()}
    <Button size="sm" icon={RefreshCwIcon} loading={busy} onclick={refresh} testid="analysis.refresh_snapshot">Actualiser les données</Button>
  {/if}
</div>

<style>
  .badge {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    font: var(--text-sm);
    color: var(--text-muted);
    white-space: nowrap;
  }
  .badge :global(.tnum) {
    color: var(--text);
    font-weight: 500;
  }
</style>
