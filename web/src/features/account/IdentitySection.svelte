<script lang="ts">
  import { api } from '../../lib/api';
  import { ApiError, fieldMessage, manager, problemMessage, session, type Me } from '../../lib/session/index.svelte';
  import { trackUnsaved } from '../../lib/session/useUnsaved.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { EMAIL_TAKEN, IDENTITY_HELP, identityErrors } from '../auth/identity';
  import FormError from './FormError.svelte';
  import Section from './Section.svelte';
  import { TID } from './testids';
  import { identityPatch } from './identity';

  const me = $derived(session.me);
  let firstName = $state(session.me?.first_name ?? '');
  let lastName = $state(session.me?.last_name ?? '');
  let email = $state(session.me?.email ?? '');
  let busy = $state(false);
  let error = $state<string | null>(null);
  let fieldErrors = $state<Record<string, string>>({});

  const patch = $derived(identityPatch(me, { firstName, lastName, email }));
  const local = $derived(identityErrors({ firstName, lastName, email }));
  const localError = (field: 'first_name' | 'last_name' | 'email') => (field in patch ? local[field] : undefined) ?? fieldErrors[field] ?? null;
  const invalid = $derived(Object.keys(patch).some((k) => local[k as keyof typeof local]));
  const dirty = $derived(Object.keys(patch).length > 0);
  trackUnsaved(() => dirty, () => busy);

  async function save(e: SubmitEvent) {
    e.preventDefault();
    if (busy || !dirty || invalid) return;
    busy = true;
    error = null;
    fieldErrors = {};
    try {
      const next = await api<Me>('/me', { method: 'PATCH', body: patch });
      manager.setMe(next);
      firstName = next.first_name ?? '';
      lastName = next.last_name ?? '';
      email = next.email ?? '';
      toast('Identité enregistrée.', { tone: 'success' });
    } catch (err) {
      if (err instanceof ApiError && err.code === 'email_taken') fieldErrors = { email: EMAIL_TAKEN };
      else if (err instanceof ApiError && err.problem?.errors?.length) fieldErrors = Object.fromEntries(err.problem.errors.map((f) => [f.field, fieldMessage(f.message)]));
      else error = problemMessage(err);
    } finally {
      busy = false;
    }
  }
</script>

<form onsubmit={save}>
  <Section title="Identité (visible des administrateurs)" description={IDENTITY_HELP} testid={TID.identity.section}>
    <FormError message={error} />
    <div class="two">
      <TextField label="Prénom" bind:value={firstName} autocomplete="given-name" maxlength={64} error={localError('first_name')} testid={TID.identity.firstName} />
      <TextField label="Nom" bind:value={lastName} autocomplete="family-name" maxlength={64} error={localError('last_name')} testid={TID.identity.lastName} />
    </div>
    <TextField
      label="Adresse e-mail"
      type="email"
      bind:value={email}
      autocomplete="email"
      autocapitalize="none"
      spellcheck="false"
      maxlength={254}
      error={localError('email')}
      testid={TID.identity.email}
    />
    <div class="actions">
      <Button type="submit" variant="primary" loading={busy} disabled={!dirty || invalid} testid={TID.identity.save}>Enregistrer</Button>
    </div>
  </Section>
</form>

<style>
  form {
    display: contents;
  }
  .two {
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: var(--space-4);
  }
  .actions {
    display: flex;
    justify-content: flex-end;
  }
  @media (max-width: 520px) {
    .two {
      grid-template-columns: 1fr;
    }
  }
</style>
