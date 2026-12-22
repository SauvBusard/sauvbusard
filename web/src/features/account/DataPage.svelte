<script lang="ts">
  import DownloadIcon from '@lucide/svelte/icons/download';
  import { reference } from '../../app/reference.svelte';
  import { api } from '../../lib/api';
  import { loadFullReference } from '../entry/refdata';
  import Meter from '../../lib/ui/Meter.svelte';
  import { photoQuotaBytes, photoQuotaLine, usageOf, videoQuotaBytes } from './quota';
  import { downloadText } from '../../lib/export/download';
  import { ApiError, manager, problemMessage, session } from '../../lib/session/index.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import RadioGroup from '../../lib/ui/RadioGroup.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import AccountLayout from './AccountLayout.svelte';
  import FormError from './FormError.svelte';
  import Section from './Section.svelte';
  import { TID } from './testids';

  const graceDays = $derived(reference.value?.account_deletion_grace_days ?? 28);
  const totp = $derived(session.me?.totp_enabled ?? false);

  let limits = $state<unknown>(null);
  void loadFullReference().then(
    (r) => (limits = r.media_limits),
    () => undefined,
  );
  const photoQuota = $derived(photoQuotaBytes(limits));
  const photoUsage = $derived(usageOf(session.me?.photo_bytes_used, photoQuota));
  const videoUsage = $derived(usageOf(session.me?.video_bytes_used, videoQuotaBytes(limits)));

  let exporting = $state(false);
  let exportError = $state<string | null>(null);

  let open = $state(false);
  let mode = $state('anonymise');
  let immediate = $state(false);
  let password = $state('');
  let code = $state('');
  let busy = $state(false);
  let error = $state<string | null>(null);

  async function download() {
    exporting = true;
    exportError = null;
    try {
      const data = await api<unknown>('/me/export');
      downloadText(JSON.stringify(data, null, 2), 'sauvbusard-export.json', 'application/json;charset=utf-8');
      toast('Export téléchargé.', { tone: 'success' });
    } catch (e) {
      exportError = problemMessage(e);
    } finally {
      exporting = false;
    }
  }

  function openDialog() {
    mode = 'anonymise';
    immediate = false;
    password = code = '';
    error = null;
    open = true;
  }

  function reset() {
    password = code = '';
  }

  async function deleteAccount() {
    if (busy || !password || (totp && !code)) return;
    busy = true;
    error = null;
    try {
      await api('/me', { method: 'DELETE', body: { password, observations: mode, immediate, ...(totp ? { code: code.replace(/\s+/g, '') } : {}) } });
      reset();
      open = false;
      if (immediate) await manager.logout();
      else await manager.reloadMe();
    } catch (e) {
      error = e instanceof ApiError && e.code === 'unauthorized' ? 'Mot de passe ou code incorrect.' : problemMessage(e);
    } finally {
      busy = false;
    }
  }
</script>

<AccountLayout title="Mes données" lead="Vos droits d’accès, de portabilité et d’effacement (RGPD).">
  <Section title="Exporter mes données" description="Un fichier JSON avec tout ce qui vous concerne : profil, observations et nids (coordonnées exactes comprises), médias, votes, signalements, masquages et vues enregistrées. Rien d’un autre utilisateur.">
    <FormError message={exportError} />
    <div class="row">
      <Button variant="secondary" icon={DownloadIcon} loading={exporting} onclick={download} testid={TID.export}>Télécharger mes données</Button>
    </div>
  </Section>

  <Section title="Espace de stockage" description="Ce que vos médias peuvent occuper sur le serveur." testid={TID.storage.section}>
    <p data-testid={TID.storage.photoQuota}>{photoQuotaLine(photoQuota)}</p>
    {#if photoUsage}
      <Meter label="Photos" value={photoUsage.ratio * 100} high={90} text={photoUsage.text} testid={TID.storage.photoUsage} />
    {/if}
    {#if videoUsage}
      <Meter label="Vidéos" value={videoUsage.ratio * 100} high={90} text={videoUsage.text} testid={TID.storage.videoUsage} />
    {/if}
  </Section>

  <Section title="Supprimer mon compte" description="Par défaut, le compte est supprimé après {graceDays} jours. Pendant ce délai vous pouvez annuler en vous reconnectant." tone="danger">
    <ul class="effects">
      <li>Votre profil public disparaît tout de suite et vos sessions sont fermées.</li>
      <li>Vos votes, recommandations, consentements et journaux de sécurité sont effacés.</li>
      <li>Vous choisirez de garder vos observations de façon anonyme ou de les effacer avec vos photos et vidéos.</li>
    </ul>
    <div class="row">
      <Button variant="danger" onclick={openDialog} testid={TID.delete.open}>Supprimer mon compte</Button>
    </div>
  </Section>
</AccountLayout>

<Dialog bind:open title="Supprimer mon compte" width={520} {busy} testid={TID.delete.dialog} onclose={reset}>
  <form id="delete-account" onsubmit={(e) => { e.preventDefault(); void deleteAccount(); }}>
    <FormError message={error} />
    <RadioGroup
      label="Que deviennent vos observations ?"
      bind:value={mode}
      options={[
        { value: 'anonymise', label: 'Conserver anonymement' },
        { value: 'delete', label: 'Tout effacer' },
      ]}
      help={mode === 'anonymise' ? 'Vos observations, nids et médias restent utiles à la protection des busards, sans votre nom.' : 'Vos observations, nids et médias sont mis à la corbeille tout de suite, puis effacés à la fin du délai.'}
      testid={TID.delete.mode}
    />
    <Checkbox bind:checked={immediate} label="Effacer immédiatement, sans délai de {graceDays} jours" help="Irréversible : aucun retour en arrière possible." testid={TID.delete.immediate} />
    <TextField label="Mot de passe" type="password" bind:value={password} autocomplete="current-password" testid={TID.delete.password} required />
    {#if totp}
      <TextField label="Code de l’application ou code de secours" bind:value={code} autocomplete="one-time-code" mono testid={TID.delete.code} required />
    {/if}
  </form>
  {#snippet footer()}
    <Button variant="secondary" disabled={busy} onclick={() => (open = false)}>Annuler</Button>
    <Button type="submit" form="delete-account" variant="danger" loading={busy} disabled={!password || (totp && !code)} testid={TID.delete.confirm}>
      {immediate ? 'Effacer définitivement' : 'Supprimer mon compte'}
    </Button>
  {/snippet}
</Dialog>

<style>
  form {
    display: grid;
    gap: var(--space-4);
  }
  .row {
    display: flex;
  }
  .effects {
    display: grid;
    gap: var(--space-1);
    margin: 0;
    padding-left: var(--space-4);
    color: var(--text-muted);
  }
</style>
