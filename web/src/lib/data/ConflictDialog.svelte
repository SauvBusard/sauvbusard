<script lang="ts">
  import Button from '../ui/Button.svelte';
  import Dialog from '../ui/Dialog.svelte';
  import { SHELL } from '../../app/testids';
  import { dataState } from './index.svelte';

  const current = $derived(dataState.conflicts[0] ?? null);
  let busy = $state(false);
  let open = $state(false);

  $effect(() => {
    open = current !== null;
  });

  const time = new Intl.DateTimeFormat('fr-FR', { hour: '2-digit', minute: '2-digit' });

  function show(value: unknown): string {
    if (value === null || value === undefined || value === '') return '—';
    if (typeof value === 'boolean') return value ? 'oui' : 'non';
    if (Array.isArray(value)) return value.length ? value.map(show).join(', ') : '—';
    if (typeof value === 'object') return JSON.stringify(value);
    return String(value);
  }

  function when(iso: string | null): string {
    const date = iso ? new Date(iso) : null;
    return date && !Number.isNaN(date.getTime()) ? ` L’autre version date de ${time.format(date)}.` : '';
  }

  async function keep() {
    if (!current) return;
    busy = true;
    try {
      await current.keepMine();
    } finally {
      busy = false;
    }
  }

  function take() {
    current?.takeTheirs();
  }
</script>

{#if current}
  <Dialog
    bind:open
    title="Cette fiche a été modifiée sur un autre appareil"
    description="{current.title} : rien n’a été enregistré.{when(current.updatedAt)}"
    width={560}
    {busy}
    closable={false}
    testid={SHELL.conflictDialog}
  >
    {#if current.rows.length}
      <table class="rows">
        <thead>
          <tr><th scope="col">Champ</th><th scope="col">Ma valeur</th><th scope="col">Valeur actuelle</th></tr>
        </thead>
        <tbody>
          {#each current.rows as row (row.field)}
            <tr data-testid="conflict.row.{row.field}">
              <th scope="row">{row.label}</th>
              <td>{show(row.mine)}</td>
              <td>{show(row.theirs)}</td>
            </tr>
          {/each}
        </tbody>
      </table>
    {:else}
      <p>Les valeurs sont maintenant identiques, mais la version a changé.</p>
    {/if}
    {#snippet footer()}
      <Button variant="secondary" disabled={busy} onclick={take} testid={SHELL.conflictTakeTheirs} data-autofocus>Prendre l’actuelle</Button>
      <Button variant="primary" loading={busy} onclick={keep} testid={SHELL.conflictKeepMine}>Garder la mienne</Button>
    {/snippet}
  </Dialog>
{/if}

<style>
  .rows {
    width: 100%;
    border-collapse: collapse;
    font-size: var(--text-md);
  }
  th,
  td {
    padding: var(--space-2) var(--space-3);
    text-align: left;
    vertical-align: top;
    border-bottom: 1px solid var(--border);
    overflow-wrap: anywhere;
  }
  thead th {
    color: var(--text-muted);
    font-size: var(--text-sm);
    font-weight: 600;
  }
  tbody th {
    font-weight: 600;
    white-space: nowrap;
  }
  td:nth-child(2) {
    background: var(--info-surface);
  }
  td:nth-child(3) {
    background: var(--warning-surface);
  }
</style>
