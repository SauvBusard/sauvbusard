<script lang="ts">
  import { href } from '../../app/router.svelte';
  import { useQuery } from '../../lib/data';
  import Button from '../../lib/ui/Button.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatBytes, formatDateTime } from '../../lib/ui/format';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import {
    FEEDBACK_CATEGORY_LABEL,
    FEEDBACK_SURFACE_LABEL,
    adminMessage,
    approveFeedbackMedia,
    fetchFeedbackMedia,
    getFeedback,
    getFeedbackMedia,
    rejectFeedbackMedia,
    type FeedbackMedia,
  } from './api';
  import { manager } from '../../lib/session/index.svelte';
  import { TID } from './testids';
  import './admin.css';

  const list = useQuery(
    () => 'admin/feedback',
    (signal) => getFeedback(signal),
  );
  const media = useQuery(
    () => 'admin/feedback/media',
    (signal) => getFeedbackMedia(signal),
  );

  let shown = $state<{ id: string; kind: FeedbackMedia['kind']; url: string } | null>(null);
  let busy = $state<string | null>(null);
  let error = $state<string | null>(null);

  $effect(() => () => {
    if (shown) URL.revokeObjectURL(shown.url);
  });

  async function show(m: FeedbackMedia) {
    error = null;
    try {
      const blob = await fetchFeedbackMedia(m.id);
      if (shown) URL.revokeObjectURL(shown.url);
      shown = { id: m.id, kind: m.kind, url: URL.createObjectURL(blob) };
    } catch (e) {
      error = adminMessage(e);
    }
  }

  async function decide(m: FeedbackMedia, approve: boolean) {
    busy = m.id;
    error = null;
    try {
      if (approve) await approveFeedbackMedia(m.id);
      else await rejectFeedbackMedia(m.id);
      toast(approve ? `Pièce jointe publiée sur le ticket n° ${m.reference}.` : `Pièce jointe refusée (ticket n° ${m.reference}).`, { tone: 'success' });
      if (shown?.id === m.id) {
        URL.revokeObjectURL(shown.url);
        shown = null;
      }
      await media.refresh();
      void manager.reloadMe();
    } catch (e) {
      error = adminMessage(e);
    } finally {
      busy = null;
    }
  }
</script>

<section class="adm-page" data-testid={TID.feedback.screen}>
  <PageHead title="Retours" lead="Tickets publics envoyés depuis l’app et le site. Le ticket ne nomme pas l’auteur : il n’apparaît qu’ici." />

  <h2 class="sub-h">Pièces jointes à vérifier</h2>
  <p class="lead">Photos et vidéos jointes aux retours : elles ne sont publiées sur le ticket public qu’après votre accord. Refusez toute image qui montre une position de nid, une personne, une plaque ou une donnée personnelle.</p>
  {#if error}<p class="adm-danger" role="alert" data-testid={TID.feedback.mediaError}>{error}</p>{/if}
  {#if media.error}
    <ErrorState title="Pièces jointes indisponibles" message={adminMessage(media.error)} onretry={() => media.refresh()} />
  {:else if media.data}
    {#if media.data.items.length}
      <div class="adm-card">
        <table>
          <thead>
            <tr><th>Date</th><th>Ticket</th><th>Type</th><th>Taille</th><th>Auteur</th><th><span class="sr-only">Actions</span></th></tr>
          </thead>
          <tbody>
            {#each media.data.items as m (m.id)}
              <tr data-testid={TID.feedback.mediaRow(m.id)}>
                <td class="tnum">{formatDateTime(m.created_at)}</td>
                <td class="tnum"><a href={m.url} target="_blank" rel="noopener noreferrer" data-external>n° {m.reference}</a></td>
                <td>{m.kind === 'video' ? 'Vidéo' : 'Photo'}</td>
                <td class="tnum">{formatBytes(m.bytes)}</td>
                <td><a href={href(`/admin/utilisateurs/${m.account.id}`)}>{m.account.pseudonym}</a></td>
                <td class="actions">
                  <Button size="sm" onclick={() => show(m)} testid={TID.feedback.mediaPreview(m.id)}>Voir</Button>
                  <Button size="sm" variant="primary" loading={busy === m.id} disabled={!!busy} onclick={() => decide(m, true)} testid={TID.feedback.mediaApprove(m.id)}>Publier</Button>
                  <Button size="sm" variant="danger" disabled={!!busy} onclick={() => decide(m, false)} testid={TID.feedback.mediaReject(m.id)}>Refuser</Button>
                </td>
              </tr>
            {/each}
          </tbody>
        </table>
      </div>
      {#if shown}
        <figure class="viewer adm-card" data-testid={TID.feedback.mediaViewer}>
          {#if shown.kind === 'video'}
            <video src={shown.url} controls><track kind="captions" /></video>
          {:else}
            <img src={shown.url} alt="Pièce jointe à vérifier" />
          {/if}
        </figure>
      {/if}
    {:else}
      <div data-testid={TID.feedback.mediaEmpty}><EmptyState title="Rien à vérifier" text="Aucune pièce jointe n’attend de décision." /></div>
    {/if}
  {:else}
    <Skeleton variant="rows" rows={3} />
  {/if}

  <h2 class="sub-h">Tous les retours</h2>
  {#if list.error}
    <ErrorState title="Retours indisponibles" message={adminMessage(list.error)} onretry={() => list.refresh()} />
  {:else if list.data}
    {#if list.data.items.length}
      <div class="adm-card">
        <table>
          <thead>
            <tr><th>Date</th><th>Ticket</th><th>Catégorie</th><th>Origine</th><th>Auteur</th></tr>
          </thead>
          <tbody>
            {#each list.data.items as r (r.id)}
              <tr data-testid={TID.feedback.row(r.reference)}>
                <td class="tnum">{formatDateTime(r.created_at)}</td>
                <td class="tnum"><a href={r.url} target="_blank" rel="noopener noreferrer" data-external>n° {r.reference}</a></td>
                <td>{FEEDBACK_CATEGORY_LABEL[r.category] ?? r.category}</td>
                <td>{FEEDBACK_SURFACE_LABEL[r.surface] ?? r.surface}</td>
                <td><a href={href(`/admin/utilisateurs/${r.account.id}`)}>{r.account.pseudonym}</a></td>
              </tr>
            {/each}
          </tbody>
        </table>
      </div>
    {:else}
      <div data-testid={TID.feedback.empty}><EmptyState title="Aucun retour" text="Aucun retour n’a encore été envoyé." /></div>
    {/if}
  {:else}
    <Skeleton variant="rows" rows={6} />
  {/if}
</section>

<style>
  .sub-h {
    font: var(--title-sm);
    margin-top: var(--space-2);
  }
  .lead {
    color: var(--text-muted);
    font: var(--text-sm);
  }
  table {
    width: 100%;
    border-collapse: collapse;
  }
  th,
  td {
    padding: var(--space-2) var(--space-3);
    border-bottom: 1px solid var(--border);
    text-align: start;
    font: var(--text-sm);
  }
  th {
    color: var(--text-muted);
    font-weight: 600;
  }
  tbody tr:last-child td {
    border-bottom: 0;
  }
  .actions {
    display: flex;
    gap: var(--space-2);
    justify-content: flex-end;
  }
  .viewer {
    margin: 0;
    padding: var(--space-3);
  }
  .viewer img,
  .viewer video {
    display: block;
    max-width: 100%;
    max-height: 480px;
    margin: 0 auto;
  }
</style>
