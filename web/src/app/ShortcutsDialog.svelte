<script lang="ts">
  import Dialog from '../lib/ui/Dialog.svelte';
  import Kbd from '../lib/ui/Kbd.svelte';
  import Switch from '../lib/ui/Switch.svelte';
  import { prefs, setShortcuts } from './prefs.svelte';
  import { SHORTCUTS } from './shortcuts';
  import { SHELL } from './testids';

  let { open = $bindable(false) }: { open?: boolean } = $props();
  let enabled = $state(prefs.shortcuts);
  $effect(() => {
    if (enabled !== prefs.shortcuts) setShortcuts(enabled);
  });
</script>

<Dialog bind:open title="Raccourcis clavier" description="Les raccourcis à une touche ne s’appliquent pas pendant la saisie dans un champ." width={760} testid={SHELL.shortcutsDialog}>
  {#snippet header()}
    <div class="toggle"><Switch label="Raccourcis à une touche" bind:checked={enabled} /></div>
  {/snippet}
  <div class="cols">
    {#each SHORTCUTS as group (group.group)}
      <section>
        <h3>{group.group}</h3>
        <table>
          <tbody>
            {#each group.rows as row (row.keys + row.label)}
              <tr>
                <td class="label">{row.label}</td>
                <td class="keys"><Kbd keys={row.keys} /></td>
              </tr>
            {/each}
          </tbody>
        </table>
      </section>
    {/each}
  </div>
</Dialog>

<style>
  .toggle {
    padding-top: var(--space-1);
    margin-right: var(--space-2);
  }
  .cols {
    columns: 2;
    column-gap: var(--space-8);
  }
  section {
    break-inside: avoid;
    margin-bottom: var(--space-4);
  }
  h3 {
    margin-bottom: var(--space-1);
    font: 600 0.6875rem/1rem var(--font-sans);
    letter-spacing: 0.06em;
    text-transform: uppercase;
    color: var(--text-muted);
  }
  table {
    width: 100%;
    border-collapse: collapse;
  }
  td {
    height: 28px;
    border-bottom: 1px solid var(--border);
    font: var(--text-sm);
  }
  .keys {
    text-align: right;
    white-space: nowrap;
  }
  .keys :global(.kbd) {
    justify-content: flex-end;
  }
</style>
