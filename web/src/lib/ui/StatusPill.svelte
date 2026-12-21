<script lang="ts">
  import brand from '../../styles/brand.json';

  type Palette = { fill: string; stroke: string; glyph: string };

  const LABELS: Record<string, string> = {
    suspected: 'Nid supposé',
    located: 'Nid localisé',
    marked: 'Jalonné',
    protected: 'Protégé',
    fledged: 'Jeunes à l’envol',
    fledged_cleared: 'Envol, enclos retiré',
    failed_protected: 'Protégé en échec',
    failed: 'Nid en échec',
  };

  const DARK: Record<string, Palette> = {
    suspected: { fill: '#16252E', stroke: '#A9BAC4', glyph: '#A9BAC4' },
    located: { fill: '#F2B632', stroke: '#F3EEDC', glyph: '#0F1A21' },
    marked: { fill: '#E8B04B', stroke: '#E8B04B', glyph: '#0F1A21' },
    protected: { fill: '#6FCFA6', stroke: '#6FCFA6', glyph: '#0F1A21' },
    fledged: { fill: '#5FB3CE', stroke: '#5FB3CE', glyph: '#0F1A21' },
    fledged_cleared: { fill: '#5FB3CE', stroke: '#5FB3CE', glyph: '#0F1A21' },
    failed_protected: { fill: '#E39A8E', stroke: '#E39A8E', glyph: '#0F1A21' },
    failed: { fill: '#E39A8E', stroke: '#E39A8E', glyph: '#0F1A21' },
  };

  let {
    code,
    label,
    testid,
  }: {
    code: string;
    label?: string;
    testid?: string;
  } = $props();

  const light = $derived((brand.nestStatus as Record<string, Palette & { shape: string }>)[code] ?? brand.nestStatus.suspected);
  const dark = $derived(DARK[code] ?? DARK.suspected!);
  const shape = $derived(light.shape);
  const text = $derived(label ?? LABELS[code] ?? code);
  const hollow = $derived(shape.startsWith('hollow'));
  const struck = $derived(shape === 'struck' || shape === 'hollow-struck');
</script>

<span
  class="status"
  style:--fill-l={light.fill}
  style:--stroke-l={light.stroke}
  style:--glyph-l={light.glyph}
  style:--fill-d={dark.fill}
  style:--stroke-d={dark.stroke}
  style:--glyph-d={dark.glyph}
  data-testid={testid}
>
  <svg viewBox="0 0 14 14" width="14" height="14" aria-hidden="true" class={['mark', { hollow }]}>
    <path
      d="M7 1.5 12.5 7 7 12.5 1.5 7Z"
      class="diamond"
      stroke-dasharray={shape === 'hollow-dashed' ? '2 1.6' : undefined}
      stroke-width={shape === 'hollow' || shape === 'hollow-struck' ? 2 : 1.25}
    />
    {#if shape === 'filled-dot'}<circle cx="7" cy="7" r="1.6" class="glyph-fill" />{/if}
    {#if struck}<path d="M3 11 11 3" class="glyph-line" />{/if}
  </svg>
  <span class="text">{text}</span>
</span>

<style>
  .status {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    min-width: 0;
    font: var(--text-sm);
    color: var(--text);
    white-space: nowrap;
    --fill: var(--fill-l);
    --stroke: var(--stroke-l);
    --glyph: var(--glyph-l);
  }
  .mark {
    flex: none;
  }
  .diamond {
    fill: var(--fill);
    stroke: var(--stroke);
    stroke-linejoin: round;
  }
  .hollow .diamond {
    fill: none;
  }
  .glyph-fill {
    fill: var(--glyph);
  }
  .glyph-line {
    stroke: var(--glyph);
    stroke-width: 1.6;
    stroke-linecap: round;
  }
  .hollow .glyph-line {
    stroke: var(--stroke);
  }
  :global([data-theme='dark']) .status {
    --fill: var(--fill-d);
    --stroke: var(--stroke-d);
    --glyph: var(--glyph-d);
  }
  .text {
    overflow: hidden;
    text-overflow: ellipsis;
  }
</style>
