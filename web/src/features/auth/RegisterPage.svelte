<script lang="ts">
  import { onDestroy, onMount } from 'svelte';
  import { DEFAULT_CARD_POLICY, loadReference, reference } from '../../app/reference.svelte';
  import { href, navigate } from '../../app/router.svelte';
  import { ApiError, fieldMessage, manager, problemMessage, session } from '../../lib/session/index.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import TextArea from '../../lib/ui/TextArea.svelte';
  import { PASSWORD_RULES } from '../../lib/ui/autofill';
  import TextField from '../../lib/ui/TextField.svelte';
  import AuthCard from './AuthCard.svelte';
  import ErrorLine from './ErrorLine.svelte';
  import RecoveryCodes from './RecoveryCodes.svelte';
  import CardPicker from './CardPicker.svelte';
  import { CARD_TEXT, cardOptions } from './cardLogic';
  import { CardPrep } from './cardPrep.svelte';
  import { CardSender } from './cardSender.svelte';
  import { TID } from './testids';
  import { PSEUDONYM_HELP, passwordStatus, passwordValid, pseudonymProblem } from './credentials';
  import { EMAIL_TAKEN, IDENTITY_HELP, identityBody, identityErrors } from './identity';

  let firstName = $state('');
  let lastName = $state('');
  let email = $state('');
  let pseudonym = $state('');
  let displayName = $state('');
  let password = $state('');
  let note = $state('');
  let consent = $state(false);
  let rules = $state(false);
  let busy = $state(false);
  let error = $state<string | null>(null);
  let fieldErrors = $state<Record<string, string>>({});
  let touched = $state<Record<string, boolean>>({});
  let codes = $state<string[] | null>(null);

  const prep = new CardPrep(cardOptions(DEFAULT_CARD_POLICY));
  const sender = new CardSender();
  const cardRequired = $derived(reference.value?.membership_card.required === true);

  onMount(() => void loadReference());
  onDestroy(() => prep.dispose());

  async function sendCard() {
    const bytes = prep.prepared?.bytes;
    if (!bytes) return;
    const card = await sender.send(bytes);
    if (!card) return;
    prep.clear();
    void manager.reloadMe();
  }

  async function retryCard() {
    if (await sender.retry()) {
      prep.clear();
      void manager.reloadMe();
    }
  }

  const pseudoError = $derived(
    pseudonymProblem(pseudonym, !!touched.pseudonym) ?? fieldErrors.pseudonym ?? null,
  );
  const pwStatus = $derived(passwordStatus(password.length, !!touched.password));
  const passwordError = $derived(pwStatus.failed ? pwStatus.message : (fieldErrors.password ?? null));
  const passwordHelp = $derived(pwStatus.failed ? undefined : pwStatus.message);
  const identity = $derived(identityErrors({ firstName, lastName, email }));
  const identityError = (field: 'first_name' | 'last_name' | 'email') => (touched[field] ? identity[field] : undefined) ?? fieldErrors[field] ?? null;
  const cardReady = $derived(!cardRequired || prep.phase === 'ready');
  const ready = $derived(consent && rules && !!reference.value && cardReady);
  const closed = $derived(reference.value?.registration_open === false);

  async function submit(e: SubmitEvent) {
    e.preventDefault();
    touched = { pseudonym: true, password: true, first_name: true, last_name: true, email: true };
    if (!ready || busy || pseudoError || passwordError || !pseudonym || !passwordValid(password.length) || Object.keys(identity).length > 0) return;
    busy = true;
    error = null;
    fieldErrors = {};
    try {
      codes = await manager.register({
        pseudonym: pseudonym.trim(),
        password,
        ...identityBody({ firstName, lastName, email }),
        display_name: displayName.trim() || null,
        registration_note: note.trim() || null,
        accepted_privacy_policy_version: reference.value!.privacy_policy_version,
        accepted_terms_version: reference.value!.terms_version ?? '',
      });
      if (prep.phase === 'ready') void sendCard();
    } catch (err) {
      if (err instanceof ApiError && err.code === 'pseudonym_taken') fieldErrors = { pseudonym: 'Ce pseudonyme est déjà utilisé.' };
      else if (err instanceof ApiError && err.code === 'email_taken') fieldErrors = { email: EMAIL_TAKEN };
      else if (err instanceof ApiError && err.problem?.errors?.length)
        fieldErrors = Object.fromEntries(err.problem.errors.map((f) => [f.field, fieldMessage(f.message)]));
      error = problemMessage(err);
    } finally {
      busy = false;
    }
  }
</script>

{#if codes}
  <AuthCard title="Vos codes de secours" lead="Compte créé. Il sera actif après validation par un administrateur." width={480}>
    <RecoveryCodes
      {codes}
      pseudonym={session.me?.pseudonym ?? pseudonym}
      oncontinue={() => navigate('/carte', { replace: true })}
      card={sender.state.phase === 'idle' ? undefined : { sender, onretry: retryCard }}
    />
  </AuthCard>
{:else}
  <AuthCard
    title="Créer un compte"
    lead="Chaque compte est validé par un administrateur de l’association avant de pouvoir publier."
    width={480}
    testid={TID.register.screen}
  >
    <form onsubmit={submit} novalidate>
      {#if closed}<ErrorLine message="Les inscriptions sont fermées pour le moment." />{:else}<ErrorLine message={error} />{/if}
      <fieldset class="card" data-testid={TID.register.identity}>
        <legend>Votre identité</legend>
        <p class="help">{IDENTITY_HELP}</p>
        <div class="two">
          <TextField
            label="Prénom"
            bind:value={firstName}
            name="given-name"
            autocomplete="given-name"
            maxlength={64}
            required
            error={identityError('first_name')}
            onblur={() => (touched.first_name = true)}
            testid={TID.register.firstName}
          />
          <TextField
            label="Nom"
            bind:value={lastName}
            name="family-name"
            autocomplete="family-name"
            maxlength={64}
            required
            error={identityError('last_name')}
            onblur={() => (touched.last_name = true)}
            testid={TID.register.lastName}
          />
        </div>
        <TextField
          label="Adresse e-mail"
          type="email"
          bind:value={email}
          name="email"
          autocomplete="email"
          autocapitalize="none"
          spellcheck="false"
          maxlength={254}
          required
          error={identityError('email')}
          onblur={() => (touched.email = true)}
          testid={TID.register.email}
        />
      </fieldset>
      <div class="two">
        <TextField
          label="Pseudonyme"
          bind:value={pseudonym}
          name="username"
          autocomplete="username"
          autocapitalize="none"
          spellcheck="false"
          required
          help={PSEUDONYM_HELP}
          error={pseudoError}
          onblur={() => (touched.pseudonym = true)}
          testid={TID.register.pseudonym}
        />
        <TextField label="Nom affiché" bind:value={displayName} autocomplete="nickname" help="Facultatif." testid={TID.register.displayName} />
      </div>
      <TextField
        label="Mot de passe"
        type="password"
        bind:value={password}
        name="new-password"
        autocomplete="new-password"
        passwordrules={PASSWORD_RULES}
        required
        help={passwordHelp}
        error={passwordError}
        onblur={() => (touched.password = true)}
        testid={TID.register.password}
      />
      <TextArea
        label="Présentation pour l’administrateur"
        bind:value={note}
        maxlength={280}
        rows={3}
        help="Facultatif : groupe local, secteur, personne qui vous a invité. Effacée après la décision."
        testid={TID.register.note}
      />
      {#if cardRequired}
        <fieldset class="card" data-testid={TID.register.card}>
          <legend>{CARD_TEXT.group}</legend>
          <p class="label">{CARD_TEXT.label}</p>
          <p class="help">{CARD_TEXT.help}</p>
          <p class="help">{CARD_TEXT.helpSecondary}</p>
          <CardPicker {prep} testid={TID.register.card} dropzone root={false} disabled={busy} />
        </fieldset>
      {/if}
      <fieldset>
        <legend class="sr-only">Consentements</legend>
        <Checkbox bind:checked={consent} required testid={TID.register.consent}>
          J’ai lu la <a href={href('/confidentialite')} target="_blank" data-testid={TID.register.policyLink}>politique de confidentialité</a>
        </Checkbox>
        <Checkbox bind:checked={rules} required testid={TID.register.rules}>
          J’accepte les <a href={href('/regles')} target="_blank" data-testid={TID.register.rulesLink}>règles de la communauté</a> (tolérance zéro pour les
          contenus choquants ou abusifs)
        </Checkbox>
      </fieldset>
      <Button type="submit" variant="primary" full loading={busy} disabled={!ready || closed} testid={TID.register.submit}>Créer mon compte</Button>
      {#if cardRequired && !ready && !closed}<p class="hint" data-testid={TID.register.submitHint}>{CARD_TEXT.disabledSubmit}</p>{/if}
    </form>
    {#snippet below()}
      Déjà un compte ? <a href={href('/connexion')}>Se connecter</a>
    {/snippet}
  </AuthCard>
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
  fieldset {
    display: grid;
    gap: var(--space-2);
    margin: 0;
    padding: 0;
    border: 0;
  }
  fieldset.card {
    gap: var(--space-2);
    padding: var(--space-3) var(--space-4) var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
  }
  fieldset.card legend {
    padding: 0 var(--space-1);
    font: var(--title-sm);
  }
  .label {
    margin: 0;
    font-weight: 600;
  }
  .help {
    margin: 0;
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .hint {
    margin: calc(-1 * var(--space-2)) 0 0;
    color: var(--text-muted);
    font: var(--text-sm);
    text-align: center;
  }
  @media (max-width: 520px) {
    .two {
      grid-template-columns: 1fr;
    }
  }
</style>
