<script lang="ts">
  import MonitorIcon from '@lucide/svelte/icons/monitor';
  import Button from '../../../lib/ui/Button.svelte';
  import { TID } from '../testids';

  let { oncontinue }: { oncontinue: () => void } = $props();
</script>

<section class="gate" data-testid={TID.gate.narrow}>
  <MonitorIcon size={24} strokeWidth={1.75} aria-hidden="true" />
  <h1 tabindex="-1">Écran trop étroit</h1>
  <p class="muted">Cette vue est faite pour un ordinateur. Les applications mobiles servent le terrain.</p>
  <Button onclick={oncontinue} testid={TID.gate.narrowContinue}>Continuer quand même</Button>
</section>

<style>
  .gate {
    display: grid;
    justify-items: start;
    gap: var(--space-3);
    padding: var(--space-8) var(--space-4);
    color: var(--text);
  }
  .gate :global(svg) {
    color: var(--text-muted);
  }
  h1 {
    font: var(--title-md);
  }
</style>
