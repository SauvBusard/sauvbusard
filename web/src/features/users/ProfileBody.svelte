<script lang="ts">
  import EllipsisIcon from '@lucide/svelte/icons/ellipsis';
  import FlagIcon from '@lucide/svelte/icons/flag';
  import UserCheckIcon from '@lucide/svelte/icons/user-check';
  import UserXIcon from '@lucide/svelte/icons/user-x';
  import { setPageCrumb } from '../../app/pagemeta.svelte';
  import { setPanelTitle } from '../../app/panel';
  import { href } from '../../app/router.svelte';
  import { api, ApiError } from '../../lib/api';
  import { useQuery } from '../../lib/data';
  import { problemMessage, session } from '../../lib/session/index.svelte';
  import Badge from '../../lib/ui/Badge.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatInt } from '../../lib/ui/format';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import Menu, { type MenuItem } from '../../lib/ui/Menu.svelte';
  import PageHeader from '../../lib/ui/PageHeader.svelte';
  import Meter from '../../lib/ui/Meter.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { openReportDialog, toggleBlock } from '../moderation';
  import { LEVEL_LABELS, memberSince, ROLE_LABELS, toggleEndorsement, type PublicUser } from './format';
  import { TID } from './testids';

  let { id, layout = 'panel' }: { id: string; layout?: 'panel' | 'page' } = $props();

  const query = useQuery(
    () => `users/${id}`,
    (signal) => api<PublicUser>(`/users/${id}`, { signal }),
  );

  let override = $state<PublicUser | null>(null);
  let busy = $state(false);

  const user = $derived(override ?? query.data);
  const own = $derived(session.me?.id === id);
  const notFound = $derived(query.error instanceof ApiError && query.error.status === 404);

  $effect(() => {
    void query.updatedAt;
    override = null;
  });

  $effect(() => {
    if (!user) return;
    if (layout === 'panel') setPanelTitle({ kind: 'user', id }, user.pseudonym, ROLE_LABELS[user.role] ?? user.role);
    else setPageCrumb(user.pseudonym);
  });

  async function endorse() {
    if (!user || busy || own) return;
    busy = true;
    const previous = override;
    const next = toggleEndorsement(user);
    override = next;
    try {
      override = await api<PublicUser>(`/users/${id}/endorsement`, { method: next.endorsed_by_me ? 'PUT' : 'DELETE' });
    } catch (e) {
      override = previous;
      toast(problemMessage(e), { tone: 'error' });
    } finally {
      busy = false;
    }
  }

  async function block() {
    await toggleBlock(id);
    await query.refresh();
  }

  const items = $derived.by<MenuItem[]>(() => {
    if (!user || own) return [];
    return [
      { id: 'report', label: 'Signaler', icon: FlagIcon, testid: TID.report, onselect: () => void openReportDialog({ type: 'user', id, authorId: id, label: user.pseudonym }) },
      { id: 'block', label: 'Masquer cet utilisateur', icon: UserXIcon, testid: TID.block, onselect: () => void block() },
    ];
  });
</script>

{#snippet more()}
  {#if items.length}
    <Menu {items} label="Plus d’actions">
      {#snippet trigger({ props })}
        <IconButton icon={EllipsisIcon} label="Plus d’actions" testid={TID.more} {...props} />
      {/snippet}
    </Menu>
  {/if}
{/snippet}

{#if notFound}
  <EmptyState title="Utilisateur introuvable" text="Ce compte n’existe pas ou n’est plus actif." testid={TID.notFound} />
{:else if query.error && !user}
  <ErrorState message={problemMessage(query.error)} onretry={() => void query.refresh()} testid={TID.error} />
{:else if !user}
  <div class="loading" data-testid={TID.loading}>
    <Skeleton variant="line" width="50%" />
    <Skeleton variant="rows" rows={4} />
  </div>
{:else if user.blocked_by_me}
  <section class={['body', layout]}>
    {#if layout === 'page'}<PageHeader title={user.pseudonym} />{/if}
    <div data-testid={TID.blocked}>
      <EmptyState title="Vous avez masqué cet utilisateur" text="Ses observations, ses nids et ses médias ne vous sont plus montrés." icon={UserXIcon}>
        {#snippet action()}
          <Button onclick={block} testid={TID.unblock}>Ne plus masquer</Button>
        {/snippet}
      </EmptyState>
    </div>
  </section>
{:else}
  <section class={['body', layout]}>
    {#if layout === 'page'}
      <PageHeader title={user.pseudonym} lead={user.display_name ?? undefined}>
        {#snippet actions()}{@render more()}{/snippet}
      </PageHeader>
    {/if}
    <header class="head">
      {#if layout === 'panel'}
        <div class="title">
          <div class="who">
            {#if user.display_name}<p class="display">{user.display_name}</p>{/if}
          </div>
          {@render more()}
        </div>
      {/if}
      <div class="badges">
        <Badge tone={user.role === 'observer' ? 'neutral' : 'info'}>{ROLE_LABELS[user.role] ?? user.role}</Badge>
        <span class="since">Membre depuis {memberSince(user.member_since)}</span>
      </div>
    </header>

    <div class="reputation" data-testid={TID.reputation}>
      <Meter label="Réputation" value={user.reputation} min={0} max={100} text={`${user.reputation} / 100 · ${LEVEL_LABELS[user.reputation_level] ?? user.reputation_level}`} />
    </div>

    <dl class="stats">
      <div><dt>Observations</dt><dd class="tnum">{formatInt(user.observation_count)}</dd></div>
      <div><dt>Nids</dt><dd class="tnum">{formatInt(user.nest_count)}</dd></div>
      <div><dt>Votes reçus</dt><dd class="tnum">▲ {formatInt(user.votes_up_received)} ▼ {formatInt(user.votes_down_received)}</dd></div>
      <div><dt>Recommandations</dt><dd class="tnum" data-testid={TID.endorseCount}>{formatInt(user.endorsement_count)}</dd></div>
    </dl>

    <div class="actions">
      {#if !own}
        <Button
          variant={user.endorsed_by_me ? 'primary' : 'secondary'}
          icon={UserCheckIcon}
          aria-pressed={user.endorsed_by_me}
          loading={busy}
          onclick={endorse}
          testid={TID.endorse}>{user.endorsed_by_me ? 'Recommandé' : 'Je recommande'}</Button
        >
      {/if}
      <a class="link" href={href(`/observations?auteur=${user.id}`)} data-testid={TID.observations}>Voir ses observations</a>
    </div>
  </section>
{/if}

<style>
  .loading {
    display: grid;
    gap: var(--space-3);
    padding: var(--space-4);
  }
  .body {
    display: grid;
    gap: var(--space-4);
    padding: var(--space-4);
    align-content: start;
  }
  .body.page {
    max-width: 720px;
    gap: var(--space-4);
    padding: 0;
  }
  .title {
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: var(--space-2);
  }
  .display {
    margin: 0;
    color: var(--text-muted);
    font: var(--text-md);
  }
  .badges {
    display: flex;
    align-items: center;
    gap: var(--space-3);
    margin-top: 0;
  }
  .since {
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .stats {
    display: grid;
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: var(--space-3);
    margin: 0;
  }
  .stats div {
    padding: var(--space-3);
    border-radius: var(--radius-card);
    box-shadow: inset 0 0 0 1px var(--border);
  }
  .stats dt {
    color: var(--text-muted);
    font: var(--text-xs);
  }
  .stats dd {
    margin: var(--space-1) 0 0;
    font: var(--title-sm);
  }
  .actions {
    display: flex;
    align-items: center;
    gap: var(--space-4);
    flex-wrap: wrap;
  }
  .link {
    color: var(--primary);
    font: var(--text-md);
  }
</style>
