<script lang="ts">
  import HelpTip from '../../lib/glossary/HelpTip.svelte';
  import { provideHelpTip } from '../../lib/glossary/tipContext';
  import { trackUnsaved } from '../../lib/session/useUnsaved.svelte';
  import { onMount, untrack } from 'svelte';
  import { applyPlace, emptyAutoState, isAuto, markEdited, observePlace, onlinePlace, placeDiffers, type AutoState } from '../entry/autofill';
  import CommuneField from '../entry/CommuneField.svelte';
  import PlaceSummary from '../entry/PlaceSummary.svelte';
  import { loadGazetteer, type Gazetteer, type Place } from '../entry/places';
  import { fullReference } from '../../lib/table/reference.svelte';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import DateField from '../../lib/ui/DateField.svelte';
  import NumberField from '../../lib/ui/NumberField.svelte';
  import RadioGroup from '../../lib/ui/RadioGroup.svelte';
  import { fieldHelp } from '../../lib/glossary';
  import Select from '../../lib/ui/Select.svelte';
  import TextArea from '../../lib/ui/TextArea.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { createInlineEditor } from './inline.svelte';
  import { FIELDS, HARVEST_PRECISIONS, LAYING_CODES, SECTIONS, changesFrom, fromDraft, toDraft, validate, type FieldSpec, type Raw } from './formspec';
  import { nestWarnings } from './lifecycle';
  import { TID } from './testids';
  import type { NestDetailRecord } from './types';

  provideHelpTip(HelpTip);

  let { nest, canContact, onchanged }: { nest: NestDetailRecord; canContact: boolean; onchanged: () => Promise<void> | void } = $props();

  const specs = $derived(FIELDS.filter((f) => !f.contact || canContact));
  const record = $derived(nest as unknown as Record<string, unknown>);

  let text = $state<Record<string, string>>({});
  let num = $state<Record<string, number | null>>({});
  let flag = $state<Record<string, boolean>>({});
  let open = $state<Record<string, boolean>>({ location: true, dates: true, laying: true, young: true, protection: true, adults: false, agreement: true, remarks: false });
  let busy = $state(false);
  let error = $state<string | null>(null);
  let version = '';
  let gazetteer = $state<Gazetteer | null>(null);
  let auto = $state<AutoState>(emptyAutoState());
  let filledAt = $state('');
  let searching = $state(false);
  let onlineError = $state<string | null>(null);

  onMount(() => {
    loadGazetteer().then(
      (g) => (gazetteer = g),
      () => {},
    );
  });

  function load() {
    const t: Record<string, string> = {};
    const n: Record<string, number | null> = {};
    const f: Record<string, boolean> = {};
    for (const spec of FIELDS) {
      const d = toDraft(spec, record[spec.key] as Raw);
      if (typeof d === 'boolean') f[spec.key] = d;
      else if (spec.kind === 'int' || spec.kind === 'num') n[spec.key] = typeof d === 'number' ? d : null;
      else t[spec.key] = typeof d === 'string' ? d : '';
    }
    text = t;
    num = n;
    flag = f;
    version = nest.updated_at;
    filledAt = '';
    auto = emptyAutoState();
  }

  function applyFound(found: Place | null, force: boolean) {
    const next = applyPlace({ commune: text.commune_insee ?? '', lieuDit: text.lieu_dit ?? '', localCode: text.local_code ?? '' }, auto, found, { force });
    text.commune_insee = next.values.commune;
    text.lieu_dit = next.values.lieuDit;
    auto = next.state;
    onlineError = null;
  }

  $effect(() => {
    const lat = num.lat;
    const lon = num.lon;
    if (!gazetteer || lat == null || lon == null) return;
    const key = `${lat},${lon}`;
    const before = untrack(() => filledAt);
    if (key === before) return;
    filledAt = key;
    const found = gazetteer.lookup(lat, lon);
    untrack(() => (before ? applyFound(found, false) : (auto = observePlace(auto, found))));
  });

  async function searchOnline() {
    const lat = num.lat;
    const lon = num.lon;
    if (lat == null || lon == null || searching) return;
    searching = true;
    onlineError = null;
    try {
      const found = await onlinePlace(lat, lon);
      if (found) applyFound(found, true);
      else onlineError = 'Aucune commune trouvée pour cette position.';
    } catch {
      onlineError = 'Recherche impossible : vérifiez la connexion puis réessayez.';
    } finally {
      searching = false;
    }
  }

  function pickCommune(insee: string) {
    text.commune_insee = insee;
    auto = markEdited(auto, 'commune');
  }

  load();

  $effect(() => {
    void nest.updated_at;
    void nest.id;
    untrack(load);
  });

  function draftOf(spec: FieldSpec): string | number | boolean | null {
    if (spec.kind === 'bool') return flag[spec.key] ?? false;
    if (spec.kind === 'int' || spec.kind === 'num') return num[spec.key] ?? null;
    return text[spec.key] ?? '';
  }

  const draft = $derived(Object.fromEntries(specs.map((s) => [s.key, draftOf(s)])) as Record<string, string | number | boolean | null>);
  const errors = $derived(Object.fromEntries(specs.map((s) => [s.key, validate(s, draftOf(s))]).filter(([, e]) => e)) as Record<string, string>);
  const changes = $derived(changesFrom(record, draft, (s) => !s.contact || canContact));
  const dirty = $derived(Object.keys(changes).length > 0);
  trackUnsaved(() => dirty, () => busy);
  const warnings = $derived(nestWarnings(Object.fromEntries(specs.map((s) => [s.key, fromDraft(s, draftOf(s))]))));

  function options(spec: FieldSpec): { value: string; label: string }[] {
    const ref = fullReference.value;
    if (spec.list === 'harvest_precision') return HARVEST_PRECISIONS.map((c) => ({ value: c.code, label: c.label_fr }));
    if (spec.list === 'laying_code') return LAYING_CODES.map((c) => ({ value: c.code, label: c.label_fr }));
    if (!ref || !spec.list) return [];
    const list = (ref as unknown as Record<string, { code: string; label_fr: string }[]>)[spec.list] ?? [];
    return list.map((c) => ({ value: c.code, label: c.label_fr }));
  }

  const editor = createInlineEditor<NestDetailRecord>({
    type: 'nest',
    apply: () => void onchanged(),
  });

  async function save() {
    if (busy || !dirty || Object.keys(errors).length) return;
    busy = true;
    error = null;
    try {
      await editor.save(nest, changes, version, {
        label: 'Fiche enregistrée',
        labels: Object.fromEntries(FIELDS.map((f) => [f.key, f.label])),
        format: (field, value) => {
          const spec = FIELDS.find((f) => f.key === field);
          if (value === null || value === undefined || value === '') return '–';
          if (spec?.kind === 'select') return options(spec).find((o) => o.value === String(value))?.label ?? String(value);
          return value;
        },
      });
    } catch (e) {
      error = e instanceof Error ? e.message : 'Enregistrement impossible.';
    } finally {
      busy = false;
    }
  }

  function onkeydown(event: KeyboardEvent) {
    if (event.key === 'Enter' && (event.ctrlKey || event.metaKey) && !event.shiftKey) {
      event.preventDefault();
      void save();
    }
  }

  const warningFor = (key: string) => warnings.find((w) => w.field === key)?.message;
  const helpFor = (key: string) => warningFor(key) ?? fieldHelp(key);
</script>

<!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
<form class="form" data-testid={TID.form} onsubmit={(e) => { e.preventDefault(); void save(); }} {onkeydown}>
  {#if warnings.length}
    <div data-testid={TID.formWarning}>
      <Banner tone="warning">
        <ul class="warns">
          {#each warnings as w (w.field + w.message)}<li>{w.message}</li>{/each}
        </ul>
        <span class="muted">Avertissements non bloquants : la fiche peut être enregistrée.</span>
      </Banner>
    </div>
  {/if}
  {#if error}<Banner tone="error" testid={TID.error}>{error}</Banner>{/if}

  {#each SECTIONS as section (section.key)}
    <details class="section" bind:open={open[section.key]} data-testid={TID.formSection(section.key)}>
      <summary>{section.label}</summary>
      <div class="grid">
        {#each specs.filter((s) => s.section === section.key) as spec (spec.key)}
          {#if spec.key === 'commune_insee'}
            <CommuneField {gazetteer} insee={text.commune_insee ?? ''} fallback={auto.place?.commune ?? null} auto={isAuto(auto, 'commune', text.commune_insee ?? '')} error={errors[spec.key]} onpick={pickCommune} testid={TID.formCommune} manualTestid={TID.formField(spec.key)} />
          {:else if spec.kind === 'text'}
            <TextField label={spec.label} tip={spec.key} bind:value={text[spec.key]} error={errors[spec.key]} help={helpFor(spec.key)} maxlength={spec.max} testid={TID.formField(spec.key)} mono={spec.key.includes('code') || spec.key.includes('ring')} />
          {:else if spec.kind === 'moves'}
            <TextField label={spec.label} tip={spec.key} bind:value={text[spec.key]} error={errors[spec.key]} help={helpFor(spec.key)} testid={TID.formField(spec.key)} />
          {:else if spec.kind === 'textarea'}
            <div class="wide"><TextArea label={spec.label} tip={spec.key} bind:value={text[spec.key]} maxlength={spec.max} rows={4} testid={TID.formField(spec.key)} /></div>
          {:else if spec.kind === 'int' || spec.kind === 'num'}
            <NumberField label={spec.label} tip={spec.key} bind:value={num[spec.key]} error={errors[spec.key]} help={helpFor(spec.key)} min={spec.kind === 'int' ? 0 : undefined} step={spec.kind === 'num' ? 'any' : 1} testid={TID.formField(spec.key)} />
          {:else if spec.kind === 'date'}
            <DateField label={spec.label} tip={spec.key} bind:value={text[spec.key]} help={helpFor(spec.key)} testid={TID.formField(spec.key)} />
          {:else if spec.kind === 'bool'}
            <Checkbox label={spec.label} tip={spec.key} help={helpFor(spec.key)} bind:checked={flag[spec.key]} testid={TID.formField(spec.key)} />
          {:else if spec.kind === 'select' && spec.key === 'laying_code'}
            <RadioGroup label={spec.label} tip={spec.key} help={helpFor(spec.key)} bind:value={text[spec.key]} options={options(spec)} size="sm" testid={TID.formField(spec.key)} />
          {:else if spec.kind === 'select'}
            <Select label={spec.label} tip={spec.key} help={helpFor(spec.key)} bind:value={text[spec.key]} options={options(spec)} placeholder={spec.nullable ? '–' : undefined} testid={TID.formField(spec.key)} />
          {/if}
        {/each}
        {#if section.key === 'location' && gazetteer && num.lat != null && num.lon != null}
          <div class="wide">
            <PlaceSummary insee={text.commune_insee ?? ''} differs={placeDiffers(auto, { commune: text.commune_insee ?? '', lieuDit: text.lieu_dit ?? '' }) ? auto.place : null} outOfArea={auto.outOfArea} {searching} error={onlineError} onfill={() => applyFound(auto.place, true)} ononline={searchOnline} testid={TID.formPlace} />
          </div>
        {/if}
      </div>
    </details>
  {/each}

  <div class="bar">
    <Button variant="primary" type="submit" loading={busy} disabled={!dirty || Object.keys(errors).length > 0} testid={TID.formSave}>Enregistrer</Button>
    <Button variant="quiet" disabled={!dirty || busy} onclick={load}>Annuler les modifications</Button>
    <span class="hint muted">Ctrl+Entrée pour enregistrer</span>
  </div>
</form>

<style>
  .form {
    display: grid;
    gap: var(--space-3);
  }
  .warns {
    margin: 0;
    padding-left: var(--space-4);
  }
  .section {
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  summary {
    padding: var(--space-2) var(--space-3);
    font: var(--title-sm);
    cursor: pointer;
  }
  summary:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: -2px;
  }
  .grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(220px, 1fr));
    gap: var(--space-3) var(--space-4);
    padding: var(--space-2) var(--space-3) var(--space-4);
  }
  .wide {
    grid-column: 1 / -1;
  }
  .bar {
    position: sticky;
    bottom: 0;
    display: flex;
    align-items: center;
    gap: var(--space-2);
    padding: var(--space-3) 0;
    background: var(--canvas);
  }
  .hint {
    font: var(--text-xs);
    margin-left: auto;
  }
</style>
