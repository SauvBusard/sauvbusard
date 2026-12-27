<script lang="ts">
  import { href, navigate } from '../../app/router.svelte';
  import { manager, problemMessage } from '../../lib/session/index.svelte';
  import { isGradeRefusal } from '../../lib/session/problem';
  import Button from '../../lib/ui/Button.svelte';
  import { PASSWORD_RULES } from '../../lib/ui/autofill';
  import TextField from '../../lib/ui/TextField.svelte';
  import AuthCard from './AuthCard.svelte';
  import ErrorLine from './ErrorLine.svelte';
  import GradeRefused from './GradeRefused.svelte';
  import { passwordStatus, passwordValid } from './credentials';
  import { TID } from './testids';

  let login = $state('');
  let code = $state('');
  let password = $state('');
  let busy = $state(false);
  let error = $state<string | null>(null);
  let refused = $state(false);
  let touched = $state(false);
  const pwStatus = $derived(passwordStatus(password.length, touched));
  const passwordError = $derived(pwStatus.failed ? pwStatus.message : null);
  const passwordHelp = $derived(pwStatus.failed ? undefined : pwStatus.message);

  async function submit(e: SubmitEvent) {
    e.preventDefault();
    touched = true;
    if (busy || !login.trim() || !code.trim() || !passwordValid(password.length)) {
      if (!login.trim() || !code.trim() || !password) error = 'Remplissez les trois champs.';
      return;
    }
    busy = true;
    error = null;
    try {
      const result = await manager.recover({ login: login.trim(), code: code.trim(), new_password: password });
      if (result.kind === 'mfa') navigate(`/connexion?suite=${encodeURIComponent('/carte')}`, { replace: true });
      else navigate('/carte', { replace: true });
    } catch (err) {
      if (isGradeRefusal(err)) refused = true;
      else error = problemMessage(err);
    } finally {
      busy = false;
    }
  }
</script>

{#if refused}
  <GradeRefused />
{:else}
<AuthCard
  title="Mot de passe oublié"
  lead="Sans email : utilisez un de vos codes de secours, ou le code de réinitialisation donné de vive voix par un administrateur."
  testid={TID.recover.screen}
>
  <form onsubmit={submit} novalidate>
    <ErrorLine message={error} />
    <TextField label="Pseudonyme" bind:value={login} name="username" autocomplete="username" autocapitalize="none" spellcheck="false" required testid={TID.recover.login} />
    <TextField
      label="Code de secours ou de réinitialisation"
      bind:value={code}
      name="recovery"
      autocomplete="off"
      spellcheck="false"
      mono
      required
      help="xxxx-xxxx-xxxx ou XXXXX-XXXXX"
      testid={TID.recover.code}
    />
    <TextField
      label="Nouveau mot de passe"
      type="password"
      bind:value={password}
      name="new-password"
      autocomplete="new-password"
      passwordrules={PASSWORD_RULES}
      required
      help={passwordHelp}
      error={passwordError}
      onblur={() => (touched = true)}
      testid={TID.recover.newPassword}
    />
    <Button type="submit" variant="primary" full loading={busy} testid={TID.recover.submit}>Changer le mot de passe</Button>
  </form>
  {#snippet below()}
    <a href={href('/connexion')}>Retour à la connexion</a>
  {/snippet}
</AuthCard>
{/if}

<style>
  form {
    display: grid;
    gap: var(--space-4);
  }
</style>
