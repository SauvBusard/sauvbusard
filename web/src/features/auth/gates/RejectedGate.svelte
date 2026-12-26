<script lang="ts">
  import CircleXIcon from '@lucide/svelte/icons/circle-x';
  import { ApiError, fieldMessage, manager, problemMessage, session } from '../../../lib/session/index.svelte';
  import Button from '../../../lib/ui/Button.svelte';
  import TextArea from '../../../lib/ui/TextArea.svelte';
  import TextField from '../../../lib/ui/TextField.svelte';
  import ErrorLine from '../ErrorLine.svelte';
  import { EMAIL_TAKEN, IDENTITY_HELP, identityBody, identityErrors } from '../identity';
  import { TID } from '../testids';
  import GatePanel from './GatePanel.svelte';
  import { resubmission } from './resubmitted.svelte';

  let editing = $state(false);
  let firstName = $state('');
  let lastName = $state('');
  let email = $state('');
  let pseudonym = $state('');
  let displayName = $state('');
  let note = $state('');
  let busy = $state(false);
  let error = $state<string | null>(null);
  let fieldErrors = $state<Record<string, string>>({});
  let tried = $state(false);

  const identity = $derived(identityErrors({ firstName, lastName, email }));
  const pseudoError = $derived(!/^[A-Za-z0-9_.-]{3,32}$/.test(pseudonym.trim()) ? '3 à 32 caractères : lettres, chiffres, « _ », « . », « - ».' : null);
  const show = (field: string, local: string | null | undefined) => (tried ? local : null) ?? fieldErrors[field] ?? null;

  function edit() {
    const me = session.me;
    firstName = me?.first_name ?? '';
    lastName = me?.last_name ?? '';
    email = me?.email ?? '';
    pseudonym = me?.pseudonym ?? '';
    displayName = me?.display_name ?? '';
    note = '';
    error = null;
    fieldErrors = {};
    tried = false;
    editing = true;
  }

  async function submit(e: SubmitEvent) {
    e.preventDefault();
    tried = true;
    if (busy || Object.keys(identity).length > 0 || pseudoError) return;
    busy = true;
    error = null;
    fieldErrors = {};
    try {
      const nextPseudonym = pseudonym.trim();
      await manager.resubmit({
        ...identityBody({ firstName, lastName, email }),
        ...(nextPseudonym !== session.me?.pseudonym ? { pseudonym: nextPseudonym } : {}),
        display_name: displayName.trim() || null,
        registration_note: note.trim() || null,
      });
      resubmission.done = true;
    } catch (err) {
      if (err instanceof ApiError && err.code === 'email_taken') fieldErrors = { email: EMAIL_TAKEN };
      else if (err instanceof ApiError && err.code === 'pseudonym_taken') fieldErrors = { pseudonym: 'Ce pseudonyme est déjà utilisé.' };
      else if (err instanceof ApiError && err.problem?.errors?.length)
        fieldErrors = Object.fromEntries(err.problem.errors.map((f) => [f.field, fieldMessage(f.message)]));
      error = problemMessage(err);
    } finally {
      busy = false;
    }
  }
</script>

{#if editing}
  <GatePanel icon={CircleXIcon} testid={TID.resubmit.screen}>
    <h1 tabindex="-1">Modifier ma demande</h1>
    <form onsubmit={submit} novalidate>
      <ErrorLine message={error} testid={TID.resubmit.error} />
      <p class="muted small">{IDENTITY_HELP}</p>
      <div class="two">
        <TextField label="Prénom" bind:value={firstName} autocomplete="given-name" maxlength={64} required error={show('first_name', identity.first_name)} testid={TID.resubmit.firstName} />
        <TextField label="Nom" bind:value={lastName} autocomplete="family-name" maxlength={64} required error={show('last_name', identity.last_name)} testid={TID.resubmit.lastName} />
      </div>
      <TextField
        label="Adresse e-mail"
        type="email"
        bind:value={email}
        autocomplete="email"
        autocapitalize="none"
        spellcheck="false"
        maxlength={254}
        required
        error={show('email', identity.email)}
        testid={TID.resubmit.email}
      />
      <div class="two">
        <TextField
          label="Pseudonyme"
          bind:value={pseudonym}
          autocomplete="username"
          autocapitalize="none"
          spellcheck="false"
          required
          help="Public : c’est le nom affiché sur vos observations."
          error={show('pseudonym', pseudoError)}
          testid={TID.resubmit.pseudonym}
        />
        <TextField label="Nom affiché" bind:value={displayName} autocomplete="nickname" maxlength={64} help="Facultatif." testid={TID.resubmit.displayName} />
      </div>
      <TextArea
        label="Présentation pour l’administrateur"
        bind:value={note}
        maxlength={280}
        rows={3}
        help="Facultatif : groupe local, secteur, personne qui vous a invité. Effacée après la décision."
        testid={TID.resubmit.note}
      />
      <div class="actions">
        <Button type="submit" variant="primary" loading={busy} testid={TID.resubmit.submit}>Renvoyer ma demande</Button>
        <Button variant="quiet" disabled={busy} onclick={() => (editing = false)} testid={TID.resubmit.cancel}>Annuler</Button>
      </div>
    </form>
  </GatePanel>
{:else}
  <GatePanel icon={CircleXIcon} testid={TID.gate.rejected}>
    <h1 tabindex="-1">Demande refusée</h1>
    <p class="muted">Un administrateur a refusé votre demande d’inscription.</p>
    {#if session.me?.status_reason}
      <section class="reason" aria-label="Motif">
        <h2>Motif</h2>
        <p data-testid={TID.gate.rejectedReason}>{session.me.status_reason}</p>
      </section>
    {/if}
    <p class="muted">Vous pouvez corriger vos informations et renvoyer votre demande. Sans renvoi, le compte est effacé 30 jours après le refus.</p>
    <div class="actions">
      <Button variant="primary" onclick={edit} testid={TID.gate.rejectedResubmit}>Modifier et renvoyer ma demande</Button>
      <Button variant="quiet" onclick={() => manager.logout()} testid={TID.gate.logout}>Se déconnecter</Button>
    </div>
  </GatePanel>
{/if}

<style>
  form {
    display: grid;
    gap: var(--space-4);
  }
  .two {
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: var(--space-4);
  }
  .reason {
    display: grid;
    gap: var(--space-1);
    padding: var(--space-3) var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface-muted);
  }
  .reason h2 {
    font: var(--title-sm);
  }
  .reason p {
    margin: 0;
    white-space: pre-wrap;
  }
  @media (max-width: 520px) {
    .two {
      grid-template-columns: 1fr;
    }
  }
</style>
