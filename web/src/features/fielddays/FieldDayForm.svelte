<script lang="ts">
  import { untrack } from 'svelte';
  import { reportStale } from '../../lib/data';
  import { ApiError } from '../../lib/api';
  import { session } from '../../lib/session/index.svelte';
  import { loadSectors, sectorOptions, sectors } from '../../lib/table/sectors.svelte';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import DateField from '../../lib/ui/DateField.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import { addDays } from '../../lib/ui/datetime';
  import { formatDate } from '../../lib/ui/format';
  import NumberField from '../../lib/ui/NumberField.svelte';
  import RadioGroup from '../../lib/ui/RadioGroup.svelte';
  import Select from '../../lib/ui/Select.svelte';
  import TextArea from '../../lib/ui/TextArea.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { parisDay } from '../../lib/export/filename';
  import { uuidv7 } from '../entry/ids';
  import { createFieldDay, deleteFieldDay, fieldDayPoints, getFieldDay, putFieldDay, restoreFieldDay, type FieldDay, type FieldDayInput, type FieldDayMode } from './api';
  import { estimateKm, estimateText, NO_POINTS_TEXT, type FieldEstimate } from './estimate';
  import { hoursText, parseHours } from './hours';
  import { duplicateMessage, MODE_LABELS, MODES, PASSENGER_HELP } from './logic';
  import { fieldDayMessage } from './messages';
  import { TID } from './testids';

  let { open = $bindable(false), record = null, onchanged }: { open?: boolean; record?: FieldDay | null; onchanged: () => void } = $props();

  const today = () => parisDay(new Date());
  const editing = $derived(record !== null);
  const own = $derived(!record || record.author_id === session.me?.id);
  const home = $derived(session.me?.home_commune ?? null);

  let day = $state('');
  let km = $state<number | null>(0);
  let hours = $state('');
  let mode = $state<FieldDayMode>('car');
  let sector = $state('');
  let notes = $state('');
  let busy = $state(false);
  let error = $state<string | null>(null);
  let fieldError = $state<Record<string, string>>({});
  let estimate = $state<FieldEstimate | null>(null);
  let estimateState = $state<'idle' | 'loading' | 'ready' | 'error'>('idle');

  $effect(() => {
    if (!open) return;
    untrack(() => {
      day = record?.day ?? today();
      km = record?.km ?? 0;
      hours = hoursText(record?.duration_min);
      mode = record?.mode ?? 'car';
      sector = record?.sector_id ?? '';
      notes = record?.notes ?? '';
      error = null;
      fieldError = {};
      estimate = null;
      void loadSectors();
    });
  });

  $effect(() => {
    const d = day;
    const live = open && own && /^\d{4}-\d{2}-\d{2}$/.test(d);
    const home_ = home;
    if (!live) {
      estimate = null;
      estimateState = 'idle';
      return;
    }
    const controller = new AbortController();
    estimateState = 'loading';
    fieldDayPoints(d, controller.signal).then(
      (points) => {
        estimate = estimateKm(points, home_ ? { lat: home_.lat, lon: home_.lon } : null);
        estimateState = 'ready';
      },
      () => {
        if (controller.signal.aborted) return;
        estimate = null;
        estimateState = 'error';
      },
    );
    return () => controller.abort();
  });

  const parsed = $derived(parseHours(hours));
  const kmError = $derived(km === null || !Number.isInteger(km) || km < 0 || km > 2000 ? 'Un nombre entier de 0 à 2000.' : null);
  const dayError = $derived(/^\d{4}-\d{2}-\d{2}$/.test(day) ? null : 'Date invalide.');
  const invalid = $derived(!!kmError || !!parsed.error || !!dayError);
  const sectorChoices = $derived(sectorOptions());

  function body(): FieldDayInput {
    const now = new Date().toISOString();
    return {
      id: record?.id ?? uuidv7(),
      created_at: record?.created_at ?? now,
      updated_at: now,
      deleted_at: null,
      day,
      km: km ?? 0,
      duration_min: parsed.minutes,
      mode,
      sector_id: sector || null,
      notes: notes.trim(),
    };
  }

  const MINE_LABELS = { day: 'Date', km: 'Kilomètres parcourus', duration_min: 'Temps passé (minutes)', mode: 'Moyen de déplacement', sector_id: 'Secteur', notes: 'Motif' };

  async function save() {
    if (busy || invalid) return;
    busy = true;
    error = null;
    fieldError = {};
    const input = body();
    try {
      if (record) await putFieldDay(record.id, input, record.updated_at);
      else await createFieldDay(input);
      open = false;
      toast('Journée enregistrée.', { tone: 'success' });
      onchanged();
    } catch (e) {
      if (e instanceof ApiError && e.code === 'field_day_exists') error = duplicateMessage(formatDate(day));
      else if (e instanceof ApiError && e.status === 412 && record) await conflict(input, e);
      else if (e instanceof ApiError && e.problem?.errors?.length) {
        fieldError = Object.fromEntries(e.problem.errors.map((f) => [f.field, f.message]));
        error = fieldDayMessage(e);
      } else error = fieldDayMessage(e);
    } finally {
      busy = false;
    }
  }

  async function conflict(input: FieldDayInput, e: ApiError) {
    const target = record!;
    let current: FieldDay;
    try {
      current = await getFieldDay(target.id);
    } catch {
      error = 'Cette journée a été modifiée par quelqu’un d’autre. Fermez puis rouvrez-la.';
      return;
    }
    const mine: Record<string, unknown> = {};
    for (const k of Object.keys(MINE_LABELS) as (keyof typeof MINE_LABELS)[]) if (JSON.stringify(input[k] ?? null) !== JSON.stringify(target[k] ?? null)) mine[k] = input[k];
    open = false;
    reportStale({
      title: `Journée du ${formatDate(target.day)}`,
      updatedAt: e.problem?.updated_at ?? null,
      updatedBy: e.problem?.updated_by_pseudonym ?? null,
      mine,
      record: current as unknown as Record<string, unknown>,
      labels: MINE_LABELS,
      format: (field, value) => (field === 'mode' ? (MODE_LABELS[value as FieldDayMode] ?? value) : field === 'sector_id' ? (sectors.names[String(value)] ?? value) : value),
      keepMine: async (latest) => {
        try {
          await putFieldDay(target.id, input, latest);
          toast('Journée enregistrée.', { tone: 'success' });
        } catch (err) {
          toast(fieldDayMessage(err), { tone: 'error' });
        }
        onchanged();
      },
      takeTheirs: onchanged,
    });
  }

  async function remove() {
    if (busy || !record) return;
    busy = true;
    error = null;
    const target = record;
    try {
      await deleteFieldDay(target.id);
      open = false;
      toast('Journée mise à la corbeille.', {
        tone: 'success',
        undo: async () => {
          try {
            await restoreFieldDay(target.id);
          } finally {
            onchanged();
          }
        },
      });
      onchanged();
    } catch (e) {
      error = fieldDayMessage(e);
    } finally {
      busy = false;
    }
  }

  function useEstimate() {
    if (estimate) km = estimate.km;
  }

  const title = $derived(editing ? 'Modifier la journée de terrain' : 'Nouvelle journée de terrain');
</script>

<Dialog bind:open {title} width={520} {busy} testid={TID.form.screen}>
  <form
    class="form"
    onsubmit={(e) => {
      e.preventDefault();
      void save();
    }}
  >
    {#if record && !own}<p class="muted">Journée de {record.author_pseudonym ?? 'compte effacé'}.</p>{/if}
    {#if error}<Banner tone="error" testid={TID.form.error}>{error}</Banner>{/if}
    <DateField label="Date" bind:value={day} max={addDays(today(), 1)} error={dayError ?? fieldError.day} testid={TID.form.day} required />
    <NumberField label="Kilomètres parcourus" bind:value={km} unit="km" min={0} max={2000} step={1} error={kmError ?? fieldError.km} testid={TID.form.km} required />
    {#if own}
      <div class="estimate" aria-live="polite">
        {#if estimateState === 'loading'}
          <span class="muted">Calcul de l’estimation…</span>
        {:else if estimate}
          <span data-testid={TID.form.estimate}>{estimateText(estimate)}</span>
          <Button size="sm" onclick={useEstimate} testid={TID.form.useEstimate}>Utiliser l’estimation</Button>
        {:else if estimateState === 'ready'}
          <span class="muted" data-testid={TID.form.estimate}>{NO_POINTS_TEXT}</span>
        {/if}
      </div>
    {/if}
    <TextField label="Temps passé (heures)" bind:value={hours} inputmode="decimal" placeholder="4,5" error={parsed.error ?? fieldError.duration_min} help="Facultatif. Virgule ou point : 4,5 vaut 4 h 30." testid={TID.form.duration} />
    <RadioGroup label="Moyen de déplacement" bind:value={mode as string} options={MODES.map((m) => ({ value: m, label: MODE_LABELS[m] }))} testid="fieldday.form.mode.option" />
    {#if mode === 'carpool_passenger'}<p class="muted" data-testid={TID.form.passengerHelp}>{PASSENGER_HELP}</p>{/if}
    <Select label="Secteur" bind:value={sector} options={sectorChoices} placeholder="Automatique" help="Automatique : le secteur de votre première saisie du jour." testid={TID.form.sector} />
    <TextArea label="Motif" bind:value={notes} maxlength={500} rows={3} error={fieldError.notes} testid={TID.form.notes} />
  </form>
  {#snippet footer()}
    {#if editing}<Button variant="danger" disabled={busy} onclick={remove} testid={TID.form.delete}>Supprimer</Button>{/if}
    <span class="spacer"></span>
    <Button disabled={busy} onclick={() => (open = false)}>Annuler</Button>
    <Button variant="primary" loading={busy} disabled={invalid} onclick={save} testid={TID.form.save}>Enregistrer</Button>
  {/snippet}
</Dialog>

<style>
  .form {
    display: grid;
    gap: var(--space-3);
  }
  .estimate {
    display: flex;
    align-items: center;
    justify-content: space-between;
    flex-wrap: wrap;
    gap: var(--space-2);
    padding: var(--space-2) var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    background: var(--surface-muted);
  }
  .estimate:empty {
    display: none;
  }
  .spacer {
    flex: 1;
  }
</style>
