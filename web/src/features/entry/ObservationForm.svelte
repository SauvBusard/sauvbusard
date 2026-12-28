<script lang="ts">
  import HelpTip from '../../lib/glossary/HelpTip.svelte';
  import { provideHelpTip } from '../../lib/glossary/tipContext';
  import { fieldLabel } from '../../lib/glossary';
  import { trackUnsaved } from '../../lib/session/useUnsaved.svelte';
  import { problemMessage } from '../../lib/session/problem';
  import ClipboardPasteIcon from '@lucide/svelte/icons/clipboard-paste';
  import { onMount, tick, untrack } from 'svelte';
  import { href, navigate } from '../../app/router.svelte';
  import { api, ApiError } from '../../lib/api';
  import { invalidate, reportStale } from '../../lib/data';
  import { installLeaveGuard, MediaQueue, MediaDropzone, remainingFor } from '../../lib/media';
  import BreedingPicker from './BreedingPicker.svelte';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import Combobox from '../../lib/ui/Combobox.svelte';
  import CoordinateField from '../../lib/ui/CoordinateField.svelte';
  import { parseCoordinates, type Coordinates } from '../../lib/ui/coordinates';
  import DateField from '../../lib/ui/DateField.svelte';
  import ConfirmDialog from '../../lib/ui/ConfirmDialog.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import Kbd from '../../lib/ui/Kbd.svelte';
  import { matchesCombo } from '../../lib/ui/keys';
  import NumberField from '../../lib/ui/NumberField.svelte';
  import RadioGroup from '../../lib/ui/RadioGroup.svelte';
  import PageHeader from '../../lib/ui/PageHeader.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import TextArea from '../../lib/ui/TextArea.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import TimeField from '../../lib/ui/TimeField.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { uuidv7 } from './ids';
  import {
    changedFields,
    CONFLICT_LABELS,
    emptyDraft,
    FIELD_LABEL,
    fromRecord,
    isDirty,
    isSensitive,
    lastOf,
    loadLast,
    nestLink,
    nextAfterSave,
    normalizedRecord,
    orderedErrors,
    saveLast,
    todayLocal,
    toInput,
    validate,
    type Errors,
    type Field,
    type ObservationDraft,
    type ObservationRecord,
  } from './observation';
  import PointMap from './PointMap.svelte';
  import TerritoryWarning from './TerritoryWarning.svelte';
  import { loadGazetteer, type Gazetteer } from './places';
  import { loadFullReference, toOptions, type FullReference } from './refdata';
  import { TID } from './testids';

  provideHelpTip(HelpTip);

  let { record = null, returnTo = '/observations' }: { record?: ObservationRecord | null; returnTo?: string } = $props();

  const initial = untrack(() => ({
    editing: record !== null,
    draft: record ? fromRecord(record) : emptyDraft(loadLast()),
    id: record?.id ?? uuidv7(),
    version: record?.updated_at ?? null,
  }));
  const editing = initial.editing;
  let ref = $state<FullReference | null>(null);
  let loadError = $state<Error | null>(null);
  let draft = $state<ObservationDraft>(initial.draft);
  let baseline = $state(JSON.stringify(initial.draft));
  let errors = $state<Errors>({});
  let showErrors = $state(false);
  let saving = $state(false);
  let banner = $state<string | null>(null);
  let confirmLeave = $state(false);
  let nearby = $state<{ id: string; lat: number; lon: number; label?: string }[]>([]);
  let scope = $state<HTMLElement>();
  let currentId = $state(initial.id);
  let version = $state<string | null>(initial.version);
  let summary = $state<HTMLElement>();
  let key = $state(0);

  const queue = new MediaQueue({
    remaining: () => remaining,
    photoMax: () => ref?.media_limits.photo_max_per_observation ?? 6,
  });

  const existing = $derived({ photos: record?.photos?.length ?? 0, videos: record?.videos?.length ?? 0 });
  const remaining = $derived(remainingFor('observation', existing, ref?.media_limits));
  const dirty = $derived(JSON.stringify(draft) !== baseline || queue.items.length > 0);
  trackUnsaved(() => dirty, () => saving || queue.uploading);
  const sensitive = $derived(isSensitive(draft.breeding));
  const list = $derived(orderedErrors(errors));

  $effect(() => {
    const upper = draft.wingTag.toUpperCase();
    if (upper !== draft.wingTag) draft.wingTag = upper;
    const ring = draft.ring.toUpperCase();
    if (ring !== draft.ring) draft.ring = ring;
  });

  let gazetteer = $state<Gazetteer | null>(null);
  const positionDepartement = $derived(draft.position && gazetteer ? (gazetteer.lookup(draft.position.lat, draft.position.lon)?.commune.departement.code ?? null) : null);

  onMount(() => {
    loadGazetteer().then(
      (g) => (gazetteer = g),
      () => {},
    );
    loadFullReference().then(
      (r) => {
        ref = r;
        void tick().then(() => focusField('position'));
      },
      (e) => (loadError = e as Error),
    );
    const stop = installLeaveGuard(() => dirty && !saving);
    return () => {
      stop();
      queue.dispose();
    };
  });

  const IDS: Record<Field, string> = {
    position: TID.obs.position,
    date: TID.obs.date,
    time: TID.obs.time,
    species: TID.obs.species,
    sex: TID.obs.sex,
    breeding: TID.obs.behaviour,
    tagStatus: TID.obs.tagStatus,
    wingTag: TID.obs.wingTagCode,
    ring: TID.obs.ringNumber,
    count: TID.obs.count,
    notes: TID.obs.notes,
  };

  function focusField(field: Field) {
    const host = document.querySelector<HTMLElement>(`[data-testid="${IDS[field]}"]`);
    const target = host?.matches('input, textarea, select, button') ? host : host?.querySelector<HTMLElement>('input:checked, input, textarea');
    target?.focus();
  }

  $effect(() => {
    if (showErrors) errors = validate(draft);
  });

  $effect(() => {
    const at = draft.position;
    const date = draft.date;
    if (!at || !date) {
      nearby = [];
      return;
    }
    const timer = setTimeout(async () => {
      const d = 0.02;
      try {
        const page = await api<{ items: { id: string; lat: number; lon: number; species: string }[] }>('/observations', {
          query: { view: 'summary', from: date, to: date, bbox: [at.lon - d, at.lat - d, at.lon + d, at.lat + d].join(','), limit: 50 },
        });
        nearby = page.items.filter((o) => o.id !== currentId).map((o) => ({ id: o.id, lat: o.lat, lon: o.lon, label: o.species }));
      } catch {
        nearby = [];
      }
    }, 500);
    return () => clearTimeout(timer);
  });

  const mapField: Record<string, Field> = {
    lat: 'position',
    lon: 'position',
    observed_at: 'time',
    species: 'species',
    sex: 'sex',
    breeding_index: 'breeding',
    tag_status: 'tagStatus',
    wing_tag_code: 'wingTag',
    ring_number: 'ring',
    count: 'count',
    notes: 'notes',
  };

  function applyServerErrors(e: ApiError) {
    const found: Errors = {};
    for (const item of e.problem?.errors ?? []) {
      const field = mapField[item.field];
      if (field) found[field] = item.message;
    }
    if (Object.keys(found).length) {
      errors = found;
      showErrors = false;
    } else banner = problemMessage(e);
  }

  async function reveal() {
    await tick();
    const first = list[0];
    if (first) focusField(first.field);
  }

  async function submit(next: boolean) {
    if (saving) return;
    banner = null;
    errors = validate(draft);
    showErrors = true;
    if (list.length) {
      await reveal();
      return;
    }
    saving = true;
    await queue.settled();
    if (queue.untranscoded.length) {
      banner = `La vidéo « ${queue.untranscoded[0]!.name} » n’est pas transcodée : choisissez la séquence puis « Transcoder », ou retirez-la.`;
      saving = false;
      return;
    }
    const body = toInput(draft, { id: currentId, createdAt: record?.created_at, nestId: record?.nest_id, locationSource: record?.location_source, gpsAccuracy: record?.gps_accuracy_m });
    try {
      const saved = editing
        ? await api<ObservationRecord>(`/observations/${currentId}`, { method: 'PUT', body, ifMatch: version ?? undefined })
        : await api<ObservationRecord>('/observations', { method: 'POST', body });
      version = saved.updated_at;
      let failed = 0;
      if (queue.items.some((i) => i.status === 'ready' || i.status === 'error')) {
        failed = (await queue.uploadAll({ type: 'observation', id: currentId })).failed;
      }
      await invalidate('observations');
      saveLast(lastOf(draft));
      if (failed) {
        banner = `${failed} média${failed > 1 ? 's n’ont' : ' n’a'} pas pu être envoyé${failed > 1 ? 's' : ''}. L’observation est enregistrée : corrigez puis réessayez.`;
        return;
      }
      toast('Observation enregistrée', { tone: 'success' });
      if (next && !editing) {
        draft = nextAfterSave(draft, loadLast());
        baseline = JSON.stringify(draft);
        queue.clear();
        currentId = uuidv7();
        errors = {};
        showErrors = false;
        key++;
        await tick();
        focusField('species');
      } else {
        baseline = JSON.stringify(draft);
        queue.clear();
        await tick();
        navigate(returnTo);
      }
    } catch (e) {
      if (e instanceof ApiError && e.status === 412) await reportConflict(body, e.problem?.updated_at ?? null, e.problem?.updated_by_pseudonym ?? null);
      else if (e instanceof ApiError && e.status === 422) applyServerErrors(e);
      else banner = e instanceof ApiError && e.code === 'network' ? 'Connexion impossible au serveur.' : e instanceof ApiError ? (problemMessage(e)) : 'Enregistrement impossible.';
    } finally {
      saving = false;
    }
  }

  async function reportConflict(input: object, updatedAt: string | null, updatedBy: string | null) {
    const body = input as Record<string, unknown>;
    let current: ObservationRecord | null = null;
    try {
      current = await api<ObservationRecord>(`/observations/${currentId}`);
    } catch {
      banner = 'Cette fiche a été modifiée par quelqu’un d’autre. Rechargez la page puis refaites votre modification.';
      return;
    }
    const finish = async () => {
      baseline = JSON.stringify(draft);
      queue.clear();
      await invalidate('observations');
      navigate(returnTo);
    };
    reportStale({
      title: 'Observation',
      updatedAt,
      updatedBy,
      mine: changedFields(body, record as unknown as Record<string, unknown>),
      record: normalizedRecord(current as unknown as Record<string, unknown>),
      labels: CONFLICT_LABELS,
      keepMine: async (latest) => {
        try {
          await api<ObservationRecord>(`/observations/${currentId}`, { method: 'PUT', body, ifMatch: latest });
          toast('Observation enregistrée', { tone: 'success' });
          await finish();
        } catch (e) {
          banner = e instanceof ApiError ? (problemMessage(e)) : 'Enregistrement impossible.';
        }
      },
      takeTheirs: () => void finish(),
    });
  }

  function cancel() {
    if (dirty) confirmLeave = true;
    else navigate(returnTo);
  }

  function leave() {
    baseline = JSON.stringify(draft);
    queue.clear();
    navigate(returnTo);
  }

  function onkeydown(event: KeyboardEvent) {
    if (!scope?.contains(event.target as Node)) return;
    if (matchesCombo(event, 'Mod+Shift+Enter')) {
      event.preventDefault();
      if (!editing) void submit(true);
    } else if (matchesCombo(event, 'Mod+Enter')) {
      event.preventDefault();
      void submit(false);
    }
  }

  function pick(point: Coordinates) {
    draft.position = point;
  }

  async function pastePosition() {
    try {
      const parsed = parseCoordinates(await navigator.clipboard.readText());
      if (parsed) draft.position = parsed;
      else toast('Le presse-papiers ne contient pas de coordonnées reconnues.', { tone: 'error' });
    } catch {
      toast('Collez les coordonnées dans le champ avec Ctrl+V.');
    }
  }

  const speciesOptions = $derived((ref?.species ?? []).map((s) => ({ value: s.code, label: s.label_fr, hint: s.map_abbr })));
  const title = $derived(editing ? 'Modifier l’observation' : 'Nouvelle observation');
</script>

<svelte:window {onkeydown} />

<form class="entry" bind:this={scope} data-testid={TID.obs.screen} novalidate onsubmit={(e) => { e.preventDefault(); void submit(false); }}>
  <PageHeader {title} />

  {#if loadError}
    <ErrorState title="Impossible de charger le référentiel" message="Vérifiez votre connexion puis réessayez." onretry={() => location.reload()} />
  {:else if !ref}
    <div class="loading"><Skeleton variant="rows" rows={8} /></div>
  {:else}
    {#if banner}<Banner tone="error" ondismiss={() => (banner = null)}>{banner}</Banner>{/if}

    <div class="cols">
      <div class="fields">
        {#if list.length && showErrors}
          <div class="summary" role="alert" tabindex="-1" bind:this={summary} data-testid={TID.obs.errors}>
            <strong>{list.length === 1 ? 'Une erreur à corriger' : `${list.length} erreurs à corriger`}</strong>
            <ul>
              {#each list as item (item.field)}
                <li><a href={`#${IDS[item.field]}`} onclick={(e) => { e.preventDefault(); focusField(item.field); }}>{FIELD_LABEL[item.field]}</a> : {item.message}</li>
              {/each}
            </ul>
          </div>
        {/if}
        {#key key}
          <div class="pos">
            <CoordinateField label="Position" bind:value={draft.position} required error={errors.position} help="Cliquez sur la carte ou saisissez : 48.68, 5.89 · 48.68N 5.89E · 48°40'48&quot;N 5°53'24&quot;E" testid={TID.obs.position} />
            <Button size="sm" icon={ClipboardPasteIcon} onclick={pastePosition}>Coller</Button>
          </div>
          <TerritoryWarning departement={positionDepartement} testid={TID.obs.outsideTerritory} />
          <div class="two">
            <DateField label="Date" bind:value={draft.date} required error={errors.date} testid={TID.obs.date} max={todayLocal()} />
            <TimeField label="Heure" bind:value={draft.time} required error={errors.time} testid={TID.obs.time} />
          </div>
          <Combobox label="Espèce" bind:value={draft.species} options={speciesOptions} required error={errors.species} testid={TID.obs.species} help="Tapez les premières lettres, puis Entrée." />
          <RadioGroup label="Sexe / âge" bind:value={draft.sex} options={toOptions(ref.sexes)} required size="sm" error={errors.sex} testid={TID.obs.sex} />
          <BreedingPicker label="Comportement" bind:value={draft.breeding} required error={errors.breeding} testid={TID.obs.behaviour} />
          {#if sensitive}
            <Banner tone="info" testid={TID.obs.nestProbable}>
              {Number(draft.breeding) >= 5 ? 'Nidification certaine' : 'Nidification probable'} : un nid est sans doute proche.
              {#snippet action()}
                {#if !editing}<a href={href(nestLink(draft))} target="_blank" rel="noopener" aria-label="Créer une fiche de nid (nouvel onglet)" data-testid={TID.obs.nestLink}>Créer une fiche de nid</a>{/if}
              {/snippet}
            </Banner>
          {:else if !editing}
            <p class="nestlink">Vous avez trouvé un nid ? <a href={href(nestLink(draft))} target="_blank" rel="noopener" aria-label="Créer une fiche de nid (nouvel onglet)" data-testid={TID.obs.nestLink}>Créer une fiche de nid</a></p>
          {/if}
          <div data-testid={TID.obs.tagStatus}>
            <RadioGroup label="Marquage" bind:value={draft.tagStatus} options={toOptions(ref.tag_statuses)} required size="sm" error={errors.tagStatus} testid={TID.obs.tagStatus + '.option'} />
          </div>
          {#if draft.tagStatus === 'read'}
            <div class="two">
              <TextField label="Marque alaire" bind:value={draft.wingTag} error={errors.wingTag} autocapitalize="characters" spellcheck="false" testid={TID.obs.wingTagCode} />
              <TextField label="Bague" bind:value={draft.ring} error={errors.ring} autocapitalize="characters" spellcheck="false" testid={TID.obs.ringNumber} />
            </div>
          {/if}
          <div class="two align">
            <NumberField label="Effectif" bind:value={draft.count} min={1} max={999} step={1} required error={errors.count} testid={TID.obs.count} />
            <Checkbox bind:checked={draft.melanistic} label={fieldLabel('melanistic')} tip="melanistic" testid={TID.obs.melanistic} />
          </div>
          <TextArea label="Notes" bind:value={draft.notes} maxlength={2000} rows={3} error={errors.notes} testid={TID.obs.notes} />
        {/key}
        <MediaDropzone {queue} {remaining} limits={ref.media_limits} {scope} />
      </div>
      <aside class="mapcol" aria-label="Carte de pointage">
        <PointMap value={draft.position} onpick={pick} markers={nearby} testid={TID.obs.map} label="Carte : cliquez pour placer l’observation" />
        <p class="legend">
          Un clic place le point, le marqueur se déplace.
          {#if nearby.length}<span> {nearby.length} observation{nearby.length > 1 ? 's' : ''} du même jour à moins de 2 km (en gris).</span>{/if}
        </p>
      </aside>
    </div>

    <footer class="bar">
      <Button variant="primary" type="submit" loading={saving} testid={TID.obs.save}>Enregistrer <Kbd keys="Mod+Enter" /></Button>
      {#if !editing}<Button loading={saving} onclick={() => submit(true)} testid={TID.obs.saveNew}>Enregistrer et nouvelle <Kbd keys="Mod+Shift+Enter" /></Button>{/if}
      <Button variant="quiet" onclick={cancel} testid={TID.obs.cancel}>Annuler</Button>
    </footer>
  {/if}
</form>

<ConfirmDialog bind:open={confirmLeave} title="Abandonner la saisie ?" message="Les informations saisies et les médias ajoutés seront perdus." confirmLabel="Abandonner" cancelLabel="Continuer la saisie" danger onconfirm={leave} testid="confirm" />

<style>
  .entry {
    display: grid;
    grid-template-columns: minmax(0, 1fr);
    gap: var(--space-4);
    max-width: 1280px;
  }
  .cols {
    display: grid;
    grid-template-columns: minmax(0, 620px) minmax(320px, 1fr);
    gap: var(--space-6);
    align-items: start;
  }
  .fields {
    display: grid;
    grid-template-columns: minmax(0, 1fr);
    gap: var(--space-4);
  }
  .mapcol {
    position: sticky;
    top: var(--space-4);
    display: grid;
    gap: var(--space-2);
    height: calc(100vh - var(--topbar-height) - 140px);
    min-height: 360px;
    grid-template-rows: minmax(0, 1fr) auto;
  }
  .legend {
    margin: 0;
    color: var(--text-muted);
    font: var(--text-xs);
  }
  .pos {
    display: grid;
    grid-template-columns: minmax(0, 1fr) auto;
    gap: var(--space-2);
    align-items: start;
  }
  .pos :global(button) {
    margin-top: 22px;
  }
  .two {
    display: grid;
    grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
    gap: var(--space-3);
  }
  .two.align {
    align-items: end;
  }
  .nestlink {
    margin: 0;
    font: var(--text-sm);
    color: var(--text-muted);
  }
  .summary {
    padding: var(--space-3) var(--space-4);
    background: var(--danger-surface);
    border: 1px solid var(--danger);
    border-radius: var(--radius-card);
    font: var(--text-sm);
    max-width: 620px;
  }
  .summary ul {
    margin: var(--space-1) 0 0;
    padding-inline-start: var(--space-4);
  }
  .summary a {
    color: var(--danger);
    font-weight: 600;
  }
  .bar {
    position: sticky;
    bottom: 0;
    display: flex;
    gap: var(--space-2);
    padding: var(--space-3) 0;
    background: var(--canvas);
    border-top: 1px solid var(--border);
    z-index: 2;
  }
  .loading {
    max-width: 620px;
  }
  @media (max-width: 1100px) {
    .cols {
      grid-template-columns: minmax(0, 1fr);
    }
    .mapcol {
      position: static;
      height: 260px;
      min-height: 0;
      order: -1;
    }
  }
</style>
