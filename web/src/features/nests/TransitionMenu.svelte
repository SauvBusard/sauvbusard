<script lang="ts">
  import ChevronDownIcon from '@lucide/svelte/icons/chevron-down';
  import { api, ApiError } from '../../lib/api';
  import { fullReference, labelOf } from '../../lib/table/reference.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import Menu, { type MenuItem } from '../../lib/ui/Menu.svelte';
  import TextArea from '../../lib/ui/TextArea.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { FAILED_STATUSES } from './lifecycle';
  import { TID } from './testids';

  let { nestId, targets, onchanged }: { nestId: string; targets: string[]; onchanged: () => Promise<void> | void } = $props();

  let pending = $state<string | null>(null);
  let note = $state('');
  let busy = $state(false);
  let error = $state<string | null>(null);
  let dialogOpen = $state(false);

  const label = (code: string) => labelOf(fullReference.value?.nest_statuses, code);
  const noteRequired = $derived(pending !== null && FAILED_STATUSES.includes(pending));

  async function apply(to: string, text: string | null) {
    busy = true;
    error = null;
    try {
      await api(`/nests/${nestId}/status`, { method: 'POST', body: { to_status: to, note: text } });
      dialogOpen = false;
      pending = null;
      note = '';
      toast(`Statut : ${label(to)}.`, { tone: 'success' });
      await onchanged();
    } catch (e) {
      error = e instanceof ApiError && e.code === 'invalid_transition' ? 'Cette transition n’est pas permise.' : e instanceof ApiError && e.code === 'forbidden' ? 'Vous ne pouvez pas changer ce statut.' : 'Transition impossible.';
      if (!dialogOpen) toast(error, { tone: 'error' });
    } finally {
      busy = false;
    }
  }

  function choose(code: string) {
    if (FAILED_STATUSES.includes(code)) {
      pending = code;
      note = '';
      error = null;
      dialogOpen = true;
    } else void apply(code, null);
  }

  const items = $derived<MenuItem[]>(targets.map((code) => ({ id: code, label: label(code), testid: TID.transitionOption(code), onselect: () => choose(code) })));
</script>

<Menu {items} label="Changer le statut" align="end">
  {#snippet trigger({ props })}
    <Button iconEnd={ChevronDownIcon} testid={TID.transition} {...props}>Transition</Button>
  {/snippet}
</Menu>

<Dialog bind:open={dialogOpen} title={pending ? `Passer en « ${label(pending)} »` : 'Transition'} description="Précisez la cause de l’échec : elle est inscrite dans la fiche." {busy} testid={TID.transitionDialog}>
  <TextArea label="Cause de l’échec" bind:value={note} required={noteRequired} maxlength={256} rows={3} error={error} testid={TID.transitionNote} />
  {#snippet footer()}
    <Button variant="quiet" disabled={busy} onclick={() => (dialogOpen = false)}>Annuler</Button>
    <Button variant="primary" loading={busy} disabled={noteRequired && note.trim() === ''} onclick={() => pending && void apply(pending, note.trim() || null)} testid={TID.transitionApply}>Appliquer</Button>
  {/snippet}
</Dialog>
