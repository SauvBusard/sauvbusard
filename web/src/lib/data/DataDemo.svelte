<script lang="ts">
  import Button from '../ui/Button.svelte';
  import { toast } from '../ui/toasts.svelte';
  import ConflictDialog from './ConflictDialog.svelte';
  import { dataState, reportStale, undoLast } from './index.svelte';

  let count = $state(5);
  let log = $state<string[]>([]);

  function conflict() {
    reportStale({
      title: 'Effectif modifié',
      mine: { count, remarks: 'Mâle posé sur la parcelle', protection_methods: ['CGT', 'SA'] },
      updatedBy: 'obs_camille',
      record: { updated_at: '2026-12-21T10:12:00.000Z', count: 7, remarks: 'Femelle observée', protection_methods: ['CGT'] },
      labels: { count: 'Effectif', remarks: 'Remarques', protection_methods: 'Protections' },
      keepMine: async (version) => void log.push(`réécriture avec ${version}`),
    });
  }

  function edit() {
    const previous = count;
    count += 1;
    toast(`Effectif ${previous} → ${count}`, {
      undo: () => {
        count = previous;
      },
    });
  }
</script>

<section class="demo" data-testid="data.demo">
  <h2>Couche de données</h2>
  <p>Effectif : <strong data-testid="data.demo.count">{count}</strong> · annulations disponibles : {dataState.undo.length} · conflits : {dataState.conflicts.length}</p>
  <div class="row">
    <Button onclick={edit} testid="data.demo.edit">Modifier (toast avec Annuler)</Button>
    <Button onclick={conflict} testid="data.demo.conflict">Simuler un conflit 412</Button>
    <Button variant="quiet" onclick={() => void undoLast()} testid="data.demo.undo">Ctrl+Z</Button>
  </div>
  <ul>{#each log as line}<li>{line}</li>{/each}</ul>
  <ConflictDialog />
</section>

<style>
  .demo {
    display: grid;
    gap: var(--space-3);
    padding: var(--space-4);
  }
  .row {
    display: flex;
    gap: var(--space-2);
  }
</style>
