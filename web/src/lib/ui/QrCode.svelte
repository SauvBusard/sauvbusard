<script lang="ts">
  import { encode } from 'uqr';

  let {
    value,
    size = 160,
    label,
    testid,
  }: {
    value: string;
    size?: number;
    label: string;
    testid?: string;
  } = $props();

  const QUIET = 4;

  const matrix = $derived(encode(value, { border: 0 }).data);
  const dimension = $derived(matrix.length + QUIET * 2);
  const path = $derived.by(() => {
    let d = '';
    matrix.forEach((row, y) => {
      let x = 0;
      while (x < row.length) {
        if (!row[x]) {
          x++;
          continue;
        }
        let run = 0;
        while (row[x + run]) run++;
        d += `M${x + QUIET} ${y + QUIET}h${run}v1h-${run}z`;
        x += run;
      }
    });
    return d;
  });
</script>

<svg
  class="qr"
  width={size}
  height={size}
  viewBox="0 0 {dimension} {dimension}"
  shape-rendering="crispEdges"
  role="img"
  aria-label={label}
  data-testid={testid}
>
  <rect width={dimension} height={dimension} fill="#ffffff" />
  <path d={path} fill="#000000" />
</svg>

<style>
  .qr {
    display: block;
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
  }
</style>
