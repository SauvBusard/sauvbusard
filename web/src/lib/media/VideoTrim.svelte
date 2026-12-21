<script lang="ts">
  import { onMount } from 'svelte';
  import { UP } from './ids';
  import { filmstrip } from './video';
  import { clampStart, formatClock } from './videoPlan';

  let {
    file,
    duration,
    start = 0,
    max = 30,
    index,
    onstart,
  }: {
    file: File;
    duration: number;
    start?: number;
    max?: number;
    index: number;
    onstart: (start: number) => void;
  } = $props();

  let bar = $state<HTMLDivElement>();
  let strip = $state<HTMLCanvasElement>();
  let dragging = false;
  let grabOffset = 0;

  const length = $derived(Math.min(max, duration));
  const left = $derived((start / duration) * 100);
  const span = $derived((length / duration) * 100);
  const fixed = $derived(duration <= max);

  onMount(() => {
    const controller = new AbortController();
    const count = 10;
    void filmstrip(
      file,
      duration,
      count,
      96,
      (i, frame) => {
        if (!strip) return;
        const ctx = strip.getContext('2d')!;
        const cellW = strip.width / count;
        const scale = Math.max(cellW / frame.width, strip.height / frame.height);
        ctx.drawImage(frame, i * cellW + (cellW - frame.width * scale) / 2, (strip.height - frame.height * scale) / 2, frame.width * scale, frame.height * scale);
        frame.close();
      },
      controller.signal,
    );
    return () => controller.abort();
  });

  function timeAt(clientX: number): number {
    const box = bar!.getBoundingClientRect();
    return ((clientX - box.left) / box.width) * duration;
  }

  function down(event: PointerEvent) {
    if (fixed) return;
    dragging = true;
    const t = timeAt(event.clientX);
    const inside = t >= start && t <= start + length;
    grabOffset = inside ? t - start : length / 2;
    (event.currentTarget as HTMLElement).setPointerCapture(event.pointerId);
    onstart(clampStart(t - grabOffset, duration, length));
  }

  function move(event: PointerEvent) {
    if (dragging) onstart(clampStart(timeAt(event.clientX) - grabOffset, duration, length));
  }

  function up() {
    dragging = false;
  }

  function key(event: KeyboardEvent) {
    const step = event.shiftKey ? 5 : 1;
    if (event.key === 'ArrowLeft') onstart(clampStart(start - step, duration, length));
    else if (event.key === 'ArrowRight') onstart(clampStart(start + step, duration, length));
    else if (event.key === 'Home') onstart(0);
    else if (event.key === 'End') onstart(duration - length);
    else return;
    event.preventDefault();
  }
</script>

<div class="trim" data-testid={UP.video.trim}>
  <div
    class="bar"
    bind:this={bar}
    onpointerdown={down}
    onpointermove={move}
    onpointerup={up}
    onpointercancel={up}
    role="presentation"
  >
    <canvas bind:this={strip} width="480" height="40" aria-hidden="true"></canvas>
    <div class="dim" style:inset-inline-start="0" style:width="{left}%"></div>
    <div class="dim" style:inset-inline-end="0" style:width="{100 - left - span}%"></div>
    <div
      class="win"
      style:inset-inline-start="{left}%"
      style:width="{span}%"
      role="slider"
      tabindex={fixed ? -1 : 0}
      aria-label="Début de la séquence de {formatClock(length)}"
      aria-valuemin={0}
      aria-valuemax={Math.max(0, duration - length)}
      aria-valuenow={Math.round(start)}
      aria-valuetext="début {formatClock(start)}"
      data-testid={UP.video.start}
      data-start={start.toFixed(2)}
      onkeydown={key}
    ></div>
  </div>
  <p class="legend tnum">
    <span>Début <strong>{formatClock(start)}</strong></span>
    <span>Fin <strong>{formatClock(start + length)}</strong></span>
    <span class="total">{formatClock(length)} sur {formatClock(duration)}</span>
  </p>
</div>

<style>
  .trim {
    display: grid;
    gap: var(--space-1);
  }
  .bar {
    position: relative;
    height: 40px;
    border-radius: var(--radius-control);
    overflow: hidden;
    background: var(--surface-muted);
    touch-action: none;
    cursor: ew-resize;
  }
  canvas {
    position: absolute;
    inset: 0;
    width: 100%;
    height: 100%;
  }
  .dim {
    position: absolute;
    inset-block: 0;
    background: rgb(15 26 33 / 0.58);
    pointer-events: none;
  }
  .win {
    position: absolute;
    inset-block: 0;
    border: 2px solid var(--accent);
    border-radius: var(--radius-control);
    box-sizing: border-box;
    outline: none;
  }
  .win:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: 1px;
  }
  .legend {
    display: flex;
    gap: var(--space-4);
    margin: 0;
    color: var(--text-muted);
    font: var(--text-xs);
  }
  .total {
    margin-inline-start: auto;
  }
  strong {
    color: var(--text);
    font-weight: 600;
  }
</style>
