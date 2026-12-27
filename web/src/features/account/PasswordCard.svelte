<script lang="ts">
  import { api } from '../../lib/api';
  import { invalidate } from '../../lib/data/index.svelte';
  import { manager, problemMessage, session } from '../../lib/session/index.svelte';
  import AccountHint from '../../lib/ui/AccountHint.svelte';
  import { PASSWORD_RULES } from '../../lib/ui/autofill';
  import Button from '../../lib/ui/Button.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import FormError from './FormError.svelte';
  import Section from './Section.svelte';
  import { passwordStatus } from '../auth/credentials';
  import { passwordProblem, securityApi } from './security';
  import { TID } from './testids';

  const security = securityApi(api);
  let current = $state('');
  let next = $state('');
  let confirm = $state('');
  let touched = $state(false);
  let busy = $state(false);
  let error = $state<string | null>(null);

  const status = $derived(passwordStatus(next.length, touched));
  const nextError = $derived(status.failed ? status.message : null);
  const confirmError = $derived(touched && status.ok && confirm !== next ? passwordProblem(next, confirm) : null);

  async function submit() {
    touched = true;
    if (busy || !current || passwordProblem(next, confirm)) return;
    busy = true;
    error = null;
    try {
      const pair = await security.changePassword(current, next);
      current = next = confirm = '';
      touched = false;
      manager.adopt(pair);
      void invalidate('me');
      toast('Mot de passe modifié. Vos autres sessions ont été fermées.', { tone: 'success' });
    } catch (e) {
      error = problemMessage(e);
    } finally {
      busy = false;
    }
  }
</script>

<form onsubmit={(e) => { e.preventDefault(); void submit(); }}>
  <Section title="Mot de passe" description="Changer le mot de passe ferme toutes vos autres sessions.">
    <FormError message={error} />
    <AccountHint value={session.me?.pseudonym ?? ''} testid={TID.password.username} />
    <TextField label="Mot de passe actuel" type="password" name="current-password" bind:value={current} autocomplete="current-password" testid={TID.password.current} required />
    <div class="pair">
      <TextField label="Nouveau mot de passe" type="password" name="new-password" bind:value={next} autocomplete="new-password" passwordrules={PASSWORD_RULES} help={nextError ? undefined : status.message} error={nextError} testid={TID.password.next} required />
      <TextField label="Confirmer" type="password" name="confirm-password" bind:value={confirm} autocomplete="new-password" passwordrules={PASSWORD_RULES} error={confirmError} testid={TID.password.confirm} required />
    </div>
    <div class="actions">
      <Button type="submit" variant="primary" loading={busy} disabled={!current || !next} testid={TID.password.submit}>Changer le mot de passe</Button>
    </div>
  </Section>
</form>

<style>
  form {
    display: contents;
  }
  .pair {
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: var(--space-4);
    align-items: start;
  }
  .actions {
    display: flex;
    justify-content: flex-end;
  }
</style>
