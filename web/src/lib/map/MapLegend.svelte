<script lang="ts">
  import { NEST_STATUS_NAMES, SPECIES_NAMES } from './labels';
  import MarkerIcon from './MarkerIcon.svelte';
  import { DENSITY_RAMP, NEST_STATUSES, SPECIES_CODES } from './palette';
  import type { MapLayerId } from './types';

  let {
    layers,
    testid,
  }: { layers: ReadonlySet<MapLayerId>; testid?: string } = $props();

</script>

<div class="legend" data-testid={testid}>
  {#if layers.has('obs')}
    <section aria-labelledby="lg-obs">
      <h3 id="lg-obs">Observation <span>le rapace vu, dans la couleur de son espèce, avec la lettre de l'espèce</span></h3>
      <ul>
        {#each SPECIES_CODES as code (code)}
          <li>
            <MarkerIcon kind="observation" {code} />
            {SPECIES_NAMES[code]}
          </li>
        {/each}
      </ul>
    </section>
  {/if}
  {#if layers.has('nids')}
    <section aria-labelledby="lg-nest">
      <h3 id="lg-nest">Nid <span>une coupe de nid dans la couleur de l'espèce, avec sa lettre ; l'œuf posé dedans donne l'état</span></h3>
      <ul>
        {#each NEST_STATUSES as code (code)}
          <li>
            <MarkerIcon kind="nest" {code} />
            {NEST_STATUS_NAMES[code]}
          </li>
        {/each}
      </ul>
    </section>
  {/if}
  {#if layers.has('secteurs') || layers.has('densite')}
  <section aria-labelledby="lg-other">
    <h3 id="lg-other">Autres</h3>
    <ul>
      {#if layers.has('secteurs')}
        <li>
          <svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true">
            <rect x="1.5" y="3.5" width="13" height="9" fill="none" stroke="var(--text)" stroke-width="1.5" stroke-dasharray="3 2" />
          </svg>
          Secteur
        </li>
      {/if}
      {#if layers.has('densite')}
        <li>
          <span class="ramp" style:background="linear-gradient(90deg, {DENSITY_RAMP.slice(1).join(', ')})"></span>
          Carte de chaleur (faible à forte)
        </li>
      {/if}
    </ul>
  </section>
  {/if}
</div>

<style>
  .legend {
    display: grid;
    gap: var(--space-3);
    min-width: 260px;
    padding: var(--space-2);
  }
  h3 {
    margin: 0 0 var(--space-1);
    font: var(--text-sm);
    font-weight: 600;
    color: var(--text);
  }
  h3 span {
    font-weight: 400;
    color: var(--text-muted);
  }
  ul {
    display: grid;
    gap: 2px;
    margin: 0;
    padding: 0;
    list-style: none;
  }
  li {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    font: var(--text-sm);
    color: var(--text);
  }
  svg {
    flex: none;
  }
  .ramp {
    flex: none;
    width: 16px;
    height: 10px;
    margin: 0 0 0 0;
    border-radius: 2px;
    width: 40px;
  }
</style>
