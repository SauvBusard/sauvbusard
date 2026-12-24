<script lang="ts">
  import ArrowLeftIcon from '@lucide/svelte/icons/arrow-left';
  import { safeNext } from '../../app/match';
  import { href, navigate, router } from '../../app/router.svelte';
  import { ApiError, manager, problemMessage } from '../../lib/session/index.svelte';
  import { isGradeRefusal } from '../../lib/session/problem';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import AccountHint from '../../lib/ui/AccountHint.svelte';
  import OtpField from '../../lib/ui/OtpField.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import AuthCard from './AuthCard.svelte';
  import ErrorLine from './ErrorLine.svelte';
  import GradeRefused from './GradeRefused.svelte';
  import { TID } from './testids';

  let step = $state<'password' | 'mfa'>('password');
  let login = $state('');
  let password = $state('');
  let remember = $state(false);
  let code = $state('');
  let recovery = $state(false);
  let mfaToken = '';
  let busy = $state(false);
  let refusedNow = $state(false);
  let error = $state<string | null>(null);
  let passwordInput = $state<HTMLInputElement>();
  let loginInput = $state<HTMLInputElement>();
  let codeInput = $state<HTMLInputElement>();

  const next = safeNext(new URLSearchParams(router.search).get('suite'));
  const refused = $derived(refusedNow || new URLSearchParams(router.search).get('raison') === 'grade');
  const expired = $derived(new URLSearchParams(router.search).get('raison') === 'expiree');

  function done() {
    navigate(next, { replace: true });
  }

  async function submitPassword(e: SubmitEvent) {
    e.preventDefault();
    if (busy) return;
    if (!login.trim() || !password) {
      error = 'Saisissez votre pseudonyme et votre mot de passe.';
      (login.trim() ? passwordInput : loginInput)?.focus();
      return;
    }
    busy = true;
    error = null;
    try {
      const result = await manager.login(login.trim(), password, remember);
      if (result.kind === 'mfa') {
        mfaToken = result.challenge.mfa_token;
        step = 'mfa';
        queueMicrotask(() => codeInput?.focus());
      } else done();
    } catch (err) {
      if (isGradeRefusal(err)) {
        refusedNow = true;
        return;
      }
      error = problemMessage(err);
      password = '';
      queueMicrotask(() => passwordInput?.focus());
    } finally {
      busy = false;
    }
  }

  async function submitCode(e: SubmitEvent) {
    e.preventDefault();
    if (busy) return;
    const value = code.trim();
    if (!value) {
      error = recovery ? 'Saisissez un code de secours.' : 'Saisissez le code à 6 chiffres.';
      codeInput?.focus();
      return;
    }
    busy = true;
    error = null;
    try {
      await manager.loginMfa(mfaToken, recovery ? value : value.replace(/\s/g, ''));
      done();
    } catch (err) {
      if (isGradeRefusal(err)) {
        refusedNow = true;
        return;
      }
      error = err instanceof ApiError && err.status === 401 && err.code !== 'mfa_invalid' ? 'Le délai de connexion a expiré : recommencez.' : problemMessage(err);
      if (err instanceof ApiError && err.status === 401 && err.code !== 'mfa_invalid') back();
      code = '';
      queueMicrotask(() => codeInput?.focus());
    } finally {
      busy = false;
    }
  }

  function back() {
    step = 'password';
    code = '';
    password = '';
    queueMicrotask(() => passwordInput?.focus());
  }
</script>

{#if refused}
  <GradeRefused />
{:else if step === 'password'}
  <AuthCard title="Connexion" lead="Espace de travail des bénévoles et responsables de secteur." testid={TID.login.screen}>
    <form onsubmit={submitPassword} novalidate>
      {#if expired}<p class="note">Votre session a expiré : reconnectez-vous pour continuer.</p>{/if}
      <ErrorLine message={error} />
      <TextField
        label="Pseudonyme"
        bind:value={login}
        bind:input={loginInput}
        id="username"
        name="username"
        autocomplete="username"
        autocapitalize="none"
        spellcheck="false"
        required
        autofocus
        testid={TID.login.login}
      />
      <TextField
        label="Mot de passe"
        type="password"
        bind:value={password}
        bind:input={passwordInput}
        id="current-password"
        name="password"
        autocomplete="current-password"
        required
        testid={TID.login.password}
      />
      <div class="row">
        <Checkbox bind:checked={remember} label="Rester connecté" help="30 jours sur cet ordinateur ; sinon 24 h." testid="auth.login.remember" />
        <a class="forgot" href={href('/mot-de-passe-oublie')} data-testid={TID.login.forgot}>Mot de passe oublié ?</a>
      </div>
      <Button type="submit" variant="primary" loading={busy} full testid={TID.login.submit}>Se connecter</Button>
    </form>
    {#snippet below()}
      Pas encore de compte ? <a href={href('/inscription')} data-testid={TID.login.toRegister}>Créer un compte</a>
    {/snippet}
  </AuthCard>
{:else}
  <AuthCard
    title="Double authentification"
    lead={recovery ? 'Saisissez un de vos codes de secours (xxxx-xxxx-xxxx).' : 'Saisissez le code à 6 chiffres affiché par votre application d’authentification.'}
    testid={TID.mfa.screen}
  >
    <form onsubmit={submitCode} novalidate>
      <ErrorLine message={error} />
      <AccountHint value={login.trim()} testid={TID.mfa.username} />
      {#if recovery}
        <TextField
          label="Code de secours"
          bind:value={code}
          bind:input={codeInput}
          name="recovery"
          autocomplete="off"
          autocapitalize="none"
          spellcheck="false"
          mono
          required
          testid={TID.mfa.code}
        />
      {:else}
        <OtpField label="Code de l’application d’authentification" bind:value={code} bind:input={codeInput} autosubmit testid={TID.mfa.code} />
      {/if}
      <Button type="submit" variant="primary" loading={busy} full testid={TID.mfa.submit}>Vérifier</Button>
      <div class="row">
        <Button variant="quiet" size="sm" icon={ArrowLeftIcon} onclick={back} testid={TID.mfa.back}>Retour</Button>
        <Button
          variant="quiet"
          size="sm"
          onclick={() => {
            recovery = !recovery;
            code = '';
            error = null;
            queueMicrotask(() => codeInput?.focus());
          }}
          testid={TID.mfa.useRecovery}>{recovery ? 'Utiliser l’application' : 'Utiliser un code de secours'}</Button
        >
      </div>
    </form>
  </AuthCard>
{/if}

<style>
  form {
    display: grid;
    gap: var(--space-4);
  }
  .row {
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: var(--space-3);
  }
  .forgot {
    font: var(--text-sm);
    white-space: nowrap;
    padding-top: 1px;
  }
  .note {
    padding: var(--space-2) var(--space-3);
    border-radius: var(--radius-control);
    background: var(--info-surface);
    color: var(--info);
    font: var(--text-sm);
  }
</style>
