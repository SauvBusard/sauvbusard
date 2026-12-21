<script lang="ts">
  import * as Plot from '@observablehq/plot';
  import { exportSvgPng } from '../../../lib/export/download';

  interface Props {
    options: Plot.PlotOptions | null;
    testid: string;
    title: string;
    filename: string;
    empty?: string;
    exportable?: boolean;
    exportTestid?: string;
  }

  let { options, testid, title, filename, empty = 'Aucune donnée pour ces filtres.', exportable = true, exportTestid }: Props = $props();

  let host: HTMLDivElement | undefined = $state();
  let width = $state(640);

  const baseStyle = { background: '#ffffff', color: '#1f2933', fontSize: '12px', fontFamily: 'system-ui, sans-serif', overflow: 'visible' };

  $effect(() => {
    if (!host) return;
    if (!options) {
      host.replaceChildren();
      return;
    }
    const chart = Plot.plot({ width: Math.max(320, width), style: baseStyle, ...options });
    host.replaceChildren(chart);
    return () => chart.remove();
  });

  function svg(): SVGSVGElement | null {
    return host?.querySelector('svg') ?? null;
  }
</script>

<section class="card" aria-label={title}>
  <div class="head">
    <h2>{title}</h2>
    {#if exportable}
      <button type="button" disabled={!options} data-testid={exportTestid ?? `${testid}.export_png`} onclick={() => exportSvgPng(svg(), `${filename}.png`)}>
        Exporter PNG
      </button>
    {/if}
  </div>
  <div class="plot" bind:clientWidth={width} data-testid={testid}>
    <div bind:this={host}></div>
    {#if !options}
      <p class="muted">{empty}</p>
    {/if}
  </div>
</section>

<style>
  .head {
    display: flex;
    justify-content: space-between;
    align-items: center;
    gap: 1rem;
  }
  .plot {
    overflow-x: auto;
  }
</style>
