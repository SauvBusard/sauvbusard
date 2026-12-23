<script lang="ts">
  import { invalidate, useQuery } from '../../lib/data';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import TextArea from '../../lib/ui/TextArea.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { COLLECTION_PATH, getVersion, restoreVersion, versionsKey, type VersionDetail } from './api';
  import { changeLine, historyReadFailure, restoredToast, revertFailure, revertTitle } from './format';
  import { TID } from './testids';
  import type { RevertTarget } from './types';

  let {
    open = $bindable(false),
    target,
    onreverted,
    onstale,
  }: {
    open?: boolean;
    target: RevertTarget | null;
    onreverted?: (detail: VersionDetail) => void;
    onstale?: (message: string) => void;
  } = $props();

  let reason = $state('');
  let busy = $state(false);
  let failure = $state<string | null>(null);

  const query = useQuery(
    () => (open && target ? `${versionsKey(target.type, target.id)}/${target.version}?compare_to=${target.current}` : null),
    (signal) => getVersion(target!.type, target!.id, target!.version, target!.current, signal),
  );

  $effect(() => {
    if (open) {
      reason = '';
      failure = null;
    }
  });

  async function confirm() {
    if (!target || busy) return;
    busy = true;
    failure = null;
    const { type, id, version, current } = target;
    try {
      const detail = await restoreVersion(type, id, version, current, reason);
      open = false;
      toast(restoredToast(version), { tone: 'success' });
      await Promise.all([invalidate(COLLECTION_PATH[type]), invalidate('nests'), invalidate('observations'), invalidate('admin'), invalidate('trash')]);
      onreverted?.(detail);
    } catch (e) {
      const f = revertFailure(e);
      if (f.kind === 'stale') {
        open = false;
        onstale?.(f.message);
      } else failure = f.message;
    } finally {
      busy = false;
    }
  }
</script>

<Dialog bind:open title={target ? revertTitle(target.version) : 'Revenir à une version'} description={target?.label} width={520} {busy} testid={TID.revertDialog}>
  {#if target}
    <div class="stack">
      {#if query.error && !query.data}
        <p class="muted" role="alert">{historyReadFailure(query.error)}</p>
      {:else if !query.data}
        <Skeleton variant="rows" rows={3} />
      {:else}
        <div>
          <p class="lead">Les champs suivants vont changer. Les versions suivantes restent dans l’historique.</p>
          {#if query.data.changes.length}
            <ul class="changes" data-testid={TID.revertSummary}>
              {#each query.data.changes as change (change.field)}
                <li>{changeLine(change)}</li>
              {/each}
            </ul>
          {:else}
            <p class="muted" data-testid={TID.revertSummary}>Aucun champ saisi ne change (seul l’état de corbeille peut changer).</p>
          {/if}
        </div>
      {/if}
      <TextArea label="Motif (facultatif)" bind:value={reason} rows={2} maxlength={500} testid={TID.revertReason} />
      {#if failure}<Banner tone="error" testid={TID.revertError}>{failure}</Banner>{/if}
    </div>
  {/if}
  {#snippet footer()}
    <Button variant="secondary" disabled={busy} onclick={() => (open = false)} testid={TID.revertCancel} data-autofocus>Annuler</Button>
    <Button variant="primary" loading={busy} disabled={!query.data} onclick={confirm} testid={TID.revertConfirm}>Revenir à cette version</Button>
  {/snippet}
</Dialog>

<style>
  .stack {
    display: grid;
    gap: var(--space-4);
  }
  .lead {
    margin-bottom: var(--space-2);
  }
  .changes {
    margin: 0;
    padding-left: var(--space-5);
    display: grid;
    gap: var(--space-1);
    font: var(--text-md);
  }
  .muted {
    color: var(--text-muted);
  }
</style>
