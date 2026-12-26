<script lang="ts">
  import { resolvedTheme } from '../../app/prefs.svelte';
  import { BIRD_OUTLINE, BIRD_SHADOW_DY, BIRD_TRANSFORM, CHIP, CHIP_TEXT, CUP_SHADOW, CUP_TRANSFORM, CUP_WEAVE, CUP_WHITE, EGG_ICON, MARKER_BOX, NEST_PATHS, marker } from './pictos';

  let { kind, code, species, size = 30 }: { kind: 'observation' | 'nest'; code: string; species?: string; size?: number } = $props();

  const m = $derived(marker(kind, code, resolvedTheme(), species));
  const t = CUP_TRANSFORM;
  const b = BIRD_TRANSFORM;
</script>

<svg width={size} height={size} viewBox="0 0 {MARKER_BOX} {MARKER_BOX}" aria-hidden="true" class="mark">
  {#if m.egg}
    <g transform="translate({t.x} {t.y}) scale({t.scale})" stroke-linecap="round" stroke-linejoin="round" fill="none">
      <path d={NEST_PATHS.cup} transform="translate(0 1.5)" stroke={CUP_SHADOW} stroke-width="3.2" />
      <path d={NEST_PATHS.egg} stroke={CUP_WHITE} stroke-width="3.2" />
      <path d={NEST_PATHS.cup} stroke={CUP_WHITE} stroke-width="3.2" />
      <path d={NEST_PATHS.twigs} stroke={CUP_WHITE} stroke-width="4.6" />
      <path d={NEST_PATHS.egg} fill={m.egg.fill} stroke={m.egg.stroke} stroke-width="1.2" stroke-dasharray={m.egg.dash?.join(' ')} />
      <path d={m.egg.icon} fill={m.egg.glyph} transform="translate({EGG_ICON.x} {EGG_ICON.y}) scale({EGG_ICON.scale})" />
      <path d={NEST_PATHS.twigs} stroke={m.color} stroke-width="1.8" />
      <path d={NEST_PATHS.cup} fill={m.color} />
      <path d={NEST_PATHS.weave} stroke={CUP_WEAVE} stroke-width="1.1" />
    </g>
  {:else if m.bird}
    <g transform="translate({b.x} {b.y}) scale({b.scale})" stroke-linejoin="round">
      <path d={m.bird} fill={CUP_SHADOW} stroke={CUP_SHADOW} stroke-width={BIRD_OUTLINE} transform="translate(0 {BIRD_SHADOW_DY})" />
      <path d={m.bird} fill={CUP_WHITE} stroke={CUP_WHITE} stroke-width={BIRD_OUTLINE} />
      <path d={m.bird} fill={m.color} />
    </g>
  {/if}
  <circle cx={CHIP.x} cy={CHIP.y} r={CHIP.r} fill={m.letter.fill} stroke={CUP_WHITE} stroke-width="1.2" />
  <text x={CHIP.x} y={CHIP.y + 0.4} text-anchor="middle" dominant-baseline="central" font-family="IBM Plex Sans Variable, system-ui, sans-serif" font-size="9" font-weight="800" fill={CHIP_TEXT}>{m.letter.text}</text>
</svg>

<style>
  .mark {
    flex: none;
  }
</style>
