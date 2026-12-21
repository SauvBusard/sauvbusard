<script lang="ts">
  import { onDestroy } from 'svelte';
  import { api } from '../../lib/api';
  import { invalidate } from '../../lib/data/index.svelte';
  import { manager, problemMessage, session } from '../../lib/session/index.svelte';
  import Badge from '../../lib/ui/Badge.svelte';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import QrCode from '../../lib/ui/QrCode.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import RecoveryCodes from '../auth/RecoveryCodes.svelte';
  import FormError from './FormError.svelte';
  import Section from './Section.svelte';
  import { securityApi, validTotpCode, type TotpSetup } from './security';
  import { TID } from './testids';

  const security = securityApi(api);
  const me = $derived(session.me);
  const enabled = $derived(me?.totp_enabled ?? false);

  type Step = 'idle' | 'password' | 'scan' | 'codes';
  let step = $state<Step>('idle');
  let password = $state('');
  let setup = $state<TotpSetup | null>(null);
  let code = $state('');
  let codes = $state<string[]>([]);
  let busy = $state(false);
  let error = $state<string | null>(null);
  let regenError = $state<string | null>(null);
  let disableError = $state<string | null>(null);

  let regenerating = $state(false);
  let regenPassword = $state('');
  let regenCode = $state('');
  let regenCodes = $state<string[] | null>(null);

  let disabling = $state(false);
  let disablePassword = $state('');
  let disableCode = $state('');

  function wipe() {
    password = '';
    code = '';
    setup = null;
    codes = [];
    regenPassword = '';
    regenCode = '';
    regenCodes = null;
    disablePassword = '';
    disableCode = '';
  }

  onDestroy(wipe);

  function cancelEnrolment() {
    wipe();
    step = 'idle';
    error = null;
  }

  async function start() {
    if (busy || !password) return;
    busy = true;
    error = null;
    try {
      setup = await security.setup(password);
      password = '';
      step = 'scan';
    } catch (e) {
      error = problemMessage(e);
    } finally {
      busy = false;
    }
  }

  async function confirmEnrolment() {
    if (busy || !validTotpCode(code)) return;
    busy = true;
    error = null;
    try {
      codes = await security.enable(code);
      setup = null;
      code = '';
      step = 'codes';
      await manager.reloadMe();
      void invalidate('me');
    } catch (e) {
      error = problemMessage(e);
    } finally {
      busy = false;
    }
  }

  function finishEnrolment() {
    wipe();
    step = 'idle';
    toast('Double authentification activée.', { tone: 'success' });
  }

  async function regenerate() {
    if (busy || !regenPassword || !regenCode) return;
    busy = true;
    regenError = null;
    try {
      regenCodes = await security.regenerate({ password: regenPassword, code: regenCode });
      regenPassword = regenCode = '';
      await manager.reloadMe();
      void invalidate('me');
    } catch (e) {
      regenError = problemMessage(e);
    } finally {
      busy = false;
    }
  }

  function closeRegenerate() {
    wipe();
    regenerating = false;
    regenError = null;
  }

  async function disable() {
    if (busy || !disablePassword || !disableCode) return;
    busy = true;
    disableError = null;
    try {
      await security.disable({ password: disablePassword, code: disableCode });
      wipe();
      disabling = false;
      await manager.reloadMe();
      void invalidate('me');
      toast('Double authentification désactivée.', { tone: 'success' });
    } catch (e) {
      disableError = problemMessage(e);
    } finally {
      busy = false;
    }
  }

  const low = $derived(enabled && (me?.recovery_codes_remaining ?? 10) <= 2);
</script>

<Section title="Double authentification" description="Un code à 6 chiffres de votre application d’authentification s’ajoute au mot de passe." testid="account.mfa">
  {#snippet aside()}
    {#if enabled}
      <Badge tone="success" testid={TID.mfa.status}>Double authentification active</Badge>
    {:else}
      <Badge tone="neutral" testid={TID.mfa.status}>Double authentification inactive</Badge>
    {/if}
  {/snippet}

  {#if me?.role === 'admin' && !enabled}
    <Banner tone="warning">La double authentification est obligatoire pour utiliser les fonctions d’administration.</Banner>
  {/if}

  {#if step === 'idle'}
    {#if enabled}
      <p class="remaining" data-testid={TID.mfa.remaining}>
        <span class="tnum">{me?.recovery_codes_remaining ?? 0}</span> code{(me?.recovery_codes_remaining ?? 0) > 1 ? 's' : ''} de secours restant{(me?.recovery_codes_remaining ?? 0) > 1 ? 's' : ''}.
      </p>
      {#if low}<Banner tone="warning">Il vous reste peu de codes de secours : régénérez-en une liste neuve.</Banner>{/if}
      <div class="actions">
        <Button variant="secondary" onclick={() => (regenerating = true)} testid={TID.recovery.regenerate}>Régénérer mes codes de secours</Button>
        <Button variant="danger" onclick={() => (disabling = true)} testid={TID.mfa.disable}>Désactiver</Button>
      </div>
    {:else}
      <div class="actions">
        <Button variant="primary" onclick={() => (step = 'password')} testid={TID.mfa.enable}>Activer la double authentification</Button>
      </div>
    {/if}
  {:else if step === 'password'}
    <form class="stack" onsubmit={(e) => { e.preventDefault(); void start(); }}>
      <FormError message={error} />
      <TextField label="Mot de passe" type="password" bind:value={password} autocomplete="current-password" help="Confirmez votre identité pour commencer." testid={TID.mfa.password} required data-autofocus />
      <div class="actions">
        <Button variant="quiet" onclick={cancelEnrolment}>Annuler</Button>
        <Button type="submit" variant="primary" loading={busy} disabled={!password} testid={TID.mfa.start}>Continuer</Button>
      </div>
    </form>
  {:else if step === 'scan' && setup}
    <form class="scan" onsubmit={(e) => { e.preventDefault(); void confirmEnrolment(); }}>
      <div class="qr">
        <QrCode value={setup.otpauth_uri} size={176} label="QR code à scanner avec l’application d’authentification" testid={TID.mfa.qr} />
      </div>
      <div class="stack">
        <ol class="steps">
          <li>Scannez le QR code avec votre application (FreeOTP, Aegis, Google Authenticator, etc.).</li>
          <li>
            Ou saisissez cette clé à la main :
            <code class="secret" data-testid={TID.mfa.secret}>{setup.secret}</code>
          </li>
          <li>Entrez le premier code affiché pour valider.</li>
        </ol>
        <FormError message={error} />
        <TextField label="Code à 6 chiffres" bind:value={code} inputmode="numeric" autocomplete="one-time-code" maxlength={7} mono testid={TID.mfa.code} required />
        <div class="actions">
          <Button variant="quiet" onclick={cancelEnrolment} testid={TID.mfa.cancel}>Annuler</Button>
          <Button type="submit" variant="primary" loading={busy} disabled={!validTotpCode(code)} testid={TID.mfa.confirm}>Activer</Button>
        </div>
      </div>
    </form>
  {:else if step === 'codes'}
    <RecoveryCodes {codes} pseudonym={me?.pseudonym ?? ''} oncontinue={finishEnrolment} />
  {/if}
</Section>

<Dialog
  bind:open={regenerating}
  title={regenCodes ? 'Nouveaux codes de secours' : 'Régénérer les codes de secours'}
  description={regenCodes ? undefined : 'Les anciens codes cessent de fonctionner.'}
  width={480}
  busy={busy}
  closable={!regenCodes}
  onclose={closeRegenerate}
>
  {#if regenCodes}
    <RecoveryCodes codes={regenCodes} pseudonym={me?.pseudonym ?? ''} oncontinue={closeRegenerate} />
  {:else}
    <form class="stack" id="regen" onsubmit={(e) => { e.preventDefault(); void regenerate(); }}>
      <FormError message={regenError} />
      <TextField label="Mot de passe" type="password" bind:value={regenPassword} autocomplete="current-password" testid={TID.recovery.password} required data-autofocus />
      <TextField label="Code de l’application" bind:value={regenCode} autocomplete="one-time-code" mono testid={TID.recovery.code} required />
    </form>
  {/if}
  {#snippet footer()}
    {#if !regenCodes}
      <Button variant="secondary" disabled={busy} onclick={closeRegenerate}>Annuler</Button>
      <Button type="submit" form="regen" variant="primary" loading={busy} disabled={!regenPassword || !regenCode} testid={TID.recovery.submit}>Régénérer</Button>
    {/if}
  {/snippet}
</Dialog>

<Dialog
  bind:open={disabling}
  title="Désactiver la double authentification"
  description="Votre compte ne sera plus protégé que par le mot de passe. Vos autres sessions seront fermées."
  width={480}
  busy={busy}
  onclose={() => {
    wipe();
    disabling = false;
    disableError = null;
  }}
>
  <form class="stack" id="disable" onsubmit={(e) => { e.preventDefault(); void disable(); }}>
    <FormError message={disableError} />
    <TextField label="Mot de passe" type="password" bind:value={disablePassword} autocomplete="current-password" testid={TID.mfa.disablePassword} required data-autofocus />
    <TextField label="Code de l’application ou code de secours" bind:value={disableCode} autocomplete="one-time-code" mono testid={TID.mfa.disableCode} required />
  </form>
  {#snippet footer()}
    <Button variant="secondary" disabled={busy} onclick={() => { wipe(); disabling = false; disableError = null; }}>Annuler</Button>
    <Button type="submit" form="disable" variant="danger" loading={busy} disabled={!disablePassword || !disableCode} testid={TID.mfa.disableConfirm}>Désactiver</Button>
  {/snippet}
</Dialog>

<style>
  .stack {
    display: grid;
    gap: var(--space-3);
  }
  .actions {
    display: flex;
    justify-content: flex-end;
    gap: var(--space-2);
  }
  .remaining {
    color: var(--text-muted);
  }
  .scan {
    display: grid;
    grid-template-columns: auto minmax(0, 1fr);
    gap: var(--space-6);
    align-items: start;
  }
  .steps {
    display: grid;
    gap: var(--space-2);
    margin: 0;
    padding-left: var(--space-4);
  }
  .secret {
    display: block;
    margin-top: var(--space-1);
    padding: var(--space-1) var(--space-2);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    background: var(--surface-muted);
    overflow-wrap: anywhere;
    letter-spacing: 0.06em;
    user-select: all;
  }
</style>
