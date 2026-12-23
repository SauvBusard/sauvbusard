<script lang="ts">
  import { ApiError, manager, problemMessage, session } from '../lib/session/index.svelte';
  import Button from '../lib/ui/Button.svelte';
  import Checkbox from '../lib/ui/Checkbox.svelte';
  import AccountHint from '../lib/ui/AccountHint.svelte';
  import Dialog from '../lib/ui/Dialog.svelte';
  import OtpField from '../lib/ui/OtpField.svelte';
  import TextField from '../lib/ui/TextField.svelte';

  let password = $state('');
  let code = $state('');
  let remember = $state(false);
  let mfaToken = $state<string | null>(null);
  let busy = $state(false);
  let error = $state<string | null>(null);
  const open = $derived(session.reauth);

  function reset() {
    password = '';
    code = '';
    mfaToken = null;
    error = null;
  }

  $effect(() => {
    if (!open) reset();
  });

  function failure(e: unknown): string {
    if (e instanceof ApiError && e.problem?.code === 'wrong_account') return `Reconnectez-vous avec le compte ${session.me?.pseudonym} pour garder votre saisie.`;
    return problemMessage(e);
  }

  async function submit(e: SubmitEvent) {
    e.preventDefault();
    if (busy) return;
    busy = true;
    error = null;
    try {
      if (mfaToken) await manager.reauthMfa(mfaToken, code.trim().replace(/\s/g, ''));
      else {
        const result = await manager.reauthLogin(session.me?.pseudonym ?? '', password, remember);
        if (result.kind === 'mfa') mfaToken = result.challenge.mfa_token;
      }
    } catch (err) {
      error = failure(err);
      if (mfaToken && err instanceof ApiError && err.code !== 'mfa_invalid') reset();
      password = '';
    } finally {
      busy = false;
    }
  }
</script>

<Dialog
  open={open}
  title="Session expirée"
  description="Votre saisie est conservée. Reconnectez-vous pour l’enregistrer."
  closable={false}
  {busy}
  testid="session.reauth"
>
  <form id="reauth-form" onsubmit={submit} novalidate>
    {#if error}<p class="error" role="alert" data-testid="session.reauth.error">{error}</p>{/if}
    <AccountHint value={session.me?.pseudonym ?? ''} testid="session.reauth.username" />
    {#if mfaToken}
      <OtpField label="Code de l’application d’authentification" bind:value={code} autosubmit data-autofocus testid="session.reauth.code" />
    {:else}
      <p class="who">Compte <strong>{session.me?.pseudonym}</strong></p>
      <TextField label="Mot de passe" type="password" name="password" bind:value={password} autocomplete="current-password" data-autofocus required testid="session.reauth.password" />
      <Checkbox bind:checked={remember} label="Rester connecté" help="30 jours sur cet ordinateur ; sinon 24 h." testid="session.reauth.remember" />
    {/if}
  </form>
  {#snippet footer()}
    <Button variant="quiet" disabled={busy} onclick={() => manager.cancelReauth()} testid="session.reauth.abandon">Abandonner la saisie</Button>
    <Button variant="primary" type="submit" form="reauth-form" loading={busy} testid="session.reauth.submit">{mfaToken ? 'Valider le code' : 'Se reconnecter'}</Button>
  {/snippet}
</Dialog>

<style>
  form {
    display: grid;
    gap: var(--space-3);
  }
  .error {
    color: var(--danger);
    font: var(--text-sm);
  }
  .who {
    color: var(--text-muted);
  }
</style>
