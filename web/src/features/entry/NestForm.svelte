<script lang="ts">
  import HelpTip from '../../lib/glossary/HelpTip.svelte';
  import { provideHelpTip } from '../../lib/glossary/tipContext';
  import { trackUnsaved } from '../../lib/session/useUnsaved.svelte';
  import { codeHint, fieldHelp, fieldLabel, glossaryOptions, type ListId } from '../../lib/glossary';
  import { fieldMessage, problemMessage } from '../../lib/session/problem';
  import { onMount, tick, untrack } from 'svelte';
  import { navigate } from '../../app/router.svelte';
  import { api, ApiError } from '../../lib/api';
  import { invalidate } from '../../lib/data';
  import { installLeaveGuard, MediaDropzone, MediaQueue, remainingFor } from '../../lib/media';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import ConfirmDialog from '../../lib/ui/ConfirmDialog.svelte';
  import Combobox from '../../lib/ui/Combobox.svelte';
  import CoordinateField from '../../lib/ui/CoordinateField.svelte';
  import DateField from '../../lib/ui/DateField.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import Kbd from '../../lib/ui/Kbd.svelte';
  import { matchesCombo } from '../../lib/ui/keys';
  import NumberField from '../../lib/ui/NumberField.svelte';
  import RadioGroup from '../../lib/ui/RadioGroup.svelte';
  import Select from '../../lib/ui/Select.svelte';
  import PageHeader from '../../lib/ui/PageHeader.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import Switch from '../../lib/ui/Switch.svelte';
  import TextArea from '../../lib/ui/TextArea.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import type { Coordinates } from '../../lib/ui/coordinates';
  import { uuidv7 } from './ids';
  import { emptyNest, nestPrefill, NEST_LABEL, orderedNestErrors, toNestInput, validateNest, type NestDraft, type NestErrors, type NestField } from './nest';
  import PointMap from './PointMap.svelte';
  import { applyPlace, emptyAutoState, isAuto, markEdited, observePlace, onlinePlace, placeDiffers, suggestLocalCode, type AutoState } from './autofill';
  import CommuneField from './CommuneField.svelte';
  import PlaceSummary from './PlaceSummary.svelte';
  import { distanceLabel, loadGazetteer, type Gazetteer } from './places';
  import TerritoryWarning from './TerritoryWarning.svelte';
  import { loadFullReference, toOptions, type FullReference } from './refdata';
  import { TID } from './testids';

  provideHelpTip(HelpTip);

  let ref = $state<FullReference | null>(null);
  let loadError = $state<Error | null>(null);
  const initialDraft = { ...emptyNest(), ...nestPrefill(window.location.search) };
  let draft = $state<NestDraft>(initialDraft);
  let baseline = $state(JSON.stringify(initialDraft));
  let errors = $state<NestErrors>({});
  let showErrors = $state(false);
  let saving = $state(false);
  let banner = $state<string | null>(null);
  let confirmLeave = $state(false);
  let scope = $state<HTMLElement>();
  let currentId = $state(uuidv7());
  let gazetteer = $state<Gazetteer | null>(null);
  let auto = $state<AutoState>(emptyAutoState());
  let filledAt = $state('');
  let searching = $state(false);
  let onlineError = $state<string | null>(null);
  let mine: { code: string | null; year: number }[] = [];

  const queue = new MediaQueue({ remaining: () => remaining, photoMax: () => ref?.media_limits.photo_max_per_nest ?? 12 });
  const remaining = $derived(remainingFor('nest', { photos: 0, videos: 0 }, ref?.media_limits));
  const dirty = $derived(JSON.stringify(draft) !== baseline || queue.items.length > 0);
  trackUnsaved(() => dirty, () => saving || queue.uploading);
  const list = $derived(orderedNestErrors(errors));

  const IDS: Partial<Record<NestField, string>> = {
    position: TID.nest.position,
    species: TID.nest.species,
    season: TID.nest.season,
    commune: TID.nest.commune,
    lieuDit: TID.nest.lieuDit,
    localCode: TID.nest.localCode,
    farmerContact: TID.nest.farmerContact,
    remarks: TID.nest.remarks,
  };

  onMount(() => {
    loadFullReference().then(
      (r) => {
        ref = r;
        void tick().then(() => focus('position'));
      },
      (e) => (loadError = e as Error),
    );
    loadGazetteer().then(
      (g) => (gazetteer = g),
      () => {},
    );
    api<{ items: { local_code: string | null; season_year: number }[] }>('/nests', { query: { mine: true, view: 'summary', limit: 5000 } }).then(
      (page) => (mine = page.items.map((n) => ({ code: n.local_code, year: n.season_year }))),
      () => {},
    );
    const stop = installLeaveGuard(() => dirty && !saving);
    return () => {
      stop();
      queue.dispose();
    };
  });

  function focus(field: NestField) {
    const id = IDS[field];
    const el = id ? document.querySelector<HTMLElement>(`[data-testid="${id}"]`) : scope?.querySelector<HTMLElement>(`[name="${field}"]`);
    el?.focus();
  }

  $effect(() => {
    if (showErrors) errors = validateNest(draft);
  });

  function fill(force = false) {
    const p = draft.position;
    if (!p || !gazetteer) return;
    const found = gazetteer.lookup(p.lat, p.lon);
    const season = draft.season ?? new Date().getFullYear();
    const next = applyPlace({ commune: draft.commune, lieuDit: draft.lieuDit, localCode: draft.localCode }, auto, found, { force, localCode: (name) => suggestLocalCode(name, season, mine) });
    draft.commune = next.values.commune;
    draft.lieuDit = next.values.lieuDit;
    draft.localCode = next.values.localCode;
    auto = next.state;
    onlineError = null;
  }

  $effect(() => {
    const p = draft.position;
    const key = p ? `${p.lat},${p.lon}` : '';
    if (!gazetteer || key === untrack(() => filledAt)) return;
    filledAt = key;
    if (p) untrack(() => fill());
    else auto = observePlace(untrack(() => auto), null);
  });

  async function searchOnline() {
    const p = draft.position;
    if (!p || searching) return;
    searching = true;
    onlineError = null;
    try {
      const found = await onlinePlace(p.lat, p.lon);
      if (!found) onlineError = 'Aucune commune trouvée pour cette position.';
      else {
        const season = draft.season ?? new Date().getFullYear();
        const next = applyPlace({ commune: draft.commune, lieuDit: draft.lieuDit, localCode: draft.localCode }, auto, found, { force: true, localCode: (name) => suggestLocalCode(name, season, mine) });
        draft.commune = next.values.commune;
        draft.lieuDit = next.values.lieuDit;
        draft.localCode = next.values.localCode;
        auto = next.state;
      }
    } catch {
      onlineError = 'Recherche impossible : vérifiez la connexion puis réessayez.';
    } finally {
      searching = false;
    }
  }

  function pickCommune(insee: string) {
    draft.commune = insee;
    auto = markEdited(auto, 'commune');
  }
  const lieuDitHelp = $derived(auto.place?.lieuDit && isAuto(auto, 'lieuDit', draft.lieuDit) ? `Lieu-dit le plus proche, à ${distanceLabel(auto.place.lieuDit.distanceM)} · rempli depuis la position` : undefined);

  async function submit(next: boolean) {
    if (saving) return;
    banner = null;
    errors = validateNest(draft);
    showErrors = true;
    if (list.length) {
      await tick();
      focus(list[0]!.field);
      return;
    }
    saving = true;
    await queue.settled();
    if (queue.untranscoded.length) {
      banner = `La vidéo « ${queue.untranscoded[0]!.name} » n’est pas transcodée : choisissez la séquence puis « Transcoder », ou retirez-la.`;
      saving = false;
      return;
    }
    try {
      await api('/nests', { method: 'POST', body: toNestInput(draft, { id: currentId }) });
      let failed = 0;
      if (queue.items.some((i) => i.status === 'ready' || i.status === 'error')) failed = (await queue.uploadAll({ type: 'nest', id: currentId })).failed;
      await invalidate('nests');
      if (failed) {
        banner = `${failed} média${failed > 1 ? 's n’ont' : ' n’a'} pas pu être envoyé${failed > 1 ? 's' : ''}. Le nid est enregistré : corrigez puis réessayez.`;
        return;
      }
      toast('Nid enregistré', { tone: 'success' });
      if (next) {
        const keep = { species: draft.species, season: draft.season, commune: draft.commune, lieuDit: draft.lieuDit, position: draft.position };
        mine = [...mine, { code: draft.localCode.trim() || null, year: draft.season ?? new Date().getFullYear() }];
        draft = { ...emptyNest(), ...keep };
        filledAt = '';
        baseline = JSON.stringify(draft);
        queue.clear();
        currentId = uuidv7();
        errors = {};
        showErrors = false;
        await tick();
        focus('position');
      } else {
        baseline = JSON.stringify(draft);
        queue.clear();
        await tick();
        navigate(`/nids/${currentId}`);
      }
    } catch (e) {
      if (e instanceof ApiError && e.status === 422 && e.problem?.errors?.length) {
        banner = e.problem.errors.map((x) => fieldMessage(x.message)).join(' ; ');
      } else banner = e instanceof ApiError && e.code === 'network' ? 'Connexion impossible au serveur.' : e instanceof ApiError ? problemMessage(e) : 'Enregistrement impossible.';
    } finally {
      saving = false;
    }
  }

  function cancel() {
    if (dirty) confirmLeave = true;
    else navigate('/nids');
  }

  function leave() {
    baseline = JSON.stringify(draft);
    queue.clear();
    navigate('/nids');
  }

  function onkeydown(event: KeyboardEvent) {
    if (!scope?.contains(event.target as Node)) return;
    if (matchesCombo(event, 'Mod+Shift+Enter')) {
      event.preventDefault();
      void submit(true);
    } else if (matchesCombo(event, 'Mod+Enter')) {
      event.preventDefault();
      void submit(false);
    }
  }

  const transitions = $derived(ref ? toOptions(ref.nest_statuses) : []);
  const speciesOptions = $derived((ref?.species ?? []).map((s) => ({ value: s.code, label: s.label_fr, hint: s.map_abbr })));
  const withHint = (list: ListId, items: { code: string; label_fr: string }[] | undefined) =>
    (items ?? []).map((c) => ({ value: c.code, label: c.label_fr, hint: codeHint(list, c.code) || undefined }));
  const sheetOptions = $derived(withHint('sheet_type', ref?.sheet_types).map((option) => ({ ...option, hint: option.hint ?? option.value })));
  const nestTypeOptions = $derived(withHint('nest_type', ref?.nest_types));
  const habitatOptions = $derived(withHint('habitat', ref?.habitats));
  const protectionOptions = $derived(withHint('protection_method', ref?.protection_methods));
  const precisions = glossaryOptions('date_precision', ['exact', 'before', 'after']);
</script>

<svelte:window {onkeydown} />

<form class="entry" bind:this={scope} data-testid={TID.nest.screen} novalidate onsubmit={(e) => { e.preventDefault(); void submit(false); }}>
  <PageHeader title="Nouveau nid" />

  {#if loadError}
    <ErrorState title="Impossible de charger le référentiel" message="Vérifiez votre connexion puis réessayez." onretry={() => location.reload()} />
  {:else if !ref}
    <div class="loading"><Skeleton variant="rows" rows={8} /></div>
  {:else}
    {#if banner}<Banner tone="error" ondismiss={() => (banner = null)}>{banner}</Banner>{/if}

    <div class="cols">
      <div class="fields">
        {#if list.length && showErrors}
          <div class="summary" role="alert" tabindex="-1" data-testid={TID.nest.errors}>
            <strong>{list.length === 1 ? 'Une erreur à corriger' : `${list.length} erreurs à corriger`}</strong>
            <ul>
              {#each list as item (item.field)}
                <li><a href={`#${item.field}`} onclick={(e) => { e.preventDefault(); focus(item.field); }}>{NEST_LABEL[item.field]}</a> : {item.message}</li>
              {/each}
            </ul>
          </div>
        {/if}
        <section aria-labelledby="s-ident">
          <h2 id="s-ident">Identification</h2>
          <div class="two">
            <Combobox label="Espèce" bind:value={draft.species} options={speciesOptions} required error={errors.species} testid={TID.nest.species} />
            <NumberField label="Saison" bind:value={draft.season} min={1990} max={2100} step={1} required error={errors.season} testid={TID.nest.season} />
          </div>
          <RadioGroup label={fieldLabel('sheet_type')} tip="sheet_type" help={fieldHelp('sheet_type')} bind:value={draft.sheetType} options={sheetOptions} size="sm" testid={TID.nest.sheetType} />
          <div class="two">
            <Combobox label={fieldLabel('nest_type')} tip="nest_type" help={fieldHelp('nest_type')} bind:value={draft.nestType} options={nestTypeOptions} clearable={false} testid={TID.nest.nestType} />
            <Select label={fieldLabel('status')} tip="status" help={fieldHelp('status')} bind:value={draft.status} options={transitions} testid={TID.nest.status} />
          </div>
          <TextField label={fieldLabel('local_code')} tip="local_code" bind:value={draft.localCode} error={errors.localCode} help={isAuto(auto, 'localCode', draft.localCode) ? 'Proposé automatiquement : commune, année, numéro. Modifiable.' : fieldHelp('local_code')} testid={TID.nest.localCode} />
        </section>

        <section aria-labelledby="s-loc">
          <h2 id="s-loc">Localisation</h2>
          <CoordinateField label="Position" bind:value={draft.position} required error={errors.position} help="Cliquez sur la carte ou saisissez des coordonnées." testid={TID.nest.position} />
          <div class="two">
            <CommuneField {gazetteer} insee={draft.commune} fallback={auto.place?.commune ?? null} auto={isAuto(auto, 'commune', draft.commune)} error={errors.commune} onpick={pickCommune} testid={TID.nest.commune} manualTestid={TID.nest.communeInsee} />
            <TextField label="Lieu-dit" bind:value={draft.lieuDit} error={errors.lieuDit} help={lieuDitHelp} testid={TID.nest.lieuDit} />
          </div>
          {#if draft.position && gazetteer}
            <PlaceSummary insee={draft.commune} differs={placeDiffers(auto, draft) ? auto.place : null} outOfArea={auto.outOfArea} {searching} error={onlineError} onfill={() => fill(true)} ononline={searchOnline} testid={TID.nest.place} />
          {/if}
          <TerritoryWarning departement={draft.position ? auto.place?.commune.departement.code : null} testid={TID.nest.outsideTerritory} />
          <Combobox label={fieldLabel('habitat')} tip="habitat" help={fieldHelp('habitat')} bind:value={draft.habitat} options={habitatOptions} testid={TID.nest.habitat} />
        </section>

        <section aria-labelledby="s-dates">
          <h2 id="s-dates">Dates</h2>
          <div class="three">
            <DateField label="Couple localisé" bind:value={draft.pairFoundOn} name="pairFoundOn" />
            <DateField label="Nid localisé" bind:value={draft.nestFoundOn} name="nestFoundOn" />
            <DateField label="Première visite" bind:value={draft.firstVisitOn} name="firstVisitOn" />
            <DateField label="Ponte estimée" bind:value={draft.layingEstimatedOn} name="layingEstimatedOn" />
            <DateField label="Envol" bind:value={draft.fledgingOn} name="fledgingOn" />
            <DateField label={fieldLabel('harvest_on')} help={fieldHelp('harvest_on')} bind:value={draft.harvestOn} name="harvestOn" />
          </div>
          <RadioGroup label={fieldLabel('harvest_precision')} tip="harvest_precision" help={fieldHelp('harvest_precision')} bind:value={draft.harvestPrecision} options={precisions} size="sm" />
        </section>

        <section aria-labelledby="s-brood">
          <h2 id="s-brood">Ponte et jeunes</h2>
          <div class="three">
            <NumberField label="Nombre d’œufs" bind:value={draft.eggsCount} min={0} step={1} error={errors.eggsCount} />
            <NumberField label="Poussins (maximum)" bind:value={draft.chicksMax} min={0} step={1} error={errors.chicksMax} />
            <div class="drone">
              <Switch label={fieldLabel('drone_used')} tip="drone_used" help={fieldHelp('drone_used')} bind:checked={draft.droneUsed} />
              {#if draft.droneUsed}<NumberField label={fieldLabel('drone_flights')} tip="drone_flights" help={fieldHelp('drone_flights')} bind:value={draft.droneFlights} min={0} step={1} error={errors.droneFlights} />{/if}
            </div>
          </div>
          <p class="note">Les visites, poussins et effectifs détaillés se complètent ensuite sur la fiche du nid.</p>
        </section>

        <section aria-labelledby="s-prot">
          <h2 id="s-prot">Protection</h2>
          <div class="two">
            <Combobox label={fieldLabel('protection_method')} tip="protection_method" help={fieldHelp('protection_method')} bind:value={draft.protectionMethod} options={protectionOptions} clearable={false} testid={TID.nest.protection} />
            <Switch label={fieldLabel('stakes')} tip="stakes" help={fieldHelp('stakes')} bind:checked={draft.stakes} />
          </div>
          <div class="two">
            <DateField label={fieldLabel('protection_installed_on')} help={fieldHelp('protection_installed_on')} bind:value={draft.protectionInstalledOn} error={errors.dates} />
            <DateField label={fieldLabel('protection_removed_on')} help={fieldHelp('protection_removed_on')} bind:value={draft.protectionRemovedOn} />
          </div>
        </section>

        <section aria-labelledby="s-adults">
          <h2 id="s-adults">Adultes</h2>
          <div class="adults">
            <fieldset>
              <legend>Mâle</legend>
              <Select label={fieldLabel('adult_identity')} tip="adult_identity#male" help={fieldHelp('adult_identity')} bind:value={draft.maleIdentity} options={toOptions(ref.adult_identities)} />
              <TextField label={fieldLabel('tag_code')} tip="tag_code#male" help={fieldHelp('tag_code')} bind:value={draft.maleTag} error={errors.maleTag} />
              <TextField label="Bague" bind:value={draft.maleRing} error={errors.maleRing} />
              <Checkbox bind:checked={draft.maleMelanistic} label={fieldLabel('melanistic')} tip="melanistic#male" help={fieldHelp('melanistic')} />
            </fieldset>
            <fieldset>
              <legend>Femelle</legend>
              <Select label={fieldLabel('adult_identity')} tip="adult_identity#female" help={fieldHelp('adult_identity')} bind:value={draft.femaleIdentity} options={toOptions(ref.adult_identities)} />
              <TextField label={fieldLabel('tag_code')} tip="tag_code#female" help={fieldHelp('tag_code')} bind:value={draft.femaleTag} error={errors.femaleTag} />
              <TextField label="Bague" bind:value={draft.femaleRing} error={errors.femaleRing} />
              <Checkbox bind:checked={draft.femaleMelanistic} label={fieldLabel('melanistic')} tip="melanistic#female" help={fieldHelp('melanistic')} />
            </fieldset>
          </div>
        </section>

        <section aria-labelledby="s-farm">
          <h2 id="s-farm">Agriculteur</h2>
          <div class="two">
            <RadioGroup label="Accord" bind:value={draft.farmerAgreement} options={toOptions(ref.farmer_agreements)} size="sm" testid={TID.nest.farmerAgreement} />
            <DateField label="Date du contact" bind:value={draft.farmerContactedOn} />
          </div>
          <TextField label="Coordonnées de l’agriculteur" bind:value={draft.farmerContact} error={errors.farmerContact} help="Donnée personnelle : visible du responsable du nid et des responsables de secteur seulement, jamais exportée." autocomplete="off" testid={TID.nest.farmerContact} />
        </section>

        <section aria-labelledby="s-rem">
          <h2 id="s-rem">Remarques et médias</h2>
          <TextArea label="Remarques" bind:value={draft.remarks} maxlength={2000} rows={3} error={errors.remarks} testid={TID.nest.remarks} />
          <MediaDropzone {queue} {remaining} limits={ref.media_limits} {scope} />
        </section>
      </div>
      <aside class="mapcol" aria-label="Carte de pointage">
        <PointMap value={draft.position} onpick={(p: Coordinates) => (draft.position = p)} testid={TID.nest.map} label="Carte : cliquez pour placer le nid" />
        <p class="legend">Un clic place le point, le marqueur se déplace. Position exacte, visible seulement des membres validés.</p>
      </aside>
    </div>

    <footer class="bar">
      <Button variant="primary" type="submit" loading={saving} testid={TID.nest.save}>Enregistrer <Kbd keys="Mod+Enter" /></Button>
      <Button loading={saving} onclick={() => submit(true)} testid={TID.nest.saveNew}>Enregistrer et nouveau <Kbd keys="Mod+Shift+Enter" /></Button>
      <Button variant="quiet" onclick={cancel} testid={TID.nest.cancel}>Annuler</Button>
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
    gap: var(--space-6);
  }
  section {
    display: grid;
    grid-template-columns: minmax(0, 1fr);
    gap: var(--space-3);
    padding-top: var(--space-3);
    border-top: 1px solid var(--border);
  }
  section:first-child {
    border-top: 0;
    padding-top: 0;
  }
  h2 {
    margin: 0;
    font: var(--title-sm);
  }
  .two {
    display: grid;
    grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
    gap: var(--space-3);
  }
  .three {
    display: grid;
    grid-template-columns: repeat(3, minmax(0, 1fr));
    gap: var(--space-3);
  }
  .drone {
    display: grid;
    gap: var(--space-2);
    align-content: start;
  }
  .adults {
    display: grid;
    grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
    gap: var(--space-4);
  }
  fieldset {
    display: grid;
    gap: var(--space-3);
    margin: 0;
    padding: var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
  }
  legend {
    padding: 0 var(--space-1);
    font: var(--text-sm);
    font-weight: 600;
  }
  .note,
  .legend {
    margin: 0;
    color: var(--text-muted);
    font: var(--text-xs);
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
      height: 320px;
      order: -1;
    }
  }
</style>
