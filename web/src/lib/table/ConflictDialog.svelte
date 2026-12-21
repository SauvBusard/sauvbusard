<script lang="ts">
  import { SHELL } from '../../app/testids';
  import Button from '../ui/Button.svelte';
  import Dialog from '../ui/Dialog.svelte';

  let {
    open = $bindable(false),
    rows,
    who,
    at,
    busy = false,
    onkeep,
    ontake,
  }: {
    open?: boolean;
    rows: { label: string; mine: string; theirs: string }[];
    who?: string | null;
    at?: string | null;
    busy?: boolean;
    onkeep: () => void | Promise<void>;
    ontake: () => void | Promise<void>;
  } = $props();

  const sentence = $derived(`Cette fiche a été modifiée sur un autre appareil${at ? ` à ${at}` : ''}${who ? ` par ${who}` : ''}.`);
</script>

<Dialog bind:open title="Modification concurrente" description={sentence} width={560} {busy} testid={SHELL.conflictDialog}>
  <table>
    <thead>
      <tr><th scope="col">Champ</th><th scope="col">Ma valeur</th><th scope="col">Valeur actuelle</th></tr>
    </thead>
    <tbody>
      {#each rows as row (row.label)}
        <tr><th scope="row">{row.label}</th><td>{row.mine}</td><td>{row.theirs}</td></tr>
      {/each}
    </tbody>
  </table>
  {#snippet footer()}
    <Button variant="secondary" disabled={busy} onclick={() => ontake()} testid={SHELL.conflictTakeTheirs}>Prendre l’actuelle</Button>
    <Button variant="primary" loading={busy} onclick={() => onkeep()} testid={SHELL.conflictKeepMine}>Garder la mienne</Button>
  {/snippet}
</Dialog>

<style>
  table {
    width: 100%;
    border-collapse: collapse;
    font: var(--text-sm);
  }
  th,
  td {
    text-align: left;
    padding: var(--space-1) var(--space-2);
    border-bottom: 1px solid var(--border);
  }
  thead th {
    color: var(--text-muted);
    font-weight: 500;
  }
  tbody th {
    font-weight: 500;
  }
</style>
