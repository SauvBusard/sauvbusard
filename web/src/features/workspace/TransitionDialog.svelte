<script lang="ts">
  import { mutate, type BatchOperation } from '../../lib/data';
  import { NEST_STATUS_NAMES } from '../../lib/map/labels';
  import { NestMark } from '../../lib/map';
  import Button from '../../lib/ui/Button.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import type { WsRow } from './model';
  import { TID } from './testids';

  let {
    open = $bindable(false),
    rows,
    options,
  }: { open?: boolean; rows: WsRow[]; options: string[] } = $props();

  let target = $state('');
  let note = $state('');
  let busy = $state(false);

  $effect(() => {
    if (open) {
      target = options[0] ?? '';
      note = '';
    }
  });

  async function apply() {
    if (!target || busy) return;
    busy = true;
    const ops: BatchOperation[] = rows.map((r) => ({
      op: 'transition',
      type: 'nest',
      id: r.id,
      if_match: r.updatedAt,
      to_status: target as BatchOperation['to_status'],
      note: note.trim() || null,
    }));
    const before = rows.map((r) => ({ id: r.id, status: r.status, updatedAt: r.updatedAt }));
    try {
      const results = await mutate(ops, {
        label: 'Transition de statut',
        undo: before.map((b): BatchOperation => ({ op: 'transition', type: 'nest', id: b.id, to_status: (b.status ?? 'suspected') as BatchOperation['to_status'], note: null })),
      });
      const failed = results.filter((r) => r.status !== 'applied').length;
      const done = results.length - failed;
      if (failed) toast(`${done} nid${done > 1 ? 's' : ''} mis à jour, ${failed} refusé${failed > 1 ? 's' : ''}.`, { tone: 'error' });
      else toast(`${done} nid${done > 1 ? 's' : ''} passé${done > 1 ? 's' : ''} à « ${NEST_STATUS_NAMES[target]} ».`, { tone: 'success' });
      open = false;
    } catch {
      toast('La transition a échoué. Réessayez.', { tone: 'error' });
    } finally {
      busy = false;
    }
  }
</script>

<Dialog bind:open title="Changer le statut" description={`${rows.length} nid${rows.length > 1 ? 's' : ''} sélectionné${rows.length > 1 ? 's' : ''}`} {busy} testid={TID.transition.dialog} width={440}>
  <fieldset class="options">
    <legend class="sr-only">Nouveau statut</legend>
    {#each options as code (code)}
      <label class={['opt', { on: target === code }]}>
        <input type="radio" name="to_status" value={code} bind:group={target} data-testid={TID.transition.option(code)} />
        <NestMark status={code} />
        <span>{NEST_STATUS_NAMES[code]}</span>
      </label>
    {/each}
  </fieldset>
  <TextField label="Note (facultative)" bind:value={note} maxlength={256} testid={TID.transition.note} />
  {#snippet footer()}
    <Button variant="secondary" onclick={() => (open = false)} disabled={busy}>Annuler</Button>
    <Button variant="primary" onclick={apply} loading={busy} disabled={!target} testid={TID.transition.apply}>Appliquer</Button>
  {/snippet}
</Dialog>

<style>
  .options {
    display: grid;
    gap: var(--space-1);
    margin: 0 0 var(--space-3);
    padding: 0;
    border: 0;
  }
  .opt {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    height: 36px;
    padding: 0 var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    cursor: pointer;
  }
  .opt.on {
    border-color: var(--primary);
    background: var(--surface-selected);
  }
  .opt input {
    accent-color: var(--primary-fill);
  }
</style>
