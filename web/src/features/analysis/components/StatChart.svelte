<script lang="ts">
  import * as Plot from '@observablehq/plot';
  import ChartCard from '../../../lib/ui/ChartCard.svelte';
  import Skeleton from '../../../lib/ui/Skeleton.svelte';
  import Banner from '../../../lib/ui/Banner.svelte';
  import Button from '../../../lib/ui/Button.svelte';
  import NumberField from '../../../lib/ui/NumberField.svelte';
  import { toCsv } from '../../../lib/export/csv';
  import { downloadText } from '../../../lib/export/download';
  import { exportFileName, objectOf, scopeOf } from '../../../lib/export/filename';
  import type { ChartSpec } from '../../../lib/opendata/charts';
  import { exportChartPng } from '../../../lib/opendata/exportPng';
  import { exportNotice } from '../../../lib/opendata/notice';
  import { palette } from '../../../lib/opendata/plot.svelte';
  import { snapshot } from '../../../lib/opendata/snapshot.svelte';
  import StatTable from './StatTable.svelte';

  interface Hit {
    label: string;
    key: string;
    testid: string;
    name: string;
  }

  interface Brush {
    selected: [number, number] | null;
    onbrush: (range: [number, number] | null) => void;
  }

  let {
    spec,
    testid,
    filename,
    loading = false,
    error = '',
    view = $bindable('chart'),
    hits,
    selectedKey = null,
    onhit,
    brush,
    emptyText,
    badge,
  }: {
    spec: ChartSpec | null;
    testid: string;
    filename: string;
    loading?: boolean;
    error?: string;
    view?: 'chart' | 'table';
    hits?: Hit[];
    selectedKey?: string | null;
    onhit?: (key: string) => void;
    brush?: Brush;
    emptyText?: string;
    badge?: string;
  } = $props();

  let host = $state<HTMLDivElement>();
  let width = $state(600);
  let overlay = $state<{ rows: { top: number; height: number; hit: Hit }[]; area: { left: number; top: number; width: number; height: number } | null; scaleX: ((px: number) => number) | null; domain: [number, number] }>({
    rows: [],
    area: null,
    scaleX: null,
    domain: [0, 1],
  });
  let drag = $state<{ from: number; to: number } | null>(null);
  let weekFrom = $state<number | null>(null);
  let weekTo = $state<number | null>(null);

  $effect(() => {
    weekFrom = brush?.selected?.[0] ?? null;
    weekTo = brush?.selected?.[1] ?? null;
  });

  const weekMin = $derived(Math.ceil(overlay.domain[0]!));
  const weekMax = $derived(Math.floor(overlay.domain[1]!));

  function commitWeeks(force = false) {
    if (!brush) return;
    if (!force && (weekFrom === null || weekTo === null)) return;
    const a = weekFrom ?? weekTo;
    const b = weekTo ?? weekFrom;
    if (a === null || b === null || !Number.isFinite(a) || !Number.isFinite(b)) return;
    const lo = Math.min(Math.max(Math.round(Math.min(a, b)), weekMin), weekMax);
    const hi = Math.min(Math.max(Math.round(Math.max(a, b)), weekMin), weekMax);
    weekFrom = lo;
    weekTo = hi;
    if (brush.selected?.[0] !== lo || brush.selected?.[1] !== hi) brush.onbrush([lo, hi]);
  }

  const noRows = $derived(spec === null || spec.rows.length === 0);
  const empty = $derived(!loading && noRows);
  const pending = $derived(loading && noRows);
  const pal = $derived(palette());

  $effect(() => {
    if (!host || !spec || view !== 'chart' || width < 120) return;
    const chart = Plot.plot(spec.options(pal, Math.floor(width))) as SVGSVGElement | HTMLElement;
    host.replaceChildren(chart);
    const m = spec.margins;
    const rows: { top: number; height: number; hit: Hit }[] = [];
    const y = (chart as unknown as { scale(name: string): { domain: string[]; step?: number; bandwidth?: number; apply(v: unknown): number } | undefined }).scale('y');
    if (hits && y?.step) {
      for (const hit of hits) {
        if (!y.domain.includes(hit.label)) continue;
        const start = y.apply(hit.label);
        rows.push({ top: start - (y.step - (y.bandwidth ?? 0)) / 2, height: y.step, hit });
      }
    }
    const x = (chart as unknown as { scale(name: string): { domain: number[]; invert?: (v: number) => number } | undefined }).scale('x');
    let scaleX: ((px: number) => number) | null = null;
    let domain: [number, number] = [0, 1];
    if (brush && x?.invert) {
      const inv = x.invert;
      scaleX = (px) => inv(px);
      domain = [x.domain[0]!, x.domain[x.domain.length - 1]!];
    }
    overlay = {
      rows,
      area: brush ? { left: m.left, top: m.top, width: Math.floor(width) - m.left - m.right, height: spec.height - m.top - m.bottom } : null,
      scaleX,
      domain,
    };
    return () => chart.remove();
  });

  function weekAt(event: PointerEvent & { currentTarget: HTMLElement }): number {
    const box = event.currentTarget.getBoundingClientRect();
    const px = event.clientX - box.left + (overlay.area?.left ?? 0);
    const w = Math.round(overlay.scaleX?.(px) ?? 0);
    return Math.min(Math.max(w, Math.ceil(overlay.domain[0]!)), Math.floor(overlay.domain[1]!));
  }

  function down(event: PointerEvent & { currentTarget: HTMLElement }) {
    event.currentTarget.setPointerCapture(event.pointerId);
    const w = weekAt(event);
    drag = { from: w, to: w };
  }
  function move(event: PointerEvent & { currentTarget: HTMLElement }) {
    if (drag) drag = { ...drag, to: weekAt(event) };
  }
  function up() {
    if (!drag || !brush) return;
    const a = Math.min(drag.from, drag.to);
    const b = Math.max(drag.from, drag.to);
    const same = brush.selected && brush.selected[0] === a && brush.selected[1] === b;
    brush.onbrush(same ? null : [a, b]);
    drag = null;
  }
  function cancelDrag() {
    drag = null;
  }

  const previewStyle = $derived.by(() => {
    if (!drag || !overlay.area || !overlay.scaleX) return null;
    const a = Math.min(drag.from, drag.to);
    const b = Math.max(drag.from, drag.to);
    const [d0, d1] = overlay.domain;
    const span = d1 - d0;
    const left = ((a - 0.5 - d0) / span) * overlay.area.width;
    const right = ((b + 0.5 - d0) / span) * overlay.area.width;
    return `left:${Math.max(0, left)}px;width:${Math.max(4, right - left)}px`;
  });

  function exportPng() {
    if (!spec) return;
    exportNotice();
    void exportChartPng(spec, snapshot.manifest?.generated_at ?? null, exportFileName(objectOf(filename), scopeOf(spec.subtitle), 'png'));
  }
  function exportCsv() {
    if (!spec) return;
    exportNotice();
    downloadText(toCsv(spec.columns, spec.rows), exportFileName(objectOf(filename), scopeOf(spec.subtitle), 'csv'));
  }
</script>

<ChartCard
  title={spec?.title ?? ''}
  subtitle={spec?.subtitle}
  bind:view
  {empty}
  busy={loading}
  insufficient={spec?.insufficient ?? false}
  {badge}
  emptyText={emptyText ?? 'Aucune donnée ne correspond aux filtres choisis.'}
  onexportpng={spec ? exportPng : undefined}
  onexportcsv={spec ? exportCsv : undefined}
  {testid}
>
  {#snippet chart()}
    <div class="wrap" bind:clientWidth={width} data-testid={`${testid}.plot`}>
      {#if error}
        <Banner tone="error">{error}</Banner>
      {/if}
      {#if (loading && !spec) || pending}
        <Skeleton variant="block" height="220px" />
      {:else if spec}
        <p class="sr-only">{spec.summary}</p>
        <div class="plot" bind:this={host} aria-hidden={hits || brush ? undefined : 'true'} style:min-height={`${spec.height}px`}></div>
        {#if overlay.rows.length}
          <div class="hits">
            {#each overlay.rows as row (row.hit.key)}
              <button
                type="button"
                class={['hit', { on: selectedKey === row.hit.key }]}
                style:top={`${row.top}px`}
                style:height={`${row.height}px`}
                aria-pressed={selectedKey === row.hit.key}
                aria-label={`Filtrer sur ${row.hit.name}`}
                data-testid={row.hit.testid}
                onclick={() => onhit?.(row.hit.key)}
              ></button>
            {/each}
          </div>
        {/if}
        {#if overlay.area}
          <!-- svelte-ignore a11y_no_static_element_interactions -->
          <div
            class="brush"
            style:left={`${overlay.area.left}px`}
            style:top={`${overlay.area.top}px`}
            style:width={`${overlay.area.width}px`}
            style:height={`${overlay.area.height}px`}
            onpointerdown={down}
            onpointermove={move}
            onpointerup={up}
            onpointercancel={cancelDrag}
            data-testid={`${testid}.brush`}
          >
            {#if previewStyle}<div class="preview" style={previewStyle}></div>{/if}
          </div>
        {/if}
      {/if}
      {#if brush && spec && !pending}
        <form class="weeks" onsubmit={(e) => (e.preventDefault(), commitWeeks(true))} aria-label="Sélection de semaines">
          <NumberField label="Semaine de" bind:value={weekFrom} min={weekMin} max={weekMax} step={1} onchange={() => commitWeeks()} testid={`${testid}.week_from`} />
          <NumberField label="à" bind:value={weekTo} min={weekMin} max={weekMax} step={1} onchange={() => commitWeeks()} testid={`${testid}.week_to`} />
          <Button size="sm" variant="quiet" type="button" disabled={!brush.selected} onclick={() => brush.onbrush(null)} testid={`${testid}.week_clear`}>Effacer la sélection</Button>
        </form>
      {/if}
    </div>
  {/snippet}
  {#snippet table()}
    {#if pending}
      <Skeleton variant="block" height="220px" />
    {:else if spec}
      <StatTable columns={spec.columns} rows={spec.rows} testid={`${testid}.table`} caption={spec.title} maxHeight="360px" />
    {/if}
  {/snippet}
</ChartCard>

<style>
  .wrap {
    position: relative;
    min-width: 0;
  }
  .plot {
    position: relative;
  }
  .hits {
    position: absolute;
    inset: 0;
    pointer-events: none;
  }
  .hit {
    position: absolute;
    left: 0;
    right: 0;
    padding: 0;
    border: 0;
    background: transparent;
    pointer-events: auto;
    cursor: pointer;
  }
  .hit:hover {
    background: var(--hover);
  }
  .hit.on {
    background: color-mix(in srgb, var(--primary) 10%, transparent);
    box-shadow: inset 2px 0 0 var(--primary);
  }
  .hit:focus-visible {
    outline-offset: -2px;
  }
  .weeks {
    display: flex;
    align-items: end;
    gap: var(--space-3);
    margin-top: var(--space-2);
  }
  .weeks :global(.field) {
    width: 104px;
  }
  .brush {
    position: absolute;
    cursor: crosshair;
    touch-action: none;
  }
  .preview {
    position: absolute;
    top: 0;
    bottom: 0;
    background: color-mix(in srgb, var(--primary) 18%, transparent);
    border-inline: 1px solid var(--primary);
    pointer-events: none;
  }
</style>
