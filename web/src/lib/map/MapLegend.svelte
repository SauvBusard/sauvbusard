<script lang="ts">
  import { resolvedTheme } from '../../app/prefs.svelte';
  import { NEST_STATUS_NAMES, SPECIES_NAMES } from './labels';
  import NestMark from './NestMark.svelte';
  import { DENSITY_RAMP, NEST_STATUSES, speciesPaint } from './palette';
  import type { MapLayerId } from './types';

  let {
    layers,
    gridKm = 5,
    testid,
  }: { layers: ReadonlySet<MapLayerId>; gridKm?: number; testid?: string } = $props();

  const theme = $derived(resolvedTheme());
  const species = ['pygargus', 'cyaneus', 'aeruginosus', 'macrourus', 'maillardi', 'unknown'];
</script>

<div class="legend" data-testid={testid}>
  {#if layers.has('obs')}
    <section aria-labelledby="lg-obs">
      <h3 id="lg-obs">Observation <span>disque, couleur = espèce</span></h3>
      <ul>
        {#each species as code (code)}
          <li>
            <svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true">
              <circle cx="8" cy="8" r="6" fill={speciesPaint(code, theme)} stroke="var(--surface)" stroke-width="1.5" />
            </svg>
            {SPECIES_NAMES[code]}
          </li>
        {/each}
      </ul>
    </section>
  {/if}
  {#if layers.has('nids')}
    <section aria-labelledby="lg-nest">
      <h3 id="lg-nest">Nid <span>carré arrondi, couleur = statut</span></h3>
      <ul>
        {#each NEST_STATUSES as code (code)}
          <li>
            <NestMark status={code} />
            {NEST_STATUS_NAMES[code]}
          </li>
        {/each}
      </ul>
    </section>
  {/if}
  <section aria-labelledby="lg-other">
    <h3 id="lg-other">Autres</h3>
    <ul>
      <li>
        <svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true">
          <defs>
            <pattern id="lg-hatch" width="5" height="5" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">
              <line x1="0" y1="0" x2="0" y2="5" stroke="var(--text-muted)" stroke-width="1.4" />
            </pattern>
          </defs>
          <rect x="1.5" y="1.5" width="13" height="13" fill="url(#lg-hatch)" stroke="var(--text-muted)" stroke-width="1.2" stroke-dasharray="3 2" />
        </svg>
        Position floutée (maille de {gridKm} km, nombre d’éléments)
      </li>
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
          Densité (faible à forte)
        </li>
      {/if}
    </ul>
  </section>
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
