<script lang="ts">
  import { resolvedTheme } from '../../app/prefs.svelte';
  import { BADGE, CHIP, DOT, GLYPH_ORIGIN, GLYPH_SCALE, MARKER_BOX, STRIKE, marker } from './pictos';

  let { kind, code, size = 30 }: { kind: 'observation' | 'nest'; code: string; size?: number } = $props();

  const m = $derived(marker(kind, code, resolvedTheme()));
  const o = BADGE.c - BADGE.side / 2;
</script>

<svg width={size} height={size} viewBox="0 0 {MARKER_BOX} {MARKER_BOX}" aria-hidden="true" class="mark">
  {#if m.badge === 'circle'}
    <circle cx={BADGE.c} cy={BADGE.c} r={BADGE.r + 1.6} fill={m.halo} />
    <circle cx={BADGE.c} cy={BADGE.c} r={BADGE.r} fill={m.fill} />
  {:else}
    <rect x={o - 1.6} y={o - 1.6} width={BADGE.side + 3.2} height={BADGE.side + 3.2} rx={BADGE.radius + 1.6} fill={m.halo} />
    <rect
      x={o}
      y={o}
      width={BADGE.side}
      height={BADGE.side}
      rx={BADGE.radius}
      fill={m.fill}
      stroke={m.strokeWidth ? m.stroke : undefined}
      stroke-width={m.strokeWidth || undefined}
      stroke-dasharray={m.dash?.join(' ')}
    />
  {/if}
  <g transform="translate({GLYPH_ORIGIN} {GLYPH_ORIGIN}) scale({GLYPH_SCALE})">
    {#each m.shapes.solid as d (d)}<path {d} fill={m.glyph} />{/each}
    {#each m.shapes.cuts as cut (cut.d)}
      {#if cut.w}
        <path d={cut.d} fill="none" stroke={m.cut} stroke-width={cut.w} stroke-linecap="round" />
      {:else}
        <path d={cut.d} fill={m.cut} />
      {/if}
    {/each}
  </g>
  {#if m.strike}<path d={STRIKE} stroke={m.strike} stroke-width="2.4" stroke-linecap="round" fill="none" />{/if}
  {#if m.dot}<circle cx={DOT.x} cy={DOT.y} r={DOT.r} fill={m.dot} />{/if}
  {#if m.letter}
    <circle cx={CHIP.x} cy={CHIP.y} r={CHIP.r} fill={m.halo} stroke={m.letter.color} stroke-width="1.2" />
    <text x={CHIP.x} y={CHIP.y + 0.4} text-anchor="middle" dominant-baseline="central" font-family="IBM Plex Sans Variable, system-ui, sans-serif" font-size="9" font-weight="700" fill={m.letter.color}>{m.letter.text}</text>
  {/if}
</svg>

<style>
  .mark {
    flex: none;
  }
</style>
