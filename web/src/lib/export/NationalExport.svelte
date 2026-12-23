<script lang="ts">
  import FileSpreadsheetIcon from '@lucide/svelte/icons/file-spreadsheet';
  import { session } from '../session/index.svelte';
  import { ApiError } from '../session/problem';
  import { loadSectors, sectorOptions, sectors } from '../table/sectors.svelte';
  import Banner from '../ui/Banner.svelte';
  import Button from '../ui/Button.svelte';
  import Dialog from '../ui/Dialog.svelte';
  import NumberField from '../ui/NumberField.svelte';
  import RadioGroup from '../ui/RadioGroup.svelte';
  import Select from '../ui/Select.svelte';
  import { toast } from '../ui/toasts.svelte';
  import { downloadBlob } from './download';
  import {
    NATIONAL_TEMPLATE_MISSING,
    canExportNationalXlsx,
    downloadNationalExport,
    fetchTemplateStatus,
    nationalExportBlockedReason,
    nationalExportMessage,
    type NationalScope,
    type TemplateStatus,
  } from './national';
  import { NATIONAL_TID } from './national.testids';

  let { size = 'sm', variant = 'quiet', explain = false }: { size?: 'sm' | 'md'; variant?: 'secondary' | 'quiet' | 'primary'; explain?: boolean } = $props();

  const allowed = $derived(canExportNationalXlsx(session.me));
  const blocked = $derived(nationalExportBlockedReason(session.me));
  let status = $state<TemplateStatus | null>(null);
  let open = $state(false);
  let busy = $state(false);
  let error = $state<string | null>(null);
  let scope = $state<NationalScope>('all');
  let season = $state<number | null>(new Date().getFullYear());
  let sectorId = $state('');

  $effect(() => {
    if (!allowed) return;
    const controller = new AbortController();
    fetchTemplateStatus(controller.signal).then(
      (next) => (status = next),
      () => undefined,
    );
    return () => controller.abort();
  });

  const missing = $derived(status?.kind === 'missing');
  const options = $derived(sectors.status === 'ready' ? sectorOptions() : []);
  const seasonValid = $derived(season !== null && Number.isInteger(season) && season >= 1990 && season <= 2100);
  const ready = $derived(seasonValid && (scope === 'all' || !!sectorId));

  function start() {
    error = null;
    if (!sectorId) sectorId = session.me?.coordinator_sector_ids[0] ?? '';
    void loadSectors();
    open = true;
  }

  async function submit() {
    if (!ready || busy || season === null) return;
    busy = true;
    error = null;
    try {
      const { blob, filename } = await downloadNationalExport(season, scope, scope === 'sector' ? sectorId : null);
      downloadBlob(blob, filename);
      open = false;
      toast(`Classeur national exporté : ${filename}.`, { tone: 'success' });
    } catch (e) {
      error = e instanceof ApiError ? nationalExportMessage(e.status, e.code) : nationalExportMessage(0, null);
      if (e instanceof ApiError && e.code === 'national_template_missing') status = { kind: 'missing' };
    } finally {
      busy = false;
    }
  }
</script>

{#if allowed}
  <Button
    {size}
    {variant}
    icon={FileSpreadsheetIcon}
    disabled={missing}
    title={missing ? NATIONAL_TEMPLATE_MISSING : undefined}
    onclick={start}
    testid={NATIONAL_TID.open}>Exporter au format national (Excel)</Button
  >
  {#if missing && explain}<p class="note" data-testid={NATIONAL_TID.missing}>{NATIONAL_TEMPLATE_MISSING}</p>{/if}
{:else if explain && blocked}
  <p class="note" data-testid={NATIONAL_TID.reserved}>{blocked}</p>
{/if}

<Dialog bind:open title="Exporter au format national (Excel)" description="Fiches de nid remplies dans le classeur national officiel. Au-delà de 30 nids, un fichier ZIP de plusieurs classeurs." width={460} {busy} testid={NATIONAL_TID.dialog}>
  <div class="form">
    {#if error}<Banner tone="error" testid={NATIONAL_TID.error}>{error}</Banner>{/if}
    <RadioGroup
      label="Nids"
      bind:value={scope}
      options={[
        { value: 'all', label: 'Tous' },
        { value: 'sector', label: 'Un secteur' },
      ]}
      testid={NATIONAL_TID.scope}
    />
    {#if scope === 'sector'}
      <Select label="Secteur" bind:value={sectorId} options={options} placeholder={sectors.status === 'loading' ? 'Chargement…' : 'Choisir un secteur'} testid={NATIONAL_TID.sector} />
    {/if}
    <NumberField label="Saison" bind:value={season} min={1990} max={2100} step={1} required error={seasonValid ? null : 'Année entre 1990 et 2100.'} testid={NATIONAL_TID.season} />
  </div>
  {#snippet footer()}
    <Button onclick={() => (open = false)} disabled={busy}>Annuler</Button>
    <Button variant="primary" icon={FileSpreadsheetIcon} loading={busy} disabled={!ready || busy} onclick={submit} testid={NATIONAL_TID.submit}>Exporter</Button>
  {/snippet}
</Dialog>

<style>
  .form {
    display: grid;
    gap: var(--space-3);
  }
  .note {
    margin: 0;
    color: var(--text-muted);
    font: var(--text-sm);
  }
</style>
