<script lang="ts">
  import { api } from '../../../lib/api';
  import { manager, problemMessage, session } from '../../../lib/session/index.svelte';
  import AccountHint from '../../../lib/ui/AccountHint.svelte';
  import Button from '../../../lib/ui/Button.svelte';
  import Dialog from '../../../lib/ui/Dialog.svelte';
  import { formatLongDate } from '../../../lib/ui/format';
  import TextField from '../../../lib/ui/TextField.svelte';
  import AuthCard from '../AuthCard.svelte';
  import ErrorLine from '../ErrorLine.svelte';
  import { TID } from '../testids';

  let busy = $state(false);
  let error = $state<string | null>(null);
  let confirming = $state(false);
  let password = $state('');
  let code = $state('');
  const due = $derived(session.me?.deletion_due_at ? formatLongDate(session.me.deletion_due_at) : '');

  async function cancel() {
    busy = true;
    error = null;
    try {
      const me = await api<NonNullable<typeof session.me>>('/me/deletion/cancel', { method: 'POST' });
      manager.setMe(me);
    } catch (e) {
      error = problemMessage(e);
    } finally {
      busy = false;
    }
  }

  async function eraseNow() {
    busy = true;
    error = null;
    try {
      await api('/me/deletion/confirm', { method: 'POST', body: { password, ...(code ? { code } : {}) } });
      confirming = false;
      await manager.logout();
    } catch (e) {
      error = problemMessage(e);
    } finally {
      busy = false;
    }
  }
</script>

<AuthCard title="Suppression prévue le {due}" width={560} testid={TID.gate.deletion}>
  <div class="content">
    <p>
      Vous avez demandé la suppression de votre compte. Jusqu’à cette date, vous pouvez l’annuler : votre compte et vos contenus seront rétablis.
    </p>
    <ErrorLine message={confirming ? null : error} />
    <div class="actions">
      <Button variant="danger" disabled={busy} onclick={() => (confirming = true)} testid={TID.gate.deletionConfirm}>Effacer immédiatement</Button>
      <span class="spacer"></span>
      <Button variant="quiet" onclick={() => manager.logout()} testid={TID.gate.logout}>Se déconnecter</Button>
      <Button variant="primary" loading={busy && !confirming} onclick={cancel} testid={TID.gate.deletionCancel}>Annuler la suppression</Button>
    </div>
  </div>
</AuthCard>

<Dialog bind:open={confirming} title="Effacer le compte maintenant" description="Cette action est définitive." busy={busy} width={440}>
  <form class="form" id="erase-now" onsubmit={(e) => { e.preventDefault(); if (password) void eraseNow(); }}>
    <ErrorLine message={error} />
    <AccountHint value={session.me?.pseudonym ?? ''} />
    <TextField label="Mot de passe" type="password" name="password" bind:value={password} autocomplete="current-password" required />
    {#if session.me?.totp_enabled}
      <TextField label="Code 2FA ou code de secours" bind:value={code} autocomplete="one-time-code" mono required />
    {/if}
  </form>
  {#snippet footer()}
    <Button variant="secondary" disabled={busy} onclick={() => (confirming = false)}>Annuler</Button>
    <Button type="submit" form="erase-now" variant="danger" loading={busy} disabled={!password}>Effacer définitivement</Button>
  {/snippet}
</Dialog>

<style>
  .content,
  .form {
    display: grid;
    gap: var(--space-3);
  }
  .actions {
    display: flex;
    gap: var(--space-2);
    margin-top: var(--space-2);
  }
  .spacer {
    flex: 1;
  }
</style>
