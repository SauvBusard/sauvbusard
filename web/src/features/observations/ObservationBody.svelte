<script lang="ts">
  import { sectorName } from '../../lib/table/sectors.svelte';
  import CopyIcon from '@lucide/svelte/icons/copy';
  import EllipsisIcon from '@lucide/svelte/icons/ellipsis';
  import ExpandIcon from '@lucide/svelte/icons/expand';
  import FlagIcon from '@lucide/svelte/icons/flag';
  import ScrollTextIcon from '@lucide/svelte/icons/scroll-text';
  import { auditLink } from '../../lib/url/auditTarget';
  import LinkIcon from '@lucide/svelte/icons/link';
  import NavigationIcon from '@lucide/svelte/icons/navigation';
  import PencilIcon from '@lucide/svelte/icons/pencil';
  import SmartphoneIcon from '@lucide/svelte/icons/smartphone';
  import ThumbsDownIcon from '@lucide/svelte/icons/thumbs-down';
  import ThumbsUpIcon from '@lucide/svelte/icons/thumbs-up';
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import UserXIcon from '@lucide/svelte/icons/user-x';
  import { setPageCrumb } from '../../app/pagemeta.svelte';
  import { closePanel, openPanel, panel, setPanelTitle } from '../../app/panel';
  import { href, navigate } from '../../app/router.svelte';
  import { api, ApiError } from '../../lib/api';
  import { invalidate, mutate, useQuery } from '../../lib/data';
  import { lightboxItems, openLightbox } from '../../lib/media';
  import { problemMessage, session } from '../../lib/session/index.svelte';
  import { coordinatesSector, isAdminViewer, isAuthor, viewerOf } from '../../lib/table/access';
  import { breedingLabel, fullReference, labelOf, loadFullReference, speciesLabel } from '../../lib/table/reference.svelte';
  import Badge from '../../lib/ui/Badge.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { NBSP, formatDateTime, formatInt, formatNumber } from '../../lib/ui/format';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import { intentOfKey, settleIntent, type RecordIntent } from '../../lib/ui/intent';
  import { isTypingTarget } from '../../lib/ui/keys';
  import Menu, { type MenuItem } from '../../lib/ui/Menu.svelte';
  import QrCode from '../../lib/ui/QrCode.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import SpeciesDot from '../../lib/ui/SpeciesDot.svelte';
  import Tabs from '../../lib/ui/Tabs.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import AddMedia from '../media/AddMedia.svelte';
  import { openReportDialog, toggleBlock } from '../moderation';
  import { normalizeDetail } from './detail';
  import { coordinatesText, directionsUrl, geoUri } from './geo';
  import LazyMiniMap from './LazyMiniMap.svelte';
  import { observationView } from './privacy';
  import { TID as HISTORY_TID } from '../history/testids';
  import { TID } from './testids';
  import Thumb from './Thumb.svelte';
  import type { VoteSummary } from './types';
  import { applyVote, fromSummary, type VoteState, type VoteValue } from './votes';

  let { id, layout = 'panel' }: { id: string; layout?: 'panel' | 'page' } = $props();

  const query = useQuery(
    () => `observations/${id}`,
    async (signal) => normalizeDetail(await api<Record<string, unknown>>(`/observations/${id}`, { signal })),
  );

  const viewer = $derived(viewerOf(session.me));
  const detail = $derived(query.data);
  const view = $derived(detail ? observationView(detail, viewer) : null);
  const canHistory = $derived(!!detail && !!viewer && (isAuthor(viewer, detail) || isAdminViewer(viewer) || coordinatesSector(viewer, detail)));
  const gridKm = $derived(Math.round((fullReference.value?.blur_grid_m ?? 5000) / 1000));
  const notFound = $derived(query.error instanceof ApiError && query.error.status === 404);

  let tab = $state('details');
  let vote = $state<(VoteState & { score: number }) | null>(null);
  let voting = $state(false);
  let phoneOpen = $state(false);

  const shown = $derived(
    vote ?? (detail ? { votes_up: detail.votes_up, votes_down: detail.votes_down, my_vote: detail.my_vote, score: detail.score } : null),
  );

  $effect(() => {
    void query.updatedAt;
    vote = null;
  });

  $effect(() => {
    void loadFullReference();
  });

  $effect(() => {
    void id;
    tab = 'details';
  });

  const dateText = $derived(detail ? formatDateTime(detail.observed_at) : '');
  const geo = $derived(detail ? geoUri(detail) : null);
  const mediaCount = $derived(detail ? detail.photos.length + detail.videos.length : 0);

  const title = $derived(detail ? `${speciesLabel(detail.species)} · ${formatInt(detail.count)}${NBSP}ind.` : '');
  const subtitle = $derived(
    detail ? [dateText, [detail.departement_code, detail.sector_id ? sectorName(detail.sector_id) : null].filter(Boolean).join(' · ')].filter(Boolean).join(' · ') : '',
  );

  $effect(() => {
    if (!detail) return;
    if (layout === 'panel') setPanelTitle({ kind: 'observation', id }, title, subtitle);
    else setPageCrumb(title);
  });

  const lightbox = $derived(
    detail && view
      ? lightboxItems(detail.photos, detail.videos, {
          parent: { type: 'observation', id },
          title,
          subtitle: dateText,
          author: view.author,
          authorId: detail.author_id,
          meId: session.me?.id ?? null,
        })
      : [],
  );

  function openMedia(index: number, event: MouseEvent) {
    const origin = event.currentTarget instanceof HTMLElement ? event.currentTarget : null;
    openLightbox(lightbox, index, { origin, onremoved: () => void query.refresh() });
  }

  const tagText = $derived.by(() => {
    if (!detail) return '';
    const status = labelOf(fullReference.value?.tag_statuses, detail.tag_status);
    const parts = [status, detail.wing_tag_code, detail.ring_number].filter(Boolean);
    return parts.join(' · ');
  });

  function duration(ms: number | null): string | undefined {
    if (ms === null) return undefined;
    const s = Math.round(ms / 1000);
    return `0:${String(s).padStart(2, '0')}`;
  }

  async function castVote(value: VoteValue) {
    if (!detail || !shown || voting || !view?.canVote) return;
    voting = true;
    const previous = vote;
    const next = applyVote(shown, value);
    vote = { ...next, score: shown.score };
    try {
      const summary =
        next.my_vote === null
          ? await api<VoteSummary>(`/observations/${id}/vote`, { method: 'DELETE' })
          : await api<VoteSummary>(`/observations/${id}/vote`, { method: 'PUT', body: { value } });
      vote = fromSummary(summary);
      void invalidate('observations');
    } catch (e) {
      vote = previous;
      toast(problemMessage(e), { tone: 'error' });
    } finally {
      voting = false;
    }
  }

  function leave() {
    if (layout === 'panel') closePanel();
    else navigate('/observations');
  }

  async function trash() {
    if (!detail) return;
    try {
      const results = await mutate([{ op: 'delete', type: 'observation', id }], {
        undo: [{ op: 'restore', type: 'observation', id }],
      });
      if (results.some((r) => r.status !== 'applied')) throw new Error('refused');
      leave();
      toast('Observation mise à la corbeille', {
        undo: async () => {
          await mutate([{ op: 'restore', type: 'observation', id }]);
        },
      });
    } catch (e) {
      toast(problemMessage(e), { tone: 'error' });
    }
  }

  function edit() {
    navigate(`/observations/${id}/modifier`);
  }

  function copy(text: string, done: string) {
    navigator.clipboard.writeText(text).then(
      () => toast(done),
      () => toast('Copie impossible', { tone: 'error' }),
    );
  }

  function copyLink() {
    copy(new URL(href(`/observations/${id}`), window.location.origin).toString(), 'Lien copié');
  }

  function openDirections() {
    const url = detail ? directionsUrl(detail) : null;
    if (url) window.open(url, '_blank', 'noopener,noreferrer');
  }

  function openDuplicate() {
    const first = detail?.possible_duplicate_ids[0];
    if (!first) return;
    if (layout === 'panel' && panel.target) openPanel({ kind: 'observation', id: first });
    else navigate(`/observations/${first}`);
  }

  const items = $derived.by<MenuItem[]>(() => {
    if (!detail || !view) return [];
    const list: MenuItem[] = [];
    if (view.canReport)
      list.push({
        id: 'report',
        label: 'Signaler',
        icon: FlagIcon,
        testid: TID.report,
        onselect: () => void openReportDialog({ type: 'observation', id, authorId: detail.author_id, label: speciesLabel(detail.species) }),
      });
    if (view.canBlock && detail.author_id) {
      const author = detail.author_id;
      list.push({ id: 'block', label: 'Masquer cet utilisateur', icon: UserXIcon, testid: TID.block, onselect: () => void toggleBlock(author) });
    }
    if (session.me?.role === 'admin')
      list.push({ id: 'audit', label: 'Voir le journal de cet élément', icon: ScrollTextIcon, separatorBefore: list.length > 0, testid: TID.auditLink, onselect: () => navigate(auditLink('observation', id)) });
    list.push({ id: 'link', label: 'Copier le lien', icon: LinkIcon, separatorBefore: list.length > 0, testid: TID.copyLink, onselect: copyLink });
    if (geo) list.push({ id: 'phone', label: 'Envoyer au téléphone', icon: SmartphoneIcon, testid: TID.sendToPhone, onselect: () => (phoneOpen = true) });
    if (view.canTrash)
      list.push({ id: 'trash', label: 'Mettre à la corbeille', icon: Trash2Icon, danger: true, separatorBefore: true, shortcut: 'Delete', testid: TID.trash, onselect: () => void trash() });
    return list;
  });

  let pending = $state<RecordIntent | null>(null);

  $effect(() => {
    void id;
    pending = null;
  });

  $effect(() => {
    if (!pending) return;
    const outcome = settleIntent(pending, view ? { edit: view.canEdit, trash: view.canTrash } : null, notFound || (!!query.error && !detail));
    if (outcome === 'wait') return;
    const intent = pending;
    pending = null;
    if (outcome !== 'run') return;
    if (intent === 'edit') edit();
    else void trash();
  });

  function onkeydown(event: KeyboardEvent) {
    if (event.defaultPrevented || event.ctrlKey || event.metaKey || event.altKey || isTypingTarget(event.target)) return;
    const intent = intentOfKey(event.key);
    if (!intent || document.querySelector('dialog[open]')) return;
    event.preventDefault();
    pending = intent;
  }
</script>

<svelte:window {onkeydown} />

{#if notFound}
  <EmptyState heading title="Observation introuvable" text="Elle a été supprimée ou vous n’y avez pas accès." testid={TID.notFound} />
{:else if query.error && !detail}
  <ErrorState heading title="Impossible de charger l’observation" message={problemMessage(query.error)} onretry={() => void query.refresh()} testid={TID.error} />
{:else if !detail || !view || !shown}
  <div class="loading" data-testid={TID.loading}>
    <Skeleton variant="line" width="60%" />
    <Skeleton variant="rows" rows={5} />
  </div>
{:else}
  {#snippet more()}
    <Menu {items} label="Plus d’actions">
      {#snippet trigger({ props })}
        <IconButton icon={EllipsisIcon} label="Plus d’actions" testid={TID.more} {...props} />
      {/snippet}
    </Menu>
  {/snippet}

  <article class={['body', layout]}>
    <header class="head">
      {#if layout === 'page'}
        <div class="title">
          <h1 class="identity">
            <SpeciesDot code={detail.species} label={speciesLabel(detail.species)} />
            <span class="muted">·</span>
            <span>{labelOf(fullReference.value?.sexes, detail.sex)}</span>
            <span class="muted tnum">×{formatInt(detail.count)}</span>
          </h1>
          <div class="top">{@render buttons('md')}{@render more()}</div>
        </div>
      {/if}
      <div class="meta">
        {#if layout === 'page'}
          <span class="tnum">{dateText}</span>
          <span class="muted">·</span>
        {/if}
        {#if view.authorLinkId}
          <a href={href(`/utilisateurs/${view.authorLinkId}`)} data-testid={TID.author}>{view.author}</a>
        {:else}
          <span data-testid={view.author === 'Utilisateur masqué' ? TID.authorHidden : undefined}>{view.author}</span>
        {/if}
        {#if layout === 'panel'}<span class="grow">{@render more()}</span>{/if}
      </div>
      <div class="badges">
        {#if detail.location_precision === 'blurred'}
          <Badge tone="warning" testid={TID.precision}>Position floutée (~{gridKm}{NBSP}km)</Badge>
        {:else}
          <Badge tone="success" testid={TID.precision}>
            Position exacte{#if detail.gps_accuracy_m !== null}{NBSP}±{NBSP}{formatNumber(detail.gps_accuracy_m, 0)}{NBSP}m{/if}
          </Badge>
        {/if}
        {#if view.showUnderReview}<Badge tone="danger" testid={TID.underReview}>En cours d’examen</Badge>{/if}
      </div>
    </header>

    {#snippet buttons(size: 'sm' | 'md')}
      {#if view.canEdit}
        <Button {size} icon={PencilIcon} onclick={edit} testid={TID.edit}>Modifier <kbd class="key">e</kbd></Button>
      {/if}
      {#if view.canNavigate}
        <Button {size} icon={NavigationIcon} onclick={openDirections} testid={TID.directions}>Itinéraire</Button>
        <Button
          {size}
          icon={CopyIcon}
          onclick={() => copy(coordinatesText(detail) ?? '', 'Coordonnées copiées')}
          testid={TID.copyCoordinates}>Copier les coordonnées</Button
        >
      {/if}
    {/snippet}

    {#snippet history()}
      {#await import('../history/HistoryPanel.svelte') then { default: HistoryPanel }}
        <HistoryPanel type="observation" {id} />
      {/await}
    {/snippet}

    {#snippet details()}
      <dl class="facts">
        {#if layout === 'panel'}
          <dt>Sexe / âge</dt>
          <dd>{labelOf(fullReference.value?.sexes, detail.sex)}</dd>
        {/if}
        <dt>Comportement</dt>
        <dd>{breedingLabel(detail.breeding_index)}</dd>
        <dt>Marquage</dt>
        <dd>{tagText || '–'}</dd>
        <dt>Mélanique</dt>
        <dd>{detail.melanistic ? 'Oui' : 'Non'}</dd>
        {#if view.showNotes}
          <dt>Notes</dt>
          <dd class="notes" data-testid={TID.notes}>{detail.notes}</dd>
        {/if}
        <dt>Département</dt>
        <dd>{detail.departement_code ?? '–'}{detail.sector_id ? ` · ${sectorName(detail.sector_id)}` : ''}</dd>
        {#if detail.possible_duplicate_ids.length}
          <dt>Doublons ?</dt>
          <dd>
            <button type="button" class="link" onclick={openDuplicate} data-testid={TID.duplicates}>
              {detail.possible_duplicate_ids.length}{NBSP}{detail.possible_duplicate_ids.length > 1 ? 'observations proches' : 'observation proche'} ▸
            </button>
          </dd>
        {/if}
      </dl>
      <div class="votes" aria-label="Votes">
        <Button
          size="sm"
          variant={shown.my_vote === 1 ? 'primary' : 'secondary'}
          icon={ThumbsUpIcon}
          disabled={!view.canVote}
          aria-pressed={shown.my_vote === 1}
          onclick={() => castVote(1)}
          testid={TID.voteUp}>Fiable <span class="tnum">{formatInt(shown.votes_up)}</span></Button
        >
        <Button
          size="sm"
          variant={shown.my_vote === -1 ? 'primary' : 'secondary'}
          icon={ThumbsDownIcon}
          disabled={!view.canVote}
          aria-pressed={shown.my_vote === -1}
          onclick={() => castVote(-1)}
          testid={TID.voteDown}>Douteuse <span class="tnum">{formatInt(shown.votes_down)}</span></Button
        >
        <span class="score">Score <strong class="tnum" data-testid={TID.score}>{formatNumber(shown.score, 2)}</strong></span>
      </div>
    {/snippet}

    {#snippet media()}
      {#if view.showMedia && mediaCount > 0}
        <div class="thumbs">
          {#each detail.photos as photo, i (photo.id)}
            <Thumb src={photo.url_thumb} label={`Photo ${i + 1}`} testid={TID.photo(i)} onopen={(e) => openMedia(i, e)} />
          {/each}
          {#each detail.videos as video, i (video.id)}
            <Thumb src={video.url_poster_thumb} label={`Vidéo ${i + 1}`} video duration={duration(video.duration_ms)} testid={TID.video(i)} onopen={(e) => openMedia(detail.photos.length + i, e)} />
          {/each}
        </div>
      {:else}
        <p class="muted empty">{view.showMedia ? 'Aucune photo ni vidéo.' : 'Médias masqués.'}</p>
      {/if}
      {#if view.canEdit}
        <AddMedia parent={{ type: 'observation', id }} existing={{ photos: detail.photos.length, videos: detail.videos.length }} onuploaded={() => void query.refresh()} />
      {/if}
    {/snippet}

    {#if layout === 'panel'}
      <Tabs
        tabs={[
          { value: 'details', label: 'Détails' },
          { value: 'media', label: 'Médias', count: view.showMedia ? mediaCount : 0 },
          ...(canHistory ? [{ value: 'history', label: 'Historique', testid: HISTORY_TID.tab }] : []),
        ]}
        bind:value={tab}
        label="Sections de l’observation"
        testid={TID.tabs}
      >
        {#snippet panel(current)}
          {#if current === 'media'}{@render media()}{:else if current === 'history'}{@render history()}{:else}{@render details()}{/if}
        {/snippet}
      </Tabs>
    {:else}
      <div class="columns">
        <section aria-label="Détails">{@render details()}</section>
        <aside class="side" aria-label="Position et médias">
          <section class="card">
            <h2 class="section">Position</h2>
            <LazyMiniMap
              lat={detail.lat}
              lon={detail.lon}
              precision={detail.location_precision}
              kind="observation"
              code={detail.species}
              gridM={fullReference.value?.blur_grid_m ?? 5000}
            />
          </section>
          <section class="card">
            <h2 class="section">Médias</h2>
            {@render media()}
          </section>
        </aside>
      </div>
    {/if}

    {#if layout === 'panel'}
      <footer class="actions">
        <Button size="sm" icon={ExpandIcon} href={href(`/observations/${id}`)} testid={TID.openFull}>Ouvrir la fiche <span class="muted">⇧⏎</span></Button>
        {@render buttons('sm')}
      </footer>
    {/if}
  </article>

  <Dialog bind:open={phoneOpen} title="Envoyer au téléphone" description="Scannez le code avec l’appareil photo du téléphone pour ouvrir l’itinéraire." width={360} testid={TID.phoneDialog}>
    {#if geo}
      <div class="qr"><QrCode value={geo} size={200} label="Code QR de la position" testid={TID.qr} /></div>
    {/if}
  </Dialog>
{/if}

<style>
  .loading {
    display: grid;
    gap: var(--space-3);
    padding: var(--space-4);
  }
  .body {
    display: flex;
    flex-direction: column;
    gap: var(--space-4);
    padding: var(--space-4);
    min-height: 100%;
  }
  .body.page {
    padding: 0;
    gap: var(--space-4);
  }
  .head {
    display: grid;
    gap: var(--space-1);
  }
  .title {
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: var(--space-2);
  }
  .identity {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    margin: 0;
    font: var(--title-sm);
    min-width: 0;
  }
  .grow {
    margin-left: auto;
    display: inline-flex;
    align-items: center;
  }
  .side {
    display: grid;
    gap: var(--space-3);
    align-content: start;
  }
  .section {
    margin: 0 0 var(--space-2);
    font: var(--text-xs);
    font-weight: 600;
    letter-spacing: 0.04em;
    text-transform: uppercase;
    color: var(--text-muted);
  }
  .card {
    padding: var(--space-3) var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  .top {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    flex-wrap: wrap;
    justify-content: flex-end;
  }
  .meta {
    margin: 0;
    display: flex;
    align-items: center;
    gap: var(--space-2);
    font: var(--text-sm);
    flex-wrap: wrap;
  }
  .badges {
    display: flex;
    gap: var(--space-2);
    flex-wrap: wrap;
  }
  .muted {
    color: var(--text-muted);
  }
  .facts {
    display: grid;
    grid-template-columns: 112px minmax(0, 1fr);
    gap: var(--space-2) var(--space-3);
    margin: 0 0 var(--space-4);
    font: var(--text-md);
  }
  .facts dt {
    color: var(--text-muted);
    font: var(--text-sm);
    padding-top: 1px;
  }
  .facts dd {
    margin: 0;
    min-width: 0;
    overflow-wrap: anywhere;
  }
  .notes {
    white-space: pre-wrap;
  }
  .link {
    border: 0;
    background: none;
    padding: 0;
    color: var(--primary);
    font: inherit;
    cursor: pointer;
    text-decoration: underline;
  }
  .votes {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    padding-top: var(--space-3);
    border-top: 1px solid var(--border);
  }
  .score {
    margin-left: auto;
    font: var(--text-sm);
    color: var(--text-muted);
  }
  .score strong {
    color: var(--text);
  }
  .thumbs {
    display: grid;
    grid-template-columns: repeat(3, minmax(0, 1fr));
    gap: var(--space-2);
    margin-bottom: var(--space-4);
  }
  .empty {
    margin: 0;
    font: var(--text-sm);
  }
  .columns {
    display: grid;
    grid-template-columns: minmax(0, 1fr) 340px;
    gap: var(--space-6);
    align-items: start;
  }
  .actions {
    position: sticky;
    bottom: 0;
    display: flex;
    gap: var(--space-2);
    flex-wrap: wrap;
    margin-top: auto;
    padding: var(--space-3) 0;
    background: var(--surface);
    border-top: 1px solid var(--border);
  }
  .page .actions {
    position: static;
    background: transparent;
  }
  .key {
    margin-left: var(--space-1);
    padding: 0 4px;
    border-radius: var(--radius-control);
    box-shadow: inset 0 0 0 1px var(--control-border);
    font: var(--text-xs);
  }
  .qr {
    display: grid;
    place-items: center;
    padding: var(--space-2);
  }
</style>
