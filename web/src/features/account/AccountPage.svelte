<script lang="ts">
  import { GRADE_DESCRIPTION } from '../../lib/session/grade-texts';
  import { GRADE_LABEL } from '../../lib/session/grades';
  import { trackUnsaved } from '../../lib/session/useUnsaved.svelte';
  import { api } from '../../lib/api';
  import { href } from '../../app/router.svelte';
  import { ApiError, fieldMessage, manager, problemMessage, session, type Me } from '../../lib/session/index.svelte';
  import Badge from '../../lib/ui/Badge.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import { formatLongDate } from '../../lib/ui/format';
  import { toast } from '../../lib/ui/toasts.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import CommuneCard from '../fielddays/CommuneCard.svelte';
  import CardSection from './CardSection.svelte';
  import IdentitySection from './IdentitySection.svelte';
  import AccountLayout from './AccountLayout.svelte';
  import FormError from './FormError.svelte';
  import Section from './Section.svelte';
  import { TID } from './testids';
  import { VOLUNTEER_ID_HELP, VOLUNTEER_ID_LABEL, volunteerIdError } from './volunteer';

  const me = $derived(session.me);
  let pseudonym = $state(session.me?.pseudonym ?? '');
  let displayName = $state(session.me?.display_name ?? '');
  let volunteerId = $state(session.me?.national_volunteer_id ?? '');
  let busy = $state(false);
  let error = $state<string | null>(null);
  let fieldErrors = $state<Record<string, string>>({});

  const PSEUDONYM = /^[A-Za-z0-9_.-]{3,32}$/;
  const pseudonymError = $derived(pseudonym && !PSEUDONYM.test(pseudonym) ? '3 à 32 caractères : lettres, chiffres, point, tiret, tiret bas.' : null);
  const volunteerError = $derived(volunteerIdError(volunteerId));
  const dirty = $derived(
    pseudonym !== (me?.pseudonym ?? '') || displayName.trim() !== (me?.display_name ?? '') || volunteerId.trim() !== (me?.national_volunteer_id ?? ''),
  );
  trackUnsaved(() => dirty, () => busy);

  async function save() {
    if (busy || pseudonymError || volunteerError || !dirty) return;
    busy = true;
    error = null;
    fieldErrors = {};
    try {
      const body: Record<string, unknown> = { display_name: displayName.trim() || null };
      if (pseudonym !== me?.pseudonym) body.pseudonym = pseudonym;
      if (volunteerId.trim() !== (me?.national_volunteer_id ?? '')) body.national_volunteer_id = volunteerId.trim() || null;
      const next = await api<Me>('/me', { method: 'PATCH', body });
      manager.setMe(next);
      pseudonym = next.pseudonym;
      displayName = next.display_name ?? '';
      volunteerId = next.national_volunteer_id ?? '';
      toast('Profil enregistré.', { tone: 'success' });
    } catch (e) {
      if (e instanceof ApiError && e.problem?.errors?.length) {
        fieldErrors = Object.fromEntries(e.problem.errors.map((f) => [f.field, fieldMessage(f.message)]));
      } else if (e instanceof ApiError && e.status === 409) {
        fieldErrors = { pseudonym: 'Ce pseudonyme est déjà utilisé.' };
      } else {
        error = problemMessage(e);
      }
    } finally {
      busy = false;
    }
  }
</script>

<AccountLayout title="Profil" lead="Votre identité sur SauvBusard. Seuls le pseudonyme et le nom affiché sont visibles des autres membres.">
  {#if me}
    <form onsubmit={(e) => { e.preventDefault(); void save(); }}>
      <Section title="Profil public">
        <FormError message={error} />
        <TextField
          label="Pseudonyme"
          bind:value={pseudonym}
          autocomplete="username"
          maxlength={32}
          error={pseudonymError ?? fieldErrors.pseudonym}
          help="Change aussi votre identifiant de connexion."
          testid={TID.pseudonym}
          required
        />
        <TextField label="Nom affiché" bind:value={displayName} maxlength={64} autocomplete="name" error={fieldErrors.display_name} help="Facultatif. Affiché à la place du pseudonyme dans le menu du compte." testid={TID.displayName} />
        <TextField
          label={VOLUNTEER_ID_LABEL}
          bind:value={volunteerId}
          inputmode="numeric"
          maxlength={10}
          error={volunteerError ?? fieldErrors.national_volunteer_id}
          help={VOLUNTEER_ID_HELP}
          testid={TID.volunteerId}
        />
        <div class="actions">
          <Button type="submit" variant="primary" loading={busy} disabled={!dirty || !!pseudonymError || !!volunteerError} testid={TID.save}>Enregistrer</Button>
        </div>
      </Section>
    </form>

    <IdentitySection />

    <CardSection />

    <CommuneCard />

    <Section title="Grade et appartenance">
      <dl>
        <div><dt>Grade</dt><dd><Badge tone={me.role === 'admin' ? 'accent' : 'neutral'} testid={TID.grade}>{GRADE_LABEL[me.role]}</Badge></dd></div>
        <div><dt>Ce qu’il donne</dt><dd data-testid={TID.gradeDescription}>{GRADE_DESCRIPTION[me.role]}</dd></div>
        {#if me.coordinator_sector_ids.length}
          <div><dt>Secteurs</dt><dd class="tnum" data-testid={TID.sectors}>Responsable de {me.coordinator_sector_ids.length} secteur{me.coordinator_sector_ids.length > 1 ? 's' : ''}</dd></div>
        {/if}
        <div><dt>Membre depuis</dt><dd>{formatLongDate(me.created_at)}</dd></div>
        <div><dt>Profil public</dt><dd><a href={href(`/utilisateurs/${me.id}`)} data-testid={TID.profileLink}>Voir mon profil public</a></dd></div>
      </dl>
      <p class="muted note">Le grade et les secteurs sont attribués par un administrateur.</p>
    </Section>
  {/if}
</AccountLayout>

<style>
  form {
    display: contents;
  }
  .actions {
    display: flex;
    justify-content: flex-end;
  }
  dl {
    display: grid;
    gap: var(--space-2);
    margin: 0;
  }
  dl > div {
    display: grid;
    grid-template-columns: 160px minmax(0, 1fr);
    align-items: center;
    min-height: var(--control-h-sm);
  }
  dt {
    color: var(--text-muted);
  }
  dd {
    margin: 0;
  }
  .note {
    font: var(--text-sm);
  }
</style>
