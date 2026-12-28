<script lang="ts">
  import ExternalLinkIcon from '@lucide/svelte/icons/external-link';
  import EyeOffIcon from '@lucide/svelte/icons/eye-off';
  import FileTextIcon from '@lucide/svelte/icons/file-text';
  import UserIcon from '@lucide/svelte/icons/user';
  import { href } from '../../app/router.svelte';
  import Badge from '../../lib/ui/Badge.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import { formatDateTime } from '../../lib/ui/format';
  import Kbd from '../../lib/ui/Kbd.svelte';
  import Select from '../../lib/ui/Select.svelte';
  import TextArea from '../../lib/ui/TextArea.svelte';
  import Thumb from '../nests/Thumb.svelte';
  import {
    ageHours,
    ageLabel,
    AUTO_HIDE_COUNT,
    availability,
    decisionRecap,
    isLate,
    NOTE_MAX,
    REASON_LABEL,
    REASONS,
    STATUS_LABEL,
    TARGET_LABEL,
    type Decision,
    type ReportGroup,
    type ReportReason,
  } from './logic';
  import { TID } from './testids';

  let {
    group,
    now,
    busy,
    reason = $bindable(),
    note = $bindable(),
    onask,
  }: {
    group: ReportGroup;
    now: number;
    busy: boolean;
    reason: ReportReason;
    note: string;
    onask: (decision: Decision) => void;
  } = $props();

  const type = $derived(group.target_type);
  const id = $derived(group.target_id);
  const hours = $derived(ageHours(group.first_reported_at, now));
  const open = $derived(group.status === 'open');
  const can = $derived(availability(group));
  const targetHref = $derived(type === 'observation' ? `/observations/${id}` : type === 'nest' ? `/nids/${id}` : type === 'user' ? `/utilisateurs/${id}` : null);
  const media = $derived(type === 'photo' || type === 'video');
</script>

<article class="card">
  <header class="head">
    <div class="title">
      <p class="kind">{TARGET_LABEL[type]}</p>
      <h2>{group.target_label}</h2>
      <p class="by">
        {#if type === 'user'}
          Profil signalé
        {:else if group.target_author_id}
          Auteur : <a href={href(`/utilisateurs/${group.target_author_id}`)}>{group.target_author_pseudonym ?? 'compte supprimé'}</a>
        {:else}
          Auteur : compte supprimé
        {/if}
      </p>
    </div>
    <div class="badges">
      {#if open}
        <span class={['age tnum', { late: isLate(hours) }]} title="Depuis le premier signalement">{ageLabel(hours)}{isLate(hours) ? ' ⚠' : ''}</span>
      {:else}
        <Badge tone={group.status === 'actioned' ? 'success' : 'neutral'} testid={TID.state(type, id)}>{STATUS_LABEL[group.status]}</Badge>
      {/if}
      {#if group.under_review}
        <Badge tone="warning" icon={EyeOffIcon} testid={TID.underReview(type, id)}>En cours d’examen</Badge>
      {/if}
    </div>
  </header>

  {#if group.under_review}
    <p class="review">Contenu mis en retrait automatiquement à {AUTO_HIDE_COUNT} signalements : visible seulement de son auteur et des administrateurs. « Sans suite » le rétablit.</p>
  {/if}

  <div class="body">
  <div class="preview" data-testid={TID.preview}>
    {#if media && group.target_url_thumb}
      <Thumb url={group.target_url_thumb} alt="Aperçu du contenu signalé" size={240} />
    {:else}
      <div class="tile">
        {#if type === 'user'}<UserIcon size={28} strokeWidth={1.5} aria-hidden="true" />{:else}<FileTextIcon size={28} strokeWidth={1.5} aria-hidden="true" />{/if}
        <span>{TARGET_LABEL[type]} sans aperçu</span>
      </div>
    {/if}
    {#if targetHref}
      <Button size="sm" variant="quiet" href={href(targetHref)} iconEnd={ExternalLinkIcon}>Ouvrir {type === 'user' ? 'le profil' : type === 'nest' ? 'le nid' : 'l’observation'}</Button>
    {/if}
  </div>

  <section aria-labelledby="reporters-title" data-testid={TID.reporters(type, id)}>
    <h3 id="reporters-title">{group.reports.length} signalement{group.reports.length > 1 ? 's' : ''}{open ? ' ouvert' + (group.reports.length > 1 ? 's' : '') : ''}</h3>
    <ul class="reports">
      {#each group.reports as report (report.id)}
        <li>
          <div class="line">
            {#if report.reporter_id}<a href={href(`/utilisateurs/${report.reporter_id}`)}>{report.reporter_pseudonym ?? 'compte supprimé'}</a>{:else}<span class="muted">compte supprimé</span>{/if}
            <Badge tone="neutral">{REASON_LABEL[report.reason] ?? report.reason}</Badge>
            <time class="muted tnum" datetime={report.created_at}>{formatDateTime(report.created_at)}</time>
          </div>
          {#if report.comment}<blockquote>{report.comment}</blockquote>{/if}
        </li>
      {/each}
    </ul>
  </section>

  </div>

  {#if !open && group.decision}
    <p class="resolution" data-testid={TID.resolution(type, id)}>
      {decisionRecap(group.decision)}{#if group.resolved_at}, le <time datetime={group.resolved_at}>{formatDateTime(group.resolved_at)}</time>{/if}
    </p>
  {/if}

  {#if open}
    <section class="decision" aria-labelledby="decision-title">
      <h3 id="decision-title">Décision</h3>
      <div class="fields">
        <Select label="Motif de la décision" bind:value={reason} required options={REASONS.map((r) => ({ value: r.code, label: r.label }))} help="Communiqué à l’auteur dans son journal de sécurité." testid={TID.reason} />
        <TextArea label="Note interne" bind:value={note} maxlength={NOTE_MAX} rows={2} help="Visible des administrateurs seulement." testid={TID.note} />
      </div>
      <div class="actions">
        <Button disabled={busy || !can.dismiss} onclick={() => onask('dismiss')} testid={TID.dismiss(type, id)}>Sans suite <Kbd keys="d" /></Button>
        <Button variant="secondary" disabled={busy || !can.trash} onclick={() => onask('trash')} testid={TID.trash(type, id)} title={can.trash ? undefined : 'Un profil ne se met pas en corbeille'}>Corbeille <Kbd keys="t" /></Button>
        <Button variant="secondary" disabled={busy || !can.suspend} onclick={() => onask('suspend')} testid={TID.suspend(type, id)} title={can.suspend ? undefined : 'Auteur inconnu'}>Suspendre <Kbd keys="s" /></Button>
        <Button variant="secondary" disabled={busy || !can.trash_and_suspend} onclick={() => onask('trash_and_suspend')} testid={TID.trashSuspend(type, id)} title={can.trash_and_suspend ? undefined : 'Corbeille ou auteur indisponible'}>Corbeille et suspendre <Kbd keys="b" /></Button>
      </div>
    </section>
  {/if}
</article>

<style>
  .card {
    display: grid;
    gap: var(--space-4);
    padding: var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  .head {
    display: flex;
    justify-content: space-between;
    gap: var(--space-3);
  }
  .title {
    min-width: 0;
  }
  .kind {
    color: var(--text-muted);
    font: var(--text-sm);
    text-transform: uppercase;
    letter-spacing: 0.04em;
  }
  h2 {
    font: var(--title-sm);
    overflow-wrap: anywhere;
  }
  h3 {
    margin-bottom: var(--space-2);
    font: var(--text-md);
    font-weight: 600;
  }
  .by {
    margin-top: var(--space-1);
    color: var(--text-muted);
  }
  .badges {
    display: flex;
    align-items: flex-start;
    gap: var(--space-2);
    flex-shrink: 0;
  }
  .age {
    font-weight: 600;
  }
  .age.late {
    color: var(--danger);
  }
  .preview {
    display: grid;
    gap: var(--space-2);
    justify-items: start;
  }
  .body {
    display: grid;
    grid-template-columns: minmax(0, 240px) minmax(0, 1fr);
    gap: var(--space-4);
    align-items: start;
  }
  .tile {
    display: flex;
    align-items: center;
    gap: var(--space-3);
    flex-direction: column;
    align-items: flex-start;
    width: 100%;
    min-height: 120px;
    padding: var(--space-3) var(--space-4);
    border: 1px dashed var(--border);
    border-radius: var(--radius-control);
    background: var(--surface-muted);
    color: var(--text-muted);
  }
  .tile span {
    color: var(--text);
    overflow-wrap: anywhere;
  }
  .review {
    padding: var(--space-2) var(--space-3);
    border-radius: var(--radius-control);
    background: var(--surface-muted);
    border-left: 3px solid var(--warning, var(--border));
  }
  .reports {
    display: grid;
    margin: 0;
    padding: 0;
    list-style: none;
  }
  .reports li {
    padding: var(--space-2) 0;
    border-top: 1px solid var(--border);
  }
  .reports li:first-child {
    border-top: 0;
  }
  .line {
    display: flex;
    align-items: center;
    flex-wrap: wrap;
    gap: var(--space-2);
  }
  .line a {
    font-weight: 600;
    color: var(--text);
  }
  .muted {
    color: var(--text-muted);
  }
  blockquote {
    margin: var(--space-1) 0 0;
    padding-left: var(--space-3);
    border-left: 2px solid var(--border);
    color: var(--text-muted);
    overflow-wrap: anywhere;
  }
  .resolution {
    margin: 0;
    font-weight: 600;
  }
  .decision {
    padding-top: var(--space-4);
    border-top: 1px solid var(--border);
  }
  .fields {
    display: grid;
    grid-template-columns: minmax(0, 1fr) minmax(0, 1.4fr);
    gap: var(--space-3);
    align-items: start;
  }
  .actions {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
    margin-top: var(--space-3);
  }
  .actions :global(.btn.secondary:not(:disabled):nth-child(n + 2)) {
    border-color: var(--danger);
    color: var(--danger);
  }
  .actions :global(.btn.secondary:not(:disabled):nth-child(n + 2):hover) {
    background: color-mix(in srgb, var(--danger) 8%, var(--surface));
  }
  .actions :global(.kbd) {
    margin-left: var(--space-1);
  }
  @media (max-width: 767px) {
    .body,
    .fields {
      grid-template-columns: minmax(0, 1fr);
    }
  }
</style>
