<script lang="ts">
  import CopyIcon from '@lucide/svelte/icons/copy';
  import KeyRoundIcon from '@lucide/svelte/icons/key-round';
  import { onMount, untrack } from 'svelte';
  import { loadReference, reference } from '../../app/reference.svelte';
  import { useQuery } from '../../lib/data';
  import { manager, session } from '../../lib/session/index.svelte';
  import Badge from '../../lib/ui/Badge.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatBytes, formatDateTime, formatInt, formatRelative } from '../../lib/ui/format';
  import RadioGroup from '../../lib/ui/RadioGroup.svelte';
  import Switch from '../../lib/ui/Switch.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { VOLUNTEER_ID_HELP, VOLUNTEER_ID_LABEL, volunteerIdError } from '../account/volunteer';
  import SidePanel from '../../lib/ui/SidePanel.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import TextArea from '../../lib/ui/TextArea.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { GRADE_LABEL } from '../../lib/session/grades';
  import type { Role } from '../../lib/session/types';
  import GradeSelect from './GradeSelect.svelte';
  import {
    IDENTITY_MISSING,
    REJECT_REASON_HELP,
    rejectReasonReady,
    STATUS_LABEL,
    STATUS_TONE,
    adminMessage,
    eraseUser,
    getSectors,
    getUser,
    issueResetCode,
    resetTotp,
    setRole,
    setNationalVolunteerId,
    setStatus,
    verifyMembershipCard,
    type AdminUser,
    type ResetCode,
    type SectorFeature,
  } from './api';
  import { setUserStaff } from '../fielddays/api';
  import CardRequestDialog from './CardRequestDialog.svelte';
  import CardViewer from './CardViewer.svelte';
  import { adminCardLine, APPROVE_BLOCKED, approvalBlocked, cardActions } from './cards';
  import Confirm from './Confirm.svelte';
  import { TID } from './testids';
  import './admin.css';

  let {
    id,
    modal = false,
    onclose,
    onchange,
    onerased,
  }: {
    id: string;
    modal?: boolean;
    onclose: () => void;
    onchange: (user: AdminUser) => void;
    onerased: (id: string) => void;
  } = $props();

  const query = useQuery(
    () => `admin/user/${id}`,
    (signal) => getUser(id, signal),
  );
  const sectorsQuery = useQuery(
    () => 'admin/sectors',
    (signal) => getSectors(signal),
  );

  let user = $state<AdminUser | null>(null);
  let role = $state<Role>('observer');
  let approveRole = $state<Role>('observer');
  let sectorIds = $state<string[]>([]);
  let volunteerId = $state('');
  let width = $state(480);
  let busy = $state(false);
  let error = $state<string | null>(null);

  let suspendOpen = $state(false);
  let rejectOpen = $state(false);
  let reason = $state('');
  let totpOpen = $state(false);
  let eraseOpen = $state(false);
  let eraseMode = $state('anonymise');
  let code = $state<ResetCode | null>(null);
  let codeOpen = $state(false);
  let copied = $state(false);
  let viewerOpen = $state(false);
  let requestOpen = $state(false);
  let suspendDialog = $state<ReturnType<typeof Confirm>>();
  let rejectDialog = $state<ReturnType<typeof Confirm>>();
  let totpDialog = $state<ReturnType<typeof Confirm>>();
  let eraseDialog = $state<ReturnType<typeof Confirm>>();

  $effect(() => {
    void id;
    user = null;
  });

  $effect(() => {
    const data = query.data;
    if (data && data.id === id) untrack(() => adopt(data));
  });

  function adopt(next: AdminUser) {
    const prev = user;
    user = next;
    if (!prev || !roleEdited(prev)) {
      role = next.role;
      sectorIds = [...next.coordinator_sector_ids];
    }
    if (!prev || approveRole === prev.role) approveRole = next.role;
    if (!prev || volunteerId.trim() === (prev.national_volunteer_id ?? '')) volunteerId = next.national_volunteer_id ?? '';
  }

  function roleEdited(base: AdminUser): boolean {
    return role !== base.role || [...sectorIds].sort().join() !== [...base.coordinator_sector_ids].sort().join();
  }

  onMount(() => void loadReference());
  const required = $derived(reference.value?.membership_card.required ?? false);
  const self = $derived(session.me?.id === id);
  const cardOps = $derived(user ? cardActions(user, required, self) : null);
  const blocked = $derived(!!user && approvalBlocked(user, required));
  const sectors = $derived<SectorFeature[]>(sectorsQuery.data?.features ?? []);
  const sectorName = (sid: string) => sectors.find((s) => s.id === sid)?.properties.name ?? 'Secteur inconnu';
  const roleDirty = $derived(
    !!user && (role !== user.role || (role !== 'observer' && [...sectorIds].sort().join() !== [...user.coordinator_sector_ids].sort().join())),
  );

  $effect(() => {
    if (!codeOpen) {
      code = null;
      copied = false;
    }
  });

  async function run<T>(work: () => Promise<T>, dialog?: { close: () => void }): Promise<T | undefined> {
    busy = true;
    error = null;
    try {
      const result = await work();
      dialog?.close();
      return result;
    } catch (e) {
      error = adminMessage(e);
      return undefined;
    } finally {
      busy = false;
    }
  }

  async function decide(status: 'active' | 'rejected' | 'suspended', dialog?: { close: () => void }) {
    const next = await run(() => setStatus(id, status, reason.trim(), status === 'active' && user && user.status !== 'suspended' ? approveRole : undefined), dialog);
    if (!next) return;
    adopt(next);
    onchange(next);
    void manager.reloadMe();
    toast(status === 'active' ? 'Compte actif.' : status === 'rejected' ? 'Compte refusé.' : 'Compte suspendu.', { tone: 'success' });
  }

  function ask(kind: 'suspend' | 'reject') {
    reason = '';
    error = null;
    if (kind === 'suspend') suspendOpen = true;
    else rejectOpen = true;
  }

  async function verifyCard() {
    const next = await run(() => verifyMembershipCard(id));
    if (!next) return;
    adopt(next);
    onchange(next);
    toast('Carte marquée comme vérifiée.', { tone: 'success' });
  }

  function cardRequested(next: AdminUser) {
    adopt(next);
    onchange(next);
    toast('Nouvelle carte demandée.', { tone: 'success' });
  }

  async function viewerApprove() {
    viewerOpen = false;
    await decide('active');
  }

  function viewerReject() {
    viewerOpen = false;
    ask('reject');
  }

  function viewerRequest() {
    viewerOpen = false;
    requestOpen = true;
  }

  async function viewerVerify() {
    viewerOpen = false;
    await verifyCard();
  }

  async function saveRole() {
    if (!user) return;
    const saved = await run(async () => {
      await setRole(id, role, sectorIds);
      const fresh = await getUser(id).catch(() => null);
      if (fresh) {
        adopt(fresh);
        role = fresh.role;
        sectorIds = [...fresh.coordinator_sector_ids];
      }
      return { fresh };
    });
    if (!saved) return;
    if (saved.fresh) onchange(saved.fresh);
    toast('Grade mis à jour.', { tone: 'success' });
  }

  const volunteerError = $derived(volunteerIdError(volunteerId));
  const volunteerDirty = $derived(!!user && volunteerId.trim() !== (user.national_volunteer_id ?? ''));

  async function saveVolunteerId() {
    if (!user || volunteerError || !volunteerDirty) return;
    const next = await run(() => setNationalVolunteerId(id, volunteerId.trim() || null));
    if (!next) return;
    adopt(next);
    onchange(next);
    if (self) void manager.reloadMe();
    toast('N° d’intervenant national enregistré.', { tone: 'success' });
  }

  function toggleSector(sid: string) {
    sectorIds = sectorIds.includes(sid) ? sectorIds.filter((s) => s !== sid) : [...sectorIds, sid];
  }

  async function toggleStaff(next: boolean) {
    if (!user || busy) return;
    const done = await run(() => setUserStaff(id, next));
    const fresh = done === undefined && error ? null : await getUser(id).catch(() => null);
    if (fresh) {
      adopt(fresh);
      onchange(fresh);
      toast(next ? 'Compte marqué salarié(e).' : 'Compte marqué bénévole.', { tone: 'success' });
    } else if (user) {
      user = { ...user };
    }
  }

  async function issueCode() {
    const next = await run(() => issueResetCode(id));
    if (!next) {
      if (error) toast(error, { tone: 'error' });
      return;
    }
    code = next;
    codeOpen = true;
  }

  async function copyCode() {
    if (!code) return;
    try {
      await navigator.clipboard.writeText(code.code);
      copied = true;
    } catch {
      toast('Copie impossible : sélectionnez le code à la main.', { tone: 'error' });
    }
  }

  async function doTotp() {
    const ok = await run(async () => {
      await resetTotp(id);
      return true;
    }, totpDialog);
    if (!ok) return;
    const fresh = await getUser(id).catch(() => null);
    if (fresh) {
      adopt(fresh);
      onchange(fresh);
    }
    toast('Double authentification réinitialisée.', { tone: 'success' });
  }

  async function doErase() {
    const ok = await run(async () => {
      await eraseUser(id, eraseMode === 'delete' ? 'delete' : 'anonymise');
      return true;
    }, eraseDialog);
    if (!ok) return;
    toast('Compte effacé.', { tone: 'success' });
    onerased(id);
  }

  const REASON_HELP = 'Facultatif. Affiché à la personne lors de sa tentative de connexion.';
</script>

<SidePanel title={user?.pseudonym ?? 'Utilisateur'} subtitle={user?.display_name ?? undefined} bind:width {modal} testid={TID.user.panel} {onclose}>
  {#if query.error && !user}
    <ErrorState message={adminMessage(query.error)} onretry={() => query.refresh()} />
  {:else if !user}
    <Skeleton variant="rows" rows={6} />
  {:else}
    <div class="fiche">
      <section data-testid={TID.user.identity}>
        <h3>Identité</h3>
        <dl class="adm-dl">
          <dt>Prénom</dt><dd class={{ muted: !user.first_name }} data-testid={TID.user.firstName}>{user.first_name ?? IDENTITY_MISSING}</dd>
          <dt>Nom</dt><dd class={{ muted: !user.last_name }} data-testid={TID.user.lastName}>{user.last_name ?? IDENTITY_MISSING}</dd>
          <dt>E-mail</dt><dd class={{ muted: !user.email }} data-testid={TID.user.email}>{#if user.email}<a href="mailto:{user.email}">{user.email}</a>{:else}{IDENTITY_MISSING}{/if}</dd>
        </dl>
      </section>

      <section>
        <h3>État</h3>
        <p class="line">
          <Badge tone={STATUS_TONE[user.status]} testid={TID.user.status}>{STATUS_LABEL[user.status]}</Badge>
          {#if user.status_reason}<span class="muted">Motif : {user.status_reason}</span>{/if}
        </p>
        {#if user.resubmitted_at}<p class="muted" data-testid={TID.user.resubmitted}>Demande renvoyée le {formatDateTime(user.resubmitted_at)}</p>{/if}
        {#if user.registration_note}<p class="note">« {user.registration_note} »</p>{/if}
        {#if user.deletion_due_at}<p class="adm-warn">Suppression prévue le {formatDateTime(user.deletion_due_at)}.</p>{/if}
      </section>

      <section data-testid={TID.user.cardSection}>
        <h3>Carte d’adhérent LPO</h3>
        <p class="line" data-testid={TID.user.card}>{adminCardLine(user.membership_card)}</p>
        {#if cardOps && (cardOps.view || cardOps.verify || cardOps.request)}
          <div class="buttons">
            {#if cardOps.view}<Button size="sm" disabled={busy} onclick={() => (viewerOpen = true)} testid={TID.user.cardView}>Voir la carte</Button>{/if}
            {#if cardOps.verify}<Button size="sm" variant="primary" disabled={busy} onclick={verifyCard} testid={TID.user.cardVerify}>Marquer comme vérifiée</Button>{/if}
            {#if cardOps.request}<Button size="sm" disabled={busy} onclick={() => (requestOpen = true)} testid={TID.user.cardRequest}>Demander une nouvelle carte</Button>{/if}
          </div>
        {/if}
      </section>

      <section>
        <h3>Grade et secteurs</h3>
        {#if self}
          <p data-testid={TID.user.gradeSelf}>{GRADE_LABEL[user.role]}</p>
        {:else}
          <GradeSelect bind:value={role} label="Grade" testid={TID.user.role} disabled={busy} />
          {#if role !== 'observer'}
            <fieldset class="sectors" data-testid={TID.user.sectors}>
              <legend>Secteurs dont il est responsable</legend>
              {#each sectors as s (s.id)}
                <Checkbox checked={sectorIds.includes(s.id)} label={s.properties.name} onchange={() => toggleSector(s.id)} />
              {:else}
                <p class="muted">Aucun secteur défini.</p>
              {/each}
            </fieldset>
          {:else if user.coordinator_sector_ids.length}
            <p class="muted">Secteurs retirés à l’enregistrement : {user.coordinator_sector_ids.map(sectorName).join(', ')}.</p>
          {/if}
          <div class="row">
            <Button size="sm" variant="primary" disabled={!roleDirty || busy} onclick={saveRole} testid={TID.user.roleSave}>Enregistrer le grade</Button>
          </div>
        {/if}
        {#if self && user.coordinator_sector_ids.length}<p class="muted">{user.coordinator_sector_ids.map(sectorName).join(', ')}</p>{/if}
      </section>

      <section>
        <h3>Statut pour le bilan de terrain</h3>
        <Switch
          checked={user.staff ?? false}
          label="Salarié(e) de l’association"
          help="Compte les journées de terrain créées ensuite comme journées de salariés ; les journées déjà saisies gardent leur statut."
          disabled={busy}
          onclick={() => void toggleStaff(!(user?.staff ?? false))}
          testid={TID.user.staffToggle}
        />
      </section>

      <section>
        <h3>Suivi national</h3>
        <TextField label={VOLUNTEER_ID_LABEL} bind:value={volunteerId} inputmode="numeric" maxlength={10} error={volunteerError} help={VOLUNTEER_ID_HELP} disabled={busy} testid={TID.user.volunteerId} />
        <div class="row">
          <Button size="sm" variant="primary" disabled={!volunteerDirty || !!volunteerError || busy} onclick={saveVolunteerId} testid={TID.user.volunteerIdSave}>Enregistrer le numéro</Button>
        </div>
      </section>

      <section>
        <h3>Activité</h3>
        <dl class="adm-dl tnum">
          <dt>Inscrit le</dt><dd>{formatDateTime(user.created_at)}</dd>
          <dt>Dernière activité</dt><dd>{formatDateTime(user.last_seen_at)} <span class="muted">({formatRelative(user.last_seen_at)})</span></dd>
          <dt>Dernière synchro</dt><dd>{user.last_sync_at ? formatDateTime(user.last_sync_at) : 'Jamais'}</dd>
          <dt>Observations</dt><dd>{formatInt(user.observation_count)}</dd>
          <dt>Nids</dt><dd>{formatInt(user.nest_count)}</dd>
        </dl>
      </section>

      <section>
        <h3>Volumes et sécurité</h3>
        <dl class="adm-dl tnum">
          <dt>Médias</dt><dd>{formatBytes(user.media_bytes)}</dd>
          <dt>Double authentification</dt><dd>{user.totp_enabled ? 'Activée' : 'Non activée'}</dd>
        </dl>
      </section>

      {#if error && !suspendOpen && !rejectOpen && !totpOpen && !eraseOpen}<p class="adm-danger" role="alert">{error}</p>{/if}

      {#if !self}
        <section class="actions">
          <h3>Actions</h3>
          <div class="buttons">
            {#if user.status === 'pending' || user.status === 'rejected'}
              <GradeSelect bind:value={approveRole} label="Grade à l’attribution" testid={TID.user.approveGrade} disabled={busy} />
            {/if}
            {#if user.status === 'pending'}
              <span title={blocked ? APPROVE_BLOCKED : undefined}>
                <Button variant="primary" size="sm" disabled={busy || blocked} onclick={() => decide('active')} testid={TID.user.approve}>Valider</Button>
              </span>
              <Button size="sm" disabled={busy} onclick={() => ask('reject')} testid={TID.user.reject}>Refuser…</Button>
            {:else if user.status === 'rejected'}
              <span title={blocked ? APPROVE_BLOCKED : undefined}>
                <Button variant="primary" size="sm" disabled={busy || blocked} onclick={() => decide('active')} testid={TID.user.approve}>Valider</Button>
              </span>
            {:else if user.status === 'active'}
              <Button size="sm" disabled={busy} onclick={() => ask('suspend')} testid={TID.user.suspend}>Suspendre…</Button>
            {:else if user.status === 'suspended'}
              <Button variant="primary" size="sm" disabled={busy} onclick={() => decide('active')} testid={TID.user.reactivate}>Réactiver</Button>
            {/if}
            <Button size="sm" icon={KeyRoundIcon} disabled={busy} onclick={issueCode} testid={TID.user.resetCode}>Code de réinitialisation</Button>
            {#if user.totp_enabled}
              <Button size="sm" disabled={busy} onclick={() => { error = null; totpOpen = true; }} testid={TID.user.resetTotp}>Réinitialiser la 2FA…</Button>
            {/if}
            <Button size="sm" variant="danger" disabled={busy} onclick={() => { error = null; eraseMode = 'anonymise'; eraseOpen = true; }} testid={TID.user.erase}>Effacer…</Button>
          </div>
        </section>
      {/if}
    </div>
  {/if}
</SidePanel>

{#if user}
  <CardViewer
    bind:open={viewerOpen}
    {user}
    {required}
    {busy}
    selfId={session.me?.id ?? null}
    onapprove={viewerApprove}
    onverify={viewerVerify}
    onrequest={viewerRequest}
    onreject={viewerReject}
  />
  <CardRequestDialog bind:open={requestOpen} {user} onrequested={cardRequested} />

  <Confirm
    bind:this={suspendDialog}
    bind:open={suspendOpen}
    title="Suspendre {user.pseudonym}"
    consequence="Toutes les sessions de {user.pseudonym} seront fermées et la connexion refusée jusqu’à la réactivation. Ses contenus restent en place."
    confirmLabel="Suspendre"
    danger
    {busy}
    {error}
    onconfirm={() => decide('suspended', suspendDialog)}
  >
    <TextArea label="Motif" bind:value={reason} maxlength={280} rows={3} help={REASON_HELP} testid={TID.user.reason} />
  </Confirm>

  <Confirm
    bind:this={rejectDialog}
    bind:open={rejectOpen}
    title="Refuser la demande de @{user.pseudonym}"
    consequence="Cette inscription sera refusée."
    confirmLabel="Refuser"
    danger
    disabled={!rejectReasonReady(reason)}
    {busy}
    {error}
    onconfirm={() => decide('rejected', rejectDialog)}
  >
    <TextArea label="Motif (envoyé à la personne)" required bind:value={reason} maxlength={280} rows={3} help={REJECT_REASON_HELP} testid={TID.user.reason} />
  </Confirm>

  <Confirm
    bind:this={totpDialog}
    bind:open={totpOpen}
    title="Réinitialiser la 2FA de {user.pseudonym}"
    consequence="La double authentification de {user.pseudonym} sera retirée et toutes ses sessions fermées. La personne devra la réactiver elle-même. À faire après vérification de l’identité."
    confirmLabel="Réinitialiser la 2FA"
    danger
    {busy}
    {error}
    onconfirm={doTotp}
  />

  <Confirm
    bind:this={eraseDialog}
    bind:open={eraseOpen}
    title="Effacer {user.pseudonym}"
    consequence={eraseMode === 'delete'
      ? `Le compte ${user.pseudonym} et toutes ses observations, nids et médias seront supprimés définitivement. Cette action est irréversible.`
      : `Le compte ${user.pseudonym} sera effacé et ses observations conservées sous un pseudonyme anonyme. Cette action est irréversible.`}
    confirmLabel="Effacer définitivement"
    danger
    typed={user.pseudonym}
    {busy}
    {error}
    onconfirm={doErase}
  >
    <RadioGroup
      label="Mode d’effacement"
      bind:value={eraseMode}
      options={[
        { value: 'anonymise', label: 'Anonymiser' },
        { value: 'delete', label: 'Tout supprimer' },
      ]}
      testid={TID.user.eraseMode}
    />
  </Confirm>

  {#if codeOpen}
  <Dialog bind:open={codeOpen} title="Code de réinitialisation" width={420} testid="{TID.user.resetCode}.dialog">
    {#if code}
      <p>Communiquez ce code à {user.pseudonym} après avoir vérifié son identité. Il remplace tout code précédent.</p>
      <p class="code mono" data-testid={TID.user.resetCodeValue}>{code.code}</p>
      <p class="muted">Valable jusqu’à {formatDateTime(code.expires_at)}, utilisable une seule fois. Il ne sera plus affiché après la fermeture de cette fenêtre.</p>
    {/if}
    {#snippet footer()}
      <Button icon={CopyIcon} onclick={copyCode} testid={TID.user.resetCodeCopy}>{copied ? 'Copié' : 'Copier'}</Button>
      <Button variant="primary" onclick={() => (codeOpen = false)} data-autofocus>Fermer</Button>
    {/snippet}
  </Dialog>
  {/if}
{/if}

<style>
  .fiche {
    display: grid;
    gap: var(--space-4);
    padding: var(--space-4) var(--space-4) var(--space-6);
  }
  section {
    display: grid;
    gap: var(--space-2);
    padding-bottom: var(--space-4);
    border-bottom: 1px solid var(--border);
  }
  section:last-child {
    border-bottom: 0;
  }
  h3 {
    font: var(--title-sm);
    font-size: 0.8125rem;
    color: var(--text-muted);
    text-transform: none;
  }
  .line {
    display: flex;
    align-items: center;
    gap: var(--space-3);
    flex-wrap: wrap;
  }
  .note {
    padding: var(--space-2) var(--space-3);
    background: var(--surface-muted);
    border-radius: var(--radius-control);
    color: var(--text-muted);
  }
  .sectors {
    display: grid;
    gap: var(--space-2);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    padding: var(--space-2) var(--space-3);
    margin: 0;
  }
  .sectors legend {
    padding: 0 var(--space-1);
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .row,
  .buttons {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
  }
  .code {
    margin: var(--space-4) 0;
    padding: var(--space-3);
    text-align: center;
    font-size: 1.5rem;
    letter-spacing: 0.08em;
    background: var(--surface-muted);
    border-radius: var(--radius-control);
    user-select: all;
  }
</style>
