<script lang="ts">
  import DownloadIcon from '@lucide/svelte/icons/download';
  import PencilIcon from '@lucide/svelte/icons/pencil-line';
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import ArrowRightLeftIcon from '@lucide/svelte/icons/arrow-right-left';
  import XIcon from '@lucide/svelte/icons/x';
  import Button from '../../lib/ui/Button.svelte';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import Tooltip from '../../lib/ui/Tooltip.svelte';
  import { formatInt } from '../../lib/ui/format';
  import { canEdit, canTransition, canTrash, commonTransitions, denyReason, type Actor, type Kind, type WsRow } from './model';
  import { TID } from './testids';

  let {
    rows,
    kind,
    who,
    onclear,
    onexport,
    ontrash,
    ontransition,
    onedit,
  }: {
    rows: WsRow[];
    kind: Kind;
    who: Actor;
    onclear: () => void;
    onexport: () => void;
    ontrash: () => void;
    ontransition: (options: string[]) => void;
    onedit: () => void;
  } = $props();

  const trashReason = $derived(denyReason(rows, (r) => canTrash(r, who)));
  const editReason = $derived(denyReason(rows, (r) => canEdit(r, who)));
  const transitionOptions = $derived(commonTransitions(rows, who.role === 'admin'));
  const transitionReason = $derived(
    denyReason(rows, (r) => canTransition(r, who)) ?? (transitionOptions.length === 0 ? 'Aucune transition commune à ces nids' : null),
  );
</script>

<div class="actions" role="toolbar" aria-label="Actions sur la sélection" data-testid={TID.actions}>
  <span class="count" data-testid={TID.selectionCount} aria-live="polite">{formatInt(rows.length)} sélectionné{rows.length > 1 ? 's' : ''}</span>
  <IconButton icon={XIcon} label="Vider la sélection" shortcut="Escape" size="sm" onclick={onclear} testid={TID.selectionClear} />
  <span class="sep" aria-hidden="true"></span>
  <Button size="sm" variant="secondary" icon={DownloadIcon} onclick={onexport} testid={TID.action.exportCsv}>Exporter CSV</Button>
  {#if kind === 'nest'}
    {#if transitionReason}
      <Tooltip text={transitionReason}>
        <Button size="sm" variant="secondary" icon={ArrowRightLeftIcon} aria-disabled="true" onclick={(e: MouseEvent) => e.preventDefault()} testid={TID.action.transition}>Transition</Button>
      </Tooltip>
    {:else}
      <Button size="sm" variant="secondary" icon={ArrowRightLeftIcon} onclick={() => ontransition(transitionOptions)} testid={TID.action.transition}>Transition</Button>
    {/if}
  {/if}
  {#if editReason}
    <Tooltip text={editReason}>
      <Button size="sm" variant="secondary" icon={PencilIcon} aria-disabled="true" onclick={(e: MouseEvent) => e.preventDefault()} testid={TID.action.editField}>Modifier un champ</Button>
    </Tooltip>
  {:else}
    <Button size="sm" variant="secondary" icon={PencilIcon} onclick={onedit} testid={TID.action.editField}>Modifier un champ</Button>
  {/if}
  {#if trashReason}
    <Tooltip text={trashReason}>
      <Button size="sm" variant="secondary" icon={Trash2Icon} aria-disabled="true" onclick={(e: MouseEvent) => e.preventDefault()} testid={TID.action.trash}>Corbeille</Button>
    </Tooltip>
  {:else}
    <Button size="sm" variant="secondary" icon={Trash2Icon} onclick={ontrash} testid={TID.action.trash}>Corbeille</Button>
  {/if}
</div>

<style>
  .actions {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-2);
  }
  .count {
    font: var(--text-md);
    font-weight: 600;
    white-space: nowrap;
  }
  .sep {
    width: 1px;
    height: 16px;
    background: var(--border);
  }
  .actions :global(button[aria-disabled='true']) {
    background: var(--surface-muted);
    border-color: var(--border);
    color: var(--text-disabled);
    cursor: not-allowed;
  }
</style>
