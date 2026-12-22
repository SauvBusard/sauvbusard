<script lang="ts">
  import Button from '../../lib/ui/Button.svelte';
  import { formatDate } from '../../lib/ui/format';
  import CardViewerShell from '../auth/CardViewerShell.svelte';
  import { adminMessage, type AdminUser } from './api';
  import { APPROVE_BLOCKED, cardActions } from './cards';
  import { TID } from './testids';

  let {
    open = $bindable(false),
    user,
    required,
    busy = false,
    selfId = null,
    onapprove,
    onverify,
    onrequest,
    onreject,
    onclose,
  }: {
    open?: boolean;
    user: AdminUser;
    required: boolean;
    busy?: boolean;
    selfId?: string | null;
    onapprove: () => void;
    onverify: () => void;
    onrequest: () => void;
    onreject: () => void;
    onclose?: () => void;
  } = $props();

  const allowed = $derived(cardActions(user, required, selfId === user.id));
  const sent = $derived(user.membership_card.submitted_at ? `Envoyée le ${formatDate(user.membership_card.submitted_at)}. ` : '');
  const failure = (e: unknown) => ((e as { status?: number })?.status === 404 ? 'Aucune carte n’a été envoyée.' : adminMessage(e));
</script>

<CardViewerShell
  bind:open
  title="Carte d’adhérent de @{user.pseudonym}"
  subtitle="{sent}Visible des seuls administrateurs ; chaque consultation est journalisée."
  alt="Carte d’adhérent de @{user.pseudonym}"
  path="/admin/users/{user.id}/membership-card"
  prefix="admin.card_viewer"
  dialogTestid={TID.cardViewer.dialog}
  errorTestid={TID.cardViewer.error}
  errorText={failure}
  {onclose}
>
  {#snippet actions()}
    {#if allowed.reject}
      <Button disabled={busy} onclick={onreject} testid={TID.cardViewer.reject}>Refuser</Button>
    {/if}
    {#if allowed.request}
      <Button disabled={busy} onclick={onrequest} testid={TID.cardViewer.request}>Demander une nouvelle carte</Button>
    {/if}
    {#if allowed.verify}
      <Button variant="primary" disabled={busy} onclick={onverify} testid={TID.cardViewer.verify}>Marquer comme vérifiée</Button>
    {/if}
    {#if allowed.approve.shown}
      <span title={allowed.approve.blocked ? APPROVE_BLOCKED : undefined}>
        <Button variant="primary" disabled={busy || allowed.approve.blocked} onclick={onapprove} testid={TID.cardViewer.approve}>Valider</Button>
      </span>
    {/if}
  {/snippet}
</CardViewerShell>
