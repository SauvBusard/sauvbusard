<script lang="ts">
  import MarkerIcon from '../map/MarkerIcon.svelte';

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

  let {
    code,
    species,
    label,
    testid,
  }: {
    code: string;
    species?: string;
    label?: string;
    testid?: string;
  } = $props();

  const text = $derived(label ?? LABELS[code] ?? code);
</script>

<span class="status" data-testid={testid}>
  <MarkerIcon kind="nest" {code} {species} size={24} />
  <span class="text">{text}</span>
</span>

<style>
  .status {
    display: inline-flex;
    align-items: center;
    gap: 6px;
    min-width: 0;
    font: inherit;
    color: var(--text);
    white-space: nowrap;
  }
  .text {
    overflow: hidden;
    text-overflow: ellipsis;
  }
</style>
