<script lang="ts" module>
  export interface MapShape {
    code: string;
    d: string;
    cx: number;
    cy: number;
    fill: string | null;
    hatched: boolean;
    focus: boolean;
    interactive: boolean;
    label: string;
    title: string;
  }
  export interface MapCell {
    x: number;
    y: number;
    w: number;
    h: number;
    fill: string;
    title: string;
  }
  export interface MapDot {
    x: number;
    y: number;
    fill: string;
  }
</script>

<script lang="ts">
  import type { Palette } from '../../../lib/opendata/plot.svelte';

  let {
    shapes,
    outlines = [],
    cells = [],
    dots = [],
    p,
    width,
    height,
    selected = null,
    onpick,
    title,
    description,
  }: {
    shapes: MapShape[];
    outlines?: MapShape[];
    cells?: MapCell[];
    dots?: MapDot[];
    p: Palette;
    width: number;
    height: number;
    selected?: string | null;
    onpick?: (code: string) => void;
    title: string;
    description: string;
  } = $props();

  const uid = $props.id();
  const sea = $derived(p.dark ? '#102029' : '#EEF3F6');
  const land = $derived(p.dark ? '#1D2F3A' : '#F6F1E1');
  const line = $derived(p.dark ? '#4B6475' : '#B9AE88');
</script>

<svg viewBox="0 0 {width} {height}" {width} {height} role="img" aria-labelledby="{uid}-t {uid}-d" xmlns="http://www.w3.org/2000/svg">
  <title id="{uid}-t">{title}</title>
  <desc id="{uid}-d">{description}</desc>
  <defs>
    <pattern id="{uid}-hatch" patternUnits="userSpaceOnUse" width="7" height="7" patternTransform="rotate(45)">
      <rect width="7" height="7" fill={land} />
      <line x1="0" y1="0" x2="0" y2="7" stroke={p.weak} stroke-width="1.6" />
    </pattern>
  </defs>
  <rect width={width} height={height} fill={sea} />
  <g stroke={line} stroke-width="0.8" stroke-linejoin="round">
    {#each outlines as s (s.code)}
      <path d={s.d} fill={land} />
    {/each}
  </g>
  <g stroke={line} stroke-width="0.8" stroke-linejoin="round">
    {#each shapes as s (s.code)}
      {#if s.interactive}
        <path
          d={s.d}
          fill={s.hatched ? `url(#${uid}-hatch)` : (s.fill ?? land)}
          stroke={selected === s.code ? p.text : s.focus ? p.muted : line}
          stroke-width={selected === s.code ? 2.2 : s.focus ? 1.2 : 0.8}
          role="button"
          tabindex="0"
          aria-pressed={selected === s.code}
          aria-label={s.title}
          style="cursor:pointer"
          data-code={s.code}
          data-testid={`analysis.map.shape.${s.code}`}
          onclick={() => onpick?.(s.code)}
          onkeydown={(e) => {
            if (e.key === 'Enter' || e.key === ' ') {
              e.preventDefault();
              onpick?.(s.code);
            }
          }}
        >
          <title>{s.title}</title>
        </path>
      {:else}
        <path d={s.d} fill={s.hatched ? `url(#${uid}-hatch)` : (s.fill ?? land)} stroke={s.focus ? p.muted : line} stroke-width={s.focus ? 1.2 : 0.8} data-code={s.code}>
          <title>{s.title}</title>
        </path>
      {/if}
    {/each}
  </g>
  <g stroke={p.text} stroke-opacity="0.45" stroke-width="0.6">
    {#each cells as c, i (i)}
      <rect x={c.x} y={c.y} width={c.w} height={c.h} fill={c.fill}><title>{c.title}</title></rect>
    {/each}
  </g>
  <g stroke={p.surface} stroke-width="1.5">
    {#each dots as d, i (i)}
      <circle cx={d.x} cy={d.y} r="4.5" fill={d.fill} />
    {/each}
  </g>
  <g font-family={p.font} font-size="11" font-weight="600" text-anchor="middle" dominant-baseline="middle" fill={p.text} stroke={p.dark ? '#16252E' : '#FFFFFF'} stroke-width="3" paint-order="stroke" pointer-events="none">
    {#each shapes.filter((s) => s.focus && s.label) as s (s.code)}
      <text x={s.cx} y={s.cy}>{s.label}</text>
    {/each}
  </g>
</svg>

<style>
  svg {
    display: block;
    width: 100%;
    height: auto;
    border-radius: var(--radius-control);
  }
  path[role='button']:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 0;
  }
</style>
