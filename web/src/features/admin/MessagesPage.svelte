<script lang="ts">
  import RotateCwIcon from '@lucide/svelte/icons/rotate-cw';
  import SendIcon from '@lucide/svelte/icons/send';
  import { GRADES, GRADE_LABEL } from '../../lib/session/grades';
  import type { Role } from '../../lib/session/types';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import TextArea from '../../lib/ui/TextArea.svelte';
  import { formatDateTime, formatInt } from '../../lib/ui/format';
  import Confirm from './Confirm.svelte';
  import { takenAt } from './when';
  import {
    adminMessage,
    getAdminNotifications,
    MESSAGE_STATUS_LABEL,
    previewAdminNotification,
    sendAdminNotification,
    type AdminNotification,
    type AdminNotificationPreview,
    type MessageAudienceInput,
  } from './api';
  import { TID } from './testids';
  import './admin.css';

  const TITLE_MAX = 60;
  const BODY_MAX = 300;
  const SEND_WORD = 'ENVOYER';

  let title = $state('');
  let body = $state('');
  let everyone = $state(true);
  let grades = $state<Role[]>([]);
  let formError = $state<string | null>(null);
  let previewing = $state(false);
  let preview = $state<AdminNotificationPreview | null>(null);
  let confirmOpen = $state(false);
  let sending = $state(false);
  let sendError = $state<string | null>(null);
  let draft: { key: string; id: string } | null = null;

  let items = $state<AdminNotification[]>([]);
  let cursor = $state<string | null>(null);
  let loading = $state(true);
  let loaded = $state(false);
  let listError = $state<string | null>(null);
  let updatedAt = $state<string | null>(null);
  let seq = 0;

  const audience = $derived<MessageAudienceInput>(everyone ? { audience: 'all' } : { audience: 'grades', grades: GRADES.filter((g) => grades.includes(g)) });
  const trimmedTitle = $derived(title.trim());
  const trimmedBody = $derived(body.trim());
  const valid = $derived(trimmedTitle.length > 0 && trimmedBody.length > 0 && (everyone || grades.length > 0));
  const audienceText = (n: Pick<AdminNotification, 'audience' | 'grades'>) =>
    n.audience === 'all' ? 'Tout le monde' : n.grades.map((g) => GRADE_LABEL[g] ?? g).join(', ');

  function toggleGrade(grade: Role, on: boolean) {
    grades = on ? [...grades, grade] : grades.filter((g) => g !== grade);
  }

  async function load(more: boolean) {
    const mine = ++seq;
    loading = true;
    listError = null;
    try {
      const page = await getAdminNotifications(more ? cursor : null);
      if (mine !== seq) return;
      items = more ? [...items, ...page.items] : page.items;
      cursor = page.next_cursor;
      updatedAt = new Date().toISOString();
      loaded = true;
    } catch (e) {
      if (mine === seq) listError = adminMessage(e);
    } finally {
      if (mine === seq) loading = false;
    }
  }

  $effect(() => {
    void load(false);
  });

  async function openPreview() {
    if (!valid || previewing) return;
    previewing = true;
    formError = null;
    sendError = null;
    try {
      preview = await previewAdminNotification(audience);
      confirmOpen = true;
    } catch (e) {
      formError = adminMessage(e);
    } finally {
      previewing = false;
    }
  }

  async function send() {
    if (!preview || sending) return;
    const key = JSON.stringify([trimmedTitle, trimmedBody, audience]);
    if (!draft || draft.key !== key) draft = { key, id: crypto.randomUUID() };
    sending = true;
    sendError = null;
    try {
      await sendAdminNotification({ id: draft.id, title: trimmedTitle, body: trimmedBody, ...audience });
      draft = null;
      confirmOpen = false;
      preview = null;
      title = '';
      body = '';
      everyone = true;
      grades = [];
      await load(false);
    } catch (e) {
      sendError = adminMessage(e);
    } finally {
      sending = false;
    }
  }
</script>

<section class="adm-page" data-testid={TID.messages.screen}>
  <PageHead title="Messages aux membres" lead="Notification envoyée sur les téléphones des membres qui l’acceptent, et relisible dans l’application pendant 90 jours." />

  <form class="compose adm-card" onsubmit={(e) => { e.preventDefault(); void openPreview(); }}>
    <TextArea label="Titre" bind:value={title} maxlength={TITLE_MAX} rows={1} required autocomplete="off" style="resize: none" onkeydown={(e) => e.key === 'Enter' && e.preventDefault()} oninput={() => (title = title.replace(/\s*\n+\s*/g, ' '))} testid={TID.messages.title} />
    <TextArea label="Message" bind:value={body} maxlength={BODY_MAX} rows={4} required testid={TID.messages.body} />
    <p class="hint" data-testid={TID.messages.hint}>Pas de donnée personnelle, ni position ou code de nid.</p>
    <fieldset class="audience">
      <legend>Destinataires</legend>
      <Checkbox label="Tout le monde" bind:checked={everyone} testid={TID.messages.audienceAll} />
      {#if !everyone}
        <div class="grades">
          {#each GRADES as grade (grade)}
            <Checkbox label={GRADE_LABEL[grade]} checked={grades.includes(grade)} onchange={(e) => toggleGrade(grade, e.currentTarget.checked)} testid={TID.messages.audience(grade)} />
          {/each}
        </div>
      {/if}
    </fieldset>
    {#if formError}<p class="adm-danger" role="alert" data-testid={TID.messages.error}>{formError}</p>{/if}
    <div class="actions">
      <Button variant="primary" type="submit" icon={SendIcon} loading={previewing} disabled={!valid} testid={TID.messages.preview}>Aperçu</Button>
    </div>
  </form>

  <Confirm
    bind:open={confirmOpen}
    title="Envoyer ce message ?"
    consequence="Le message partira immédiatement et ne pourra pas être retiré."
    confirmLabel={preview ? `Envoyer à ${formatInt(preview.targeted_accounts)} ${preview.targeted_accounts > 1 ? 'comptes' : 'compte'} (${formatInt(preview.devices_targeted)} ${preview.devices_targeted > 1 ? 'appareils' : 'appareil'})` : 'Envoyer'}
    confirmTestid={TID.messages.send}
    typed={SEND_WORD}
    busy={sending}
    disabled={!preview || preview.targeted_accounts === 0}
    error={sendError}
    onconfirm={send}
  >
    <article class="push" data-testid={TID.messages.previewCard}>
      <strong>{trimmedTitle}</strong>
      <p>{trimmedBody}</p>
    </article>
    {#if preview}
      <p data-testid={TID.messages.previewCounts}>
        {formatInt(preview.targeted_accounts)} {preview.targeted_accounts > 1 ? 'comptes' : 'compte'}, {formatInt(preview.devices_targeted)} {preview.devices_targeted > 1 ? 'appareils' : 'appareil'} ({everyone ? 'tout le monde' : audienceText({ audience: 'grades', grades: audience.grades ?? [] })}).
      </p>
    {/if}
  </Confirm>

  <div class="history" data-testid={TID.messages.history}>
    <div class="head">
      <h2>Historique</h2>
      <span class="muted tnum">{#if updatedAt}Relevé {takenAt(updatedAt)}{/if}</span>
      <Button icon={RotateCwIcon} loading={loading && loaded} onclick={() => load(false)} testid={TID.messages.refresh}>Rafraîchir</Button>
    </div>
    {#if listError && !items.length}
      <ErrorState title="Historique indisponible" message={listError} onretry={() => load(false)} />
    {:else if !loaded}
      <Skeleton variant="rows" rows={4} />
    {:else if !items.length}
      <EmptyState title="Aucun message envoyé" text="Les messages envoyés apparaissent ici pendant 90 jours." />
    {:else}
      <div class="scroll">
        <table>
          <thead>
            <tr><th>Date</th><th>Auteur</th><th>Message</th><th>Public</th><th>Statut</th><th class="num">Comptes</th><th class="num">Appareils</th></tr>
          </thead>
          <tbody>
            {#each items as n (n.id)}
              <tr data-testid={TID.messages.row(n.id)}>
                <td class="tnum">{formatDateTime(n.created_at)}</td>
                <td>{n.author_pseudonym ?? 'Compte supprimé'}</td>
                <td class="msg"><strong>{n.title}</strong><span>{n.body}</span></td>
                <td>{audienceText(n)}</td>
                <td>{MESSAGE_STATUS_LABEL[n.status]}</td>
                <td class="num tnum">{formatInt(n.targeted_accounts)}</td>
                <td class="num tnum">{formatInt(n.devices_delivered)} remis sur {formatInt(n.devices_targeted)}, {formatInt(n.devices_failed)} {n.devices_failed > 1 ? 'échecs' : 'échec'}</td>
              </tr>
            {/each}
          </tbody>
        </table>
      </div>
      <div class="adm-foot">
        <span>{cursor ? 'La liste continue.' : ''}</span>
        {#if listError}<span class="adm-danger" role="alert">{listError}</span>{/if}
        {#if cursor}<Button size="sm" loading={loading} onclick={() => load(true)} testid={TID.messages.more}>Charger plus</Button>{/if}
      </div>
    {/if}
  </div>
</section>

<style>
  .compose {
    display: grid;
    gap: var(--space-3);
    padding: var(--space-4);
    max-width: 640px;
  }
  .hint {
    font: var(--text-sm);
    color: var(--text-muted);
  }
  .audience {
    display: grid;
    gap: var(--space-2);
    border: 0;
    padding: 0;
    margin: 0;
  }
  .audience legend {
    font: var(--text-sm);
    font-weight: 600;
    color: var(--text-muted);
    padding: 0;
    margin-bottom: var(--space-1);
  }
  .grades {
    display: grid;
    gap: var(--space-2);
    padding-left: var(--space-4);
  }
  .actions {
    display: flex;
    justify-content: flex-end;
  }
  .push {
    display: grid;
    gap: var(--space-1);
    padding: var(--space-3);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface-muted);
    overflow-wrap: anywhere;
  }
  .push p {
    white-space: pre-line;
  }
  .history {
    display: grid;
    gap: var(--space-3);
  }
  .head {
    display: flex;
    align-items: center;
    gap: var(--space-3);
  }
  .head h2 {
    font: var(--title-md);
    margin-right: auto;
  }
  .scroll {
    overflow-x: auto;
    border: 1px solid var(--border);
    background: var(--surface);
  }
  table {
    width: 100%;
    border-collapse: collapse;
    font: var(--text-sm);
  }
  th,
  td {
    padding: var(--space-2) var(--space-3);
    border-bottom: 1px solid var(--border);
    text-align: left;
    vertical-align: top;
  }
  th {
    color: var(--text-muted);
    font-weight: 600;
    white-space: nowrap;
  }
  .num {
    text-align: right;
  }
  .msg {
    display: grid;
    gap: 2px;
    min-width: 220px;
    max-width: 420px;
    overflow-wrap: anywhere;
  }
  .msg span {
    color: var(--text-muted);
    white-space: pre-line;
  }
</style>
