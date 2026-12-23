<script lang="ts">
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import DateField from '../../lib/ui/DateField.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import Select from '../../lib/ui/Select.svelte';
  import TextArea from '../../lib/ui/TextArea.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { invalidate } from '../../lib/data';
  import { bulkRevert, ENTITY_TYPE_LABEL, type BulkRevertResponse } from '../history/api';
  import { bulkActionLabel, bulkFailure, confirmBulkLabel, countLabel, LATER_CHANGES_WARNING, changesSummary, todayIso } from '../history/format';
  import { TID } from './testids';

  let {
    open = $bindable(false),
    members,
    initialMember = '',
    ondone,
  }: {
    open?: boolean;
    members: { value: string; label: string }[];
    initialMember?: string;
    ondone?: () => void;
  } = $props();

  let member = $state('');
  let since = $state(todayIso());
  let reason = $state('');
  let preview = $state<(BulkRevertResponse & { key: string }) | null>(null);
  let busy = $state(false);
  let failure = $state<string | null>(null);

  const key = $derived(`${member}|${since}`);
  const fresh = $derived(preview && preview.key === key ? preview : null);

  $effect(() => {
    if (!open) return;
    member = initialMember;
    since = todayIso();
    reason = '';
    preview = null;
    failure = null;
  });

  async function run(dry: boolean) {
    if (!member || !since || busy) return;
    busy = true;
    failure = null;
    try {
      const result = await bulkRevert({
        actor_id: member,
        since,
        dry_run: dry,
        expected_count: dry ? null : fresh?.count,
        reason: dry ? null : reason.trim() || null,
      });
      if (dry) {
        preview = { ...result, key };
        return;
      }
      open = false;
      toast(result.count === 1 ? '1 modification annulée' : `${result.count} modifications annulées`, { tone: 'success' });
      await Promise.all(['observations', 'nests', 'photos', 'videos', 'trash', 'admin'].map((c) => invalidate(c)));
      ondone?.();
    } catch (e) {
      failure = bulkFailure(e);
      if (!dry) preview = null;
    } finally {
      busy = false;
    }
  }
</script>

<Dialog bind:open title="Annuler les modifications d’un membre" description="Chaque élément qu’il a modifié revient à la version d’avant son premier changement ; ce qu’il a créé part à la corbeille." width={640} {busy} testid={TID.versions.bulkDialog}>
  <div class="stack">
    <div class="row">
      <div class="member"><Select label="Membre" bind:value={member} options={members} placeholder="Choisir un membre" testid={TID.versions.bulkMember} /></div>
      <DateField label="Depuis le" bind:value={since} testid={TID.versions.bulkSince} />
    </div>
    <div>
      <Button variant="secondary" disabled={!member || !since} loading={busy && !fresh} onclick={() => run(true)} testid={TID.versions.bulkPreview}>Prévisualiser</Button>
    </div>
    {#if failure}<Banner tone="error" testid={TID.versions.bulkError}>{failure}</Banner>{/if}
    {#if fresh}
      <p class="count" role="status" data-testid={TID.versions.bulkCount}>{fresh.count ? countLabel(fresh.count) : 'Aucun élément à rétablir.'}</p>
      {#if fresh.items.length}
        <ul class="list" data-testid={TID.versions.bulkList}>
          {#each fresh.items as item, i (`${item.entity_type}:${item.entity_id}`)}
            <li data-testid={TID.versions.bulkItem(i)}>
              <strong>{item.label}</strong>
              <span class="muted"> · {ENTITY_TYPE_LABEL[item.entity_type]} · {bulkActionLabel(item.action)}</span>
              {#if item.changes.length}<p class="changes">{changesSummary(item.changes)}</p>{/if}
              {#if item.later_changes_by_others}<p class="warn" data-testid={TID.versions.bulkWarning(i)}>{LATER_CHANGES_WARNING}</p>{/if}
            </li>
          {/each}
        </ul>
      {/if}
      {#if fresh.count}
        <TextArea label="Motif (facultatif)" bind:value={reason} rows={2} maxlength={500} testid={TID.versions.bulkReason} />
      {/if}
    {/if}
  </div>
  {#snippet footer()}
    <Button variant="secondary" disabled={busy} onclick={() => (open = false)} testid={TID.versions.bulkCancel}>Fermer</Button>
    <Button variant="danger" loading={busy && !!fresh} disabled={!fresh || !fresh.count} onclick={() => run(false)} testid={TID.versions.bulkConfirm}>{confirmBulkLabel(fresh?.count ?? 0)}</Button>
  {/snippet}
</Dialog>

<style>
  .stack {
    display: grid;
    gap: var(--space-4);
  }
  .row {
    display: flex;
    gap: var(--space-3);
    flex-wrap: wrap;
    align-items: flex-end;
  }
  .member {
    flex: 1 1 14rem;
  }
  .count {
    font: var(--text-lg);
    font-weight: 600;
  }
  .list {
    list-style: none;
    margin: 0;
    padding: 0;
    max-height: 16rem;
    overflow: auto;
    display: grid;
    gap: var(--space-2);
  }
  .list li {
    padding: var(--space-2) var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
  }
  .changes {
    font: var(--text-sm);
    overflow-wrap: anywhere;
  }
  .warn {
    font: var(--text-sm);
    color: var(--warning-text);
  }
  .muted {
    color: var(--text-muted);
  }
</style>
