<script lang="ts">
  import { onMount } from 'svelte';
  import { manager, problemMessage, session } from '../../lib/session/index.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import Section from '../account/Section.svelte';
  import { communeLabel, loadGazetteer, searchInTerritory, type Commune, type Gazetteer } from '../entry/places';
  import { fullReference, loadFullReference } from '../../lib/table/reference.svelte';
  import { setHomeCommune } from './api';
  import { COMMUNE_HELP } from './logic';
  import { TID } from './testids';

  let gazetteer = $state<Gazetteer | null>(null);
  let loadFailed = $state(false);
  let query = $state('');
  let busy = $state(false);
  let error = $state<string | null>(null);

  const home = $derived(session.me?.home_commune ?? null);
  const options = $derived(gazetteer && fullReference.status !== 'loading' ? searchInTerritory(gazetteer, query) : []);

  onMount(() => {
    void loadFullReference();
    loadGazetteer().then(
      (g) => (gazetteer = g),
      () => (loadFailed = true),
    );
  });

  async function save(value: { insee: string; name: string; lat: number; lon: number } | null) {
    if (busy) return;
    busy = true;
    error = null;
    try {
      manager.setMe(await setHomeCommune(value));
      query = '';
      toast(value ? 'Commune de départ enregistrée.' : 'Commune de départ effacée.', { tone: 'success' });
    } catch (e) {
      error = problemMessage(e);
    } finally {
      busy = false;
    }
  }

  function pick(c: Commune) {
    const centre = gazetteer?.centroidOf(c.insee);
    if (!centre) {
      error = 'Cette commune ne peut pas être choisie.';
      return;
    }
    void save({ insee: c.insee, name: c.name, ...centre });
  }
</script>

<Section title="Commune de départ (facultative)" description={COMMUNE_HELP} testid={TID.commune.section}>
  <p data-testid={TID.commune.current}>{home ? `Commune de départ : ${home.name}` : 'Commune de départ : aucune'}</p>
  <TextField label="Chercher une commune" bind:value={query} autocomplete="off" disabled={busy || (!gazetteer && !loadFailed)} error={loadFailed ? 'La liste des communes n’a pas pu être chargée.' : error} testid={TID.commune.input} />
  {#if options.length}
    <ul class="options" aria-label="Communes proposées">
      {#each options as c (c.insee)}
        <li><button type="button" onclick={() => pick(c)} disabled={busy} data-testid={TID.commune.option(c.insee)}>{communeLabel(c)} <span class="muted">{c.departement.name}</span></button></li>
      {/each}
    </ul>
  {:else if query.trim().length >= 2 && gazetteer}
    <p class="muted">Aucune commune ne correspond.</p>
  {/if}
  <div class="actions">
    <Button disabled={!home || busy} onclick={() => save(null)} testid={TID.commune.clear}>Effacer</Button>
  </div>
  <p class="muted" data-testid={TID.commune.staff}>Statut : {session.me?.staff ? 'salarié(e) de l’association' : 'bénévole'}. Il est fixé par un administrateur.</p>
</Section>

<style>
  .options {
    display: grid;
    max-height: 240px;
    margin: 0;
    padding: 0;
    overflow: auto;
    list-style: none;
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
  }
  .options button {
    width: 100%;
    padding: var(--space-2) var(--space-3);
    border: 0;
    background: none;
    color: var(--text);
    font: var(--text-md);
    text-align: start;
    cursor: pointer;
  }
  .options button:hover,
  .options button:focus-visible {
    background: var(--hover);
  }
  .actions {
    display: flex;
    justify-content: flex-end;
  }
</style>
