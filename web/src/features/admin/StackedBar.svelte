<script lang="ts">
  import { formatBytes, formatPercent } from '../../lib/ui/format';

  let {
    segments,
    cap,
    label,
    testid,
  }: {
    segments: { label: string; bytes: number }[];
    cap: number | null;
    label: string;
    testid?: string;
  } = $props();

  const used = $derived(segments.reduce((s, x) => s + x.bytes, 0));
  const scale = $derived(cap && cap > 0 ? Math.max(cap, used) : used || 1);
  const tones = ['var(--primary-fill)', 'var(--info)', 'var(--accent)', 'var(--warning)', 'var(--text-muted)'];
</script>

<div class="wrap" data-testid={testid}>
  <div class="bar" role="img" aria-label="{label} : {formatBytes(used)}{cap ? ` sur ${formatBytes(cap)}` : ''}">
    {#each segments as s, i (s.label)}
      {#if s.bytes > 0}<span style:width="{(s.bytes / scale) * 100}%" style:background={tones[i % tones.length]}></span>{/if}
    {/each}
  </div>
  <ul class="legend">
    {#each segments as s, i (s.label)}
      <li><i style:background={tones[i % tones.length]}></i>{s.label} <b class="tnum">{formatBytes(s.bytes)}</b>{#if used}<span class="muted tnum pct">{formatPercent(s.bytes / used)}</span>{/if}</li>
    {/each}
  </ul>
  {#if cap}<p class="muted cap tnum">{formatPercent(used / cap, 1)} du plafond de {formatBytes(cap)}</p>{/if}
</div>

<style>
  .wrap {
    display: grid;
    gap: var(--space-2);
  }
  .bar {
    display: flex;
    height: 14px;
    border: 1px solid var(--control-border);
    border-radius: 2px;
    background: var(--surface-muted);
    overflow: hidden;
  }
  .bar span {
    height: 100%;
    border-right: 1px solid var(--surface);
  }
  .legend {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-1) var(--space-4);
    list-style: none;
    margin: 0;
    padding: 0;
    font: var(--text-sm);
  }
  .legend i {
    display: inline-block;
    width: 8px;
    height: 8px;
    margin-right: 6px;
    border-radius: 1px;
  }
  .pct {
    margin-left: 6px;
  }
  .cap {
    font: var(--text-sm);
  }
</style>
