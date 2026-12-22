<script lang="ts">
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import Select from '../../lib/ui/Select.svelte';
  import { palette } from '../../lib/opendata/plot.svelte';
  import { CHART_KINDS, categories, chartOptions, colorRange, type ChartKind, type ChartSpec } from './chart';
  import { TID } from './testids';

  let {
    columns,
    rows,
    kind = $bindable('bar'),
    x = $bindable(''),
    y = $bindable(''),
    color = $bindable(''),
  }: { columns: string[]; rows: ChartSpec['rows']; kind?: ChartKind; x?: string; y?: string; color?: string } = $props();

  let host: HTMLDivElement | undefined = $state();
  let width = $state(720);
  let failed = $state('');
  let panelHeight = $state(0);
  let drawn = $state(false);

  const columnOptions = $derived(columns.map((c) => ({ value: c, label: c })));
  const legend = $derived.by(() => {
    const cats = categories({ kind, columns, rows, x, y, color });
    const range = colorRange(cats, palette());
    return cats.map((label, i) => ({ label, color: range[i]! }));
  });
  const colorOptions = $derived([{ value: '', label: 'Aucune' }, ...columnOptions]);

  $effect(() => {
    const spec: ChartSpec = { kind, columns, rows, x, y, color };
    const p = palette();
    const w = Math.max(320, width);
    const h = Math.max(240, Math.min(460, Math.round(panelHeight / 40) * 40 - 190 - (spec.color ? 28 : 0)));
    if (!host) return;
    let cancelled = false;
    import('@observablehq/plot')
      .then((Plot) => {
        if (cancelled || !host) return;
        const options = chartOptions(Plot, spec, p, w, h);
        host.replaceChildren();
        drawn = !!options;
        failed = '';
        if (!options) return;
        host.append(Plot.plot(options));
      })
      .catch((e: unknown) => {
        failed = e instanceof Error ? e.message : String(e);
      });
    return () => {
      cancelled = true;
    };
  });
</script>

<div class="panel" bind:clientHeight={panelHeight}>
  <div class="controls">
    <Select label="Type de graphe" bind:value={kind} options={CHART_KINDS} testid={TID.sql.chartType} />
    <Select label="Axe x" bind:value={x} options={columnOptions} testid={TID.sql.chartX} />
    <Select label="Axe y" bind:value={y} options={columnOptions} testid={TID.sql.chartY} disabled={kind === 'hist'} />
    <Select label="Couleur" bind:value={color} options={colorOptions} testid={TID.sql.chartColor} />
  </div>
  {#if legend.length}
    <ul class="legend" aria-label="Légende">
      {#each legend as item (item.label)}<li><span class="swatch" style:background={item.color}></span>{item.label || '(vide)'}</li>{/each}
    </ul>
  {/if}
  <div class="plot" bind:clientWidth={width} data-testid={TID.sql.chart} data-drawn={drawn}>
    <div bind:this={host}></div>
    {#if failed}
      <p class="error" role="alert">{failed}</p>
    {:else if !drawn}
      <EmptyState title="Graphe indisponible" text="Choisissez au moins une colonne pour l'axe x et une pour l'axe y." align="center" />
    {/if}
  </div>
</div>

<style>
  .panel {
    display: grid;
    gap: var(--space-4);
    padding: var(--space-4);
    overflow: auto;
    height: 100%;
    align-content: start;
  }
  .controls {
    display: grid;
    grid-template-columns: repeat(4, minmax(120px, 200px));
    gap: var(--space-3);
  }
  .legend {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-1) var(--space-4);
    margin: 0;
    padding: 0;
    list-style: none;
    font: var(--text-xs);
  }
  .legend li {
    display: flex;
    align-items: center;
    gap: var(--space-1);
  }
  .swatch {
    width: 10px;
    height: 10px;
    border-radius: 2px;
  }
  .plot {
    min-width: 0;
  }
  .error {
    color: var(--danger);
  }
</style>
