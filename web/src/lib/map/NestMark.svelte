<script lang="ts">
  import { resolvedTheme } from '../../app/prefs.svelte';
  import { nestPaint } from './palette';

  let { status, size = 16 }: { status: string; size?: number } = $props();

  const p = $derived(nestPaint(status, resolvedTheme()));
  const hollow = $derived(p.shape.startsWith('hollow'));
  const struck = $derived(p.shape === 'struck' || p.shape === 'hollow-struck');
</script>

<svg width={size} height={size} viewBox="0 0 16 16" aria-hidden="true" class="mark">
  <rect
    x="2.5"
    y="2.5"
    width="11"
    height="11"
    rx="3"
    fill={hollow ? (p.shape === 'hollow-dashed' ? 'var(--surface)' : 'none') : p.fill}
    stroke={p.stroke}
    stroke-width={p.shape === 'hollow' || p.shape === 'hollow-struck' ? 2 : 1.4}
    stroke-dasharray={p.shape === 'hollow-dashed' ? '2.4 1.8' : undefined}
  />
  {#if p.shape === 'filled-dot'}<circle cx="8" cy="8" r="1.7" fill={p.glyph} />{/if}
  {#if struck}<path d="M5 11 11 5" stroke={hollow ? p.stroke : p.glyph} stroke-width="1.6" stroke-linecap="round" />{/if}
</svg>

<style>
  .mark {
    flex: none;
  }
</style>
