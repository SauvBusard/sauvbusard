<script lang="ts">
  import Button from '../../lib/ui/Button.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import { REASON_CODES, REASON_LABEL } from '../auth/cardLogic';
  import { adminMessage, requestMembershipCard, type AdminUser, type MembershipCardReason } from './api';
  import { TID } from './testids';

  let {
    open = $bindable(false),
    user,
    onrequested,
  }: { open?: boolean; user: AdminUser | null; onrequested: (user: AdminUser) => void } = $props();

  let reason = $state<MembershipCardReason | null>(null);
  let busy = $state(false);
  let error = $state<string | null>(null);

  $effect(() => {
    if (open) {
      reason = null;
      error = null;
    }
  });

  async function submit() {
    if (!user || !reason || busy) return;
    busy = true;
    error = null;
    try {
      const next = await requestMembershipCard(user.id, reason);
      open = false;
      onrequested(next);
    } catch (e) {
      error = adminMessage(e);
    } finally {
      busy = false;
    }
  }
</script>

<Dialog bind:open title="Demander une nouvelle carte" width={480} {busy} testid={TID.cardRequest.dialog}>
  {#if user}
    <p class="text">
      @{user.pseudonym} verra le motif et pourra envoyer une autre carte. Un compte actif reste actif ; un compte en attente reste dans la file.
    </p>
    <fieldset class="reasons" disabled={busy}>
      <legend>Motif</legend>
      {#each REASON_CODES as code (code)}
        <label class="reason">
          <input type="radio" name="card-reason" value={code} bind:group={reason} data-testid={TID.cardRequest.reason(code)} />
          <span>{REASON_LABEL[code]}</span>
        </label>
      {/each}
    </fieldset>
    {#if error}<p class="error" role="alert">{error}</p>{/if}
  {/if}
  {#snippet footer()}
    <Button disabled={busy} onclick={() => (open = false)} testid={TID.cardRequest.cancel}>Annuler</Button>
    <Button variant="primary" loading={busy} disabled={!reason} onclick={submit} testid={TID.cardRequest.submit}>Envoyer la demande</Button>
  {/snippet}
</Dialog>

<style>
  .text {
    margin: 0 0 var(--space-3);
    max-width: 60ch;
  }
  .reasons {
    display: grid;
    gap: var(--space-2);
    margin: 0;
    padding: 0;
    border: 0;
  }
  legend {
    padding: 0;
    margin-bottom: var(--space-1);
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .reason {
    display: flex;
    align-items: flex-start;
    gap: var(--space-2);
    padding: var(--space-2) var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    cursor: pointer;
  }
  .reason:has(input:checked) {
    border-color: var(--primary);
    background: var(--surface-selected);
  }
  .reason input {
    margin-top: 3px;
    accent-color: var(--primary);
  }
  .error {
    margin: var(--space-3) 0 0;
    color: var(--danger);
  }
</style>
